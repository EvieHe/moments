import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// A UI-only scope, never persisted as a collection ID.
enum StickerLibraryScope {
    static let defaultID=UUID(uuidString:"00000000-0000-0000-0000-000000000001")!
    static let importKey="library-import-photos"
    static func matches(_ collection:UUID?,scope:UUID?)->Bool {
        if scope==defaultID { return collection==nil }
        return scope==nil || collection==scope
    }
    static func ordered(_ a:PersonalSticker,_ b:PersonalSticker,oldestFirst:Bool)->Bool {
        if a.created==b.created { return a.id<b.id }
        return oldestFirst ? a.created<b.created : a.created>b.created
    }
}

/// A sweep is a transaction over selection only. Its first tile fixes the
/// add/remove intent; crossing a tile twice never toggles it back.
enum StickerSweepIntent: Equatable {
    case undecided, scrolling, selecting
    static func classify(from start:CGPoint,to point:CGPoint)->Self {
        let dx=abs(point.x-start.x),dy=abs(point.y-start.y)
        guard hypot(dx,dy)>=9 else {return .undecided}
        if dx>dy*1.20 {return .selecting}
        if dy>dx*1.05 || hypot(dx,dy)>=18 {return .scrolling}
        return .undecided
    }
}

struct StickerSweepSession {
    let initial:Set<String>
    let adding:Bool
    private(set) var selected:Set<String>
    private var visited=Set<String>()
    private(set) var visitOrder:[String]=[]
    init(initial:Set<String>,start:String) {
        self.initial=initial;selected=initial;adding = !initial.contains(start)
        visit(start)
    }
    mutating func visit(_ key:String) {
        guard visited.insert(key).inserted else { return }
        visitOrder.append(key)
        if adding { selected.insert(key) } else { selected.remove(key) }
    }
    mutating func traverse(from a:CGPoint,to b:CGPoint,frames:[String:CGRect],viewport:CGRect) {
        // Liang–Barsky clipping: exact intersection of a segment and a
        // visible tile, including large pointer jumps across multiple rows.
        var hits:[(String,CGFloat)]=[]
        for (key,frame) in frames where !visited.contains(key) {
            let rect=frame.intersection(viewport)
            guard !rect.isNull,!rect.isEmpty,let entry=Self.entry(a,b,rect) else {continue}
            hits.append((key,entry))
        }
        for hit in hits.sorted(by:{$0.1 == $1.1 ? $0.0 < $1.0 : $0.1 < $1.1}) {visit(hit.0)}
    }
    static func intersects(_ a:CGPoint,_ b:CGPoint,_ rect:CGRect)->Bool {entry(a,b,rect) != nil}
    private static func entry(_ a:CGPoint,_ b:CGPoint,_ rect:CGRect)->CGFloat? {
        let dx=b.x-a.x,dy=b.y-a.y
        var low:CGFloat=0,high:CGFloat=1
        for (p,q) in [(-dx,a.x-rect.minX),(dx,rect.maxX-a.x),(-dy,a.y-rect.minY),(dy,rect.maxY-a.y)] {
            if abs(p)<0.0001 { if q<0 { return nil };continue }
            let r=q/p
            if p<0 { low=max(low,r) } else { high=min(high,r) }
            if low>high { return nil }
        }
        return low
    }
}

@MainActor
final class StickerSweepDiagnostics:ObservableObject {
    @Published private(set) var snapshot="no attachment"
    private var entries:[String]=[]
    func record(_ value:String) {
        guard ProcessInfo.processInfo.environment["MOMENTS_UI_TRAY_DIAGNOSTICS"]=="1" else{return}
        entries.append(value)
        if entries.count>16 {entries.removeFirst(entries.count-16)}
        let report=entries.joined(separator:" | ")
        // Attachment/layout callbacks may occur inside a SwiftUI update.
        Task { @MainActor [weak self] in self?.snapshot=report }
    }
}

struct StickerSweepDiagnosticView:View {
    @ObservedObject var log:StickerSweepDiagnostics
    var body:some View {
        Text(log.snapshot).font(.system(size:8)).lineLimit(1)
            .frame(maxWidth:80,alignment:.leading)
            .accessibilityLabel(log.snapshot)
            .accessibilityIdentifier("tray-sweep-debug")
            .allowsHitTesting(false)
    }
}

@MainActor
final class StickerSweepController {
    let diagnostics=StickerSweepDiagnostics()
    private var frames:[String:CGRect]=[:]
    private final class WeakTile {
        weak var view:UIView?
        init(_ view:UIView) {self.view=view}
    }
    private var nativeTiles:[String:WeakTile]=[:]

    func registerNativeTile(_ view:UIView,key:String) {nativeTiles[key]=WeakTile(view)}
    func unregisterNativeTile(_ view:UIView,key:String) {
        if nativeTiles[key]?.view === view {nativeTiles.removeValue(forKey:key)}
    }
    // Use the same UIScrollView coordinate basis as physical touch, including
    // drawer transforms, content offsets and clipping.
    func nativeScroll(in window:UIWindow)->UIScrollView? {
        func enclosingScroll(_ start:UIView?)->UIScrollView? {
            var view=start
            while let current=view {
                if let scroll=current as? UIScrollView{return scroll}
                view=current.superview
            }
            return nil
        }
        for tile in nativeTiles.values {
            guard let view=tile.view,view.window === window,!view.bounds.isEmpty else{continue}
            if let found=enclosingScroll(view.superview){return found}
            let center=CGPoint(x:view.bounds.midX,y:view.bounds.midY)
            let point=view.convert(center,to:window)
            if let found=enclosingScroll(window.hitTest(point,with:nil)){return found}
        }
        return nil
    }

    func nativeFrames(in scroll:UIScrollView)->[String:CGRect] {
        var result:[String:CGRect]=[:]
        for (key,tile) in nativeTiles {
            guard let view=tile.view,view.isDescendant(of:scroll),view.window === scroll.window else{continue}
            let frame=view.convert(view.bounds,to:scroll).offsetBy(dx:-scroll.bounds.minX,dy:-scroll.bounds.minY)
            if !frame.isEmpty && !frame.isNull && !frame.isInfinite {result[key]=frame}
        }
        return result
    }
    private var session:StickerSweepSession?
    private var lastPoint:CGPoint?
    var viewport:CGRect = .zero
    private(set) var suppressTap=false
    var active:Bool { session != nil }
    var visitOrder:[String] {session?.visitOrder ?? []}

    func freshTouch() { suppressTap=false }
    func key(at point:CGPoint)->String? {
        guard viewport.contains(point) else { return nil }
        return frames.keys.sorted().first { frames[$0]?.contains(point)==true }
    }
    func begin(_ point:CGPoint,selected:Set<String>,startKey:String?=nil)->Set<String>? {
        // Pin the starting tile at touch-down. SwiftUI may publish a new
        // layout between the first contact and crossing the drag threshold.
        guard let key=startKey ?? key(at:point),frames[key] != nil else { return nil }
        session=StickerSweepSession(initial:selected,start:key)
        lastPoint=point;suppressTap=true
        return session?.selected
    }
    func move(_ point:CGPoint)->Set<String>? {
        guard var current=session,let lastPoint else { return nil }
        let previous=current.selected
        current.traverse(from:lastPoint,to:point,frames:frames,viewport:viewport)
        session=current;self.lastPoint=point
        return previous==current.selected ? nil:current.selected
    }
    func updateFrames(_ values:[String:CGRect])->Set<String>? {
        frames=values
        guard let lastPoint,active else { return nil }
        return move(lastPoint)
    }
    func finish() { session=nil;lastPoint=nil }
    func cancel()->Set<String>? {
        guard let initial=session?.initial else { return nil }
        finish();return initial
    }
    func abandon() { finish();suppressTap=false }
}

struct StickerSweepFrames:PreferenceKey {
    static var defaultValue:[String:CGRect] { [:] }
    static func reduce(value:inout [String:CGRect],nextValue:()->[String:CGRect]) {
        value.merge(nextValue(),uniquingKeysWith:{ _,new in new })
    }
}
struct StickerSweepFrame:View {
    static let space="moments-sticker-sweep-viewport"
    let id:String
    var body:some View {
        GeometryReader { proxy in
            Color.clear.preference(key:StickerSweepFrames.self,
                value:[id:proxy.frame(in:.named(Self.space))])
        }.allowsHitTesting(false)
    }
}

/// A real UIKit anchor tracks each tray tile's current physical geometry
/// inside the transitionable drawer. It never receives touches or selects.
struct StickerSweepNativeFrame:UIViewRepresentable {
    let controller:StickerSweepController
    let id:String
    final class Anchor:UIView {
        weak var controller:StickerSweepController?
        var key:String?
        func connect(_ controller:StickerSweepController,key:String) {
            if self.controller !== controller || self.key != key {
                disconnect()
                self.controller=controller;self.key=key
            }
            controller.registerNativeTile(self,key:key)
        }
        func disconnect() {
            if let key {controller?.unregisterNativeTile(self,key:key)}
            controller=nil;key=nil
        }
    }
    func makeUIView(context:Context)->Anchor {
        let view=Anchor();view.isUserInteractionEnabled=false
        view.connect(controller,key:id);return view
    }
    func updateUIView(_ view:Anchor,context:Context) {view.connect(controller,key:id)}
    static func dismantleUIView(_ view:Anchor,coordinator:()) {view.disconnect()}
}

/// Installed on its enclosing UIScrollView, or the tray's window with
/// explicit real-scroll viewport ownership (like CalendarHorizontalPan).
/// In explicit selection mode, a horizontal-first gesture starting on a tile
/// owns selection; vertical-first or gap gestures belong to native scrolling. A second finger cancels
/// the provisional sweep; the independent IX01 observer still sees it.
struct StickerSweepProbe:UIViewRepresentable {
    let controller:StickerSweepController
    @Binding var selection:Set<String>
    var enabled:Bool
    var reservedLeadingEdge:CGFloat=0
    var usesNativeFrames=false

    final class Probe:UIView {
        weak var coordinator:Coordinator?
        override func didMoveToWindow() { super.didMoveToWindow();coordinator?.attach(from:self) }
        override func layoutSubviews() { super.layoutSubviews();coordinator?.attach(from:self) }
    }
    @MainActor
    final class Coordinator:NSObject,UIGestureRecognizerDelegate {
        var owner:StickerSweepProbe
        weak var scroll:UIScrollView?
        private var recognizer:SweepRecognizer?
        private var link:CADisplayLink?
        private var pointer:CGPoint?
        private var attachmentRetry:Task<Void,Never>?
        init(_ owner:StickerSweepProbe) { self.owner=owner }

        private func targetScroll(from view:Probe,window:UIWindow)->UIScrollView? {
            var ancestor=view.superview
            while let candidate=ancestor,!(candidate is UIScrollView) { ancestor=candidate.superview }
            // The tray is hosted inside a changing drawer. Resolve the
            // actual UIKit owner from its mounted tiles if the layout probe
            // is not itself a descendant of the scroll view.
            if owner.usesNativeFrames,let tileScroll=owner.controller.nativeScroll(in:window) {return tileScroll}
            return ancestor as? UIScrollView
        }

        func attach(from view:Probe) {
            guard let window=view.window else { detach();return }
            guard let target=targetScroll(from:view,window:window) else {
                if owner.usesNativeFrames && attachmentRetry==nil {
                    trace("awaiting tray scroll")
                    attachmentRetry=Task { @MainActor [weak self,weak view] in
                        for _ in 0..<10 {
                            try? await Task.sleep(for:.milliseconds(50))
                            guard !Task.isCancelled,let self,let view,let window=view.window else{return}
                            if self.targetScroll(from:view,window:window) != nil {
                                self.attachmentRetry=nil
                                self.attach(from:view);return
                            }
                        }
                        self?.attachmentRetry=nil
                        self?.trace("tray scroll not found")
                    }
                }
                return
            }
            // The tray's physical window gesture is scoped by the real
            // viewport and tile hit. This avoids SwiftUI drawer overlays
            // starving a recognizer installed only on the inner scroll.
            let host:UIView=owner.usesNativeFrames ? window : target
            if target === scroll,recognizer?.view === host {
                if recognizer?.isEnabled != owner.enabled { recognizer?.isEnabled=owner.enabled }
                return
            }
            detach()
            let g=SweepRecognizer(target:self,action:#selector(ignoreAction))
            g.coordinator=self;g.delegate=self;g.cancelsTouchesInView=true
            g.delaysTouchesBegan=false;g.delaysTouchesEnded=true
            host.addGestureRecognizer(g)
            target.panGestureRecognizer.require(toFail:g)
            scroll=target;recognizer=g;g.isEnabled=owner.enabled
            trace("attached window=\(owner.usesNativeFrames) viewport=\(target.bounds.size)")
        }
        @objc private func ignoreAction() {}
        func detach() {
            attachmentRetry?.cancel();attachmentRetry=nil
            stop()
            if let recognizer { recognizer.view?.removeGestureRecognizer(recognizer) }
            recognizer=nil;scroll=nil;owner.controller.abandon()
        }
        func point(_ touch:UITouch)->CGPoint? {
            guard let scroll else { return nil }
            owner.controller.viewport=CGRect(origin:.zero,size:scroll.bounds.size)
            let p=touch.location(in:scroll)
            return CGPoint(x:p.x-scroll.bounds.minX,y:p.y-scroll.bounds.minY)
        }
        @discardableResult
        private func refreshNativeFrames()->Int {
            guard owner.usesNativeFrames,let scroll else{return 0}
            let frames=owner.controller.nativeFrames(in:scroll)
            if let changed=owner.controller.updateFrames(frames) {owner.selection=changed}
            return frames.count
        }
        private func trace(_ value:String) {
            guard owner.usesNativeFrames else{return}
            owner.controller.diagnostics.record(value)
            #if DEBUG
            if ProcessInfo.processInfo.environment["MOMENTS_UI_RUN"] != nil {print("TraySweep: "+value)}
            #endif
        }
        func startKey(_ p:CGPoint)->String? {
            let count=refreshNativeFrames()
            owner.controller.freshTouch()
            let key=owner.enabled && p.x>=owner.reservedLeadingEdge ? owner.controller.key(at:p) : nil
            trace("start enabled=\(owner.enabled) frames=\(count) point=\(p) viewport=\(owner.controller.viewport) hit=\(key != nil)")
            return key
        }
        func noteIntent(_ value:String) {trace(value)}
        func begin(_ p:CGPoint,key:String)->Bool {
            guard owner.enabled,let selected=owner.controller.begin(p,selected:owner.selection,startKey:key) else { return false }
            owner.selection=selected
            trace("begin selected=\(selected.count)")
            return true
        }
        func move(_ p:CGPoint) {
            refreshNativeFrames()
            pointer=p
            if let changed=owner.controller.move(p) { owner.selection=changed }
            if link==nil {
                let display=CADisplayLink(target:self,selector:#selector(tick(_:)))
                display.add(to:.main,forMode:.common);link=display
            }
        }
        func finish(cancelled:Bool) {
            trace("finish cancelled=\(cancelled) selected=\(owner.selection.count)")
            stop()
            if cancelled {
                if let baseline=owner.controller.cancel(),owner.enabled { owner.selection=baseline }
            } else { owner.controller.finish() }
        }
        private func stop() { link?.invalidate();link=nil;pointer=nil }
        @objc private func tick(_ display:CADisplayLink) {
            guard owner.enabled,owner.controller.active,let scroll,let pointer else { stop();return }
            let height=scroll.bounds.height,edge=min(56,height/4)
            guard edge>0,pointer.x >= -20,pointer.x <= scroll.bounds.width+20 else { return }
            let fraction:CGFloat
            if pointer.y<edge { fraction = -min(1,max(0,(edge-pointer.y)/edge)) }
            else if pointer.y>height-edge { fraction=min(1,max(0,(pointer.y-height+edge)/edge)) }
            else { return }
            let dt=max(0,min(1.0/20,display.targetTimestamp-display.timestamp))
            let inset=scroll.adjustedContentInset
            let low = -inset.top,high=max(low,scroll.contentSize.height-height+inset.bottom)
            let target=min(high,max(low,scroll.contentOffset.y+fraction*480*CGFloat(dt)))
            if abs(target-scroll.contentOffset.y)>0.1 {
                scroll.setContentOffset(CGPoint(x:scroll.contentOffset.x,y:target),animated:false)
                refreshNativeFrames()
                // Preference updates hit-test the new visible tiles against
                // the stationary finger, not the old offscreen frame map.
            }
        }
        func gestureRecognizer(_ gestureRecognizer:UIGestureRecognizer,shouldReceive touch:UITouch)->Bool {
            guard owner.usesNativeFrames else{return true}
            guard owner.enabled,let scroll,!scroll.isHidden,scroll.alpha>0.01 else{return false}
            // A second physical finger cancels the active selection
            // transaction even if it lands just outside the tray.
            if recognizer?.hasPrimary==true{return true}
            let point=touch.location(in:scroll)
            guard scroll.bounds.contains(point) else{return false}
            trace("received window touch")
            return true
        }
        func gestureRecognizer(_ gestureRecognizer:UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer:UIGestureRecognizer)->Bool {
            otherGestureRecognizer !== scroll?.panGestureRecognizer
        }
    }
    final class SweepRecognizer:UIGestureRecognizer {
        weak var coordinator:Coordinator?
        private var primary:UITouch?
        var hasPrimary:Bool {primary != nil}
        private var start=CGPoint.zero
        private var started=false
        private var startKey:String?
        // Only a horizontal-first tile-originating single-finger drag owns selection.
        // The independent touch observer remains simultaneous and can
        // revoke this transaction when a second finger arrives.
        override func canBePrevented(by preventingGestureRecognizer:UIGestureRecognizer)->Bool {
            startKey == nil
        }
        override func touchesBegan(_ touches:Set<UITouch>,with event:UIEvent) {
            guard let coordinator else { state = .failed;return }
            if primary != nil || touches.count != 1 {
                coordinator.finish(cancelled:true);started=false
                state = state == .possible ? .failed:.cancelled
                return
            }
            guard let first=touches.first,let point=coordinator.point(first),let key=coordinator.startKey(point) else {
                state = .failed;return
            }
            primary=first;start=point;startKey=key
        }
        override func touchesMoved(_ touches:Set<UITouch>,with event:UIEvent) {
            guard let coordinator,let primary,touches.contains(primary),let p=coordinator.point(primary) else { return }
            if !started {
                switch StickerSweepIntent.classify(from:start,to:p) {
                case .undecided:return
                case .scrolling:coordinator.noteIntent("vertical scroll");state = .failed;return
                case .selecting:coordinator.noteIntent("horizontal select");break
                }
                guard let startKey,coordinator.begin(start,key:startKey) else { state = .failed;return }
                started=true;state = .began
            } else { state = .changed }
            coordinator.move(p)
        }
        override func touchesEnded(_ touches:Set<UITouch>,with event:UIEvent) {
            guard let primary,touches.contains(primary) else { return }
            // A quick reverse swipe may coalesce its final movement into
            // touch-up. Do not turn a real drag into a failed tap.
            if !started,let coordinator,let key=startKey,let p=coordinator.point(primary),
               StickerSweepIntent.classify(from:start,to:p) == .selecting,coordinator.begin(start,key:key) {
                started=true;state = .began
            }
            if started {
                if let p=coordinator?.point(primary) { coordinator?.move(p) }
                coordinator?.finish(cancelled:false);started=false;state = .ended
            } else { state = .failed }
        }
        override func touchesCancelled(_ touches:Set<UITouch>,with event:UIEvent) {
            coordinator?.finish(cancelled:true);started=false
            state = state == .possible ? .failed:.cancelled
        }
        override func reset() {
            super.reset()
            if started { coordinator?.finish(cancelled:true) }
            primary=nil;startKey=nil;started=false
        }
    }
    func makeCoordinator()->Coordinator { Coordinator(self) }
    func makeUIView(context:Context)->Probe {
        let view=Probe();view.isUserInteractionEnabled=false;view.coordinator=context.coordinator;return view
    }
    func updateUIView(_ view:Probe,context:Context) {
        context.coordinator.owner=self;context.coordinator.attach(from:view)
    }
    static func dismantleUIView(_ view:Probe,coordinator:Coordinator) { coordinator.detach() }
}
