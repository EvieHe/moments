import SwiftUI

struct HomeDailyMarkFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// Mutable frame cache, intentionally not observable: scrolling does not
/// publish the root view on every geometry sample.
final class HomeDailySelectionGeometry {
    var marks: [String: CGRect] = [:]
    var records: [UUID: CGRect] = [:]
}

struct HomeDailySelectionFlight: Identifiable {
    let id = UUID()
    let day: String
    let record: DailyStickerRecord
    let source: CGRect
    let destination: CGRect
}

@MainActor
struct HomeDailySelectionArtwork: View, Animatable {
    let flight: HomeDailySelectionFlight
    let store: PersonalStore
    let globalOrigin: CGPoint
    nonisolated var progress: CGFloat
    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    var body: some View {
        let p = min(1, max(0, progress))
        let travel = min(1, p / 0.8)
        let rect = JournalMotion.coverFrame(source: flight.source, destination: flight.destination, progress: travel)
        let rest = p <= 0.8 ? travel : (1-p)/0.2
        let scale = 1 + 0.04 * rest
        DailyStickerImage(store: store, record: flight.record)
            .frame(width: rect.width, height: rect.height)
            .scaleEffect(scale)
            .position(x: rect.midX-globalOrigin.x, y: rect.midY-globalOrigin.y-4*rest)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
