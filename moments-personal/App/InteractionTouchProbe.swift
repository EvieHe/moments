import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// The latch belongs to a physical touch sequence, not the magnification
/// factor. A late SwiftUI tap/drag end must still be rejected after pinch ends.
/// A new physical single touch is the only thing that reopens the latch.
@MainActor
final class InteractionTouchGate {
    private(set) var blocked=false
    private(set) var active=false
    // The final tap may arrive after SwiftUI has reset GestureState.
    private(set) var objectDragClaimed=false
    func claimObjectDrag() {objectDragClaimed=true}
    // Cross-day presentation is independent of physical pinch ownership.
    // A new finger can still interrupt the native rail, but cannot lift a
    // moving/hidden poster from the previous date.
    var presentationBlocked=false
    // Measure stationary time from physical events, not the delivery time
    // of the first SwiftUI drag. Once past the slop, a crop stays a crop.
    private var startTime:TimeInterval?
    private var startPoint=CGPoint.zero
    private var stationaryDuration:TimeInterval?
    func begin(at time:TimeInterval?=nil,point:CGPoint = .zero) {
        blocked=false;active=true;objectDragClaimed=false
        startTime=time;startPoint=point;stationaryDuration=nil
    }
    func trackMovement(at time:TimeInterval,point:CGPoint) {
        guard active,!blocked,let startTime,stationaryDuration==nil,
              hypot(point.x-startPoint.x,point.y-startPoint.y)>=8 else{return}
        stationaryDuration=max(0,time-startTime)
    }
    var qualifiesForSlotHold:Bool {
        guard !blocked,let startTime else{return false}
        // SwiftUI can deliver the final drag AFTER the physical observer
        // has ended. Preserve measured pre-movement hold time for that
        // sequence; never turn a stationary completed tap into a drag.
        if let stationaryDuration {return stationaryDuration>=0.35}
        return active && ProcessInfo.processInfo.systemUptime-startTime>=0.35
    }
    func multiple() { blocked=true }
    func end(cancelled:Bool=false) {
        active=false
        if cancelled {startTime=nil;stationaryDuration=nil}
    }
}

/// Observe the window's physical touch sequence in a visible viewport. Never
/// prevent native scroll, the held-sticker recognizer, or normal one-finger
/// interactions. Report a centroid and distance ratio as a single session.
struct InteractionTouchProbe:UIViewRepresentable {
    let gate:InteractionTouchGate
    var enabled=true
    var pairStartsInBounds=false
    var first:()->Void={}
    var begin:(CGPoint)->Void={_ in}
    var changed:(CGFloat,CGSize)->Void={_,_ in}
    var ended:(CGFloat,CGSize,Bool)->Void={_,_,_ in}
    // Optional physical pair hooks; existing list-density clients remain unchanged.
    var pairBegan:((CGPoint,CGPoint)->Void)?=nil
    var pairChanged:((CGFloat,CGSize,Double)->Void)?=nil
    var pairEnded:((CGFloat,CGSize,Double,Bool)->Void)?=nil

    func makeUIView(context:Context)->Anchor {
        let anchor=Anchor();anchor.isUserInteractionEnabled=false
        anchor.owner=self;return anchor
    }
    func updateUIView(_ view:Anchor,context:Context) { view.owner=self }
    static func dismantleUIView(_ view:Anchor,coordinator:()) { view.detach() }

    final class Anchor:UIView,UIGestureRecognizerDelegate {
        var owner:InteractionTouchProbe?
        private lazy var observer:Observer = {
            let g=Observer(target:self,action:#selector(ignoreAction))
            g.anchor=self;g.delegate=self;g.cancelsTouchesInView=false
            g.delaysTouchesBegan=false;g.delaysTouchesEnded=false
            return g
        }()
        @objc private func ignoreAction() {}
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if observer.view !== window {
                detach();window?.addGestureRecognizer(observer)
            }
        }
        func detach() {
            observer.view?.removeGestureRecognizer(observer)
        }
        func gestureRecognizer(_ gesture:UIGestureRecognizer,shouldReceive touch:UITouch)->Bool {
            guard let owner,owner.enabled,window != nil else { return false }
            return bounds.contains(touch.location(in:self)) || (observer.hasTouches && !owner.pairStartsInBounds)
        }
        func gestureRecognizer(_ gestureRecognizer:UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer:UIGestureRecognizer)->Bool { true }
    }

    final class Observer:UIGestureRecognizer {
        weak var anchor:Anchor?
        private var contacts:[UITouch]=[]
        private var initialCenter=CGPoint.zero
        private var initialDistance:CGFloat=1
        private var lastScale:CGFloat=1
        private var lastTranslation=CGSize.zero
        private var previousAngle:Double=0
        private var lastRotation:Double=0
        private var reporting=false
        private var consumed=false
        private var delivered=false
        var hasTouches:Bool { !contacts.isEmpty }

        override func canPrevent(_ preventedGestureRecognizer:UIGestureRecognizer)->Bool { false }
        override func canBePrevented(by preventingGestureRecognizer:UIGestureRecognizer)->Bool { false }
        private func pair()->(CGPoint,CGFloat,CGPoint,CGPoint)? {
            guard let anchor,contacts.count>=2 else { return nil }
            let a=contacts[0].location(in:anchor),b=contacts[1].location(in:anchor)
            return (CGPoint(x:(a.x+b.x)/2,y:(a.y+b.y)/2),max(1,hypot(a.x-b.x,a.y-b.y)),a,b)
        }
        override func touchesBegan(_ touches:Set<UITouch>,with event:UIEvent) {
            guard let owner=anchor?.owner else { state = .failed;return }
            if contacts.isEmpty,let touch=touches.first {
                owner.gate.begin(at:touch.timestamp,point:touch.location(in:nil))
                owner.first()
            }
            contacts.append(contentsOf:touches.filter{ !contacts.contains($0) })
            if contacts.count>=2 && !consumed,let (center,distance,a,b)=pair() {
                consumed=true;reporting=true
                initialCenter=center;initialDistance=distance
                lastScale=1;lastTranslation = .zero
                owner.gate.multiple()
                previousAngle=atan2(Double(b.y-a.y),Double(b.x-a.x));lastRotation=0
                if let begin=owner.pairBegan {begin(a,b)} else {owner.begin(center)}
                state = .began
            }
        }
        private func samplePair() {
            guard reporting,let owner=anchor?.owner,let (center,distance,a,b)=pair() else { return }
            lastScale=distance/initialDistance
            lastTranslation=CGSize(width:center.x-initialCenter.x,height:center.y-initialCenter.y)
            let angle=atan2(Double(b.y-a.y),Double(b.x-a.x))
            lastRotation += atan2(sin(angle-previousAngle),cos(angle-previousAngle))
            previousAngle=angle
            if let changed=owner.pairChanged {changed(lastScale,lastTranslation,lastRotation)} else {owner.changed(lastScale,lastTranslation)}
        }
        override func touchesMoved(_ touches:Set<UITouch>,with event:UIEvent) {
            if !consumed,let touch=contacts.first {
                anchor?.owner?.gate.trackMovement(at:touch.timestamp,point:touch.location(in:nil))
            }
            guard reporting else{return}
            samplePair();state = .changed
        }
        private func finish(_ touches:Set<UITouch>,cancelled:Bool) {
            let owner=anchor?.owner
            if !cancelled,!consumed,let touch=contacts.first,touches.contains(touch) {
                // A coalesced final movement still establishes the physical
                // stationary duration before SwiftUI consumes its end event.
                owner?.gate.trackMovement(at:touch.timestamp,point:touch.location(in:nil))
            }
            let pairEnded=contacts.prefix(2).contains { touches.contains($0) }
            if reporting && pairEnded && !cancelled {samplePair()}
            contacts.removeAll { touches.contains($0) }
            if reporting && (pairEnded || cancelled) {reporting=false}
            if contacts.isEmpty || cancelled {
                if consumed && !delivered {
                    delivered=true
                    if let end=owner?.pairEnded {end(lastScale,lastTranslation,lastRotation,cancelled)} else {owner?.ended(lastScale,lastTranslation,cancelled)}
                }
                owner?.gate.end(cancelled:cancelled)
                state=consumed ? (cancelled ? .cancelled : .ended) : .failed
            }
        }
        override func touchesEnded(_ touches:Set<UITouch>,with event:UIEvent) { finish(touches,cancelled:false) }
        override func touchesCancelled(_ touches:Set<UITouch>,with event:UIEvent) { finish(touches,cancelled:true) }
        override func reset() {
            super.reset()
            if consumed && !delivered {
                if let end=anchor?.owner?.pairEnded {end(lastScale,lastTranslation,lastRotation,true)} else {anchor?.owner?.ended(lastScale,lastTranslation,true)}
            }
            anchor?.owner?.gate.end()
            contacts=[];reporting=false;consumed=false;delivered=false
            lastScale=1;lastTranslation = .zero;lastRotation=0;previousAngle=0
        }
    }
}
