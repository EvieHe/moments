import SwiftUI
import UIKit

/// Only a new, outward drag which begins at an edge can change dates.
/// Native scrolling and deceleration never feed the date selection.
enum DailyHomeRibbonSwipe {
    struct Edge: Equatable {
        let leading: Bool
        let trailing: Bool

        init(offset: CGFloat, minimum: CGFloat, maximum: CGFloat) {
            leading = offset <= minimum + 1
            trailing = offset >= maximum - 1
        }
    }

    static func dayOffset(from edge: Edge, translation: CGPoint) -> Int? {
        let x = translation.x
        guard abs(x) >= 44, abs(x) > abs(translation.y) * 1.25 else { return nil }
        if x > 0, edge.leading { return -1 }
        if x < 0, edge.trailing { return 1 }
        return nil
    }
}

@MainActor
struct DailyHomeRibbon: View {
    let day: String
    let store: PersonalStore
    let records: [DailyStickerRecord]
    let enterAtEnd: Bool
    let showTime: Bool
    let showPlace: Bool
    let ink: Color
    let openCollection: () -> Void
    let add: () -> Void
    let stepDay: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: UUID?

    var body: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width)
            let cellWidth = min(116, max(62, width / 3.3))
            let side = max(0, (width-cellWidth)/2)
            ScrollView(.horizontal) {
                Group {
                    if records.isEmpty {
                        Button(action: add) {
                            Image(systemName: "plus")
                                .font(.system(size: 20, weight: .light))
                                .foregroundStyle(ink.opacity(0.54))
                                .frame(width: width, height: 86)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(MomentL10n.text("Add a photo"))
                        .accessibilityIdentifier("daily-add-empty")
                    } else {
                        LazyHStack(spacing: 10) {
                            ForEach(records) { record in
                                tile(record,width:cellWidth)
                                .id(record.id)
                            }
                        }
                        .scrollTargetLayout()
                        .padding(.horizontal, side)
                    }
                }
                .background {
                    DailyHomePanObserver(step: stepDay).frame(width: 0, height: 0)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .accessibilityIdentifier("daily-ribbon-" + day)
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.always, axes: .horizontal)
            .scrollPosition(id: $position, anchor: .center)
            .onAppear {
                // An explicit day selection starts at the first photo; entering
                // from the following day starts at the last photo instead.
                // Do not jump when the existing ribbon merely reappears.
                guard position == nil else { return }
                position = enterAtEnd ? records.last?.id : records.first?.id
            }
        }
        .frame(height: 96)
    }
    private func tile(_ record:DailyStickerRecord,width:CGFloat)->some View {
        let shouldReduceMotion=reduceMotion
        return Button(action:openCollection) {
            DailyStickerTile(store:store,record:record,showTime:showTime,showPlace:showPlace,height:78)
                .frame(width:width,height:92)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(MomentL10n.text("Daily stickers"))
        .accessibilityIdentifier("daily-ribbon-record-" + record.id.uuidString)
        .shadow(color:ink.opacity(shouldReduceMotion ? 0:0.08),radius:3,y:2)
        .scrollTransition(.interactive,axis:.horizontal) { content, phase in
            let distance:CGFloat = min(1,abs(phase.value))
            let scale:CGFloat = shouldReduceMotion ? 1 : 1 - 0.14*distance
            let fading:Double = shouldReduceMotion ? 1 : 1 - 0.32*Double(distance)
            return content.opacity(fading).scaleEffect(scale)
        }
    }
}

/// Observe the nearest scroll view's native pan without replacing its
/// delegate, intercepting taps, or competing with the outer vertical scroll.
private struct DailyHomePanObserver: UIViewRepresentable {
    let step: (Int) -> Void

    final class Probe: UIView {
        weak var coordinator: Coordinator?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            coordinator?.connect(self)
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            coordinator?.connect(self)
        }
    }

    @MainActor final class Coordinator: NSObject {
        var step: (Int) -> Void = { _ in }
        weak var scroll: UIScrollView?
        var start: DailyHomeRibbonSwipe.Edge?

        func disconnect() {
            scroll?.panGestureRecognizer.removeTarget(self, action: #selector(observePan(_:)))
            scroll = nil
            start = nil
        }

        func connect(_ view: UIView) {
            guard view.window != nil else { disconnect(); return }
            var ancestor = view.superview
            while let current = ancestor, !(current is UIScrollView) { ancestor = current.superview }
            let found = ancestor as? UIScrollView
            guard found !== scroll else { return }
            disconnect()
            scroll = found
            found?.panGestureRecognizer.addTarget(self, action: #selector(observePan(_:)))
        }

        @objc private func observePan(_ pan: UIPanGestureRecognizer) {
            guard let scroll else { return }
            switch pan.state {
            case .began:
                let minimum = -scroll.adjustedContentInset.left
                let maximum = max(minimum, scroll.contentSize.width - scroll.bounds.width + scroll.adjustedContentInset.right)
                start = DailyHomeRibbonSwipe.Edge(offset: scroll.contentOffset.x, minimum: minimum, maximum: maximum)
            case .ended:
                let edge = start
                start = nil
                guard let edge, let offset = DailyHomeRibbonSwipe.dayOffset(from: edge, translation: pan.translation(in: scroll)) else { return }
                step(offset)
            case .cancelled, .failed:
                start = nil
            default:
                break
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        return view
    }
    func updateUIView(_ view: Probe, context: Context) {
        context.coordinator.step = step
        context.coordinator.connect(view)
    }
    static func dismantleUIView(_ view: Probe, coordinator: Coordinator) { coordinator.disconnect() }
}
