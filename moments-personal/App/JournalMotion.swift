import SwiftUI
import UIKit

enum JournalMotion {
    static func coverFrame(source: CGRect, destination: CGRect, progress: CGFloat) -> CGRect {
        let p = min(1, max(0, progress))
        func lerp(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b-a)*p }
        return CGRect(x: lerp(source.minX, destination.minX), y: lerp(source.minY, destination.minY),
                      width: lerp(source.width, destination.width), height: lerp(source.height, destination.height))
    }

    static func usableCover(_ source: CGRect, viewport: CGRect) -> Bool {
        guard source.width > 0, source.height > 0, source.width.isFinite, source.height.isFinite,
              source.minX.isFinite, source.minY.isFinite, !viewport.isEmpty else { return false }
        let visible = source.intersection(viewport)
        return !visible.isNull && visible.width * visible.height >= source.width * source.height * 0.9
    }
    static func route(reduced: Bool) -> Animation? {
        reduced ? nil : .spring(duration: 0.27, bounce: 0.05)
    }
    static func panel(reduced: Bool) -> Animation? {
        reduced ? nil : .spring(duration: 0.29, bounce: 0.04)
    }
    static func local(reduced: Bool) -> Animation? {
        reduced ? nil : .easeOut(duration: 0.14)
    }
    static func edgeProgress(startX: CGFloat, translation: CGSize, width: CGFloat) -> CGFloat {
        guard startX <= 28, translation.width > 0,
              translation.width > abs(translation.height) * 1.35 else { return 0 }
        return min(max(0, width), translation.width)
    }
    static func shouldCompleteBack(progress: CGFloat, projected: CGFloat, width: CGFloat) -> Bool {
        guard width > 0, progress > 24 else { return false }
        return progress >= width * 0.36 || projected >= width * 0.55
    }
    static func monthDirection(_ translation: CGSize) -> Int {
        guard abs(translation.width) > 65, abs(translation.width) > abs(translation.height) * 1.4 else { return 0 }
        return translation.width < 0 ? 1 : -1
    }
}


/// Only the ordinary calendar uses explicit tap recognition. A drag must
/// never invoke a date's button on release, even when the month did not change.
struct CalendarSwipeState: Equatable {
    var isDragging = false
    var offset: CGFloat = 0

    init() {}

    init(translation: CGSize) {
        isDragging = true
        if abs(translation.width) > abs(translation.height) * 1.4 {
            offset = min(90, max(-90, translation.width * 0.38))
        }
    }
}

/// Use a tap recognizer rather than a press/release action for ordinary
/// date cells and journal covers. Native scrolling retains gesture ownership.
struct CalendarTapOnlyStyle: PrimitiveButtonStyle {
    var strictMovement = false

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        if strictMovement {
            // A short horizontal movement is still a drag, not a date tap.
            // Observe the full touch without preventing the parent grid swipe
            // or the native vertical scroll recognizer from participating.
            configuration.label
                .contentShape(Rectangle())
                .simultaneousGesture(DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        guard hypot(value.translation.width, value.translation.height) < 8 else { return }
                        configuration.trigger()
                    })
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { configuration.trigger() }
        } else {
            configuration.label
                .contentShape(Rectangle())
                .onTapGesture { configuration.trigger() }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { configuration.trigger() }
        }
    }
}

struct CalendarDateActivation: ViewModifier {
    let target: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if target {
            content.buttonStyle(.plain)
        } else {
            content.buttonStyle(CalendarTapOnlyStyle(strictMovement: true))
        }
    }
}


/// Saves the browse calendar's vertical position only at explicit departure.
/// Never owns a gesture, scroll delegate, or the cross-date placement grid.
@MainActor
final class CalendarBrowseScrollMemory: ObservableObject {
    private weak var scroll: UIScrollView?
    private var savedY: CGFloat?
    private var needsRestore = false
    private var scheduled = false
    private var generation = 0

    func connect(_ view: UIScrollView) {
        if scroll !== view {
            generation += 1
            scheduled = false
            scroll = view
        }
        scheduleRestore()
    }

    func remember() {
        guard let scroll, scroll.window != nil else { return }
        generation += 1
        scheduled = false
        needsRestore = false
        savedY = max(0, scroll.contentOffset.y + scroll.adjustedContentInset.top)
    }

    func resume() {
        needsRestore = savedY != nil
        scheduleRestore()
    }

    func forget() {
        generation += 1
        scheduled = false
        needsRestore = false
        savedY = nil
    }

    private func scheduleRestore() {
        guard needsRestore, !scheduled, let view = scroll, view.window != nil else { return }
        scheduled = true
        let ticket = generation
        DispatchQueue.main.async { [weak self, weak view] in
            guard let self, self.generation == ticket else { return }
            self.scheduled = false
            guard let view, self.scroll === view, view.window != nil,
                  self.needsRestore, let y = self.savedY else { return }
            view.layoutIfNeeded()
            guard view.bounds.height > 0, view.contentSize.height > 0 else { return }
            // Do not take a user's fresh gesture away from them.
            guard !view.isTracking, !view.isDragging, !view.isDecelerating else {
                self.forget()
                return
            }
            let inset = view.adjustedContentInset
            let low = -inset.top
            let high = max(low, view.contentSize.height - view.bounds.height + inset.bottom)
            self.savedY = nil
            self.needsRestore = false
            view.setContentOffset(CGPoint(x: view.contentOffset.x, y: min(high, max(low, y - inset.top))), animated: false)
        }
    }
}
