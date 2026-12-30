import SwiftUI
import UIKit

/// Screen artwork samples are already complete compositions. Their non-photo
/// base and alpha-only masks allow the original poster to be layered without
/// distributing independent photo assets or doing per-frame image work.
private struct PetPreparedArt: @unchecked Sendable {
    struct Piece {
        let rect: CGRect
        let image: UIImage
    }
    let base: UIImage
    let pieces: [Piece]
}
private final class PetPreparedBox: NSObject {
    let art: PetPreparedArt
    init(_ art: PetPreparedArt) { self.art = art }
}

/// One bounded, serial background preparation cache. A moving layer is cropped
/// and masked ONCE, then uses the same native texture as a real notebook layer.
private actor PetHomeMotionCache {
    static let shared = PetHomeMotionCache()
    private let cache = NSCache<NSString, PetPreparedBox>()
    init() { cache.totalCostLimit = 42 * 1024 * 1024 }

    func artwork(_ key: String, rects: [CGRect]) -> PetPreparedArt? {
        guard !Task.isCancelled else { return nil }
        if let hit = cache.object(forKey: key as NSString) { return hit.art }
        guard let base = UIImage(named: "moments-pet-motion-" + key + "-base"),
              let full = UIImage(named: "moments-pet-home-" + key)?.cgImage,
              let mask = UIImage(named: "moments-pet-motion-" + key + "-mask")?.cgImage,
              full.width == mask.width, full.height == mask.height else { return nil }
        var pieces: [PetPreparedArt.Piece] = []
        var cost = (base.cgImage?.bytesPerRow ?? 4320) * (base.cgImage?.height ?? 2340)
        for rect in rects {
            guard !Task.isCancelled else { return nil }
            guard let crop = full.cropping(to: rect), let alpha = mask.cropping(to: rect),
                  let context = CGContext(data: nil, width: crop.width, height: crop.height,
                    bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            let bounds = CGRect(x: 0, y: 0, width: CGFloat(crop.width), height: CGFloat(crop.height))
            context.draw(crop, in: bounds)
            context.setBlendMode(.destinationIn)
            context.draw(alpha, in: bounds)
            guard let result = context.makeImage() else { return nil }
            pieces.append(.init(rect: rect, image: UIImage(cgImage: result)))
            cost += result.bytesPerRow * result.height
        }
        let art = PetPreparedArt(base: base, pieces: pieces)
        cache.setObject(PetPreparedBox(art), forKey: key as NSString, cost: cost)
        return art
    }
}

@MainActor
struct PetHomeMotionArtwork: View {
    let pet: PetLifeTemplate
    let size: CGSize
    @Environment(\.notebookPagerLayerContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @State private var prepared: PetPreparedArt?
    private static let canvas = CGSize(width: 1080, height: 2340)
    private static let rects: [String: [CGRect]] = [
        "adventure": [CGRect(x: 286, y: 801, width: 590, height: 896)],
        "trouble": [CGRect(x: 309, y: 807, width: 469, height: 840)],
        "mews": [CGRect(x: 171, y: 813, width: 739, height: 757)],
        "peek": [CGRect(x: 68, y: 735, width: 942, height: 878)],
        "small-love": [CGRect(x: 140, y: 803, width: 800, height: 613)],
        "darling": [CGRect(x: 0, y: 960, width: 1080, height: 1380)],
        "chaos": [CGRect(x: 0, y: 960, width: 745, height: 1180)],
        "busy-day": [CGRect(x: 616, y: 714, width: 190, height: 166), CGRect(x: 747, y: 862, width: 176, height: 176), CGRect(x: 802, y: 1069, width: 159, height: 177), CGRect(x: 750, y: 1277, width: 171, height: 178), CGRect(x: 619, y: 1429, width: 185, height: 177), CGRect(x: 445, y: 1485, width: 190, height: 178), CGRect(x: 274, y: 1444, width: 190, height: 147), CGRect(x: 154, y: 1277, width: 179, height: 178), CGRect(x: 109, y: 1070, width: 177, height: 176), CGRect(x: 164, y: 861, width: 159, height: 178), CGRect(x: 274, y: 711, width: 188, height: 173), CGRect(x: 453, y: 653, width: 172, height: 177)],
        "hours": [CGRect(x: 636, y: 629, width: 210, height: 183), CGRect(x: 787, y: 804, width: 202, height: 203), CGRect(x: 850, y: 1055, width: 183, height: 204), CGRect(x: 789, y: 1308, width: 197, height: 205), CGRect(x: 637, y: 1494, width: 209, height: 200), CGRect(x: 435, y: 1564, width: 210, height: 197), CGRect(x: 234, y: 1513, width: 210, height: 163), CGRect(x: 88, y: 1308, width: 206, height: 205), CGRect(x: 36, y: 1056, width: 204, height: 203), CGRect(x: 100, y: 803, width: 183, height: 204), CGRect(x: 234, y: 625, width: 208, height: 191), CGRect(x: 440, y: 550, width: 198, height: 204)]
    ]
    var body: some View {
        let scale = max(size.width / Self.canvas.width, size.height / Self.canvas.height)
        let origin = CGPoint(x: (size.width - Self.canvas.width * scale) / 2,
                             y: (size.height - Self.canvas.height * scale) / 2)
        let enabled = !reducedMotion && context?.reduced == false
        ZStack(alignment: .topLeading) {
            pet.paperColor.color
            if enabled, let prepared, let context {
                Image(uiImage: prepared.base).resizable().interpolation(.high).scaledToFill()
                    .frame(width: size.width, height: size.height).clipped()
                ForEach(Array(prepared.pieces.enumerated()), id: \.offset) { i, piece in
                    let stamp = CGSize(width: piece.rect.width * scale, height: piece.rect.height * scale)
                    let photo = pet == .darling || pet == .chaos
                    let clock = pet == .hours || pet == .busyDay
                    // Photos feel heavier and clock faces have smaller, varied movements.
                    let weight: CGFloat = photo ? 0.40 : (clock ? 0.47 + CGFloat(i % 4) * 0.055 : 0.88)
                    NotebookPreparedTexture(image: piece.image, stamp: stamp, margin: 0, angle: 0,
                        driver: context.motion.layerDriver, index: context.index, weight: weight, order: i,
                        reduced: context.reduced, phase: .complete, track: nil)
                        .frame(width: stamp.width, height: stamp.height)
                        .position(x: origin.x + piece.rect.midX * scale, y: origin.y + piece.rect.midY * scale)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            } else if let image = UIImage(named: "moments-pet-home-" + pet.rawValue) ?? UIImage(named: pet.posterName) {
                Image(uiImage: image).resizable().interpolation(.high).scaledToFill()
                    .frame(width: size.width, height: size.height).clipped()
            }
        }
        .frame(width: size.width, height: size.height).clipped()
        .task(id: pet.rawValue + (enabled ? "-motion" : "-still")) {
            guard enabled, let rects = Self.rects[pet.rawValue], prepared == nil else { return }
            let result = await PetHomeMotionCache.shared.artwork(pet.rawValue, rects: rects)
            guard !Task.isCancelled else { return }
            prepared = result
        }
    }
}
