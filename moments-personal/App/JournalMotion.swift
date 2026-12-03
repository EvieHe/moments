import SwiftUI

enum JournalMotion {
    static func route(reduced: Bool) -> Animation? {
        reduced ? nil : .spring(duration: 0.27, bounce: 0.05)
    }
    static func panel(reduced: Bool) -> Animation? {
        reduced ? nil : .spring(duration: 0.29, bounce: 0.04)
    }
    static func local(reduced: Bool) -> Animation? {
        reduced ? nil : .easeOut(duration: 0.14)
    }
    static func edgeProgress(startX: CGFloat, translation: CGSize, width: CGFloat) -> CGFloat {
        guard startX <= 28, translation.width > 0,
              translation.width > abs(translation.height) * 1.35 else { return 0 }
        return min(max(0, width), translation.width)
    }
    static func shouldCompleteBack(progress: CGFloat, projected: CGFloat, width: CGFloat) -> Bool {
        guard width > 0, progress > 24 else { return false }
        return progress >= width * 0.36 || projected >= width * 0.55
    }
    static func monthDirection(_ translation: CGSize) -> Int {
        guard abs(translation.width) > 65, abs(translation.width) > abs(translation.height) * 1.4 else { return 0 }
        return translation.width < 0 ? 1 : -1
    }
}
