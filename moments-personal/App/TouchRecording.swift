import SwiftUI
import UIKit
import QuartzCore
import ObjectiveC.runtime

/// Session-only recording aid. Nothing in the journal model or gesture arena
/// observes these events. The window always forwards the original UIEvent once.
@MainActor
final class TouchRecording: NSObject, ObservableObject {
    static let shared = TouchRecording()
    @Published private(set) var enabled = false
    private var installed = false
    private let overlays = NSMapTable<UIWindow, TouchRecordingOverlay>.weakToWeakObjects()

    private override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(clear),
            name: UIApplication.willResignActiveNotification, object: nil)
    }

    func setEnabled(_ value: Bool) {
        if value {
            if !installed {
                guard let original = class_getInstanceMethod(UIWindow.self, #selector(UIWindow.sendEvent(_:))),
                      let observer = class_getInstanceMethod(UIWindow.self, #selector(UIWindow.momentsRecordingSendEvent(_:))) else { return }
                method_exchangeImplementations(original, observer)
                installed = true
            }
            enabled = true
        } else {
            enabled = false
            clear()
        }
    }

    @objc private func clear() {
        for overlay in overlays.objectEnumerator()?.allObjects ?? [] {
            (overlay as? TouchRecordingOverlay)?.removeFromSuperview()
        }
        overlays.removeAllObjects()
    }

    fileprivate func observe(_ event: UIEvent, in window: UIWindow) {
        guard enabled, event.type == .touches, window.windowLevel == .normal,
              window.rootViewController != nil, window.windowScene?.activationState == .foregroundActive,
              let touches = event.allTouches else { return }
        let local = Array(touches.filter { $0.window === window && $0.type == .direct })
        guard !local.isEmpty else { return }
        let overlay: TouchRecordingOverlay
        if let current = overlays.object(forKey: window) {
            overlay = current
        } else {
            guard local.contains(where: { $0.phase == .began }) else { return }
            overlay = TouchRecordingOverlay(frame: window.bounds)
            overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            window.addSubview(overlay)
            overlays.setObject(overlay, forKey: window)
        }
        if local.contains(where: { $0.phase == .began }) {
            window.bringSubviewToFront(overlay)
        }
        overlay.observe(local)
    }
}

extension UIWindow {
    @objc fileprivate dynamic func momentsRecordingSendEvent(_ event: UIEvent) {
        // After the exchange this selector calls UIKit's original implementation.
        // Sample before forwarding; the overlay never participates in hit testing.
        TouchRecording.shared.observe(event, in: self)
        momentsRecordingSendEvent(event)
    }
}

@MainActor
struct TouchRecordingSetting: View {
    let label: String
    @ObservedObject private var recording = TouchRecording.shared

    var body: some View {
        Toggle(label, isOn: Binding(get: { recording.enabled },
                                    set: { recording.setEnabled($0) }))
            .accessibilityIdentifier("settings-show-touches")
    }
}

@MainActor
private final class TouchRecordingOverlay: UIView {
    @MainActor
    private final class Marker {
        let group = CALayer()
        let trail = CAShapeLayer()
        let dot = CAShapeLayer()
        var points: [CGPoint] = []
        init(bounds: CGRect) {
            group.frame = bounds
            trail.frame = group.bounds
            dot.frame = group.bounds
            group.addSublayer(trail)
            group.addSublayer(dot)
            trail.fillColor = UIColor.clear.cgColor
            trail.strokeColor = UIColor(red: 0.14, green: 0.60, blue: 0.92, alpha: 0.64).cgColor
            trail.lineWidth = 3
            trail.lineCap = .round
            trail.lineJoin = .round
            dot.fillColor = UIColor(red: 0.14, green: 0.60, blue: 0.92, alpha: 0.54).cgColor
            dot.strokeColor = UIColor.white.cgColor
            dot.lineWidth = 2
            dot.shadowColor = UIColor.black.cgColor
            dot.shadowOpacity = 0.28
            dot.shadowRadius = 2
            dot.shadowOffset = .zero
        }

        func move(to point: CGPoint, reduceMotion: Bool) {
            if points.last.map({ hypot($0.x - point.x, $0.y - point.y) >= 2 }) ?? true {
                points.append(point)
                if points.count > 18 { points.removeFirst(points.count - 18) }
            }
            let path = UIBezierPath()
            if !reduceMotion, let first = points.first {
                path.move(to: first)
                for p in points.dropFirst() { path.addLine(to: p) }
            }
            trail.path = path.cgPath
            dot.path = UIBezierPath(ovalIn: CGRect(x: point.x - 12, y: point.y - 12,
                                                   width: 24, height: 24)).cgPath
            dot.shadowPath = dot.path
        }
    }

    private var active: [ObjectIdentifier: Marker] = [:]
    private var fading: [Marker] = []
    private var lastSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }
    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        if lastSize != bounds.size {
            if lastSize != .zero { reset() }
            lastSize = bounds.size
        }
    }

    private func reset() {
        for marker in active.values { marker.group.removeFromSuperlayer() }
        for marker in fading { marker.group.removeFromSuperlayer() }
        active.removeAll()
        fading.removeAll()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { reset() }
    }

    func observe(_ touches: [UITouch]) {
        let reduced = UIAccessibility.isReduceMotionEnabled
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        for touch in touches {
            let key = ObjectIdentifier(touch)
            let point = touch.location(in: self)
            switch touch.phase {
            case .began:
                guard active.count < 10, active[key] == nil else { continue }
                let marker = Marker(bounds: bounds)
                marker.move(to: point, reduceMotion: reduced)
                layer.addSublayer(marker.group)
                active[key] = marker
            case .moved:
                active[key]?.move(to: point, reduceMotion: reduced)
            case .ended:
                guard let marker = active.removeValue(forKey: key) else { continue }
                marker.move(to: point, reduceMotion: reduced)
                finish(marker, reduced: reduced)
            case .cancelled:
                active.removeValue(forKey: key)?.group.removeFromSuperlayer()
            default:
                break
            }
        }
    }

    private func finish(_ marker: Marker, reduced: Bool) {
        if fading.count >= 12 { fading.removeFirst().group.removeFromSuperlayer() }
        fading.append(marker)
        let duration: CFTimeInterval = reduced ? 0.22 : 0.36
        if !reduced {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            fade.duration = duration
            marker.group.opacity = 0
            marker.group.add(fade, forKey: "recordingFade")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self, weak marker] in
            guard let self, let marker else { return }
            marker.group.removeFromSuperlayer()
            self.fading.removeAll { $0 === marker }
        }
    }
}
