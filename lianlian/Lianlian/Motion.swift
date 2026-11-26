import SwiftUI
import UIKit

// Small, tactile responses; never animate content when Reduce Motion is enabled.
enum NotebookFeedback {
    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func softImpact() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }
}

struct PaperPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var scale: CGFloat = 0.975

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? scale : 1))
            .opacity(configuration.isPressed ? 0.74 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.27, dampingFraction: 0.75),
                       value: configuration.isPressed)
    }
}

struct PageReveal: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    var delay: Double = 0

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion || appeared ? 1 : 0)
            .offset(y: reduceMotion || appeared ? 0 : 13)
            .onAppear {
                guard !appeared else { return }
                if reduceMotion {
                    appeared = true
                } else {
                    withAnimation(.easeOut(duration: 0.48).delay(delay)) {
                        appeared = true
                    }
                }
            }
    }
}

extension View {
    func pageReveal(delay: Double = 0) -> some View {
        modifier(PageReveal(delay: delay))
    }
}
