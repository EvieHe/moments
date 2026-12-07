import SwiftUI

/// Only this projection observes high-frequency viewport samples. The paper
/// builder, persistent geometry and selection do not rebuild per sample.
@MainActor
final class PaperZoomFeedback:ObservableObject {
    struct Sample:Equatable {
        var scale:CGFloat=1
        var anchor:UnitPoint = .center
        var translation:CGSize = .zero
    }
    @Published private(set) var sample=Sample()
    func begin(anchor:UnitPoint) { sample=Sample(anchor:anchor) }
    func update(zoom:CGFloat,magnification:CGFloat,translation:CGSize) {
        guard zoom.isFinite,magnification.isFinite,zoom>0,magnification>0,
              translation.width.isFinite,translation.height.isFinite else { return }
        let effective=min(4,max(0.00001,zoom*magnification))
        let next=Sample(scale:effective/zoom,anchor:sample.anchor,translation:translation)
        if sample != next { sample=next }
    }
    func reset() { if sample != Sample() { sample=Sample() } }
}

struct PaperLiveZoom<Content:View>:View {
    @ObservedObject var feedback:PaperZoomFeedback
    @ViewBuilder let content:()->Content
    var body:some View {
        content().scaleEffect(feedback.sample.scale,anchor:feedback.sample.anchor)
            .offset(feedback.sample.translation)
    }
}
