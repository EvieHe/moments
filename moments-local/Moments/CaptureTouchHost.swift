import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// The window owns the primary gesture so replacing the photo or composer
/// cannot take the drag away from the finger that started it.
struct CaptureTouchHost: UIViewRepresentable {
    let canBegin: (CGPoint) -> Bool
    let touch: (UIGestureRecognizer.State, CGPoint) -> Void
    var permitsConcurrentTouches = false

    func makeUIView(context: Context) -> Anchor {
        let anchor = Anchor()
        anchor.isUserInteractionEnabled = false
        return anchor
    }

    func updateUIView(_ view: Anchor, context: Context) {
        view.canBegin = canBegin
        view.onTouch = touch
        view.permitsConcurrentTouches = permitsConcurrentTouches
    }

    static func dismantleUIView(_ view: Anchor, coordinator: ()) {
        view.detach()
    }

    final class Anchor: UIView, UIGestureRecognizerDelegate {
        var canBegin: ((CGPoint) -> Bool)?
        var onTouch: ((UIGestureRecognizer.State, CGPoint) -> Void)?
        var permitsConcurrentTouches = false {
            didSet { recognizer.permitsConcurrentTouches = permitsConcurrentTouches }
        }
        private lazy var recognizer: PrimaryHold = {
            let gesture = PrimaryHold(target: self, action: #selector(handle(_:)))
            gesture.delegate = self
            gesture.cancelsTouchesInView = true
            gesture.delaysTouchesEnded = false
            return gesture
        }()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            window?.addGestureRecognizer(recognizer)
        }

        func detach() {
            recognizer.view?.removeGestureRecognizer(recognizer)
        }

        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            recognizer.primary == nil && gesture.state == .possible
                && canBegin?(touch.location(in: self)) == true
        }

        @objc private func handle(_ gesture: PrimaryHold) {
            guard let window else { return }
            onTouch?(gesture.state, convert(gesture.point, from: window))
        }
    }

    final class PrimaryHold: UIGestureRecognizer {
        private(set) var primary: UITouch?
        private(set) var point = CGPoint.zero
        private var start = CGPoint.zero
        private var timer: Timer?
        var permitsConcurrentTouches = false

        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
            !permitsConcurrentTouches && super.canPrevent(preventedGestureRecognizer)
        }

        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
            if permitsConcurrentTouches && (state == .began || state == .changed) { return false }
            return super.canBePrevented(by: preventingGestureRecognizer)
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            guard primary == nil, let touch = touches.first else { return }
            primary = touch
            for other in touches where other !== touch { ignore(other, for: event) }
            point = touch.location(in: view)
            start = point
            let timer = Timer(timeInterval: 0.45, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.primary != nil, self.state == .possible else { return }
                    self.state = .began
                }
            }
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let primary, touches.contains(primary) else { return }
            point = primary.location(in: view)
            if state == .possible {
                if hypot(point.x - start.x, point.y - start.y) > 12 { state = .failed }
            } else if state == .began || state == .changed {
                state = .changed
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let primary, touches.contains(primary) else { return }
            point = primary.location(in: view)
            state = state == .possible ? .failed : .ended
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let primary, touches.contains(primary) else { return }
            state = state == .possible ? .failed : .cancelled
        }

        // The hold owns only the picking finger. Other fingers can continue
        // to tap or scroll in the destination while this one stays down.
        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }

        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
            state == .possible
        }

        override func reset() {
            super.reset()
            timer?.invalidate()
            timer = nil
            primary = nil
        }
    }
}


struct CaptureScrollProbe: UIViewRepresentable {
    let connect: (UIScrollView) -> Void

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Probe, context: Context) {
        view.connect = connect
        view.findScrollView()
    }

    final class Probe: UIView {
        var connect: ((UIScrollView) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            findScrollView()
        }

        func findScrollView() {
            guard window != nil else { return }
            var ancestor = superview
            while let view = ancestor {
                if let scroll = view as? UIScrollView {
                    connect?(scroll)
                    return
                }
                ancestor = view.superview
            }
        }
    }
}
