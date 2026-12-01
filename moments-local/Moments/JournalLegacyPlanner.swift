import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// No I/O and no mutation of V7. A plan is only staged until the activation gate.
struct JournalLegacyItem {
    let record: JournalLegacyRecord
    let createdAt: Date
    let text: String
    let mood: String?
    let photos: [JournalMedia?] // same order as original photos; nil is a missing image
}

struct JournalLegacyLink: Codable, Equatable {
    let memoryID: String
    let elementIDs: [UUID]
    let missingPhotoPositions: [Int]
}

struct JournalLegacyPlan {
    let owner: String
    let day: String
    let records: [JournalLegacyRecord]
    let page: JournalPage?
    let assets: [JournalMedia]
    let links: [JournalLegacyLink]
    let readOnlyReason: String?
}

struct JournalLegacyReceipt: Codable, Equatable {
    let owner: String
    let day: String
    let pageID: UUID?
    let links: [JournalLegacyLink]
    let readOnlyReason: String?
}

enum JournalLegacyPlanner {
    static func make(items: [JournalLegacyItem], owner: String, day: String,
                     zone: String, editable: Bool) throws -> JournalLegacyPlan {
        guard !items.isEmpty, JournalDay.valid(day), UUID(uuidString: owner) != nil,
              items.allSatisfy({ $0.record.owner == owner && $0.record.day == day && UUID(uuidString: $0.record.id) != nil }),
              Set(items.map { $0.record.id }).count == items.count else { throw JournalDataError.invalid }
        let ordered = items.sorted { a, b in
            a.createdAt == b.createdAt ? a.record.id < b.record.id : a.createdAt < b.createdAt
        }
        let records = ordered.map(\.record).sorted { $0.id < $1.id }
        func fallback(_ reason: String) -> JournalLegacyPlan {
            JournalLegacyPlan(owner: owner, day: day, records: records, page: nil, assets: [],
                links: ordered.map { item in JournalLegacyLink(memoryID: item.record.id, elementIDs: [],
                    missingPhotoPositions: editable ? item.photos.indices.filter { item.photos[$0] == nil } : []) }, readOnlyReason: reason)
        }
        guard editable else { return fallback("read_only_author_or_date") }
        var page = JournalPage(id: UUID(), owner: owner, day: day, originZone: zone, revision: 1)
        var links: [JournalLegacyLink] = []
        var assets: [String: JournalMedia] = [:]
        var y: CGFloat = 24
        func append(_ kind: JournalElement.Kind, _ media: JournalMedia?, _ text: String?, _ size: CGSize) -> UUID? {
            guard page.elements.count < 200, size.height.isFinite, size.width.isFinite,
                  size.height > 0, size.width > 0, y + size.height + 16 <= 2880 else { return nil }
            let id = UUID()
            let element = JournalElement(id: id, kind: kind, mediaKey: media?.key, text: text,
                importedCopy: true, rect: CGRect(x: (360 - size.width) / 2, y: y, width: size.width, height: size.height))
            guard element.valid else { return nil }
            page.elements.append(element)
            y += size.height + 16
            return id
        }
        for item in ordered {
            var ids: [UUID] = []
            var missing: [Int] = []
            if let mood = item.mood { page.mood = mood }
            if !item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                // Conservative estimate. The native renderer must measure and review before activation.
                let lines = item.text.split(separator: "\n", omittingEmptySubsequences: false)
                    .reduce(0) { $0 + max(1, Int(ceil(Double($1.count) / 16))) }
                guard item.text.count <= 5000, let id = append(.text, nil, item.text,
                    CGSize(width: 328, height: max(48, CGFloat(lines) * 26 + 20))) else { return fallback("content_exceeds_canvas") }
                ids.append(id)
            }
            for (position, photo) in item.photos.enumerated() {
                if let photo {
                    guard photo.valid, photo.kind == .photo,
                          let size = JournalAutoPlacement.size(aspect: CGFloat(photo.width) / CGFloat(photo.height), longEdge: 260),
                          let id = append(.photo, photo, nil, size) else { return fallback("content_exceeds_canvas") }
                    assets[photo.key] = photo; ids.append(id)
                } else {
                    missing.append(position)
                    guard let id = append(.text, nil, "照片暂不可用", CGSize(width: 328, height: 54)) else { return fallback("content_exceeds_canvas") }
                    ids.append(id)
                }
            }
            links.append(JournalLegacyLink(memoryID: item.record.id, elementIDs: ids, missingPhotoPositions: missing))
        }
        guard !page.elements.isEmpty else { return fallback("no_editable_content") }
        page.height = max(480, ceil(y / 480) * 480)
        guard page.valid else { return fallback("content_exceeds_canvas") }
        return JournalLegacyPlan(owner: owner, day: day, records: records, page: page,
            assets: assets.values.sorted { $0.key < $1.key }, links: links, readOnlyReason: nil)
    }
}
