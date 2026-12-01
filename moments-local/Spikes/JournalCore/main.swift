import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
var checks = 0
func check(_ value: @autoclosure () -> Bool, _ name: String) {
    guard value() else { fatalError(name) }; checks += 1; print("PASS \(name)")
}
let today = JournalDropTarget.page("2026-11-30")
let recent = JournalDropTarget.page("2026-11-29")
let p = CGPoint(x: 10, y: 20)
var s = JournalDropSession(); s.move(to: p, over: today, at: 1)
check(s.release(over: today) == .automatic("2026-11-30"), "quick drop")
check(s.release(over: today) == .cancel, "duplicate release")
s = JournalDropSession(); s.move(to: p, over: recent, at: 1)
check(s.tick(at: 1.5) == nil, "no early hover")
check(s.tick(at: 1.8) == recent, "hover opens")
check(s.release(over: nil) == .cancel, "release outside opening row does not commit")
s = JournalDropSession(); s.move(to: p, over: recent, at: 1); _ = s.tick(at: 2)
check(s.release(over: recent) == .automatic("2026-11-29"), "release inside opening row falls back to quick drop")
s = JournalDropSession(); s.move(to: p, over: recent, at: 1); _ = s.tick(at: 2); s.opened()
s.move(to: CGPoint(x: 100, y: 100), over: nil, at: 3, canvas: CGPoint(x: 40, y: 50))
check(s.release(over: nil, canvas: CGPoint(x: 40, y: 50)) == .precise("2026-11-29", CGPoint(x: 40, y: 50)), "same session precise drop")
s = JournalDropSession(); s.move(to: p, over: today, at: 1); _ = s.tick(at: 2); s.opened()
check(s.release(over: nil, canvas: p) == .cancel, "no accidental canvas drop")
s = JournalDropSession(); s.move(to: p, over: today, at: 1); s.move(to: p, over: recent, at: 1.6)
check(s.tick(at: 1.8) == nil, "target changes restart dwell")
s.move(to: CGPoint(x: 40, y: 20), over: recent, at: 2)
check(s.tick(at: 2.5) == nil, "motion restarts dwell")
s.cancel(); check(s.release(over: today) == .cancel, "cancel never commits")
s = JournalDropSession(); s.move(to: p, over: .newDate, at: 1)
check(s.release(over: .newDate) == .chooseDate, "new date selection")
s = JournalDropSession(); s.move(to: p, over: .newDate, at: 1); check(s.tick(at: 2) == .newDate, "hover date tray")
s.move(to: p, over: recent, at: 2.1); check(s.release(over: recent) == .automatic("2026-11-29"), "date tray drop")
s = JournalDropSession(); check(s.release(over: .collection) == .collect, "collect only")
let size = JournalAutoPlacement.size(aspect: 2)!
check(size == CGSize(width: 120, height: 60), "aspect preserved")
let first = JournalAutoPlacement.place(size: size, pageHeight: 480, occupied: [])!
let next = JournalAutoPlacement.place(size: size, pageHeight: 480, occupied: [first.rect])!
check(!first.rect.insetBy(dx: -12, dy: -12).intersects(next.rect), "no overlap")
check(next == JournalAutoPlacement.place(size: size, pageHeight: 480, occupied: [first.rect]), "deterministic")
let full = CGRect(x: 0, y: 0, width: 360, height: 480)
check(JournalAutoPlacement.place(size: size, pageHeight: 480, occupied: [full])!.pageHeight == 960, "extend page")
check(JournalAutoPlacement.place(size: size, pageHeight: 2880, occupied: [CGRect(x: 0, y: 0, width: 360, height: 2880)]) == nil, "limit")
check(JournalAutoPlacement.size(aspect: .nan) == nil, "invalid geometry")
print("\(checks)/\(checks) passed")
