import Foundation

enum JournalPhotoShape: String, CaseIterable, Codable {
    case original = "Original", square = "Square", circle = "Circle", star = "Star", stamp = "Stamp"
    var isRectangular: Bool { self == .original || self == .square }
    var squareAspect: Bool { self != .original }
}

/// Normalized content window. Square masks must never stretch pixels.
enum EditorV3Geometry {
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
        guard sourceAspect.isFinite, targetAspect.isFinite, sourceAspect > 0, targetAspect > 0 else { return nil }
        let ratio = sourceAspect / targetAspect
        let w = min(rect.width, rect.height/ratio)
        let h = w*ratio
        guard w >= 0.1-1e-9, h >= 0.1-1e-9 else { return nil }
        return CGRect(x:rect.midX-w/2,y:rect.midY-h/2,width:max(0.1,w),height:max(0.1,h))
    }
    static func reframe(_ rect: CGRect, dx: Double, dy: Double, zoom: Double) -> CGRect {
        guard [dx,dy,zoom].allSatisfy(\.isFinite), zoom > 0,
              rect.width >= 0.1-1e-9, rect.height >= 0.1-1e-9 else { return rect }
        let minZoom = max(rect.width,rect.height)
        let maxZoom = min(rect.width,rect.height)/0.1
        let factor = min(maxZoom,max(minZoom,zoom))
        let w = min(1,max(0.1,rect.width/factor)), h = min(1,max(0.1,rect.height/factor))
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
