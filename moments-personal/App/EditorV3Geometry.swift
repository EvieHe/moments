import Foundation

enum JournalPhotoShape: String, CaseIterable, Codable {
    case original = "Original", square = "Square", circle = "Circle", star = "Star", stamp = "Stamp"
    var isRectangular: Bool { self == .original || self == .square }
    var squareAspect: Bool { self != .original }
}

/// Normalized content window. Square masks must never stretch pixels.
enum EditorV3Geometry {
    // Normalized safety floor. Existing free corner handles still use 0.1
    // unless an aspect-constrained crop is already narrower.
    static let minimumCropDimension = 0.0001
    static func squareWindow(x: Double, y: Double, width: Double, height: Double, aspect: Double) -> CGRect {
        guard [x,y,width,height,aspect].allSatisfy(\.isFinite), width > 0, height > 0, aspect > 0 else {
            return CGRect(x: 0, y: 0, width: 1, height: 1)
        }
        let w = min(width, height / aspect)
        let h = w * aspect
        return CGRect(x: x + (width-w)/2, y: y + (height-h)/2, width: w, height: h)
    }
    static func anchoredCenter(x: Double, y: Double, angle: Double, before: CGSize, after: CGSize) -> CGPoint {
        let radians = angle * .pi / 180
        let dx = Double(after.width-before.width)/2
        let dy = Double(after.height-before.height)/2
        return CGPoint(x: x + (dx*cos(radians)-dy*sin(radians))/340,
                       y: y + (dx*sin(radians)+dy*cos(radians))/340)
    }
    static func ratioWindow(_ rect: CGRect, sourceAspect: Double, targetAspect: Double) -> CGRect? {
        guard sourceAspect.isFinite, targetAspect.isFinite, sourceAspect > 0, targetAspect > 0,
              PhotoCrop(x:rect.minX,y:rect.minY,width:rect.width,height:rect.height).valid else { return nil }
        let ratio = sourceAspect / targetAspect
        let w = min(rect.width, rect.height/ratio)
        let h = w*ratio
        guard w >= minimumCropDimension-1e-10, h >= minimumCropDimension-1e-10 else { return nil }
        return CGRect(x:rect.midX-w/2,y:rect.midY-h/2,width:w,height:h)
    }

    /// Fit a new ratio inside the current crop where possible. For very
    /// small existing crops, fall back to a source-wide window, centered
    /// as close as possible to the user's current focal point.
    static func presetWindow(_ rect: CGRect, sourceAspect: Double, targetAspect: Double) -> CGRect? {
        if let fitted = ratioWindow(rect,sourceAspect:sourceAspect,targetAspect:targetAspect) { return fitted }
        guard let full = ratioWindow(CGRect(x:0,y:0,width:1,height:1),sourceAspect:sourceAspect,targetAspect:targetAspect) else { return nil }
        return CGRect(x:min(1-full.width,max(0,rect.midX-full.width/2)),
                      y:min(1-full.height,max(0,rect.midY-full.height/2)),
                      width:full.width,height:full.height)
    }

    /// Keep the original normalized focal point and as much of the selected
    /// window as possible when a different source aspect is supplied.
    static func replacementWindow(_ prior: CGRect, sourceAspect: Double, targetAspect: Double) -> CGRect? {
        presetWindow(prior,sourceAspect:sourceAspect,targetAspect:targetAspect)
    }

    static func reframe(_ rect: CGRect, dx: Double, dy: Double, zoom: Double,
                        minimum: Double = 0.1) -> CGRect {
        guard [dx,dy,zoom,minimum].allSatisfy(\.isFinite), zoom > 0,
              PhotoCrop(x:rect.minX,y:rect.minY,width:rect.width,height:rect.height).valid else { return rect }
        let floor = max(minimumCropDimension,min(minimum,min(rect.width,rect.height)))
        let minZoom = max(rect.width,rect.height)
        let maxZoom = max(minZoom,min(rect.width,rect.height)/floor)
        let factor = min(maxZoom,max(minZoom,zoom))
        let w = min(1,rect.width/factor), h = min(1,rect.height/factor)
        let x = min(1-w,max(0,rect.midX-w/2+dx*rect.width))
        let y = min(1-h,max(0,rect.midY-h/2+dy*rect.height))
        return CGRect(x:x,y:y,width:w,height:h)
    }
    static func dockSlots(width: CGFloat, hasSource: Bool) -> Int {
        guard width.isFinite else { return 4 }
        return max(4, Int((max(0,width)-30-(hasSource ? 44 : 0))/44))
    }
    static func radius(_ fraction: Double, size: CGSize) -> CGFloat {
        CGFloat(min(0.5, max(0, fraction))) * min(size.width,size.height)
    }
}

struct JournalRGB: Codable, Equatable {
    var r: Double
    var g: Double
    var b: Double
    var valid: Bool { [r,g,b].allSatisfy { $0.isFinite && (0...1).contains($0) } }
}

struct PhotoCrop: Codable, Equatable {
    var x: Double = 0
    var y: Double = 0
    var width: Double = 1
    var height: Double = 1
    enum Corner: CaseIterable { case topLeft, topRight, bottomLeft, bottomRight }

    func resizing(_ corner: Corner, dx: Double, dy: Double) -> PhotoCrop {
        guard valid, dx.isFinite, dy.isFinite else { return self }
        let left = corner == .topLeft || corner == .bottomLeft
        let top = corner == .topLeft || corner == .topRight
        let minW = min(0.1, width), minH = min(0.1, height)
        let x1 = left ? max(0, min(x + width - minW, x + dx)) : x
        let x2 = left ? x + width : min(1, max(x + minW, x + width + dx))
        let y1 = top ? max(0, min(y + height - minH, y + dy)) : y
        let y2 = top ? y + height : min(1, max(y + minH, y + height + dy))
        // Round minimum-size boundary to avoid binary rounding below 0.1.
        return PhotoCrop(x: x1, y: y1, width: max(minW, x2 - x1), height: max(minH, y2 - y1))
    }

    func translated(dx: Double, dy: Double) -> PhotoCrop {
        guard valid, dx.isFinite, dy.isFinite else { return self }
        return PhotoCrop(x: min(max(0, x + dx), max(0, 1 - width)),
                         y: min(max(0, y + dy), max(0, 1 - height)),
                         width: width, height: height)
    }

    var valid: Bool {
        [x, y, width, height].allSatisfy(\.isFinite) &&
        x >= 0 && y >= 0 && width >= EditorV3Geometry.minimumCropDimension - 1e-10 && height >= EditorV3Geometry.minimumCropDimension - 1e-10 &&
        x + width <= 1.000001 && y + height <= 1.000001
    }
}

