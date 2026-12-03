import Foundation
import os

/// Local-only points of interest. Names describe operations, never dates,
/// asset digests, personal text or image contents. No network or analytics.
enum JournalTrace {
    private static let log = OSLog(subsystem: "com.eviehe.moments.personal", category: .pointsOfInterest)
    struct Span {
        fileprivate let name: StaticString
        fileprivate let id: OSSignpostID
        fileprivate let start: TimeInterval
    }

    static func begin(_ name: StaticString) -> Span {
        let id = OSSignpostID(log: log)
        os_signpost(.begin, log: log, name: name, signpostID: id)
        return Span(name: name, id: id, start: ProcessInfo.processInfo.systemUptime)
    }

    @discardableResult
    static func end(_ span: Span) -> Double {
        let ms = (ProcessInfo.processInfo.systemUptime - span.start) * 1000
        os_signpost(.end, log: log, name: span.name, signpostID: span.id, "duration_ms=%{public}.2f", ms)
        return ms
    }

    static func event(_ name: StaticString) {
        os_signpost(.event, log: log, name: name)
    }

    static func percentile(_ values: [Double], _ p: Double) -> Double? {
        let sorted = values.filter { $0.isFinite && $0 >= 0 }.sorted()
        guard !sorted.isEmpty else { return nil }
        let index = max(0, min(sorted.count - 1, Int(ceil(min(1, max(0, p)) * Double(sorted.count))) - 1))
        return sorted[index]
    }
}
