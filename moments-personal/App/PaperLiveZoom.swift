import SwiftUI

/// High-frequency samples invalidate only the visual projection modifier,
/// not the gesture-owning canvas builder or committed paper geometry.
private final class PaperZoomFeedback: ObservableObject {
    struct Sample: Equatable {
        var scale: CGFloat = 1
        var anchor: UnitPoint = .center
    }
    @Published private(set) var sample = Sample()

    func update(zoom: CGFloat, magnification: CGFloat, anchor: UnitPoint) {
        guard zoom.isFinite, magnification.isFinite, zoom > 0, magnification > 0 else { return }
        let effective = min(4, max(0.00001, zoom * magnification))
        let next = Sample(scale: effective / zoom, anchor: anchor)
        if next != sample { sample = next }
    }

    func reset() {
        if sample != Sample() { sample = Sample() }
    }
}

private struct PaperZoomProjection: ViewModifier {
    @ObservedObject var feedback: PaperZoomFeedback
    func body(content: Content) -> some View {
        content.scaleEffect(feedback.sample.scale, anchor: feedback.sample.anchor)
    }
}

/// The gesture stays on blank paper. Object transforms and held-sticker
/// placement keep their original owners; layout commits once on release.
struct PaperLiveZoom<Content: View>: View {
    let zoom: CGFloat
    let enabled: Bool
    let begin: (UnitPoint) -> Void
    let finish: (CGFloat) -> Void
    let cancel: () -> Void
    @ViewBuilder let content: (AnyGesture<MagnifyGesture.Value>) -> Content

    @State private var feedback = PaperZoomFeedback()
    @GestureState private var active = false
    @State private var tracking = false
    @State private var span: JournalTrace.Span?

    private func endSession() {
        if let span { JournalTrace.end(span) }
        span = nil
        tracking = false
        feedback.reset()
    }

    var body: some View {
        let gesture = MagnifyGesture()
            .updating($active) { _, state, transaction in
                guard enabled else { return }
                transaction.animation = nil
                state = true
            }
            .onChanged { value in
                guard enabled else { return }
                if !tracking {
                    tracking = true
                    span = JournalTrace.begin("PaperPinchSession")
                    begin(value.startAnchor)
                }
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    feedback.update(zoom: zoom, magnification: value.magnification, anchor: value.startAnchor)
                }
            }
            .onEnded { value in
                guard tracking else { return }
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    endSession()
                    if enabled { finish(value.magnification) }
                    else { cancel() }
                }
            }
        return content(AnyGesture(gesture))
            .modifier(PaperZoomProjection(feedback: feedback))
            .onChange(of: active) { was, isActive in
                if was && !isActive && tracking { endSession(); cancel() }
            }
            .onChange(of: enabled) { _, isEnabled in
                if !isEnabled && tracking { endSession(); cancel() }
            }
            .onDisappear {
                if tracking { endSession(); cancel() }
            }
    }
}
