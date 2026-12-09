import Foundation
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers

// Explicit staging only, never called by the old launch/read/write paths.
struct JournalLegacyMigration {
    let repository: JournalRepository
    let media: JournalMediaStore
    let photosRoot: URL
    let localOwner: String

    /// Resumable staging. Each group commits independently, so retrying after an
    /// interruption reuses its receipt and verifies that the V7 source still matches.
    func stageAll(now: Date = .now, zone: TimeZone = .current) throws -> [JournalLegacyReceipt] {
        let groups = try repository.legacySourceGroups()
        let receipts = try groups.map { group in
            try stage(day: group.day, author: group.author, now: now, zone: zone)
        }

        guard try repository.legacySourceGroups() == groups else { throw JournalDataError.conflict }
        for (group, receipt) in zip(groups, receipts) {
            guard try repository.legacyMigration(day: group.day, author: group.author) == receipt
            else { throw JournalDataError.conflict }
        }
        return receipts
    }

    func stage(day: String, author: String, now: Date = .now, zone: TimeZone = .current) throws -> JournalLegacyReceipt {
        if let existing = try repository.legacyMigration(day: day, author: author) { return existing }
        let records = try repository.legacySource(day: day, author: author)
        let editable = author == localOwner && day <= JournalDay.key(now, zone: zone)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let items = try records.map { record -> JournalLegacyItem in
            let entry = try decoder.decode(MemoryEntry.self, from: record.payload)
            guard entry.id.uuidString == record.id,
                  entry.authorDeviceID == nil || entry.authorDeviceID == record.owner,
                  (entry.revision ?? 0) == record.revision else { throw JournalDataError.invalid }
            // Peer and future-day data are preserved as read-only original records.
            // No unnecessary copying of their media.
            let photos = try entry.photos.map { name in
                if editable { return try normalizedPhoto(name) }
                return nil as JournalMedia?
            }
            return JournalLegacyItem(record: record, createdAt: entry.createdAt,
                text: entry.text, mood: entry.mood?.rawValue, photos: photos)
        }
        let plan = try JournalLegacyPlanner.make(items: items, owner: author, day: day,
            zone: zone.identifier, editable: editable)
        return try repository.stageLegacy(plan)
    }

    private func normalizedPhoto(_ name: String) throws -> JournalMedia? {
        guard name.hasSuffix(".jpg"), UUID(uuidString: String(name.dropLast(4))) != nil,
              !name.contains("/"), !name.contains("\\") else { return nil }
        let sourceURL = photosRoot.appendingPathComponent(name, isDirectory: false)
        guard FileManager.default.fileExists(atPath: sourceURL.path) else { return nil }
        let values = try sourceURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true,
              let bytes = values.fileSize, bytes > 0, bytes <= 15_000_000 else { return nil }
        let original = try Data(contentsOf: sourceURL, options: .mappedIfSafe)
        guard let source = CGImageSourceCreateWithData(original as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2048
              ] as CFDictionary) else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData,
            UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        // Stage errors propagate; disk or hash failure is never reported as a
        // missing photograph. Original bytes and old references remain untouched.
        return try media.stage(data as Data, kind: .photo)
    }
}
