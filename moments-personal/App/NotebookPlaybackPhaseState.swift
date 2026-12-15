import Foundation

/// Tiny playback metadata is independent of the much smaller decoded-frame
/// cache. A sheet can lose its pixels under memory pressure without restarting
/// its logical time when the reader or a different renderer mounts it.
struct NotebookPlaybackPhaseState {
    static let capacity = 2048
    private struct Entry {
        var epoch: TimeInterval?
        var sample: Double?
        var access: UInt64 = 0
    }
    private var entries: [String: Entry] = [:]
    private var serial: UInt64 = 0
    var count: Int { entries.count }

    mutating func elapsed(_ key: String, now: TimeInterval) -> TimeInterval {
        guard now.isFinite else { return 0 }
        var entry = entries[key] ?? Entry()
        if entry.epoch == nil { entry.epoch = now }
        let elapsed = max(0, now - (entry.epoch ?? now))
        put(entry, key: key)
        return elapsed
    }

    mutating func lastSample(_ key: String) -> Double? {
        guard let entry = entries[key] else { return nil }
        put(entry, key: key)
        return entry.sample
    }

    mutating func rememberSample(_ value: Double, key: String) {
        guard value.isFinite else { return }
        var entry = entries[key] ?? Entry()
        entry.sample = value
        put(entry, key: key)
    }

    private mutating func put(_ value: Entry, key: String) {
        if entries[key] == nil, entries.count >= Self.capacity,
           let oldest = entries.min(by: { $0.value.access < $1.value.access })?.key {
            entries.removeValue(forKey: oldest)
        }
        serial &+= 1
        var entry = value
        entry.access = serial
        entries[key] = entry
    }

    mutating func reset() {
        entries.removeAll()
        serial = 0
    }
}
