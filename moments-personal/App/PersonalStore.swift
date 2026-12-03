import CryptoKit
import Foundation
import SwiftUI
import UIKit

enum PaperTheme: String, CaseIterable, Codable {
    case coffee = "Coffee", moss = "Moss", rose = "Rose"

    var ink: Color {
        switch self {
        case .coffee: Color(red: 0.45, green: 0.30, blue: 0.22)
        case .moss: Color(red: 0.29, green: 0.37, blue: 0.28)
        case .rose: Color(red: 0.46, green: 0.32, blue: 0.42)
        }
    }

    var tint: Color {
        switch self {
        case .coffee: Color(red: 0.92, green: 0.87, blue: 0.82)
        case .moss: Color(red: 0.87, green: 0.91, blue: 0.85)
        case .rose: Color(red: 0.92, green: 0.86, blue: 0.90)
        }
    }
}

enum PaperFinish: String, CaseIterable, Codable {
    case fine = "Fine paper", rough = "Rough paper", frosted = "Frosted"
}

enum PersonalDay {
    static let displayLocale = Locale(identifier: "en_US")

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = displayLocale
        calendar.timeZone = .current
        return calendar
    }

    static func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1],
                    day: parts[2], hour: 12)), self.key(date) == key else { return nil }
        return date
    }

    static func label(_ key: String) -> String {
        date(key)?.formatted(.dateTime.month(.abbreviated).day().locale(displayLocale)) ?? key
    }

    static var today: String { key(.now) }
}

struct LayerPoint: Codable, Equatable {
    var x: Double
    var y: Double

    static let center = LayerPoint(x: 0.5, y: 0.5)

    static func at(_ point: CGPoint, in canvas: CGRect, size: CGSize, offset: CGSize = .zero) -> Self {
        guard canvas.width > 0, canvas.height > 0 else { return .center }
        let marginX = min(0.5, size.width / canvas.width / 2)
        let marginY = min(0.5, size.height / canvas.height / 2)
        return Self(x: min(1 - marginX, max(marginX, (point.x + offset.width - canvas.minX) / canvas.width)),
                    y: min(1 - marginY, max(marginY, (point.y + offset.height - canvas.minY) / canvas.height)))
    }
}

enum StickerEdge: String, CaseIterable, Codable, Identifiable {
    case original = "Original", white = "White", cream = "Cream", ink = "Ink", card = "Paper card"
    var id: String { rawValue }
}

struct PersonalLayer: Identifiable, Codable, Equatable {
    var id = UUID()
    let sticker: String
    var at: LayerPoint
    var angle: Double = 0
    var whiteEdge = true
    var sourcePhoto: String?
    // Optional persisted values keep v1 manifests and backups readable.
    var scale: Double?
    var edge: StickerEdge?
    var edgeWidth: Double?
    var shadow: Bool?
    var locked: Bool?

    var displayScale: Double { min(2.5, max(0.25, scale ?? 1)) }
    var displayEdge: StickerEdge { edge ?? (whiteEdge ? .white : .original) }
    var displayEdgeWidth: Double { min(6, max(1, edgeWidth ?? 2)) }
    var displayShadow: Bool { shadow ?? true }

    func rotatedSize(_ size: CGSize) -> CGSize {
        let radians = angle * .pi / 180
        return CGSize(width: abs(cos(radians)) * size.width + abs(sin(radians)) * size.height,
                      height: abs(sin(radians)) * size.width + abs(cos(radians)) * size.height)
    }
}

struct PersonalPage: Codable, Equatable {
    var text = ""
    var photos: [String] = []
    var layers: [PersonalLayer] = []
    var finish: PaperFinish = .fine
    var representative: UUID?

    var hasContent: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !photos.isEmpty || !layers.isEmpty
    }
}

struct PersonalSticker: Identifiable, Codable, Equatable {
    var id: String
    let sourcePhoto: String?
    let day: String
    let created: Date
    var name: String?
    var lastUsed: Date?
}

struct PersonalNotebook: Codable, Equatable {
    var pages: [String: PersonalPage] = [:]
    var drafts: [String: String] = [:]
    var stickers: [String: PersonalSticker] = [:]
    var theme: PaperTheme = .coffee
    var draftFinishes: [String: PaperFinish]?
    var deletedPages: [String: PersonalPage]?
    var defaultFinish: PaperFinish?
}

struct PersonalBackup: Codable {
    var version = 1
    let notebook: PersonalNotebook
    let media: [String: Data]
}

enum PersonalStorageError: LocalizedError {
    case invalid, unavailable, backupTooLarge
    var errorDescription: String? {
        switch self {
        case .backupTooLarge: "This notebook exceeds the 180 MB backup limit."
        case .invalid: "This file could not be read."
        case .unavailable: "The notebook could not be saved. Try again."
        }
    }
}

@MainActor
final class PersonalStore: ObservableObject {
    struct Placement {
        let day: String
        let layer: PersonalLayer
        let automaticallyCollected: Bool
    }

    @Published private(set) var notebook = PersonalNotebook()
    @Published private(set) var openingError: String?
    let root: URL
    private static let backupLimit = 180_000_000
    private let cache = NSCache<NSString, UIImage>()
    private var manifest: URL { root.appendingPathComponent("Notebook.json") }
    private var mediaDirectory: URL { root.appendingPathComponent("Media", isDirectory: true) }

    init(root: URL) {
        self.root = root
        cache.countLimit = 36
        reload()
    }

    func reload() {
        do {
            try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: manifest.path) {
                notebook = try JSONDecoder().decode(PersonalNotebook.self, from: Data(contentsOf: manifest))
            }
            openingError = nil
        } catch {
            openingError = "The notebook could not be opened."
        }
    }

    func page(_ day: String) -> PersonalPage {
        var page = notebook.pages[day] ?? PersonalPage(finish: notebook.defaultFinish ?? .fine)
        if let finish = notebook.draftFinishes?[day] { page.finish = finish }
        return page
    }

    func text(_ day: String) -> String { notebook.drafts[day] ?? page(day).text }

    // Include persisted, unfinished writing in every date-based entry point.
    // An untouched blank editor still does not become a journal.
    func hasVisibleContent(_ day: String) -> Bool {
        page(day).hasContent ||
        !(notebook.drafts[day] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var visibleDays: [String] {
        Set(notebook.pages.keys).union(notebook.drafts.keys)
            .filter { hasVisibleContent($0) }.sorted(by: >)
    }

    private func write(_ operation: (inout PersonalNotebook) throws -> Void) throws {
        guard openingError == nil else { throw PersonalStorageError.unavailable }
        var next = notebook
        try operation(&next)
        try JSONEncoder().encode(next).write(to: manifest, options: .atomic)
        notebook = next
    }

    func draft(_ text: String, day: String) throws {
        guard day <= PersonalDay.today, PersonalDay.date(day) != nil else { throw PersonalStorageError.invalid }
        guard text != self.text(day) else { return }
        try write { $0.drafts[day] = text }
    }

    func finish(_ day: String) throws {
        guard notebook.drafts[day] != nil else { return }
        try write { try Self.save(Self.openPage(day, in: $0), day: day, in: &$0) }
    }

    private static func openPage(_ day: String, in notebook: PersonalNotebook) -> PersonalPage {
        var page = notebook.pages[day] ?? PersonalPage(finish: notebook.defaultFinish ?? .fine)
        if let draft = notebook.drafts[day] { page.text = draft }
        if let finish = notebook.draftFinishes?[day] { page.finish = finish }
        return page
    }

    private static func save(_ page: PersonalPage, day: String, in notebook: inout PersonalNotebook) throws {
        guard day <= PersonalDay.today, PersonalDay.date(day) != nil else { throw PersonalStorageError.invalid }
        notebook.pages[day] = page.hasContent ? page : nil
        notebook.drafts[day] = nil
        notebook.draftFinishes?[day] = nil
    }

    func theme(_ theme: PaperTheme) throws { try write { $0.theme = theme } }

    func paper(_ finish: PaperFinish, day: String) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            guard page.hasContent else {
                var finishes = $0.draftFinishes ?? [:]
                finishes[day] = finish
                $0.draftFinishes = finishes
                return
            }
            page.finish = finish
            try Self.save(page, day: day, in: &$0)
        }
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func stage(_ data: Data) throws -> String {
        guard !data.isEmpty, data.count <= 40_000_000, UIImage(data: data) != nil else {
            throw PersonalStorageError.invalid
        }
        let key = Self.digest(data)
        let url = mediaDirectory.appendingPathComponent(key)
        if !FileManager.default.fileExists(atPath: url.path) { try data.write(to: url, options: .atomic) }
        return key
    }

    func bytes(_ key: String) -> Data? {
        guard key.count == 64, key.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        return try? Data(contentsOf: mediaDirectory.appendingPathComponent(key))
    }

    func image(_ key: String) -> UIImage? {
        if let image = cache.object(forKey: key as NSString) { return image }
        guard let data = bytes(key), let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key as NSString)
        return image
    }

    func keepPhoto(_ data: Data, day: String) throws {
        let key = try stage(data)
        try write {
            var page = Self.openPage(day, in: $0)
            if !page.photos.contains(key) { page.photos.append(key) }
            try Self.save(page, day: day, in: &$0)
        }
    }

    func place(_ data: Data, original: Data?, day: String, at: LayerPoint, id: UUID = UUID()) throws -> Placement {
        guard day <= PersonalDay.today, PersonalDay.date(day) != nil else { throw PersonalStorageError.invalid }
        let key = try stage(data)
        if let layer = page(day).layers.first(where: { $0.id == id }) {
            guard layer.sticker == key else { throw PersonalStorageError.invalid }
            return Placement(day: day, layer: layer, automaticallyCollected: false)
        }
        let source = try original.map(stage) ?? notebook.stickers[key]?.sourcePhoto
        return try insert(key, source: source, day: day, at: at, id: id)
    }

    func reuse(_ key: String, day: String, at: LayerPoint, id: UUID = UUID()) throws -> Placement {
        guard let sticker = notebook.stickers[key], bytes(key) != nil else { throw PersonalStorageError.invalid }
        if let layer = page(day).layers.first(where: { $0.id == id }) {
            guard layer.sticker == key else { throw PersonalStorageError.invalid }
            return Placement(day: day, layer: layer, automaticallyCollected: false)
        }
        return try insert(key, source: sticker.sourcePhoto, day: day, at: at, id: id)
    }

    private func insert(_ key: String, source: String?, day: String, at: LayerPoint, id: UUID) throws -> Placement {
        let layer = PersonalLayer(id: id, sticker: key, at: at, sourcePhoto: source)
        let newlyCollected = notebook.stickers[key] == nil
        try write {
            if newlyCollected { $0.stickers[key] = PersonalSticker(id: key, sourcePhoto: source, day: day, created: .now) }
            $0.stickers[key]?.lastUsed = .now
            var page = Self.openPage(day, in: $0)
            page.layers.append(layer)
            try Self.save(page, day: day, in: &$0)
        }
        return Placement(day: day, layer: layer, automaticallyCollected: newlyCollected)
    }

    func undo(_ placement: Placement) throws {
        try write {
            var page = Self.openPage(placement.day, in: $0)
            guard page.layers.contains(where: { $0.id == placement.layer.id }) else { return }
            page.layers.removeAll { $0.id == placement.layer.id }
            try Self.save(page, day: placement.day, in: &$0)
            if placement.automaticallyCollected,
               !$0.pages.values.contains(where: { $0.layers.contains { $0.sticker == placement.layer.sticker } }) {
                $0.stickers[placement.layer.sticker] = nil
            }
        }
    }

    func update(_ layer: PersonalLayer, day: String) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            guard let index = page.layers.firstIndex(where: { $0.id == layer.id }) else { return }
            page.layers[index] = layer
            try Self.save(page, day: day, in: &$0)
        }
    }

    func remove(_ id: UUID, day: String) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            page.layers.removeAll { $0.id == id }
            try Self.save(page, day: day, in: &$0)
        }
    }

    // Restore just the removed instance, at its original stacking position.
    // Do not overwrite edits or placements made since the deletion.
    func restoreRemovedLayer(_ layer: PersonalLayer, day: String, index: Int) throws {
        guard bytes(layer.sticker) != nil else { throw PersonalStorageError.invalid }
        try write {
            var page = Self.openPage(day, in: $0)
            guard !page.layers.contains(where: { $0.id == layer.id }) else { return }
            page.layers.insert(layer, at: min(max(0, index), page.layers.count))
            try Self.save(page, day: day, in: &$0)
        }
    }

    func removePhoto(_ key: String, day: String) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            page.photos.removeAll { $0 == key }
            try Self.save(page, day: day, in: &$0)
        }
    }

    func removeSticker(_ key: String) throws { try removeStickers([key]) }

    func removeStickers(_ keys: Set<String>) throws {
        try write { next in for key in keys { next.stickers[key] = nil } }
    }

    func renameSticker(_ key: String, name: String) throws {
        try write {
            guard $0.stickers[key] != nil else { throw PersonalStorageError.invalid }
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            $0.stickers[key]?.name = trimmed.isEmpty ? nil : String(trimmed.prefix(100))
        }
    }

    func usageDays(_ key: String) -> [String] {
        notebook.pages.keys.filter { day in page(day).layers.contains { $0.sticker == key } }.sorted(by: >)
    }

    func searchDays(_ query: String) -> [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return visibleDays }
        return visibleDays.filter { day in
            day.localizedCaseInsensitiveContains(q) ||
            PersonalDay.label(day).localizedCaseInsensitiveContains(q) ||
            text(day).localizedCaseInsensitiveContains(q)
        }
    }

    func representative(_ day: String, id: UUID) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            guard page.layers.contains(where: { $0.id == id }) else { throw PersonalStorageError.invalid }
            page.representative = id
            try Self.save(page, day: day, in: &$0)
        }
    }

    func representativeLayer(_ day: String) -> PersonalLayer? {
        let page = page(day)
        return page.layers.first { $0.id == page.representative } ?? page.layers.first
    }

    func defaultPaper(_ finish: PaperFinish) throws { try write { $0.defaultFinish = finish } }

    func deletePage(_ day: String) throws {
        try write {
            let page = Self.openPage(day, in: $0)
            guard page.hasContent, $0.deletedPages?[day] == nil else { throw PersonalStorageError.invalid }
            var deleted = $0.deletedPages ?? [:]
            deleted[day] = page
            $0.deletedPages = deleted
            $0.pages[day] = nil
            $0.drafts[day] = nil
            $0.draftFinishes?[day] = nil
        }
    }

    func restorePage(_ day: String) throws {
        try write {
            guard let page = $0.deletedPages?[day],
                  !Self.openPage(day, in: $0).hasContent else { throw PersonalStorageError.invalid }
            try Self.save(page, day: day, in: &$0)
            $0.deletedPages?[day] = nil
        }
    }

    func permanentlyDeletePage(_ day: String) throws {
        try write { $0.deletedPages?[day] = nil }
    }

    func duplicateLayer(_ layer: PersonalLayer, day: String) throws -> PersonalLayer {
        var copy = layer
        copy.id = UUID()
        copy.locked = false
        copy.at = LayerPoint(x: min(0.8, layer.at.x + 0.04), y: min(0.8, layer.at.y + 0.04))
        try write {
            var page = Self.openPage(day, in: $0)
            page.layers.append(copy)
            try Self.save(page, day: day, in: &$0)
        }
        return copy
    }

    func arrangeLayer(_ id: UUID, day: String, offset: Int) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            guard let index = page.layers.firstIndex(where: { $0.id == id }) else { throw PersonalStorageError.invalid }
            let target = max(0, min(page.layers.count - 1, index + offset))
            let layer = page.layers.remove(at: index)
            page.layers.insert(layer, at: target)
            try Self.save(page, day: day, in: &$0)
        }
    }

    func replaceLayers(_ layers: [PersonalLayer], day: String) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            page.layers = layers
            try Self.save(page, day: day, in: &$0)
        }
    }

    func transferLayer(_ id: UUID, from: String, to: String, moving: Bool) throws {
        guard from != to else { throw PersonalStorageError.invalid }
        try write {
            var source = Self.openPage(from, in: $0)
            var target = Self.openPage(to, in: $0)
            guard var layer = source.layers.first(where: { $0.id == id }) else { throw PersonalStorageError.invalid }
            if moving { source.layers.removeAll { $0.id == id } }
            else { layer.id = UUID() }
            target.layers.append(layer)
            try Self.save(source, day: from, in: &$0)
            try Self.save(target, day: to, in: &$0)
        }
    }

    func reuseBatch(_ keys: [String], day: String) throws -> [PersonalLayer] {
        guard !keys.isEmpty else { return [] }
        var inserted: [PersonalLayer] = []
        try write {
            var page = Self.openPage(day, in: $0)
            let spots = [LayerPoint(x: 0.5, y: 0.5), LayerPoint(x: 0.2, y: 0.2),
                         LayerPoint(x: 0.8, y: 0.2), LayerPoint(x: 0.2, y: 0.8), LayerPoint(x: 0.8, y: 0.8),
                         LayerPoint(x: 0.5, y: 0.2), LayerPoint(x: 0.5, y: 0.8),
                         LayerPoint(x: 0.2, y: 0.5), LayerPoint(x: 0.8, y: 0.5)]
            for key in keys {
                guard let item = $0.stickers[key], bytes(key) != nil else { throw PersonalStorageError.invalid }
                let at = spots.max { a, b in
                    func distance(_ point: LayerPoint) -> Double {
                        page.layers.map { hypot($0.at.x - point.x, $0.at.y - point.y) }.min() ?? 1
                    }
                    return distance(a) < distance(b)
                } ?? .center
                let layer = PersonalLayer(sticker: key, at: at, sourcePhoto: item.sourcePhoto)
                page.layers.append(layer)
                inserted.append(layer)
                $0.stickers[key]?.lastUsed = .now
            }
            try Self.save(page, day: day, in: &$0)
        }
        return inserted
    }

    func mediaUsage() throws -> Int64 {
        try FileManager.default.contentsOfDirectory(at: mediaDirectory, includingPropertiesForKeys: [.fileSizeKey])
            .reduce(Int64(0)) { total, url in
                total + Int64((try url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
    }

    private static func referencedKeys(_ notebook: PersonalNotebook) -> Set<String> {
        var result = Set(notebook.stickers.keys)
        result.formUnion(notebook.stickers.values.compactMap(\.sourcePhoto))
        for page in Array(notebook.pages.values) + Array((notebook.deletedPages ?? [:]).values) {
            result.formUnion(page.photos)
            result.formUnion(page.layers.map(\.sticker))
            result.formUnion(page.layers.compactMap(\.sourcePhoto))
        }
        return result
    }

    func backup() throws -> Data {
        guard openingError == nil else { throw PersonalStorageError.unavailable }
        let media = try Dictionary(uniqueKeysWithValues: Self.referencedKeys(notebook).map { key in
            guard let data = bytes(key) else { throw PersonalStorageError.invalid }
            return (key, data)
        })
        let backup = try JSONEncoder().encode(PersonalBackup(notebook: notebook, media: media))
        guard backup.count <= Self.backupLimit else { throw PersonalStorageError.backupTooLarge }
        return backup
    }

    func restore(_ data: Data) throws {
        guard data.count <= Self.backupLimit else { throw PersonalStorageError.invalid }
        let backup = try JSONDecoder().decode(PersonalBackup.self, from: data)
        let required = Self.referencedKeys(backup.notebook)
        guard backup.version == 1, required == Set(backup.media.keys),
              backup.notebook.pages.keys.allSatisfy({ PersonalDay.date($0) != nil }),
              backup.notebook.drafts.keys.allSatisfy({ PersonalDay.date($0) != nil }),
              (backup.notebook.deletedPages ?? [:]).keys.allSatisfy({ PersonalDay.date($0) != nil }),
              (Array(backup.notebook.pages.values) + Array((backup.notebook.deletedPages ?? [:]).values)).flatMap(\.layers).allSatisfy({
                  $0.at.x.isFinite && $0.at.y.isFinite && $0.angle.isFinite &&
                  ($0.scale.map { $0.isFinite && (0.25...2.5).contains($0) } ?? true) &&
                  ($0.edgeWidth.map { $0.isFinite && (1...6).contains($0) } ?? true) &&
                  (0...1).contains($0.at.x) && (0...1).contains($0.at.y)
              }) else { throw PersonalStorageError.invalid }
        for (key, bytes) in backup.media {
            guard Self.digest(bytes) == key, bytes.count <= 40_000_000, UIImage(data: bytes) != nil else {
                throw PersonalStorageError.invalid
            }
        }
        for bytes in backup.media.values { _ = try stage(bytes) }
        try JSONEncoder().encode(backup.notebook).write(to: manifest, options: .atomic)
        notebook = backup.notebook
        openingError = nil
        cache.removeAllObjects()
    }
}
