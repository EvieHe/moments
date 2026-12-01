import SwiftUI
import UIKit

/// The recognizer lives above the changing photo, list and canvas subtrees.
struct CaptureTouchHost<Content: View>: UIViewControllerRepresentable {
    let content: Content
    let canBegin: (CGPoint) -> Bool
    let touch: (UIGestureRecognizer.State, CGPoint) -> Void
    let scroll: () -> (CGRect, CGFloat)?

    func makeUIViewController(context: Context) -> Controller {
        Controller(root: content, canBegin: canBegin, touch: touch, scroll: scroll)
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.canBegin = canBegin
        controller.touch = touch
        controller.scroll = scroll
        controller.host.rootView = content
    }

    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.stopScrolling()
    }

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        let host: UIHostingController<Content>
        var canBegin: (CGPoint) -> Bool
        var touch: (UIGestureRecognizer.State, CGPoint) -> Void
        var scroll: () -> (CGRect, CGFloat)?
        private var clock: CADisplayLink?
        private var activePoint = CGPoint.zero

        init(root: Content, canBegin: @escaping (CGPoint) -> Bool,
             touch: @escaping (UIGestureRecognizer.State, CGPoint) -> Void,
             scroll: @escaping () -> (CGRect, CGFloat)?) {
            host = UIHostingController(rootView: root)
            self.canBegin = canBegin
            self.touch = touch
            self.scroll = scroll
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) { return nil }

        override func viewDidLoad() {
            super.viewDidLoad()
            host.view.backgroundColor = .clear
            host.safeAreaRegions = []
            addChild(host)
            view.addSubview(host.view)
            host.view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                host.view.topAnchor.constraint(equalTo: view.topAnchor),
                host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
            host.didMove(toParent: self)
            let press = UILongPressGestureRecognizer(target: self, action: #selector(handle(_:)))
            press.minimumPressDuration = 0.48
            press.allowableMovement = 12
            press.delegate = self
            view.addGestureRecognizer(press)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            if gestureRecognizer.state == .began || gestureRecognizer.state == .changed {
                self.touch(.cancelled, activePoint)
                stopScrolling()
                return false
            }
            return canBegin(touch.location(in: host.view))
        }

        @objc private func handle(_ press: UILongPressGestureRecognizer) {
            activePoint = press.location(in: host.view)
            touch(press.state, activePoint)
            if press.state == .began {
                stopScrolling()
                let clock = CADisplayLink(target: self, selector: #selector(tick))
                clock.add(to: .main, forMode: .common)
                self.clock = clock
            } else if press.state != .changed {
                stopScrolling()
            }
        }

        func stopScrolling() {
            clock?.invalidate()
            clock = nil
        }

        @objc private func tick() {
            guard let (viewport, speed) = scroll(),
                  let scroller = scrollView(in: host.view, matching: viewport) else { return }
            let old = scroller.contentOffset
            let inset = scroller.adjustedContentInset
            let minY = -inset.top
            let maxY = max(minY, scroller.contentSize.height - scroller.bounds.height + inset.bottom)
            let y = min(maxY, max(minY, old.y + speed))
            guard y != old.y else { return }
            scroller.setContentOffset(CGPoint(x: old.x, y: y), animated: false)
            touch(.changed, activePoint)
        }

        private func scrollView(in view: UIView, matching frame: CGRect) -> UIScrollView? {
            if let scroll = view as? UIScrollView {
                let rect = scroll.convert(scroll.bounds, to: host.view)
                if abs(rect.midY - frame.midY) < 12 && abs(rect.height - frame.height) < 20 {
                    return scroll
                }
            }
            for child in view.subviews {
                if let match = scrollView(in: child, matching: frame) { return match }
            }
            return nil
        }
    }
}

/// Captures the canvas viewport without changing the scroll view's delegate.
struct CaptureScrollPosition: UIViewRepresentable {
    let initial: CGFloat
    let focus: UUID?
    let onOffset: (CGFloat) -> Void

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) {
        view.onOffset = onOffset
        view.initial = initial
        if view.focus != focus {
            view.focus = focus
            if focus != nil { view.restore() }
        }
    }

    final class Probe: UIView {
        var initial: CGFloat = 0
        var focus: UUID?
        var onOffset: ((CGFloat) -> Void)?
        private var observation: NSKeyValueObservation?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            observation = nil
            if window != nil { restore() }
        }

        func restore() {
            DispatchQueue.main.async { [weak self] in
                guard let self, window != nil else { return }
                var ancestor = superview
                while let view = ancestor, !(view is UIScrollView) { ancestor = view.superview }
                guard let scroll = ancestor as? UIScrollView else { return }
                scroll.layoutIfNeeded()
                let top = -scroll.adjustedContentInset.top
                let bottom = max(top, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
                scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: min(bottom, max(top, initial))), animated: false)
                observation = scroll.observe(\.contentOffset, options: [.new]) { [weak self] _, change in
                    guard let offset = change.newValue else { return }
                    DispatchQueue.main.async { [weak self] in self?.onOffset?(offset.y) }
                }
            }
        }
    }
}
