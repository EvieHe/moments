import Foundation

/// A single source for the Memories shown on the Time homepage.
/// This is independent of the calendar's selected month: an old text-only
/// memory must have the same chance to be seen as a recent photo memory.
enum TimeCapsuleSelection {
    static func isEligible(_ entry: MemoryEntry) -> Bool {
        !entry.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !entry.photos.isEmpty
    }

    static func shuffledIDs(from entries: [MemoryEntry]) -> [UUID] {
        entries.filter(isEligible).map(\.id).shuffled()
    }

    /// Ordered snapshot: show each real memory at most once before repeating.
    /// A new entry is included even if the UI has not regenerated its order yet.
    static func select(from entries: [MemoryEntry], orderedIDs: [UUID],
                       limit: Int = 8) -> [MemoryEntry] {
        guard limit > 0 else { return [] }
        let candidates = entries.filter(isEligible)
        let byID = Dictionary(candidates.map { ($0.id, $0) },
                              uniquingKeysWith: { first, _ in first })
        var result: [MemoryEntry] = []
        var seen = Set<UUID>()
        for id in orderedIDs {
            if seen.insert(id).inserted, let memory = byID[id] {
                result.append(memory)
                if result.count == limit { return result }
            }
        }
        // Safe fallback while first shuffle is prepared, or for newly saved records.
        for memory in candidates {
            if seen.insert(memory.id).inserted {
                result.append(memory)
                if result.count == limit { break }
            }
        }
        return result
    }
}
