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

/// Keep all snap destinations inside the real content, with no fake edge cells.
enum DailyRibbonGeometry {
    static func cellWidth(viewport: CGFloat, density: Double, spacing: CGFloat) -> CGFloat {
        let count = CGFloat(min(6, max(2, density)))
        return max(44, (viewport - (count - 1) * spacing) / count)
    }
    static func snap(proposed: CGFloat, viewport: CGFloat, content: CGFloat,
                     cellWidth: CGFloat, spacing: CGFloat, inset: CGFloat) -> CGFloat {
        let end = max(0, content - viewport)
        let x = min(end, max(0, proposed))
        guard end > 0, x > 1, x < end - 1 else { return x }
        let stride = cellWidth + spacing
        guard stride > 0 else { return x }
        let first = inset + cellWidth / 2
        let index = max(0, ((x + viewport / 2 - first) / stride).rounded())
        return min(end, max(0, first + index * stride - viewport / 2))
    }
}

/// Keep the content coordinate underneath the two fingers as density changes.
/// The native scroll view remains responsible for ordinary single-finger scrolling.
@MainActor
private final class DailyRibbonPinchAnchor {
    private weak var scroll: UIScrollView?
    private var fraction: CGFloat?
    private var focal: CGFloat = 0
    private var requested: (stride: CGFloat, expected: CGFloat, inset: CGFloat)?
    func connect(_ view: UIScrollView) {
        scroll=view
        alignIfReady()
    }
    func begin(at point: CGFloat, stride: CGFloat, inset: CGFloat) {
        guard let scroll, stride>0 else { return }
        fraction=(scroll.contentOffset.x + scroll.adjustedContentInset.left + point - inset)/stride
        focal=point
    }
    func update(stride: CGFloat, expected: CGFloat, inset: CGFloat, translation: CGFloat) {
        guard fraction != nil else { return }
        requested=(stride,expected,inset)
        alignIfReady(translation:translation)
    }
    private var lastTranslation: CGFloat = 0
    func alignIfReady(translation: CGFloat? = nil) {
        if let translation { lastTranslation=translation }
        guard let scroll,let fraction,let request=requested,
              abs(scroll.contentSize.width-request.expected)<3 else { return }
        let insets=scroll.adjustedContentInset
        let low = -insets.left
        let high=max(low,scroll.contentSize.width-scroll.bounds.width+insets.right)
        let offset=fraction*request.stride+request.inset-focal-lastTranslation+low
        let target=min(high,max(low,offset))
        requested=nil
        if abs(target-scroll.contentOffset.x)>0.5 {
            scroll.setContentOffset(CGPoint(x:target,y:scroll.contentOffset.y),animated:false)
        }
    }
    func clear() {fraction=nil;requested=nil;lastTranslation=0}
}

private struct DailyRibbonSnap: ScrollTargetBehavior {
    let cellWidth: CGFloat
    let spacing: CGFloat
    let inset: CGFloat
    let enabled: Bool
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard enabled, context.axes.contains(.horizontal) else { return }
        target.rect.origin.x = DailyRibbonGeometry.snap(
            proposed: target.rect.minX, viewport: context.containerSize.width,
            content: context.contentSize.width, cellWidth: cellWidth, spacing: spacing, inset: inset)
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
    var focusRecord: ((UUID) -> Void)? = nil
    var rememberedPosition: Binding<UUID?>? = nil
    var openJournal: (() -> Void)? = nil
    var touchGate: InteractionTouchGate? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: UUID?
    @State private var viewportWidth: CGFloat = 350
    private var scrollAnchor: Binding<UUID?> { rememberedPosition ?? $position }
    private var rowHeight: CGFloat {
        let cell = DailyRibbonGeometry.cellWidth(viewport: max(1, viewportWidth - 2 * inset), density: pinchDensity ?? density, spacing: gap)
        return max(92, min(190, cell + 20))
    }
    @State private var localTouches = InteractionTouchGate()
    private var touches: InteractionTouchGate { touchGate ?? localTouches }
    @State private var pinching = false
    @State private var pinchStart: Double = 4.5
    @State private var pinchDensity: Double?
    @State private var pinchAnchor=DailyRibbonPinchAnchor()
    @State private var pinchEpoch=UUID()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("moments.sticker.ribbon.density") private var density = 4.5
    @AppStorage("moments.sticker.ribbon.spacing") private var spacing = 10.0
    private let inset: CGFloat = 4
    private var gap: CGFloat { CGFloat(min(20, max(4, spacing))) }

    var body: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width)
            let cellWidth = DailyRibbonGeometry.cellWidth(viewport: max(1, width - 2 * inset),
                density: pinchDensity ?? density, spacing: gap)
            let scrollable = CGFloat(records.count) * cellWidth + CGFloat(max(0, records.count - 1)) * gap + 2 * inset > width + 1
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
                        LazyHStack(spacing: gap) {
                            ForEach(records) { record in
                                tile(record, width: cellWidth, viewport: width, focused: scrollable)
                                .id(record.id)
                            }
                        }
                        .scrollTargetLayout()
                        .padding(.horizontal, inset)
                    }
                }
                .background {
                    DailyHomePanObserver(step: { offset in
                        guard !touches.blocked, !pinching else { return }; stepDay(offset)
                    }).frame(width: 0, height: 0)
                        .allowsHitTesting(false).accessibilityHidden(true)
                    CaptureScrollProbe(tracksLayout:true) {pinchAnchor.connect($0)}
                        .frame(width:0,height:0).allowsHitTesting(false)
                }
            }
            .accessibilityIdentifier("daily-ribbon-" + day)
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.always, axes: .horizontal)
            .coordinateSpace(name: "dailyRibbonViewport")
            .personalRegion(.dailyRibbonViewport)
            .scrollPosition(id: scrollAnchor, anchor: .center)
            .scrollTargetBehavior(DailyRibbonSnap(cellWidth: cellWidth, spacing: gap, inset: inset,
                enabled: scrollable && !pinching))
            .scrollDisabled(pinching)
            .background {
                InteractionTouchProbe(gate: touches, enabled:scenePhase == .active, begin: { point in
                    pinchEpoch=UUID()
                    pinchStart = density
                    pinchAnchor.clear()
                    pinchAnchor.begin(at:point.x,stride:cellWidth+gap,inset:inset)
                    pinching = true
                }, changed: { scale, translation in
                    guard pinching else{return}
                    let next=min(6,max(2,pinchStart / Double(max(0.1,scale))))
                    pinchDensity=next
                    let nextWidth=DailyRibbonGeometry.cellWidth(viewport:max(1,width-2*inset),density:next,spacing:gap)
                    let expected=max(width,CGFloat(records.count)*nextWidth+CGFloat(max(0,records.count-1))*gap+2*inset)
                    pinchAnchor.update(stride:nextWidth+gap,expected:expected,inset:inset,translation:translation.width)
                }, ended: { _, _, cancelled in
                    if !cancelled, let next = pinchDensity { density = next }
                    if cancelled {
                        pinchAnchor.clear()
                        pinchDensity=nil
                        pinching=false
                        return
                    }
                    let epoch=pinchEpoch
                    pinchDensity = nil
                    Task { @MainActor in
                        try? await Task.sleep(for:.milliseconds(60))
                        guard pinchEpoch==epoch else{return}
                        pinchAnchor.alignIfReady()
                        pinchAnchor.clear()
                        pinching=false
                    }
                })
            }
            .accessibilityAction(named: Text(MomentL10n.text("Previous day"))) { stepDay(-1) }
            .accessibilityAction(named: Text(MomentL10n.text("Next day"))) { stepDay(1) }
            .accessibilityAction(named: Text(MomentL10n.text("Open journal"))) { openJournal?() }
            .onChange(of: width, initial: true) { _, next in viewportWidth = next }
            .onChange(of:scenePhase) {_,phase in
                if phase != .active {pinchEpoch=UUID();pinchAnchor.clear();pinchDensity=nil;pinching=false}
            }
            .onDisappear {pinchEpoch=UUID();pinchAnchor.clear();pinchDensity=nil;pinching=false}
            .onAppear {
                // An explicit day selection starts at the first photo; entering
                // from the following day starts at the last photo instead.
                // Do not jump when the existing ribbon merely reappears.
                if let current = scrollAnchor.wrappedValue, records.contains(where: { $0.id == current }) { return }
                scrollAnchor.wrappedValue = enterAtEnd ? records.last?.id : records.first?.id
            }
        }
        .frame(height: rowHeight)
    }
    private func tile(_ record: DailyStickerRecord, width: CGFloat, viewport: CGFloat, focused: Bool) -> some View {
        let animateFocus = !reduceMotion && focused && !pinching
        return Button {
            guard !touches.blocked, !pinching else { return }
            if let focusRecord { focusRecord(record.id) } else { openCollection() }
        } label: {
            DailyStickerTile(store: store, record: record, showTime: showTime, showPlace: showPlace, height: width)
                .frame(width: width, height: rowHeight - 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(MomentL10n.text("Daily stickers"))
        .accessibilityIdentifier("daily-ribbon-record-" + record.id.uuidString)
        .personalRegion(.dailyMaterial(record.id,record.asset,day))
        .visualEffect { content, proxy in
            let center = proxy.frame(in: .named("dailyRibbonViewport")).midX
            let distance = animateFocus ? min(1, abs(center - viewport / 2) / max(1, viewport / 2)) : 0
            return content.scaleEffect(1 - 0.14 * distance)
                .opacity(1 - 0.15 * Double(distance))
                .offset(y: 3 * distance)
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
