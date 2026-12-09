import Foundation

/// Only the sticker's share composition is edited. Center offsets are
/// normalized against the overflow of an aspect-fill photograph.
struct StickerSourceFraming: Codable, Equatable {
    var zoom: Double = 1
    var x: Double = 0
    var y: Double = 0
    static let initial = Self()

    var valid: Bool {
        zoom.isFinite && x.isFinite && y.isFinite &&
        (1...3).contains(zoom) && (-1...1).contains(x) && (-1...1).contains(y)
    }

    func imageFrame(in window: CGSize, image: CGSize) -> CGRect {
        guard valid, window.width > 0, window.height > 0,
              image.width > 0, image.height > 0 else { return .zero }
        let fit = max(window.width / image.width, window.height / image.height) * CGFloat(zoom)
        let size = CGSize(width: image.width * fit, height: image.height * fit)
        let dx = max(0, (size.width - window.width) / 2)
        let dy = max(0, (size.height - window.height) / 2)
        return CGRect(x: (window.width - size.width) / 2 + CGFloat(x) * dx,
                      y: (window.height - size.height) / 2 + CGFloat(y) * dy,
                      width: size.width, height: size.height)
    }

    func adjusted(in window: CGSize, image: CGSize, delta: CGSize = .zero,
                  multiplier: CGFloat = 1, anchor: CGPoint? = nil) -> Self {
        guard valid, multiplier.isFinite, multiplier > 0,
              delta.width.isFinite, delta.height.isFinite else { return self }
        let old = imageFrame(in: window, image: image)
        guard old.width > 0, old.height > 0 else { return self }
        let nextZoom = min(3, max(1, zoom * Double(multiplier)))
        let ratio = CGFloat(nextZoom / zoom)
        let center = anchor ?? CGPoint(x: window.width / 2, y: window.height / 2)
        let w = old.width * ratio, h = old.height * ratio
        let dx = max(0, (w - window.width) / 2), dy = max(0, (h - window.height) / 2)
        let proposedX = center.x + (old.midX - center.x) * ratio + delta.width - window.width / 2
        let proposedY = center.y + (old.midY - center.y) * ratio + delta.height - window.height / 2
        return Self(zoom: nextZoom,
                    x: dx > 0.0001 ? Double(min(1, max(-1, proposedX / dx))) : 0,
                    y: dy > 0.0001 ? Double(min(1, max(-1, proposedY / dy))) : 0)
    }
}

enum StickerShareLayout {
    static let topRatio: CGFloat = 0.78
    static let photoRatio: CGFloat = 9.0 / 16.0
    static let cornerRatio: CGFloat = 0.115
    static let widthFraction: CGFloat = 0.84
    static let canvasWidth: CGFloat = 320
    // Presentation geometry, not export dimensions. Reserve the same control
    // budget for every ordinary inspector and every feedback state.
    static func studioHeight(viewportHeight: CGFloat) -> CGFloat {
        min(156, max(88, viewportHeight * 0.22))
    }
    static let statusHeight: CGFloat = 36
    static func previewWidth(viewport: CGSize, expanded: Bool) -> CGFloat {
        let chrome: CGFloat = 260 + statusHeight
        let inspector = expanded ? studioHeight(viewportHeight: viewport.height) : 0
        return max(1, min(400, viewport.width * widthFraction,
                          (viewport.height - chrome - inspector) / compositeHeightRatio))
    }
    static var compositeHeightRatio: CGFloat { topRatio + photoRatio }
    static func canvasHeight(composite: Bool) -> CGFloat {
        canvasWidth * (composite ? compositeHeightRatio : 1)
    }
}


/// Pure paging decisions. Horizontal intent, distance and velocity are
/// evaluated in the hero region only. Adjacent formats are never skipped.
enum StickerPagerMotion {
    static func horizontal(_ translation: CGSize) -> Bool {
        abs(translation.width) > abs(translation.height) * 1.35
    }

    static func offset(translation: CGSize, index: Int, count: Int, width: CGFloat) -> CGFloat {
        guard count > 1, width > 0, horizontal(translation) else { return 0 }
        let x = min(width, max(-width, translation.width))
        if (index == 0 && x > 0) || (index == count - 1 && x < 0) {
            return x * 0.18
        }
        return x
    }

    static func destination(translation: CGSize, predicted: CGSize,
                            index: Int, count: Int, width: CGFloat) -> Int {
        guard count > 1, width > 0, horizontal(translation) else { return index }
        let x = translation.width
        let fast = abs(x) >= 18 && abs(predicted.width) >= width * 0.35 &&
            (x < 0) == (predicted.width < 0) && horizontal(predicted)
        guard abs(x) >= width * 0.22 || fast else { return index }
        return min(count - 1, max(0, index + (x < 0 ? 1 : -1)))
    }
}
