import Foundation

final class Count: @unchecked Sendable {
    private let lock=NSLock()
    private var calls=0
    private var cancellations=0
    let completed=DispatchSemaphore(value:0)
    func record(_ ticket:JournalDecodeTicket) {
        lock.lock();calls+=1;if ticket.isCancelled {cancellations+=1};lock.unlock()
        completed.signal()
    }
    var result:(Int,Int) {lock.lock();defer{lock.unlock()};return (calls,cancellations)}
}
var checks=0
func check(_ condition:Bool,_ message:String) {
    guard condition else{fatalError(message)}
    checks+=1
}
let visible=DispatchQueue(label:"test.visible"),prefetch=DispatchQueue(label:"test.prefetch")
// Deterministic promotion while the original lane is unable to run.
for i in 0..<250 {
    let ticket=JournalDecodeTicket(),count=Count()
    prefetch.suspend()
    if i%2==0 {ticket.promote(to:visible)}
    ticket.install({count.record(ticket)},initial:prefetch,visible:visible)
    ticket.promote(to:visible);ticket.promote(to:visible)
    check(count.completed.wait(timeout:.now()+2) == .success,"promotion blocked")
    prefetch.resume();prefetch.sync{};visible.sync{}
    check(count.result.0==1,"double decode")
    check(count.result.1==0,"spurious cancellation")
}
// Cancellation before or after installation releases the waiting operation.
for i in 0..<250 {
    let ticket=JournalDecodeTicket(),count=Count()
    prefetch.suspend()
    if i%2==0 {ticket.cancel()}
    ticket.install({count.record(ticket)},initial:prefetch,visible:visible)
    ticket.cancel();ticket.cancel();ticket.promote(to:visible)
    check(count.completed.wait(timeout:.now()+2) == .success,"cancellation blocked")
    prefetch.resume();prefetch.sync{};visible.sync{}
    check(count.result.0==1,"double continuation after cancellation")
    check(count.result.1==1,"cancellation lost")
}
// Race the two runnable lanes and cancellation, including before install.
let racers=DispatchQueue(label:"test.racers",attributes:.concurrent)
for _ in 0..<1000 {
    let ticket=JournalDecodeTicket(),count=Count(),group=DispatchGroup()
    racers.async(group:group){ticket.install({count.record(ticket)},initial:prefetch,visible:visible)}
    racers.async(group:group){ticket.promote(to:visible)}
    racers.async(group:group){ticket.cancel()}
    check(group.wait(timeout:.now()+2) == .success,"race blocked")
    check(count.completed.wait(timeout:.now()+2) == .success,"race lost continuation")
    prefetch.sync{};visible.sync{}
    check(count.result.0==1,"race double invocation")
    check(ticket.isCancelled,"cancel flag lost")
}
print("PASS: \(checks) assertions, 1500 queue admission cases")
