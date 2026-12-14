import SwiftUI
import UIKit

/// Geometry is shared by the native scroll and the paper preview. No change
/// to stored artwork, page IDs, or the editor's gesture/transaction ownership.
enum NotebookBrowseGeometry {
    static func stride(_ width: CGFloat) -> CGFloat { max(1, width * 0.53) }
    static func paperSize(in viewport: CGSize, extent: CGSize) -> CGSize {
        let ratio = max(0.01, extent.width / max(1, extent.height))
        let w = min(max(1, viewport.width * 0.90), max(1, viewport.height - 16) * ratio)
        return CGSize(width: w, height: w / ratio)
    }
    struct Projection {
        let offset: CGFloat
        let degrees: Double
        let scale: CGFloat
        let opacity: Double
        let depth: Double
    }
    static func projection(distance d: CGFloat, width: CGFloat, reduced: Bool) -> Projection {
        let a = abs(d), sign: CGFloat = d < 0 ? -1 : 1
        let e = sin(min(a, 1) * .pi / 2)
        let target = sign * (stride(width) * e + max(0, a - 1) * width * 0.126)
        return Projection(offset: reduced ? 0 : target - d * stride(width),
                          degrees: reduced ? 0 : Double(-sign * 36 * e),
                          scale: reduced ? 1 : 1 - 0.09 * e,
                          opacity: reduced ? 1 : Double(min(1, max(0, (4.7 - a) / 0.65))),
                          depth: -Double(a))
    }
    static func readerReturn(translation: CGSize, projected: CGSize) -> Bool {
        let up = -translation.height
        return up > abs(translation.width) * 1.4 &&
            (up >= 92 || (up >= 27 && -projected.height >= 190))
    }
}

/// Continuous damped spring. One state per browser, never per sticker.
/// Driving force is scroll velocity, not a new animation on page selection.
struct NotebookStickerSpring {
    var displacement: CGFloat = 0
    var velocity: CGFloat = 0
    mutating func step(scrollVelocity: CGFloat, dt: CGFloat) {
        let duration = min(max(dt, 0), 0.05)
        let count = max(1, Int(ceil(duration / (1.0 / 120.0))))
        let h = duration / CGFloat(count)
        let target = min(10, max(-10, -scrollVelocity * 0.022))
        for _ in 0..<count {
            velocity += (320 * (target - displacement) - 18 * velocity) * h
            displacement = min(10, max(-10, displacement + velocity * h))
        }
        if abs(target) < 0.01 && abs(displacement) < 0.035 && abs(velocity) < 0.5 {
            displacement = 0; velocity = 0
        }
    }
}

struct NotebookStickerMotion: Equatable {
    var displacement: CGFloat = 0
    static let zero = Self()
    func weight(_ layer: PersonalLayer, order: Int) -> CGFloat {
        if layer.isPhoto || layer.isText || layer.isPrimary || layer.isEmptyPhotoFrame { return 0 }
        if layer.isDecoration { return 0.16 }
        return 0.78 + CGFloat(order % 4) * 0.07
    }
    func offset(_ layer: PersonalLayer, order: Int) -> CGSize {
        let w = weight(layer, order: order)
        let direction: CGFloat = order % 2 == 0 ? 1 : -1
        return CGSize(width: displacement * w, height: displacement * w * direction * 0.13)
    }
    func rotation(_ layer: PersonalLayer, order: Int) -> Double {
        Double(displacement * weight(layer, order: order) * (order % 2 == 0 ? 0.38 : -0.29))
    }
}
private struct NotebookStickerMotionKey: EnvironmentKey {
    static let defaultValue = NotebookStickerMotion.zero
}
extension EnvironmentValues {
    var notebookStickerMotion: NotebookStickerMotion {
        get { self[NotebookStickerMotionKey.self] }
        set { self[NotebookStickerMotionKey.self] = newValue }
    }
}

/// Read UIKit's existing scroll offset without taking its delegate or
/// installing a competing recognizer. Only mounted card views observe samples.
@MainActor
final class NotebookPagerMotion: NSObject, ObservableObject {
    struct Sample: Equatable {
        var position: CGFloat = 0
        var displacement: CGFloat = 0
        var moving = false
    }
    @Published private(set) var sample = Sample()
    private weak var scroll: UIScrollView?
    private var link: CADisplayLink?
    private var previousOffset: CGFloat = 0
    private var previousTime: CFTimeInterval = 0
    private var spring = NotebookStickerSpring()
    private var stride: CGFloat = 1
    private var reduced = false
    func connect(_ view: UIScrollView, stride: CGFloat, reduced: Bool) {
        self.stride = max(1, stride); self.reduced = reduced
        guard scroll !== view || link == nil else { return }
        stop()
        scroll = view
        previousOffset = view.contentOffset.x + view.adjustedContentInset.left
        sample = Sample(position: previousOffset / self.stride)
        let display = CADisplayLink(target: self, selector: #selector(tick(_:)))
        display.add(to: .main, forMode: .common)
        link = display
    }
    func stop() {
        link?.invalidate(); link = nil; scroll = nil
        previousTime = 0; spring = NotebookStickerSpring()
    }
    @objc private func tick(_ display: CADisplayLink) {
        guard let scroll, scroll.window != nil else { stop(); return }
        let offset = scroll.contentOffset.x + scroll.adjustedContentInset.left
        let dt = previousTime == 0 ? 1.0 / 60.0 : min(0.05, max(0.001, display.timestamp - previousTime))
        let moving = scroll.isDragging || scroll.isDecelerating || abs(offset - previousOffset) > 0.05
        let speed = (offset - previousOffset) / CGFloat(dt)
        previousTime = display.timestamp; previousOffset = offset
        if reduced { spring = NotebookStickerSpring() }
        else { spring.step(scrollVelocity: speed, dt: CGFloat(dt)) }
        let next = Sample(position: offset / stride, displacement: spring.displacement, moving: moving)
        if next != sample { sample = next }
    }
}
@MainActor
struct NotebookPagerCard<Content: View>: View {
    @ObservedObject var motion: NotebookPagerMotion
    let index: Int
    let width: CGFloat
    let reduced: Bool
    let content: Content
    init(motion: NotebookPagerMotion, index: Int, width: CGFloat, reduced: Bool, @ViewBuilder content: () -> Content) {
        self.motion = motion; self.index = index; self.width = width; self.reduced = reduced
        self.content = content()
    }
    var body: some View {
        let d = CGFloat(index) - motion.sample.position
        let p = NotebookBrowseGeometry.projection(distance: d, width: width, reduced: reduced)
        content
            .environment(\.notebookStickerMotion, NotebookStickerMotion(displacement: reduced ? 0 : motion.sample.displacement * max(0.18, 1 - abs(d) * 0.23)))
            .scaleEffect(p.scale)
            .rotation3DEffect(.degrees(p.degrees), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
            .opacity(p.opacity)
            .offset(x: p.offset)
            .frame(width: NotebookBrowseGeometry.stride(width))
            .zIndex(p.depth)
    }
}

struct HomeNotebookCoverFrames: PreferenceKey {
    static let defaultValue: [String:CGRect] = [:]
    static func reduce(value: inout [String:CGRect], nextValue: () -> [String:CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// One progress value, separate cover and actual inner artwork. No asset
/// morphing: the front cover always keeps its measured physical proportion.
@MainActor
struct NotebookCoverOpening<Cover:View,Paper:View>: View, Animatable {
    let source: CGRect
    let inner: CGRect
    nonisolated var progress: CGFloat
    let cover: Cover
    let paper: Paper
    init(source:CGRect,inner:CGRect,progress:CGFloat,@ViewBuilder cover:()->Cover,@ViewBuilder paper:()->Paper) {
        self.source=source;self.inner=inner;self.progress=progress
        self.cover=cover();self.paper=paper()
    }
    nonisolated var animatableData: CGFloat {
        get {progress}
        set {progress=newValue}
    }
    private func phase(_ low:CGFloat,_ high:CGFloat)->CGFloat {
        min(1,max(0,(progress-low)/(high-low)))
    }
    var body: some View {
        let ratio=max(0.01,source.width/max(1,source.height))
        let w=min(max(inner.width,source.width),max(inner.height,source.height)*ratio)
        let h=w/ratio
        let target=CGRect(x:inner.midX-w/2,y:inner.midY-h/2,width:w,height:h)
        let rect=JournalMotion.coverFrame(source:source,destination:target,progress:phase(0,0.58))
        ZStack {
            paper.frame(width:inner.width,height:inner.height)
                .position(x:inner.midX,y:inner.midY)
                .opacity(Double(phase(0.28,0.65)))
            cover.frame(width:rect.width,height:rect.height)
                .rotation3DEffect(.degrees(-104*Double(phase(0.27,0.91))),axis:(x:0,y:1,z:0),anchor:.leading,perspective:0.5)
                .opacity(Double(1-phase(0.70,0.90)))
                .position(x:rect.midX,y:rect.midY)
        }
    }
}
