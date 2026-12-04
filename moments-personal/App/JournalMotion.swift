import SwiftUI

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

/// Preserve the Button's accessibility activation, but use a tap recognizer
/// rather than a press/release action for ordinary date cells.
struct CalendarTapOnlyStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .onTapGesture { configuration.trigger() }
    }
}

struct CalendarDateActivation: ViewModifier {
    let target: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if target {
            content.buttonStyle(.plain)
        } else {
            content.buttonStyle(CalendarTapOnlyStyle())
        }
    }
}
