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
    /// Fit the sheet to a stable workspace, not to the changing drawer.
    static func workspaceFitViewport(_ workspace: CGSize) -> CGSize {
        CGSize(width: max(1, workspace.width), height: max(1, workspace.height - 49 - 73))
    }

    /// The crop display's inner window must occupy the same points as the
    /// existing photo on entry. Never size it from the inspector viewport.
    static func cropWorkspaceSize(visibleSize: CGSize, window: PhotoCrop) -> CGSize {
        CGSize(width: max(1, visibleSize.width) / max(minimumCropDimension, window.width),
               height: max(1, visibleSize.height) / max(minimumCropDimension, window.height))
    }

    static func rotatedVector(_ point: CGPoint, angle: Double) -> CGPoint {
        let a = angle * .pi / 180
        return CGPoint(x: point.x * cos(a) - point.y * sin(a),
                       y: point.x * sin(a) + point.y * cos(a))
    }

    /// All distances here use the fixed 340pt logical paper basis.
    /// Project the finger's displacement onto the corner diagonal; clamp
    /// scale, not center, so the opposite rotated corner cannot drift.
    static func anchoredCornerScale(center: CGPoint, size: CGSize, angle: Double,
                                    corner: Int, translation: CGSize, minScale: CGFloat,
                                    maxScale: CGFloat, bounds: CGRect?)
        -> (center: CGPoint, scale: CGFloat) {
        guard size.width > 0, size.height > 0, (0...3).contains(corner),
              [center.x, center.y, size.width, size.height, translation.width, translation.height,
               minScale, maxScale, CGFloat(angle)].allSatisfy(\.isFinite),
              minScale > 0, maxScale >= minScale else { return (center, 1) }
        let sx: CGFloat = corner.isMultiple(of: 2) ? -1 : 1
        let sy: CGFloat = corner < 2 ? -1 : 1
        let diagonal = rotatedVector(CGPoint(x: sx * size.width, y: sy * size.height), angle: angle)
        let fixed = CGPoint(x: center.x - diagonal.x / 2, y: center.y - diagonal.y / 2)
        let norm = diagonal.x * diagonal.x + diagonal.y * diagonal.y
        let projection = (translation.width * diagonal.x + translation.height * diagonal.y) / norm
        var upper = maxScale
        if let bounds {
            for x in [CGFloat(0), sx * size.width] {
                for y in [CGFloat(0), sy * size.height] {
                    let v = rotatedVector(CGPoint(x: x, y: y), angle: angle)
                    if v.x > 0.000001 { upper = min(upper, (bounds.maxX - fixed.x) / v.x) }
                    else if v.x < -0.000001 { upper = min(upper, (bounds.minX - fixed.x) / v.x) }
                    if v.y > 0.000001 { upper = min(upper, (bounds.maxY - fixed.y) / v.y) }
                    else if v.y < -0.000001 { upper = min(upper, (bounds.minY - fixed.y) / v.y) }
                }
            }
        }
        guard upper >= minScale else { return (center, 1) }
        let scale = max(minScale, min(upper, 1 + projection))
        return (CGPoint(x: fixed.x + diagonal.x * scale / 2,
                        y: fixed.y + diagonal.y * scale / 2), scale)
    }

    /// Free crop, starting from the actual visible source window and the
    /// stationary opposite edge. Translation is expressed in screen points.
    static func cropRenderRegion(full:CGSize,center:CGPoint,visible:CGRect,angle:Double)->CGRect {
        guard [full.width,full.height,center.x,center.y,visible.minX,visible.minY,visible.width,
               visible.height,CGFloat(angle)].allSatisfy(\.isFinite),full.width>0,full.height>0 else{return .zero}
        let extent=CGRect(origin:.zero,size:full)
        let padded=visible.insetBy(dx:-48,dy:-48)
        let corners=[CGPoint(x:padded.minX,y:padded.minY),CGPoint(x:padded.maxX,y:padded.minY),
                     CGPoint(x:padded.maxX,y:padded.maxY),CGPoint(x:padded.minX,y:padded.maxY)].map {
            rotatedVector(CGPoint(x:$0.x-center.x,y:$0.y-center.y),angle:-angle)
        }
        let left=(corners.map(\.x).min() ?? 0)+full.width/2
        let right=(corners.map(\.x).max() ?? 0)+full.width/2
        let top=(corners.map(\.y).min() ?? 0)+full.height/2
        let bottom=(corners.map(\.y).max() ?? 0)+full.height/2
        let region=extent.intersection(CGRect(x:left,y:top,width:max(0,right-left),height:max(0,bottom-top)))
        return region.isNull || region.isEmpty ? .zero:region
    }

    // Decide from virtual source dimensions as well as the crop window:
    // tiny normalized crops can magnify a small visible window millions of points.
    static func oversizedCropSource(full:CGSize,window:PhotoCrop,source:PhotoCrop)->Bool {
        guard window.valid,source.valid,[full.width,full.height].allSatisfy(\.isFinite),
              full.width>0,full.height>0 else{return true}
        let w=full.width*window.width/source.width,h=full.height*window.height/source.height
        return max(full.width,full.height,w,h)>2048 || full.width*full.height>2_000_000 || w*h>4_000_000
    }

    static func directCornerCrop(source:PhotoCrop,content:CGSize,scale:Double,angle:Double,
                                 delta:CGSize,unit:CGFloat)->(crop:PhotoCrop,size:CGSize,shift:CGPoint)? {
        guard source.valid,scale.isFinite,scale>0,unit.isFinite,unit>0,
              [content.width,content.height,delta.width,delta.height,CGFloat(angle)].allSatisfy(\.isFinite),
              content.width>0,content.height>0 else{return nil}
        let local=rotatedVector(CGPoint(x:delta.width,y:delta.height),angle:-angle)
        let dx=Double(local.x/unit/scale/content.width)*source.width
        let dy=Double(local.y/unit/scale/content.height)*source.height
        let right=source.x+source.width,bottom=source.y+source.height
        let minW=min(source.width,max(minimumCropDimension,12*source.width/content.width))
        let minH=min(source.height,max(minimumCropDimension,12*source.height/content.height))
        let left=max(0,right-min(source.width*680/content.width,right),
                     min(right-minW,source.x+dx))
        let top=max(0,bottom-min(source.height*680/content.height,bottom),
                    min(bottom-minH,source.y+dy))
        let crop=PhotoCrop(x:left,y:top,width:right-left,height:bottom-top)
        guard crop.valid else{return nil}
        let size=CGSize(width:content.width*crop.width/source.width,height:content.height*crop.height/source.height)
        guard [size.width,size.height].allSatisfy(\.isFinite) else{return nil}
        let shift=rotatedVector(CGPoint(x:(content.width-size.width)*scale/2,y:(content.height-size.height)*scale/2),angle:angle)
        return (crop,size,shift)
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


// V31-01: separate the visible crop frame from the source pixels. Both
// windows use normalized coordinates, but only the source window is saved.
extension PhotoCrop {
    enum Handle: CaseIterable {
        case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
        var xSide: Int {
            switch self { case .topLeft, .bottomLeft, .left: -1
            case .topRight, .bottomRight, .right: 1
            default: 0 }
        }
        var ySide: Int {
            switch self { case .topLeft, .topRight, .top: -1
            case .bottomLeft, .bottomRight, .bottom: 1
            default: 0 }
        }
    }
    func resized(_ handle: Handle, dx: Double, dy: Double, minimum: Double = 0.02) -> PhotoCrop {
        guard valid, dx.isFinite, dy.isFinite, minimum.isFinite else { return self }
        let mw = min(width, max(EditorV3Geometry.minimumCropDimension, minimum))
        let mh = min(height, max(EditorV3Geometry.minimumCropDimension, minimum))
        let l = handle.xSide == -1 ? min(x + width - mw, max(0, x + dx)) : x
        let r = handle.xSide == 1 ? max(x + mw, min(1, x + width + dx)) : x + width
        let t = handle.ySide == -1 ? min(y + height - mh, max(0, y + dy)) : y
        let b = handle.ySide == 1 ? max(y + mh, min(1, y + height + dy)) : y + height
        return PhotoCrop(x:l,y:t,width:r-l,height:b-t)
    }
    var rect: CGRect { CGRect(x:x,y:y,width:width,height:height) }
}

extension EditorV3Geometry {
    /// Map a crop-frame handle movement back into source coordinates. Freeze
    /// both windows at gesture start; preserve their affine mapping exactly.
    static func resizeCrop(source: PhotoCrop, window: PhotoCrop, handle: PhotoCrop.Handle,
                           dx: Double, dy: Double,content:CGSize?=nil) -> (source: PhotoCrop, window: PhotoCrop) {
        guard source.valid, window.valid, dx.isFinite, dy.isFinite else { return (source, window) }
        // Bound the moving edge in display space before deriving the source.
        // A fast drag past the handle must end at the same bound as a slow drag.
        func bounded(_ delta:Double,_ side:Int,_ span:Double,_ length:CGFloat?)->Double {
            guard let length,side != 0,length.isFinite,length>0 else{return delta}
            let direction=Double(side)
            let minimum=span*(min(1,12/Double(length))-1)
            let maximum=span*(max(1,680/Double(length))-1)
            return direction*min(maximum,max(minimum,direction*delta))
        }
        let proposed = window.resized(handle,dx:bounded(dx,handle.xSide,window.width,content?.width),
                                      dy:bounded(dy,handle.ySide,window.height,content?.height))
        let sx = source.width / window.width, sy = source.height / window.height
        let sourceDX = (handle.xSide < 0 ? proposed.x-window.x : proposed.x+proposed.width-window.x-window.width)*sx
        let sourceDY = (handle.ySide < 0 ? proposed.y-window.y : proposed.y+proposed.height-window.y-window.height)*sy
        let next = source.resized(handle,dx:sourceDX,dy:sourceDY,minimum:minimumCropDimension)
        let display = PhotoCrop(x:window.x+(next.x-source.x)/sx,y:window.y+(next.y-source.y)/sy,
                                width:next.width/sx,height:next.height/sy)
        guard display.valid, next.valid else { return (source, window) }
        return (next, display)
    }
    static func focusedCrop(_ source: PhotoCrop, dx: Double, dy: Double, zoom: Double, anchor: CGPoint) -> PhotoCrop {
        guard source.valid, anchor.x.isFinite, anchor.y.isFinite, dx.isFinite, dy.isFinite, zoom.isFinite, zoom > 0 else { return source }
        let centered = reframe(source.rect,dx:0,dy:0,zoom:zoom,minimum:minimumCropDimension)
        let ax = min(1,max(0,anchor.x)), ay = min(1,max(0,anchor.y))
        let x = min(1-centered.width,max(0,source.x+(source.width-centered.width)*ax-dx*source.width))
        let y = min(1-centered.height,max(0,source.y+(source.height-centered.height)*ay-dy*source.height))
        return PhotoCrop(x:x,y:y,width:centered.width,height:centered.height)
    }
}

enum JournalStrokePattern: String, Codable, CaseIterable {
    case none = "None", solid = "Solid", dash = "Dash", dot = "Dot"
    func dashArray(width: CGFloat, spacing: CGFloat = 1) -> [CGFloat] {
        switch self {
        case .none, .solid: []
        case .dash: [max(3,width*3)*spacing,max(2,width*2)*spacing]
        case .dot: [0.001,max(3,width*3)*spacing]
        }
    }
}
enum JournalDecorationKind: String, Codable, CaseIterable {
    case rectangle = "Frame", curve = "Curve", ellipse = "Circle", stamp = "Stamp", star = "Star"
    case kitVector = "Kit vector", kitComponent = "Kit component"
    static var nativePresets: [Self] { allCases.filter { $0 != .kitVector && $0 != .kitComponent } }
}
/// Native component family, default appearance, and exact editable field contract.
struct KitComponentSpec {
    enum Family { case box, pill, ellipse, smallEllipse, brackets, tag, bubble, cloud, flag, ribbon, dashed, doubleBox, rounded, seal, dateTicket, calendar, dateLine, palette, progress, weekRange, tracker, checklist, count, music, dictionary, renamePanel, retryPanel }
    let family: Family
    let foreground: JournalRGB
    let background: JournalRGB?
    let outline: JournalRGB?
    let colorEditable: Bool
    let textKind: String?
    var multiFields: [String]? {
        switch family {
        case .progress: return ["value"]
        case .weekRange: return ["startDate","endDate"]
        case .tracker: return ["days"]
        case .checklist: return ["items"]
        case .count: return ["value","unit"]
        case .music: return ["title","subtitle","progress"]
        case .dictionary: return ["title","definition"]
        case .renamePanel: return ["title","value"]
        case .retryPanel: return ["title","message"]
        default: return nil
        }
    }
    var fields: [String] {
        if let multiFields { return multiFields }
        if family == .palette { return ["colors"] }
        if colorEditable { return ["text","foreground","background"] }
        return textKind.map { [$0] } ?? []
    }
    static func rgb(_ hex: UInt32) -> JournalRGB {
        JournalRGB(r:Double((hex >> 16)&255)/255,g:Double((hex >> 8)&255)/255,b:Double(hex&255)/255)
    }
    static let specs: [String:Self] = {
        var result:[String:Self]=[:]
        func add(_ ids:String,_ family:Family,_ fg:UInt32,_ bg:UInt32?,_ stroke:UInt32?,_ edit:Bool=false,_ text:String?="text") {
            let spec=Self(family:family,foreground:rgb(fg),background:bg.map(rgb),outline:stroke.map(rgb),colorEditable:edit,textKind:text)
            for id in ids.split(separator:" ") { result[String(id)]=spec }
        }
        let ink:UInt32=0x191919, white:UInt32=0xffffff, brown:UInt32=0x73533e
        add("a-02",.box,white,ink,white,true)
        add("a-05",.ellipse,ink,nil,ink,true)
        add("a-08",.brackets,ink,nil,ink)
        add("a-09",.pill,white,ink,nil,true)
        add("a-10",.tag,ink,nil,ink)
        add("a-12 c-24",.seal,white,ink,white,false,"number")
        add("a-13 a-35 c-10 c-11 c-16 d-19 d-20 d-30 d-32",.pill,ink,0xeee9e8,nil,true)
        add("a-14",.bubble,white,ink,white,true)
        add("a-15",.cloud,ink,white,ink,true)
        add("a-16",.bubble,ink,white,ink,true)
        add("a-31",.dateTicket,ink,white,ink,false,"date")
        add("a-33",.ellipse,ink,white,ink,true)
        add("a-34",.flag,white,ink,nil)
        add("b-02",.box,brown,0xf2e7d6,brown)
        add("b-03",.ellipse,brown,nil,brown)
        add("b-04",.cloud,brown,0xf6df9e,brown,true)
        add("b-06 b-07",.calendar,brown,0xfbf7ed,0xc2b6a4,false,"date")
        add("b-13",.cloud,brown,0xfbf7ed,brown,true)
        add("b-14",.ellipse,brown,nil,brown,true)
        add("b-15",.bubble,brown,0xfbf7ed,brown,true)
        add("b-16",.box,brown,0xdce0ca,brown,true)
        add("b-17",.ribbon,brown,0xf5eddb,brown,true)
        add("b-18",.pill,brown,0xefe1c9,nil,true)
        add("b-19 b-23",.pill,brown,0xf3d183,nil,true)
        add("b-20",.pill,brown,0xefbaa7,nil,true)
        add("b-21",.pill,brown,0xf1dfca,nil,true)
        add("b-22",.pill,brown,0xd4dcc3,nil,true)
        add("b-24",.dashed,brown,nil,brown)
        add("b-25",.cloud,0x87956e,nil,0x87956e)
        add("b-26",.doubleBox,brown,nil,brown)
        add("c-12 d-15",.box,ink,white,ink,true)
        add("c-40-ui c-41-ui c-42-ui c-43-ui c-44-ui c-45-ui",.pill,ink,0xefebe7,nil)
        add("d-21 d-22 d-23",.pill,ink,0xded1db,nil,true)
        add("d-28 e-09",.palette,ink,nil,nil,false,nil)
        add("e-06",.smallEllipse,ink,nil,ink)
        add("e-17",.dateLine,ink,nil,nil,false,"date")
        add("e-22",.rounded,0x333333,0xf7f2ed,0x333333)
        add("a-20",.progress,ink,nil,ink,false,nil)
        add("b-05",.weekRange,brown,0xfbf7ed,0xddd3c5,false,nil)
        add("b-08",.tracker,brown,nil,brown,false,nil)
        add("b-09",.checklist,brown,0xfbf7ed,brown,false,nil)
        add("b-10 b-11 b-12",.count,brown,0xfbf7ed,0xddd3c5,false,nil)
        add("c-19 d-24",.music,white,0x282828,nil,false,nil)
        add("d-16",.dictionary,ink,nil,nil,false,nil)
        add("d-25",.renamePanel,ink,0xf7f5f4,0xaaaaaa,false,nil)
        add("d-26",.retryPanel,ink,0xf7f5f4,0xaaaaaa,false,nil)
        return result
    }()
    static func validDate(_ key:String) -> Bool {
        let parts=key.split(separator:"-").compactMap { Int($0) }
        guard parts.count==3, (1...9999).contains(parts[0]) else { return false }
        let calendar=Calendar(identifier:.gregorian)
        guard let date=calendar.date(from:DateComponents(year:parts[0],month:parts[1],day:parts[2],hour:12)) else { return false }
        let c=calendar.dateComponents([.year,.month,.day],from:date)
        return c.year==parts[0] && c.month==parts[1] && c.day==parts[2] && key==String(format:"%04d-%02d-%02d",parts[0],parts[1],parts[2])
    }
    func validText(_ text:String?) -> Bool {
        guard let text else { return false }
        if textKind == "date" { return Self.validDate(text) }
        if textKind == "number" { return !text.isEmpty && text.utf8.count<=4 && text.utf8.allSatisfy { (48...57).contains($0) } }
        return text.count<=60
    }
}

/// Bounded native payload; only fields declared by the component are accepted.
/// No arbitrary HTML, actions, URLs, or embedded media in decorative cards.
struct KitChecklistItem: Codable, Equatable {
    var text: String
    var checked: Bool = false
}
struct KitComponentData: Codable, Equatable {
    var strings: [String:String] = [:]
    var scalar: Double?
    var flags: [Bool]?
    var items: [KitChecklistItem]?

    func valid(for spec:KitComponentSpec) -> Bool {
        guard let fields=spec.multiFields else { return false }
        let keys: Set<String>
        switch spec.family {
        case .weekRange: keys=["startDate","endDate"]
        case .count: keys=["unit"]
        case .music: keys=["title","subtitle"]
        case .dictionary: keys=["title","definition"]
        case .renamePanel: keys=["title","value"]
        case .retryPanel: keys=["title","message"]
        default: keys=[]
        }
        guard Set(strings.keys)==keys,
              strings.allSatisfy({ key,value in value.count <= (key=="unit" ? 12 : key=="definition" || key=="message" ? 140 : 60) }) else { return false }
        if spec.family == .weekRange {
            guard let start=strings["startDate"],let end=strings["endDate"],
                  KitComponentSpec.validDate(start),KitComponentSpec.validDate(end),start<=end else { return false }
        }
        if spec.family == .progress || spec.family == .music || spec.family == .count {
            guard let scalar,scalar.isFinite,(0...(spec.family == .count ? 9999 : 1)).contains(scalar) else { return false }
        } else if scalar != nil { return false }
        if spec.family == .tracker {
            guard flags?.count==7 else { return false }
        } else if flags != nil { return false }
        if spec.family == .checklist {
            guard let items,items.count==3,items.allSatisfy({ $0.text.count<=60 }) else { return false }
        } else if items != nil { return false }
        return !fields.isEmpty
    }
    var displayScalar: String {
        guard let scalar,scalar.isFinite,(0...9999).contains(scalar) else { return "" }
        return scalar.rounded()==scalar ? String(Int(scalar)) : String(format:"%.1f",scalar)
    }
}

struct JournalDecoration: Codable, Equatable {
    var kind: JournalDecorationKind
    var width: Double = 120
    var height: Double = 76
    var stroke: Double = 1.5
    var pattern: JournalStrokePattern = .solid
    var color = JournalRGB(r:0.36,g:0.29,b:0.23)
    var corner: Double = 4
    var spacing: Double = 1
    var bend: Double = 0.6
    var filled = false
    // Template grid: ordinary decoration geometry, private shape metadata.
    var lamplightGridRows: Int?
    var caption: String = ""
    var date: String = ""
    // New enum case deliberately makes older readers fail closed rather than silently losing art.
    var kitAssetID: String?
    var kitTint: JournalRGB?
    var kitText: String?
    var kitBackground: JournalRGB?
    var kitData: KitComponentData?
    var kitColors: [JournalRGB]?
    var kitStretchRule: Bool?
    var studioBitmap:String?
    var studioStretched:Bool?
    var studioAmbient:Bool?
    private var studioBitmapValid:Bool {
        guard let key=studioBitmap else{return studioStretched==nil && studioAmbient==nil}
        guard kind == .rectangle,lamplightGridRows==nil else{return false}
#if canImport(UIKit)
        return compositionShape==nil && NoelCatalog.assets.contains(key)
#else
        return false
#endif
    }
#if canImport(UIKit)
    var compositionShape: CompositionDecorShape?
    var compositionNodes: [LayerPoint]?
    private var compositionFieldsValid: Bool {
        guard let shape=compositionShape else{return compositionNodes==nil}
        guard kind == .rectangle,!isKitArtwork else{return false}
        if shape == .serpent {
            guard let nodes=compositionNodes,(2...20).contains(nodes.count),
                nodes.allSatisfy({$0.x.isFinite && $0.y.isFinite && (0...1).contains($0.x) && (0...1).contains($0.y)}) else{return false}
            return zip(nodes,nodes.dropFirst()).allSatisfy{$0.y <= $1.y}
        }
        return compositionNodes==nil
    }
#else
    private var compositionFieldsValid: Bool {true}
#endif
    var isKitVector: Bool { kind == .kitVector }
    var isKitArtwork: Bool { kind == .kitVector || kind == .kitComponent }
    var kitComponentSpec: KitComponentSpec? { kind == .kitComponent ? kitAssetID.flatMap { KitComponentSpec.specs[$0] } : nil }
    var isKitComponentFixedColor: Bool { if let spec=kitComponentSpec { return !spec.colorEditable && spec.family != .palette }; return false }
    static let tintableKitIDs: Set<String> = Set("a-01 a-03 a-04 a-06 a-07 a-11 a-17 a-18 a-19 a-21 a-22 a-23 a-24 a-25 a-26 a-27 a-28 a-29 a-30 a-36 b-27 b-28 b-29 b-31 b-32 b-33 b-34 b-35 c-01 c-02 c-03 c-04 c-05 c-06 c-07 c-08 c-09 c-13 c-14 c-15 c-17 c-18 c-25 c-26 c-27 c-28 c-29 c-30 c-31 c-32 c-33 c-34 c-35 c-36 c-38 c-39 c-40 c-41 c-42 c-43 c-44 c-45 c-46 c-47 c-48 d-11 d-12 d-13 d-14 d-17 d-18 d-27 d-29 d-31 d-34 d-36 e-02 e-03 e-04 e-05 e-08 e-10 e-11 e-12 e-13 e-14 e-15 e-16 e-18 e-19 e-20 e-21 e-23 e-24 e-25".split(separator:" ").map(String.init))
    static func isSupplementalArtworkID(_ id:String) -> Bool {
        id.range(of:"^ds2-(ins|jelly|ink|paper|tape|watercolor|lettering|color-doodle)-[a-z0-9]+(?:-[a-z0-9]+)*$",options:.regularExpression) != nil && id.count<=80
    }
    static let supplementalTintIDs:Set<String> = Set(["swing","stairs","window","umbrella","bicycle","doorway","hammock","lighthouse","sailboat","mountains","bow","flag","vase","book","watering-can","cat"].map{"ds2-ink-"+$0})
    var canTintKit: Bool { isKitVector && (kitAssetID.map { Self.tintableKitIDs.contains($0) || Self.supplementalTintIDs.contains($0) } ?? false) }
    static let originalKitColors = [JournalRGB(r:88.0/255,g:67.0/255,b:54.0/255), JournalRGB(r:165.0/255,g:139.0/255,b:124.0/255), JournalRGB(r:222.0/255,g:208.0/255,b:200.0/255)]
    private var kitFieldsValid: Bool {
        switch kind {
        case .kitVector:
            return (kitAssetID == "moments-headphones-01" || kitAssetID.map(Self.isSupplementalArtworkID) == true || kitAssetID?.range(of:"^[a-e]-[0-9]{2}(-ui)?$",options:.regularExpression) != nil) &&
                kitText == nil && kitBackground == nil && kitColors == nil && kitData == nil && (kitStretchRule != true || kitAssetID == "c-42") &&
                (kitTint == nil || (canTintKit && kitTint?.valid == true))
        case .kitComponent:
            guard kitTint == nil, kitStretchRule == nil, let spec=kitComponentSpec else { return false }
            if spec.family == .palette {
                return kitText == nil && kitBackground == nil && kitData == nil && kitColors?.count == 3 && kitColors?.allSatisfy(\.valid) == true
            }
            if spec.multiFields != nil {
                return kitText == nil && kitBackground == nil && kitColors == nil && kitData?.valid(for:spec) == true
            }
            return kitData == nil && kitColors == nil && spec.validText(kitText) &&
                (spec.colorEditable ? (kitBackground?.valid ?? true) : kitBackground == nil)
        default: return kitAssetID == nil && kitTint == nil && kitText == nil && kitBackground == nil && kitColors == nil && kitData == nil && kitStretchRule == nil
        }
    }
    var valid: Bool {
        [width,height,stroke,corner,spacing,bend].allSatisfy(\.isFinite) &&
        ((isKitArtwork || studioBitmap != nil ? 0.5 : 12)...680).contains(width) && ((isKitArtwork || studioBitmap != nil ? 0.5 : 12)...680).contains(height) &&
        (0.5...12).contains(stroke) && (0...40).contains(corner) &&
        (0.5...3).contains(spacing) && (-1...1).contains(bend) &&
        color.valid && caption.count <= 60 && date.count <= 40 &&
        kitFieldsValid && studioBitmapValid && compositionFieldsValid &&
        (lamplightGridRows.map { kind == .rectangle && (4...6).contains($0) } ?? true)
    }
    static func preset(_ kind: JournalDecorationKind, date: String) -> Self {
        var value = Self(kind:kind)
        switch kind {
        case .rectangle: value.pattern = .dash
        case .curve: value.height = 28
        case .ellipse: value.width=90; value.height=90
        case .stamp: value.width=92; value.height=92; value.date=date
        case .star: value.width=54; value.height=54
        case .kitVector: value.width=90; value.height=90; value.kitAssetID="a-06"
        case .kitComponent: value.width=116; value.height=30; value.kitAssetID="e-09"; value.kitColors=Self.originalKitColors
        }
        return value
    }
}

extension EditorV3Geometry {
    /// Fit the saved crop into a stable square editing surface, not the
    /// potentially tiny uncropped image or the changing paper extent.
    static func cropDisplayWindow(_ source: PhotoCrop, sourceAspect: Double) -> PhotoCrop {
        guard source.valid, sourceAspect.isFinite, sourceAspect > 0 else { return source }
        let ratio = sourceAspect * source.width / source.height
        let w = max(minimumCropDimension, min(0.88, 0.88 * ratio))
        let h = max(minimumCropDimension, min(0.88, 0.88 / ratio))
        return PhotoCrop(x:(1-w)/2,y:(1-h)/2,width:w,height:h)
    }
    /// Resize and rotate a curve about its stationary opposite endpoint.
    static func curveEndpoint(center: CGPoint, length: Double, angle: Double, movingStart: Bool,
                              translation: CGSize, minLength: Double, maxLength: Double)
        -> (center: CGPoint, length: Double, angle: Double) {
        let a = angle * .pi / 180
        let ux = cos(a), uy = sin(a), sign = movingStart ? -1.0 : 1.0
        let fixed = CGPoint(x:center.x-sign*ux*length/2,y:center.y-sign*uy*length/2)
        let vx = ux*length + sign*translation.width, vy = uy*length + sign*translation.height
        let distance = hypot(vx,vy)
        let direction = distance > 1e-8 ? atan2(vy,vx) : a
        let newLength = max(minLength,min(maxLength,distance))
        return (CGPoint(x:fixed.x+sign*cos(direction)*newLength/2,y:fixed.y+sign*sin(direction)*newLength/2),
                newLength,direction*180 / .pi)
    }
}
