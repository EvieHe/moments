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
