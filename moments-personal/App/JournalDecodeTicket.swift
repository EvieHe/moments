import Foundation

// One pending operation, claimable by either lane. Promotion of a queued
// prefetch never starts a second decode, and cancellation releases a
// waiting continuation even when its original lane has a backlog.
final class JournalDecodeTicket: @unchecked Sendable {
    private let lock=NSLock()
    private var cancelled=false
    private var promoted=false
    private var pending:(@Sendable ()->Void)?
    var isCancelled: Bool { lock.lock(); defer {lock.unlock()}; return cancelled }
    func install(_ work:@escaping @Sendable ()->Void,initial:DispatchQueue,visible:DispatchQueue) {
        lock.lock()
        if cancelled {lock.unlock();work();return}
        pending=work
        let lane=promoted ? visible:initial
        lock.unlock()
        lane.async {self.run()}
    }
    func promote(to lane:DispatchQueue) {
        lock.lock()
        let enqueue = !promoted && pending != nil && !cancelled
        promoted=true
        lock.unlock()
        if enqueue {lane.async {self.run()}}
    }
    private func run() {
        lock.lock();let work=pending;pending=nil;lock.unlock()
        work?()
    }
    func cancel() {
        lock.lock();cancelled=true;let work=pending;pending=nil;lock.unlock()
        work?()
    }
}
