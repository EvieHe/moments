import SwiftUI

/// Only this subtree observes the high-frequency gesture. Logical paper
/// geometry, scroll rebase, thumbnails and store stay at the committed zoom
/// until release. This is intentionally not a replacement UIScrollView yet.
struct PaperLiveZoom<Content: View>: View {
    let zoom: CGFloat
    let enabled: Bool
    let begin: (UnitPoint) -> Void
    let finish: (CGFloat) -> Void
    let cancel: () -> Void
    @ViewBuilder let content: (AnyGesture<MagnifyGesture.Value>) -> Content

    private struct Feedback {
        var scale: CGFloat = 1
        var anchor: UnitPoint = .center
        var active = false
    }
    @GestureState private var feedback = Feedback()
    @State private var tracking = false

    var body: some View {
        let gesture = MagnifyGesture()
            .updating($feedback) { value, state, transaction in
                guard enabled else { return }
                transaction.animation = nil
                let effective = min(4, max(0.00001, zoom * value.magnification))
                state = Feedback(scale: effective / max(0.00001, zoom),
                                 anchor: value.startAnchor, active: true)
            }
            .onChanged { value in
                guard enabled, !tracking else { return }
                tracking = true
                begin(value.startAnchor)
            }
            .onEnded { value in
                guard tracking else { return }
                tracking = false
                if enabled { finish(value.magnification) }
                else { cancel() }
            }
        return content(AnyGesture(gesture))
            .scaleEffect(feedback.scale, anchor: feedback.anchor)
            .onChange(of: feedback.active) { was, active in
                if was && !active && tracking { tracking = false; cancel() }
            }
    }
}
