import Foundation

/// Calendar dates retain their original keys. Custom pages use a disjoint,
/// typed namespace; never synthesize dates for notebook pages.
enum PageRef: Hashable, Codable {
    case daily(String)
    case notebook(bookID: UUID, pageID: UUID)

    var key: String {
        switch self {
        case .daily(let day): day
        case .notebook(let bookID, let pageID):
            "book:" + bookID.uuidString.lowercased() + ":" + pageID.uuidString.lowercased()
        }
    }

    init?(key: String) {
        if key.hasPrefix("book:") {
            let parts = key.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 3, let book = UUID(uuidString: String(parts[1])),
                  let page = UUID(uuidString: String(parts[2])) else { return nil }
            self = .notebook(bookID: book, pageID: page)
            guard self.key == key else { return nil }
        } else {
            guard PersonalDay.date(key) != nil else { return nil }
            self = .daily(key)
        }
    }

    static func isCustom(_ key: String) -> Bool {
        if case .notebook? = PageRef(key: key) { return true }
        return false
    }

    /// Capture hit regions are authored by the root; storage separately
    /// checks actual ownership and liveness before committing.
    static func targetSyntax(_ key: String) -> Bool {
        guard let ref = PageRef(key: key) else { return false }
        switch ref {
        case .daily(let day): return day <= PersonalDay.today
        case .notebook: return true
        }
    }
}

enum NotebookRef: Hashable, Identifiable {
    case diary
    case custom(UUID)
    var id: String {
        switch self {
        case .diary: "diary"
        case .custom(let id): id.uuidString
        }
    }
}

struct JournalBook: Codable, Equatable, Identifiable {
    // Stable backing identity for independent dated Diary pages. It is not a second visible notebook.
    static let diaryID = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!
    var id = UUID()
    var name: String
    var finish: PaperFinish
    var pageOrder: [UUID] = []
    var lastPage: UUID?
    var updated: Date = .now
    var archived: Bool = false
    // Optional for decoding existing books; new books freeze an explicit ratio.
    var paperRatio: JournalPaperRatio?
    var fixedPaperRatio: JournalPaperRatio { paperRatio ?? .portrait }
}
