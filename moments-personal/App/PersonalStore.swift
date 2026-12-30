import CryptoKit
import Combine
import Darwin
import Foundation
import SwiftUI
import UIKit
import ImageIO
import UniformTypeIdentifiers

enum PaperTheme: String, CaseIterable, Codable {
    case coffee = "Coffee", moss = "Moss", rose = "Rose"

    var ink: Color {
        switch self {
        case .coffee: Color(red: 0.45, green: 0.30, blue: 0.22)
        case .moss: Color(red: 0.29, green: 0.37, blue: 0.28)
        case .rose: Color(red: 0.46, green: 0.32, blue: 0.42)
        }
    }

    var tint: Color {
        switch self {
        case .coffee: Color(red: 0.92, green: 0.87, blue: 0.82)
        case .moss: Color(red: 0.87, green: 0.91, blue: 0.85)
        case .rose: Color(red: 0.92, green: 0.86, blue: 0.90)
        }
    }
}

enum PaperFinish: String, CaseIterable, Codable {
    case fine = "Fine paper", rough = "Rough paper", frosted = "Frosted"
}

enum PersonalDay {
    static var displayLocale: Locale { MomentL10n.locale }

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = displayLocale
        calendar.timeZone = .current
        return calendar
    }

    static func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1],
                    day: parts[2], hour: 12)), self.key(date) == key else { return nil }
        return date
    }

    static func label(_ key: String) -> String {
        date(key)?.formatted(.dateTime.month(.abbreviated).day().locale(displayLocale)) ?? (key.hasPrefix("book:") ? MomentL10n.text("Page") : key)
    }

    static var today: String { key(.now) }
}

struct LayerPoint: Codable, Equatable {
    var x: Double
    var y: Double

    static let center = LayerPoint(x: 0.5, y: 0.5)

    static func at(_ point: CGPoint, in canvas: CGRect, size: CGSize, offset: CGSize = .zero) -> Self {
        guard canvas.width > 0, canvas.height > 0 else { return .center }
        let marginX = min(0.5, size.width / canvas.width / 2)
        let marginY = min(0.5, size.height / canvas.height / 2)
        return Self(x: min(1 - marginX, max(marginX, (point.x + offset.width - canvas.minX) / canvas.width)),
                    y: min(1 - marginY, max(marginY, (point.y + offset.height - canvas.minY) / canvas.height)))
    }
}

enum StickerEdge: String, CaseIterable, Codable, Identifiable {
    case original = "Original", white = "White", cream = "Cream", ink = "Ink", card = "Paper card"
    var id: String { rawValue }
}

enum PaperObjectKind: String, Codable { case sticker, photo, text, decoration }
enum PhotoFrameStyle: String, Codable, CaseIterable {
    case original = "Original", white = "White edge", polaroid = "Polaroid", rounded = "Rounded"
    case vintage = "Vintage", film = "Film", tape = "Tape"
    static var selectable: [Self] { [.original,.white,.polaroid,.vintage,.film,.tape] }
    var requiresRectangle: Bool { self == .polaroid || self == .film }
    var padding: (side: CGFloat, bottom: CGFloat) {
        switch self {
        case .white: (5,5)
        case .polaroid: (5,22)
        case .vintage: (9,9)
        case .film: (13,13)
        default: (0,0)
        }
    }
}
enum NoteTypeface: String, Codable, CaseIterable { case system = "Sans", serif = "Serif", mono = "Mono", handwritten = "Handwritten" }
enum NoteInk: String, Codable, CaseIterable { case black = "Black", coffee = "Coffee", moss = "Moss", rose = "Rose" }
enum NoteAlignment: String, Codable, CaseIterable { case leading = "Left", center = "Center", trailing = "Right" }


struct PersonalLayer: Identifiable, Codable, Equatable {
    var id = UUID()
    var sticker: String
    var at: LayerPoint
    var angle: Double = 0
    var whiteEdge = true
    var sourcePhoto: String?
    // Optional persisted values keep v1 manifests and backups readable.
    var scale: Double?
    // Set only by an explicit individual media transform; older pages decode nil.
    var authoredPaperOverflow: Bool?
    var edge: StickerEdge?
    var edgeWidth: Double?
    var shadow: Bool?
    var locked: Bool?
    var kind: PaperObjectKind?
    var content: String?
    var primaryNote: Bool?
    var material:JournalMaterial?
    var photoFrame: PhotoFrameStyle?
    var crop: PhotoCrop?
    var photoAspect: Double?
    // Explicit logical frame dimensions. Legacy photos retain their original
    // crop-derived sizing until the user adjusts one of these controls.
    var photoFrameWidth: Double?
    var photoFrameHeight: Double?
    var photoRatioLocked: Bool?
    var stickerAspect: Double?
    // Original cutout retained even if removed from the sticker library.
    var artOriginal: String?
    var artColorBase: String?
    var collectionStickerID: String?
    var textWidth: Double?
    var fontSize: Double?
    var typeface: NoteTypeface?
    var fontPostScriptName: String?
    var ink: NoteInk?
    var alignment: NoteAlignment?
    var bold: Bool?
    // Nil deliberately preserves legacy fixed-width text and original art.
    var autoTextWidth: Bool?
    var italic: Bool?
    var underlined: Bool?
    var struckThrough: Bool?
    var explicitTextLines: Bool?
    var verticalText:Bool?
    var reverseTextColumns:Bool?
    var textMask:[JournalTextMaskStroke]?
    var stickerMask:[JournalTextMaskStroke]?
    // Frame-local, non-destructive masks for photos and vector decorations.
    var elementMask:[JournalTextMaskStroke]?
    var customInk: JournalRGB?
    var highlight: JournalRGB?
    var textBackground: JournalRGB?
    var textAppearance:JournalTextAppearance?
    var customEdge: JournalRGB?
    var outlinePattern: JournalStrokePattern?
    var outlineGap: Double?
    var decoration: JournalDecoration?
    var decorationMotion:JournalDecorationMotion?
    var decorationFreeRatio:Bool?
    var backing: JournalRGB?
    var raisedShadow: Bool?
    var letterSpacing: Double?
    var lineSpacing: Double?
    var photoShape: JournalPhotoShape?
    // Individual layout choices take precedence over the preset's shared shape.
    var layoutPhotoShapePinned: Bool?
    var photoContour:JournalPhotoContour?
    var emptyPhotoFrame:Bool?
    var cornerFraction: Double?
    var objectOpacity: Double?
    var flippedX: Bool?
    var flippedY: Bool?
    var photoBrightness: Double?
    var photoSaturation: Double?
    var photoGrade:ArtStudioColorGrade?
    var studioPhotoShade:Double?
    var photoFilter:JournalPhotoFilter?
    // Per-placement filter: never rewrites the original collection pixels.
    var stickerFilter:JournalPhotoFilter?
    var photoMovie:String?
    var dynamicSticker:JournalDynamicSticker?
    var deferredMotion:JournalDeferredStickerMotion?
    var motionPaused:Bool?
    var refinement:JournalStickerRefinement?
    var photoBorderWidth: Double?
    var photoBorderColor: JournalRGB?
    // Small template folios use real glyph metrics, not the old 40pt note minimum.
    var templateCompactText: Bool?
    var templateStickerBaseEdge: Double?
    var templateStickerTrim: TemplateStickerTrim?
    var studioOrnament:Bool?
    var compositionGenerated: Bool?
    var compositionTextCurve: Double?
    var dailyPlacementEvent: DailyPlacementEvent?
    var calendarSlotDate:String?
    var calendarLabelDate:String?
    // Identifies only generated calendar headers, never authored text.
    var calendarHeaderRole:String?
    var localStyleProperties:Set<PageElementStyleProperty>?
    // Optional, page-local grouping for direct layout. Older manifests decode unchanged.
    var directLayoutGroup:UUID?
    var directLayoutChoice:String?
    var directLayoutOrder:Int?
    var directLayoutGap:Double?
    var directLayoutMargin:Double?
    // Relative frame budget preserves transparent/contained media slots on swap.
    var directLayoutSlotFit:CGSize?
    var directLayoutGroupContain:Bool?
    var directLayoutContainOverride:Bool?
    var directLayoutCoverCrop:PhotoCrop?
    var naturalSourceFrame:JournalNaturalSourceFrame?
    var previousCollage:JournalCollageGeometry?
    var directLayoutContainsPhoto:Bool {directLayoutContainOverride ?? directLayoutGroupContain ?? false}
    // Authored recipe frame in logical paper coordinates, independent of
    // visible/contained media. Optional for older journal manifests.
    var directLayoutOuterBounds:CGRect?
    // Explicit instance slot membership; never written back into a preset.
    var studioSlotIndex:Int?
    var studioInstanceMember:Bool?
    var calendarGeometryEdited:Bool?

    var objectKind: PaperObjectKind { kind ?? .sticker }
    var isSticker: Bool { objectKind == .sticker }
    var isPrimary: Bool { objectKind == .text && primaryNote == true }
    var isText: Bool { objectKind == .text }
    /// Authored, explicit-line titles may cross the fixed paper edge.
    /// Generated calendar/recipe labels retain their layout containment.
    var permitsTextPaperClipping:Bool {
        isText && explicitTextLines == true && templateCompactText != true &&
        compositionTextCurve == nil && compositionGenerated != true &&
        calendarLabelDate == nil && calendarHeaderRole == nil && studioInstanceMember == nil
    }
    /// Existing media remain independent objects even when assigned a layout slot.
    /// Empty structural frames and generated labels still require containment.
    var permitsIndependentPaperClipping:Bool {
        permitsTextPaperClipping || ((isPhoto || isSticker) && hasMedia && !isEmptyPhotoFrame)
    }
    var supportsFreeStickerSizing:Bool {
        isSticker && supportsAuthoredMediaOverflow && directLayoutGroup == nil &&
            studioSlotIndex == nil && studioInstanceMember == nil && calendarSlotDate == nil
    }
    var stickerLongestEdge:Double {(templateStickerBaseEdge ?? 108.8)*displayScale}
    var stickerSizeValid:Bool {
        templateStickerBaseEdge.map{isSticker && $0.isFinite && (JournalFreeStickerImport.minimumStoredEdge...JournalFreeStickerImport.maximumStoredEdge).contains($0)} ?? true
    }
    var supportsAuthoredMediaOverflow:Bool {
        (hasMedia || isDecoration) && !isEmptyPhotoFrame && compositionGenerated != true
    }
    var permitsAuthoredMediaOverflow:Bool {
        authoredPaperOverflow == true && supportsAuthoredMediaOverflow
    }
    var supportsExplicitTextEditing:Bool {
        isText && templateCompactText != true && compositionTextCurve == nil &&
        compositionGenerated != true && calendarLabelDate == nil && calendarHeaderRole == nil
    }
    var isPhoto: Bool { objectKind == .photo }
    var isDecoration: Bool { objectKind == .decoration }
    var supportsDecorationRatio:Bool {
        guard decorationMotion?.isSystemPreset != true,let value=decoration,isDecoration else{return false}
        if !value.isKitArtwork {return true}
        guard let spec=value.kitComponentSpec,spec.textKind=="text",spec.multiFields==nil else{return false}
        switch spec.family {case .box,.pill,.ellipse,.smallEllipse:return true;default:return false}
    }
    var freeDecorationRatio:Bool {supportsDecorationRatio && (decorationFreeRatio ?? (decoration?.isKitArtwork != true))}
    var usesReflowedDecoration:Bool {
        guard supportsDecorationRatio,decorationFreeRatio != nil,let value=decoration,value.isKitArtwork,
              let id=value.kitAssetID,let asset=VectorKitBundle.asset(id) else{return false}
        let original=VectorKitBundle.decoration(asset)
        return abs(value.width/max(0.01,value.height)-original.width/max(0.01,original.height))>0.01
    }
    func resizingDecoration(width:Double?=nil,height:Double?=nil)->PersonalLayer {
        guard supportsDecorationRatio,var decor=decoration else{return self}
        guard let size=EditorR6Sizing.resize(current:.init(width:decor.width,height:decor.height),width:width,height:height,locked:!freeDecorationRatio) else{return self}
        decor.width=size.width;decor.height=size.height
        guard VectorKitBundle.valid(decor) else{return self}
        var next=self;next.decoration=decor;return anchoredLayout(next)
    }
    var isEmptyPhotoFrame:Bool {isPhoto && emptyPhotoFrame==true}
    var supportsElementMask:Bool {(isPhoto && !isEmptyPhotoFrame) || (isDecoration && decoration != nil)}
    var supportsEraser:Bool {isText || isSticker || supportsElementMask}
    var requiresEditorReader:Bool {
        if authoredPaperOverflow == true {return true}
        if calendarSlotDate != nil || calendarLabelDate != nil || calendarHeaderRole != nil {return true}
        if photoFrameWidth != nil || photoFrameHeight != nil || photoRatioLocked != nil || photoGrade != nil || photoFilter != nil || stickerFilter != nil {return true}
        if photoMovie != nil || photoContour != nil || dynamicSticker != nil || deferredMotion != nil || motionPaused != nil || isEmptyPhotoFrame {return true}
        return material != nil || refinement != nil || textAppearance != nil || textMask != nil || stickerMask != nil || elementMask != nil || explicitTextLines == true || verticalText == true || struckThrough == true || decorationMotion != nil || decorationFreeRatio != nil || decoration?.kitAssetID == "moments-headphones-01" || (decoration?.kitAssetID.map(JournalDecoration.isSupplementalArtworkID) ?? false)
    }
    var editorPropertiesValid:Bool {
        guard stickerSizeValid, authoredPaperOverflow != true || supportsAuthoredMediaOverflow,
              material.map({hasMedia && $0.valid}) ?? true,
              (photoFrameWidth == nil) == (photoFrameHeight == nil),
              photoFrameWidth.map({isPhoto && $0.isFinite && ((directLayoutContainsPhoto ? 0.1:12.0)...680).contains($0)}) ?? true,
              photoFrameHeight.map({isPhoto && $0.isFinite && ((directLayoutContainsPhoto ? 0.1:12.0)...680).contains($0)}) ?? true,
              photoRatioLocked == nil || isPhoto,
              studioPhotoShade.map({isPhoto && (0...1).contains($0)}) ?? true,
              photoGrade.map({isPhoto && $0.journalValid}) ?? true,
              photoFilter.map({isPhoto && $0.valid}) ?? true,
              stickerFilter.map({isSticker && $0.valid}) ?? true,
              photoContour.map({isPhoto && $0.valid}) ?? true,
              photoMovie.map({isPhoto && WorkPackageCodec.validDigest($0) && $0 != sticker}) ?? true,
              dynamicSticker.map({isSticker && $0.valid}) ?? true,
              motionPaused == nil || photoMovie != nil || dynamicSticker != nil,
              refinement.map({isSticker && $0.valid}) ?? true,
              textAppearance.map({isText && $0.valid}) ?? true,
              explicitTextLines != true || isText,
              verticalText != true || (isText && explicitTextLines == true && templateCompactText != true && compositionTextCurve == nil),
              fontSize.map({$0.isFinite && noteSizeRange.contains($0)}) ?? true,
              letterSpacing.map({$0.isFinite && abs($0)<=(explicitTextLines == true ? 36:5)}) ?? true,
              lineSpacing.map({$0.isFinite && abs($0)<=(explicitTextLines == true ? 90:36)}) ?? true,
              textMask.map({isText && JournalTextMaskStroke.validHistory($0)}) ?? true,
              stickerMask.map({isSticker && JournalTextMaskStroke.validHistory($0)}) ?? true,
              elementMask.map({supportsElementMask && JournalTextMaskStroke.validHistory($0)}) ?? true,
              decorationMotion.map({(isDecoration || (isSticker && $0.studioLoop != nil && !$0.isSystemPreset)) && $0.valid}) ?? true,
              decorationFreeRatio == nil || supportsDecorationRatio else{return false}
        guard calendarHeaderRole.map({isText && ["title","subtitle","weekday-0","weekday-1","weekday-2","weekday-3","weekday-4","weekday-5","weekday-6"].contains($0)}) ?? true else{return false}
        return emptyPhotoFrame.map{$0 && isPhoto && sticker.isEmpty && photoMovie==nil && sourcePhoto==nil && artOriginal==nil && artColorBase==nil} ?? true
    }
    var hasMedia: Bool { (isPhoto && !isEmptyPhotoFrame) || isSticker }
    var noteWidth: Double {
        if explicitTextLines == true {
            return JournalTextMetrics.explicitSize(self).width
        }
        if autoTextWidth == true {
            return JournalTextMetrics.width(text: content ?? "", size: noteSize,
                typeface: typeface ?? .system, bold: bold == true, italic: italic == true,
                spacing: letterSpacing ?? 0, postScriptName: fontPostScriptName)
        }
        return min(320, max(36, textWidth ?? 280))
    }
    var displayPhotoShape: JournalPhotoShape { photoShape ?? .original }
    var displayOpacity: Double { min(1, max(0.15, objectOpacity ?? 1)) }
    var effectivePhotoCrop: CGRect {
        let c = normalizedCrop
        if let w=photoFrameWidth,let h=photoFrameHeight,w>0,h>0 {
            let rect=CGRect(x:c.x,y:c.y,width:c.width,height:c.height)
            return EditorV3Geometry.presetWindow(rect,sourceAspect:photoAspect ?? 1,targetAspect:w/h*(photoContour?.paired == true ? 2:1)) ?? rect
        }
        if displayPhotoShape.squareAspect {
            return EditorV3Geometry.squareWindow(x: c.x, y: c.y, width: c.width, height: c.height, aspect: photoAspect ?? 1)
        }
        return CGRect(x: c.x, y: c.y, width: c.width, height: c.height)
    }
    var noteSizeRange:ClosedRange<Double> { explicitTextLines == true ? 8...72:11...36 }
    var noteSize: Double { min(noteSizeRange.upperBound,max(noteSizeRange.lowerBound,fontSize ?? 16)) }
    var letterSpacingLimit:Double {explicitTextLines == true ? noteSize*0.5:5}
    var lineSpacingLimit:Double {explicitTextLines == true ? noteSize*1.25:36}
    mutating func resizeTextFont(_ size:Double) {
        let before=noteSize
        fontSize=min(noteSizeRange.upperBound,max(noteSizeRange.lowerBound,size))
        guard explicitTextLines == true else{return}
        let factor=noteSize/max(1,before)
        if let letters=letterSpacing {letterSpacing=min(letterSpacingLimit,max(-letterSpacingLimit,letters*factor))}
        if let lines=lineSpacing {lineSpacing=min(lineSpacingLimit,max(-lineSpacingLimit,lines*factor))}
    }
    var normalizedCrop: PhotoCrop { crop ?? PhotoCrop() }
    var logicalAspect: Double {
        if let w=photoFrameWidth,let h=photoFrameHeight,w>0,h>0 {return w/h}
        if displayPhotoShape.squareAspect { return 1 }
        let crop = normalizedCrop
        return min(100, max(0.01, (photoAspect ?? 1) * crop.width / max(EditorV3Geometry.minimumCropDimension, crop.height)))
    }

    var photoContentWidth:Double {photoFrameWidth ?? min(190,300*logicalAspect)}
    var photoContentHeight:Double {photoFrameHeight ?? photoContentWidth/logicalAspect}
    var explicitPhotoFrame:Bool {photoFrameWidth != nil && photoFrameHeight != nil}
    var preservesStudioPhotoFrame:Bool {
        isPhoto && !isEmptyPhotoFrame && locked != true && studioSlotIndex != nil && explicitPhotoFrame
    }
    func studioPhotoReframe(delta:CGSize,frame:CGSize,zoom:Double=1,focus:CGPoint=CGPoint(x:0.5,y:0.5))->PersonalLayer {
        guard preservesStudioPhotoFrame,delta.width.isFinite,delta.height.isFinite,
              frame.width.isFinite,frame.height.isFinite,frame.width>0,frame.height>0,
              zoom.isFinite,zoom>0 else{return self}
        let rect=effectivePhotoCrop
        let source=PhotoCrop(x:rect.minX,y:rect.minY,width:rect.width,height:rect.height)
        guard source.valid else{return self}
        let local=EditorV3Geometry.rotatedVector(CGPoint(x:delta.width,y:delta.height),angle:-angle)
        var next=self
        next.crop=EditorV3Geometry.focusedCrop(source,dx:local.x/frame.width,dy:local.y/frame.height,
            zoom:zoom,anchor:focus)
        return next
    }
    func resizingPhotoFrame(width:Double?=nil,height:Double?=nil)->PersonalLayer {
        guard isPhoto else{return self}
        var next=self
        guard let size=EditorR6Sizing.resize(current:.init(width:photoContentWidth,height:photoContentHeight),width:width,height:height,locked:photoRatioLocked != false) else{return self}
        let w=size.width,h=size.height
        next.photoFrameWidth=w;next.photoFrameHeight=h
        let old=effectivePhotoCrop
        guard let window=EditorV3Geometry.presetWindow(old,sourceAspect:photoAspect ?? 1,targetAspect:w/h*(photoContour?.paired == true ? 2:1)) else{return self}
        next.crop=PhotoCrop(x:window.minX,y:window.minY,width:window.width,height:window.height)
        return anchoredLayout(next)
    }

    var photoPadding: (side: CGFloat, bottom: CGFloat) {
        (photoFrame ?? .original).padding
    }

    // Coordinates use a fixed 340-point basis; extending the paper does not
    // renormalize existing objects. Text height follows line wrapping.
    func logicalSize(aspect: Double? = nil) -> CGSize {
        switch objectKind {
        case .sticker:
            let edge = (templateStickerBaseEdge ?? 340 * 0.32) * displayScale
            let ratio = min(100, max(0.01, stickerAspect ?? aspect ?? 1))
            return ratio >= 1 ? CGSize(width: edge, height: edge / ratio) : CGSize(width: edge * ratio, height: edge)
        case .photo:
            let pad = photoPadding
            let width = photoContentWidth
            let height = photoContentHeight
            return CGSize(width: (width + 2 * pad.side) * displayScale,
                          height: (height + pad.side + pad.bottom) * displayScale)
        case .decoration:
            let value = decoration ?? .preset(.rectangle,date:"")
            return CGSize(width:value.width*displayScale,height:value.height*displayScale)
        case .text:
            if explicitTextLines == true && templateCompactText != true && compositionTextCurve == nil {
                let size=JournalTextMetrics.explicitSize(self)
                let margin=textEffects.explicitExtent*2
                return CGSize(width:(size.width+margin)*displayScale,height:(size.height+margin)*displayScale)
            }
            let height = JournalTextMetrics.height(text: content ?? "", width: noteWidth, size: noteSize,
                                                  typeface: typeface ?? .system, bold: bold == true,
                                                  italic: italic == true, spacing: letterSpacing ?? 0,
                                                  lineSpacing: lineSpacing ?? 0, postScriptName: fontPostScriptName, compact:templateCompactText == true)
            let measuredHeight = Double(height)
            let curvedHeight: Double
            if let curve = compositionTextCurve {
                curvedHeight = max(measuredHeight, noteWidth * abs(curve) * 0.25 + noteSize * 1.6)
            } else {
                curvedHeight = measuredHeight
            }
            let margin=textEffects.extent*2
            return CGSize(width:CGFloat((noteWidth+margin) * displayScale), height:CGFloat((curvedHeight+margin) * displayScale))
        }
    }

    // Preserve the top edge when text changes height. For a side handle,
    // preserve the left edge in unrotated paper coordinates.
    func reflowingText(_ value: String) -> PersonalLayer {
        var next = self
        next.content = value
        return anchoredLayout(next)
    }

    func reflowingWidth(_ width: Double) -> PersonalLayer {
        var next = self
        next.textWidth = min(320, max(36, width))
        next.autoTextWidth = false
        return anchoredLayout(next)
    }

    func anchoredLayout(_ value: PersonalLayer) -> PersonalLayer {
        if explicitTextLines == true { return value }
        var next = value
        let center = EditorV3Geometry.anchoredCenter(x: at.x, y: at.y, angle: angle,
            before: logicalSize(), after: next.logicalSize())
        next.at.x = PaperBoardGeometry.clamp(center.x)
        next.at.y = PaperBoardGeometry.clamp(center.y)
        return next
    }

    func applyingStickerAppearance(_ source: PersonalLayer) -> PersonalLayer {
        guard isSticker, source.isSticker, locked != true else { return self }
        var next = self
        next.edge = source.edge; next.whiteEdge = source.whiteEdge
        next.edgeWidth = source.edgeWidth; next.customEdge = source.customEdge
        next.outlinePattern = source.outlinePattern; next.outlineGap = source.outlineGap
        next.shadow = source.shadow; next.raisedShadow = source.raisedShadow
        next.backing = source.backing; next.objectOpacity = source.objectOpacity
        return next
    }

    // Persisted legacy rotations may be finite but exceed Int's range.
    // Normalize only the control value; never rewrite an authored transform.
    var rotationControlAngle: Double { angle.isFinite ? angle.truncatingRemainder(dividingBy: 360) : 0 }
    var displayScale: Double { min(2.5, max(0.25, scale ?? 1)) }
    var displayEdge: StickerEdge { edge ?? (whiteEdge ? .white : .original) }
    var displayEdgeWidth: Double { min(6, max(1, edgeWidth ?? 2)) }
    var displayShadow: Bool { shadow ?? true }

    func rotatedSize(_ size: CGSize) -> CGSize {
        let radians = angle * .pi / 180
        return CGSize(width: abs(cos(radians)) * size.width + abs(sin(radians)) * size.height,
                      height: abs(sin(radians)) * size.width + abs(cos(radians)) * size.height)
    }
}

enum JournalPaperRatio: String, CaseIterable, Codable, Identifiable {
    case portrait = "3:4", story = "9:16", square = "1:1"
    static let newNotebook: JournalPaperRatio = .story
    var id:String {rawValue}
    var height:CGFloat {
        switch self {case .portrait: 340*4/3;case .story:340*16/9;case .square:340}
    }
    var extent:CGRect {CGRect(x:0,y:0,width:340,height:height)}
}

struct PersonalPage: Codable, Equatable {
    // Single ordered collection for every object; v1 properties below are
    // compatibility projections, not a second source of truth.
    var items: [PersonalLayer] = []
    /// Persisted but not rendered or included in portable templates or work.
    var offPaperMedia: [PersonalLayer] = []
    var studioMediaOrder: [UUID]?
    var retainedItems: [PersonalLayer] { items + offPaperMedia }
    var requiresCoffeeMotionReader:Bool {retainedItems.contains{$0.decorationMotion?.requiresCoffeeMotionReader == true} || studio?.requiresCoffeeMotionReader == true}
    var requiresSystemMotionReader:Bool {retainedItems.contains{$0.decorationMotion?.isSystemPreset == true} || studio?.requiresSystemMotionReader == true}
    var requiresElementMaskReader:Bool {retainedItems.contains{$0.elementMask != nil} || studio?.requiresElementMaskReader == true}
    var studioMediaCandidates: [PersonalLayer] {
        let media=retainedItems.filter(\.studioMedia)
        guard let studioMediaOrder else {return media}
        let ordered=Set(studioMediaOrder)
        let grouped=Dictionary(grouping:media,by:\.id)
        return studioMediaOrder.compactMap{grouped[$0]?.first}+media.filter{!ordered.contains($0.id)}
    }
    var finish: PaperFinish = .fine
    var representative: UUID?
    var paperRatio: JournalPaperRatio?
    var paperColor: JournalRGB?
    var paperMaterial:JournalMaterial?
    var creationPaperMaterial:JournalMaterial?
    var compositionPaper: CompositionPaperStyle?
    var paperBackground:PaperBackgroundAsset?
    var backgroundFraming:PaperBackgroundFraming?
    var revealRecipe:JournalPageRevealRecipe?
    var frozenLayout:JournalFrozenLayout?
    var layoutApplied:Bool?
    var studio: MomentTemplate?
    var studioInstanceTransform:StudioInstanceTransform?
    var studioForegroundTombstones:Set<UUID>?
    var lamplightGridManaged: Bool?
    var calendarSheet:JournalCalendarRecipe?
    var pageGrade:ArtStudioColorGrade?
    var elementStyleDefaults:[PageElementStyleProperty:Data]?
    var fixedBounds: CGRect? {paperRatio?.extent}
    var paperGeometryValid:Bool {
        guard paperMaterial?.valid ?? true, creationPaperMaterial?.valid ?? true, studio?.valid ?? true, studioInstanceTransform?.valid ?? true,
              studioInstanceTransform == nil || studio != nil, calendarSheet?.valid ?? true, frozenLayout?.valid ?? true, backgroundFraming.map({$0.valid && paperBackground != nil}) ?? true, pageGrade?.journalValid ?? true, paperBackground.map({$0.valid && compositionPaper==nil && paperColor==nil}) ?? true else {return false}
        guard let style=compositionPaper else {return true}
        guard style.valid else {return false}
        guard let ratio=paperRatio else {return true}
        return style.sectionTops == [0] && abs(style.ratio.height-ratio.height)<0.01
    }
    func boardExtent(reserve:CGRect?=nil)->CGRect {compositionExtent(reserve:reserve)}
    var requiresEditorReader:Bool {
        paperMaterial != nil || elementStyleDefaults?.isEmpty == false || !offPaperMedia.isEmpty || studio != nil || calendarSheet != nil || frozenLayout != nil || revealRecipe != nil || backgroundFraming != nil || pageGrade != nil || items.contains(where: \.requiresEditorReader)
    }
    var requiresExtendedWorkReader:Bool {
        requiresCompositionReader || paperRatio != nil || paperColor != nil || paperBackground != nil || requiresEditorReader
    }
    var fitsPaper: Bool {
        guard let bounds=fixedBounds else {return true}
        let tolerance=bounds.insetBy(dx:-0.01,dy:-0.01)
        // Persist the complete transform, not the intersection with paper.
        // Keep a recoverable center for independently placed media and text.
        // Layout construction checks its own slot bounds before committing.
        // Legacy centered media may already have edge clipping without the new marker.
        let clipped=items.filter{$0.permitsIndependentPaperClipping && !$0.permitsAuthoredMediaOverflow}
        guard clipped.allSatisfy({tolerance.contains(CGPoint(x:$0.at.x*340,y:$0.at.y*340))}) else{return false}
        let authored=items.filter(\.permitsAuthoredMediaOverflow)
        guard authored.allSatisfy({PaperBoardGeometry.validAuthoredPlacement($0,in:bounds)}) else{return false}
        let occupied=PaperBoardGeometry.occupied(items.filter{!$0.permitsIndependentPaperClipping && !$0.permitsAuthoredMediaOverflow})
        return occupied.isNull || tolerance.contains(occupied)
    }

    /// An authored overflow marker never exempts newly generated layout geometry.
    func containsNewLayoutGeometry(from source:PersonalPage)->Bool {
        guard let paper=fixedBounds else{return true}
        let before=Dictionary(grouping:source.items,by:\.id)
        return items.allSatisfy { item in
            guard item.supportsAuthoredMediaOverflow else{return true}
            if let old=before[item.id]?.first,old.at==item.at,old.scale==item.scale,old.angle==item.angle,old.logicalSize()==item.logicalSize() {return true}
            return JournalRecipeGeometry.contains(paper,PaperBoardGeometry.occupied([item]))
        }
    }
    var authoredClippedItems:[PersonalLayer] {
        guard let paper=fixedBounds else{return []}
        return items.filter{$0.permitsAuthoredMediaOverflow && !JournalRecipeGeometry.contains(paper,PaperBoardGeometry.occupied([$0]))}
    }

    init(finish: PaperFinish = .fine) { self.finish = finish }

    private enum CodingKeys: String, CodingKey { case items, text, photos, layers, finish, representative, paperRatio, paperColor, paperMaterial, creationPaperMaterial, compositionPaper, paperBackground, pageGrade, backgroundFraming, revealRecipe, frozenLayout, layoutApplied, calendarSheet, studio, lamplightGridManaged, offPaperMedia, studioMediaOrder, elementStyleDefaults, studioInstanceTransform, studioForegroundTombstones }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        finish = try c.decodeIfPresent(PaperFinish.self, forKey: .finish) ?? .fine
        representative = try c.decodeIfPresent(UUID.self, forKey: .representative)
        paperRatio=try c.decodeIfPresent(JournalPaperRatio.self,forKey:.paperRatio)
        paperColor=try c.decodeIfPresent(JournalRGB.self,forKey:.paperColor)
        paperMaterial=try c.decodeIfPresent(JournalMaterial.self,forKey:.paperMaterial)
        creationPaperMaterial=try c.decodeIfPresent(JournalMaterial.self,forKey:.creationPaperMaterial)
        compositionPaper=try c.decodeIfPresent(CompositionPaperStyle.self,forKey:.compositionPaper)
        paperBackground=try c.decodeIfPresent(PaperBackgroundAsset.self,forKey:.paperBackground)
        studio=try c.decodeIfPresent(MomentTemplate.self,forKey:.studio)
        studioInstanceTransform=try c.decodeIfPresent(StudioInstanceTransform.self,forKey:.studioInstanceTransform)
        studioForegroundTombstones=try c.decodeIfPresent(Set<UUID>.self,forKey:.studioForegroundTombstones)
        lamplightGridManaged=try c.decodeIfPresent(Bool.self,forKey:.lamplightGridManaged)
        guard studio?.valid ?? true else {throw PersonalStorageError.invalid}
        calendarSheet=try c.decodeIfPresent(JournalCalendarRecipe.self,forKey:.calendarSheet)
        frozenLayout=try c.decodeIfPresent(JournalFrozenLayout.self,forKey:.frozenLayout)
        layoutApplied=try c.decodeIfPresent(Bool.self,forKey:.layoutApplied)
        offPaperMedia=try c.decodeIfPresent([PersonalLayer].self,forKey:.offPaperMedia) ?? []
        studioMediaOrder=try c.decodeIfPresent([UUID].self,forKey:.studioMediaOrder)
        elementStyleDefaults=try c.decodeIfPresent([PageElementStyleProperty:Data].self,forKey:.elementStyleDefaults)
        guard elementStyleDefaults?.allSatisfy({$0.value.count<=4096}) ?? true else {throw PersonalStorageError.invalid}
        revealRecipe=try c.decodeIfPresent(JournalPageRevealRecipe.self,forKey:.revealRecipe)
        backgroundFraming=try c.decodeIfPresent(PaperBackgroundFraming.self,forKey:.backgroundFraming)
        pageGrade=try c.decodeIfPresent(ArtStudioColorGrade.self,forKey:.pageGrade)?.nonNeutral
        if let objects = try c.decodeIfPresent([PersonalLayer].self, forKey: .items) {
            items = objects
        } else {
            let oldText = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
            let oldLayers = try c.decodeIfPresent([PersonalLayer].self, forKey: .layers) ?? []
            let oldPhotos = try c.decodeIfPresent([String].self, forKey: .photos) ?? []
            // Maintain original sticker order/relative placement. Place the
            // legacy note above that region and old photos beneath it.
            text = oldText
            // Preserve the original v1 note geometry when decoding.
            if let index = items.firstIndex(where: \.isPrimary) {
                items[index].autoTextWidth = nil
                let size = items[index].logicalSize()
                items[index].at = LayerPoint(x: 0.5, y: (18 + size.height/2)/340)
            }
            var offset: Double = 0
            if let note = items.first {
                let center: Double = note.at.y * 340.0
                let halfHeight: Double = Double(note.logicalSize().height) / 2.0
                offset = (center + halfHeight + 12.0) / 340.0
            }
            items.append(contentsOf: oldLayers.map { value in
                var layer = value
                layer.at.y += offset
                return layer
            })
            photos = oldPhotos
        }
        migrateLamplightGridIfNeeded()
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(items, forKey: .items)
        if !offPaperMedia.isEmpty {try c.encode(offPaperMedia, forKey: .offPaperMedia)}
        try c.encodeIfPresent(studioMediaOrder, forKey: .studioMediaOrder)
        try c.encodeIfPresent(elementStyleDefaults,forKey:.elementStyleDefaults)
        try c.encode(finish, forKey: .finish)
        try c.encodeIfPresent(representative, forKey: .representative)
        try c.encodeIfPresent(paperRatio,forKey:.paperRatio)
        try c.encodeIfPresent(paperColor,forKey:.paperColor)
        try c.encodeIfPresent(paperMaterial,forKey:.paperMaterial)
        try c.encodeIfPresent(creationPaperMaterial,forKey:.creationPaperMaterial)
        try c.encodeIfPresent(compositionPaper,forKey:.compositionPaper)
        try c.encodeIfPresent(paperBackground,forKey:.paperBackground)
        try c.encodeIfPresent(studio,forKey:.studio)
        try c.encodeIfPresent(studioInstanceTransform,forKey:.studioInstanceTransform)
        try c.encodeIfPresent(studioForegroundTombstones,forKey:.studioForegroundTombstones)
        try c.encodeIfPresent(lamplightGridManaged,forKey:.lamplightGridManaged)
        try c.encodeIfPresent(calendarSheet,forKey:.calendarSheet)
        try c.encodeIfPresent(frozenLayout,forKey:.frozenLayout)
        try c.encodeIfPresent(layoutApplied,forKey:.layoutApplied)
        try c.encodeIfPresent(revealRecipe,forKey:.revealRecipe)
        try c.encodeIfPresent(backgroundFraming,forKey:.backgroundFraming)
        try c.encodeIfPresent(pageGrade?.nonNeutral,forKey:.pageGrade)
    }

    var text: String {
        get { items.first(where: \.isPrimary)?.content ?? "" }
        set {
            if let i = items.firstIndex(where: \.isPrimary) {
                if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { items.remove(at: i) }
                else {
                    items[i] = items[i].reflowingText(newValue)
                }
            } else if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                var item = PersonalLayer(id: Self.stableID("primary"), sticker: "", at: .center)
                item.kind = .text
                item.primaryNote = true
                item.content = newValue
                item.autoTextWidth = true
                let size = item.logicalSize()
                let requested = nextPosition(size: size, topIfEmpty: true)
                let leftAligned = LayerPoint(x: (30 + size.width/2)/340, y: requested.y)
                // On fixed paper, look for real free space instead of always
                // extending below the last element. If there is none, the
                // existing fixed-paper validation rejects the draft atomically.
                item.at = fixedBounds == nil ? leftAligned : (fixedFreePosition(for: item, near: leftAligned) ?? leftAligned)
                items.append(item)
            }
        }
    }

    var photos: [String] {
        get {
            var seen = Set<String>()
            return items.filter{$0.isPhoto && !$0.isEmptyPhotoFrame}.map(\.sticker).filter { seen.insert($0).inserted }
        }
        set {
            items.removeAll { $0.isPhoto && !$0.isEmptyPhotoFrame && !newValue.contains($0.sticker) }
            for key in newValue where !items.contains(where: { $0.isPhoto && $0.sticker == key }) {
                var item = PersonalLayer(id: Self.stableID("photo:" + key), sticker: key, at: .center)
                item.kind = .photo
                item.at = nextPosition(size: item.logicalSize(), topIfEmpty: true)
                items.append(item)
            }
        }
    }

    var layers: [PersonalLayer] {
        get { items.filter(\.isSticker) }
        set {
            var remaining = newValue[...]
            var result: [PersonalLayer] = []
            for item in items {
                if item.isSticker {
                    if let next = remaining.popFirst() { result.append(next) }
                } else { result.append(item) }
            }
            result.append(contentsOf: remaining)
            items = result
        }
    }

    var hasContent: Bool { (paperMaterial != nil && paperMaterial != creationPaperMaterial) || !offPaperMedia.isEmpty || studio != nil || pageGrade?.nonNeutral != nil || paperBackground != nil || items.contains { !$0.isText || !($0.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
    var allText: String { items.filter(\.isText).compactMap(\.content).joined(separator: "\n") }
    var paperHeight: Double { max(340, bottom + 24, compositionPaper?.reserve.maxY ?? 0) }
    private var bottom: Double {
        items.map { $0.at.y * 340 + Double($0.rotatedSize($0.logicalSize()).height) / 2 }.max() ?? 0
    }

    func nextPosition(size: CGSize, topIfEmpty: Bool = false) -> LayerPoint {
        let top = items.isEmpty && topIfEmpty ? 18 : bottom + 18
        return LayerPoint(x: 0.5, y: (top + Double(size.height) / 2) / 340)
    }

    /// Fixed-page direct media insertion. Existing content is never moved;
    /// intentional overlap is allowed. Source media aspect and identity survive.
    func centeredMediaBatch(_ incoming: [PersonalLayer]) throws -> [PersonalLayer] {
        guard let board=fixedBounds else {return try arrangedBatch(incoming,columns:2)}
        guard !incoming.isEmpty else {return []}
        let target=board.insetBy(dx:12,dy:12)
        guard target.width>0,target.height>0 else {throw PersonalStorageError.paperOverflow}
        let area=board.width*board.height/9
        var result=incoming
        for i in result.indices {
            var layer=result[i]
            // Direct photo imports should keep their upright source orientation.
            // Leave existing objects untouched; only stickers keep the fan effect.
            if !layer.isPhoto {
                layer.angle = result.count == 1 ? 0 : Double((i%5)-2)*2
            }
            let s=layer.logicalSize()
            guard s.width.isFinite,s.height.isFinite,s.width>0,s.height>0 else {throw PersonalStorageError.invalid}
            let factor=min(sqrt(area/(s.width*s.height)),target.width*0.65/s.width,target.height*0.65/s.height)
            layer.scale=min(2.5,max(0.25,layer.displayScale*Double(factor)))
            let displacement=Double(i)-Double(result.count-1)/2
            let step=min(12.0,Double(target.width)*0.26/Double(max(1,result.count-1)))
            layer.at=LayerPoint(x:Double(target.midX)/340+displacement*step/340,
                                y:Double(target.midY)/340+displacement*step*0.72/340)
            result[i]=layer
        }
        // Shrink around the composition center only if rotated bounds exceed
        // the safe rectangle; fail rather than clip or silently drop a photo.
        for attempt in 0...20 {
            let factor=1-Double(attempt)*0.0375
            let fitted=result.map { original -> PersonalLayer in
                var item=original
                item.scale=max(0.25,original.displayScale*factor)
                item.at=LayerPoint(x:Double(target.midX)/340+(original.at.x-Double(target.midX)/340)*factor,
                                   y:Double(target.midY)/340+(original.at.y-Double(target.midY)/340)*factor)
                return item
            }
            if JournalRecipeGeometry.contains(target,PaperBoardGeometry.occupied(fitted)) {return fitted}
        }
        throw PersonalStorageError.paperOverflow
    }

    /// Lay out only the incoming batch; never rewrite existing coordinates.
    func arrangedBatch(_ incoming: [PersonalLayer], columns: Int) throws -> [PersonalLayer] {
        guard !incoming.isEmpty else { return [] }
        if fixedBounds != nil {
            // Insert into available space without moving existing objects.
            // Fit only incoming objects, keeping their relative scale and
            // every existing placement. Reject atomically if no legal fit.
            let minimum = incoming.map { 0.25 / $0.displayScale }.max() ?? 1
            guard minimum <= 1 else { throw PersonalStorageError.paperOverflow }
            for step in 0...20 {
                let factor = 1 - (1 - minimum) * Double(step) / 20
                var occupied = self
                var result: [PersonalLayer] = []
                for original in incoming {
                    var layer = original
                    if step != 0 { layer.scale = max(0.25, original.displayScale * factor) }
                    guard let point = occupied.fixedFreePosition(for: layer, near: .center) else { break }
                    layer.at = point
                    result.append(layer)
                    occupied.items.append(layer)
                }
                if result.count == incoming.count { return result }
            }
            throw PersonalStorageError.paperOverflow
        }
        if incoming.count == 1 {
            var item = incoming[0]
            if item.isPhoto { item.at = nextPosition(size: item.logicalSize(), topIfEmpty: true) }
            else { item.at = freePosition(for: item) }
            return [item]
        }
        var fitted = incoming
        let cell = Double(JournalBatchLayout.cellWidth(columns: columns))
        for index in fitted.indices {
            let item = fitted[index]
            let width = Double(item.logicalSize().width)
            if width > cell { fitted[index].scale = item.displayScale * cell / width }
        }
        let sizes = fitted.map { $0.rotatedSize($0.logicalSize()) }
        let bounds = JournalBatchLayout.frames(sizes: sizes, columns: columns, after: CGFloat(bottom))
        guard bounds.count == fitted.count else { throw PersonalStorageError.invalid }
        for index in fitted.indices {
            let frame = bounds[index]
            let x = Double(frame.midX / 340), y = Double(frame.midY / 340)
            guard PaperBoardGeometry.limit.contains(x), PaperBoardGeometry.limit.contains(y),
                  frame.maxY <= 340_000 else { throw PersonalStorageError.invalid }
            fitted[index].at = LayerPoint(x: x, y: y)
        }
        return fitted
    }

    func independentFixedPosition(for layer:PersonalLayer,near:LayerPoint)->LayerPoint? {
        guard let board=fixedBounds else{return near}
        guard near.x.isFinite,near.y.isFinite else{return nil}
        if layer.supportsAuthoredMediaOverflow {
            let envelope=board.insetBy(dx:-2*board.width,dy:-2*board.height)
            let x=PaperBoardGeometry.clamp(Double(min(envelope.maxX,max(envelope.minX,near.x*340))/340))
            let y=PaperBoardGeometry.clamp(Double(min(envelope.maxY,max(envelope.minY,near.y*340))/340))
            return LayerPoint(x:x,y:y)
        }
        guard layer.permitsIndependentPaperClipping else{return clampedFixedPosition(for:layer,near:near)}
        return LayerPoint(x:min(board.maxX,max(board.minX,near.x*340))/340,y:min(board.maxY,max(board.minY,near.y*340))/340)
    }

    func clampedFixedPosition(for layer:PersonalLayer,near:LayerPoint)->LayerPoint? {
        guard let board=fixedBounds else {return near}
        if layer.permitsTextPaperClipping {
            guard near.x.isFinite,near.y.isFinite else{return nil}
            return LayerPoint(x:min(board.maxX,max(board.minX,near.x*340))/340,y:min(board.maxY,max(board.minY,near.y*340))/340)
        }
        let size=layer.rotatedSize(layer.logicalSize())
        guard size.width.isFinite,size.height.isFinite,size.width<=board.width,size.height<=board.height else {return nil}
        let x=min(board.maxX-size.width/2,max(board.minX+size.width/2,near.x*340))
        let y=min(board.maxY-size.height/2,max(board.minY+size.height/2,near.y*340))
        return LayerPoint(x:x/340,y:y/340)
    }

    func fixedFreePosition(for layer:PersonalLayer,near:LayerPoint)->LayerPoint? {
        guard let board=fixedBounds,let center=clampedFixedPosition(for:layer,near:near) else {return nil}
        let size=layer.rotatedSize(layer.logicalSize())
        let occupied=items.map {item -> CGRect in
            let s=item.rotatedSize(item.logicalSize())
            return CGRect(x:item.at.x*340-s.width/2,y:item.at.y*340-s.height/2,width:s.width,height:s.height).insetBy(dx:-5,dy:-5)
        }
        func available(_ point:LayerPoint)->Bool {
            let frame=CGRect(x:point.x*340-size.width/2,y:point.y*340-size.height/2,width:size.width,height:size.height)
            return board.insetBy(dx:-0.001,dy:-0.001).contains(frame) && !occupied.contains{$0.intersects(frame)}
        }
        if available(center) {return center}
        // Candidate edges from real occupied objects plus a bounded grid.
        // This handles narrow free gaps without changing existing positions.
        var xs=[board.minX+size.width/2,board.maxX-size.width/2,center.x*340]
        var ys=[board.minY+size.height/2,board.maxY-size.height/2,center.y*340]
        for frame in occupied {
            xs += [frame.minX-size.width/2-1,frame.maxX+size.width/2+1]
            ys += [frame.minY-size.height/2-1,frame.maxY+size.height/2+1]
        }
        xs=Array(Set(xs.filter{$0>=board.minX+size.width/2 && $0<=board.maxX-size.width/2}))
        ys=Array(Set(ys.filter{$0>=board.minY+size.height/2 && $0<=board.maxY-size.height/2}))
        xs=Array(xs.sorted{abs($0-center.x*340)<abs($1-center.x*340)}.prefix(40))
        ys=Array(ys.sorted{abs($0-center.y*340)<abs($1-center.y*340)}.prefix(40))
        var best: LayerPoint?
        var bestDistance = Double.infinity
        for x in xs {
            for y in ys {
                let point = LayerPoint(x: Double(x) / 340, y: Double(y) / 340)
                let dx = point.x - center.x
                let dy = point.y - center.y
                let distance = dx * dx + dy * dy
                if distance < bestDistance, available(point) {
                    best = point
                    bestDistance = distance
                }
            }
        }
        return best
    }

    /// Only a new authored title gets a placement decision. Existing text
    /// edits never call this method. Prefer a clear center, then the closest
    /// fully visible free gap, and finally a deliberate centered overlay.
    func initialTextPlacement(_ layer:PersonalLayer)->PersonalLayer {
        guard layer.isText,layer.explicitTextLines == true,let paper=fixedBounds else{return layer}
        var next=layer
        let center=LayerPoint(x:Double(paper.midX)/340,y:Double(paper.midY)/340)
        let size=next.rotatedSize(next.logicalSize())
        let fit=min(1,min(paper.width*0.88/max(1,size.width),paper.height*0.88/max(1,size.height)))
        next.scale=max(0.25,next.displayScale*Double(fit))
        next.at=fixedFreePosition(for:next,near:center) ?? clampedFixedPosition(for:next,near:center) ?? center
        return next
    }

    func freePosition(for layer: PersonalLayer, near: LayerPoint = .center) -> LayerPoint {
        if fixedBounds != nil {
            return fixedFreePosition(for:layer,near:near) ?? clampedFixedPosition(for:layer,near:near) ?? near
        }
        let bounds = layer.rotatedSize(layer.logicalSize())
        let halfW = Double(bounds.width) / 2 + 5
        let halfH = Double(bounds.height) / 2 + 5
        let occupied = items.map { item -> CGRect in
            let size = item.rotatedSize(item.logicalSize())
            return CGRect(x: item.at.x * 340 - Double(size.width) / 2 - 5,
                          y: item.at.y * 340 - Double(size.height) / 2 - 5,
                          width: Double(size.width) + 10, height: Double(size.height) + 10)
        }
        let extent = PaperBoardGeometry.extent(items)
        let extended = near.x < 0 || near.x > 1 || near.y < 0 ||
                       extent.minX < 0 || extent.maxX > 340 || extent.minY < 0
        let minX = extended ? max(-340_000 + halfW, min(extent.minX, near.x * 340 - 340)) : halfW
        let maxX = extended ? min(340_000 - halfW, max(extent.maxX, near.x * 340 + 340)) : max(halfW, 340 - halfW)
        let minY = extended ? max(-340_000 + halfH, min(extent.minY, near.y * 340 - 340)) : halfH
        let maxY = min(340_000 - halfH, max(extent.maxY, near.y * 340 + 340))
        func available(_ x: Double, _ y: Double) -> Bool {
            guard x >= minX, x <= maxX, y >= minY, y <= maxY else { return false }
            let frame = CGRect(x: x-halfW, y: y-halfH, width: halfW*2, height: halfH*2)
            return !occupied.contains { $0.intersects(frame) }
        }
        let centerX = min(maxX, max(minX, near.x*340))
        let centerY = min(maxY, max(minY, near.y*340))
        if available(centerX, centerY) { return LayerPoint(x: centerX/340, y: centerY/340) }
        // Bounded nearest-first search independent of total board size.
        // A distant object must not produce an enormous candidate grid.
        for ring in 1...12 {
            let offset = Double(ring) * 28
            var candidates: [CGPoint] = []
            for i in -ring...ring {
                let step = Double(i) * 28
                candidates.append(CGPoint(x: centerX + step, y: centerY - offset))
                candidates.append(CGPoint(x: centerX + step, y: centerY + offset))
                if abs(i) < ring {
                    candidates.append(CGPoint(x: centerX - offset, y: centerY + step))
                    candidates.append(CGPoint(x: centerX + offset, y: centerY + step))
                }
            }
            candidates.sort { hypot($0.x-centerX, $0.y-centerY) < hypot($1.x-centerX, $1.y-centerY) }
            if let p = candidates.first(where: { available($0.x, $0.y) }) {
                return LayerPoint(x: p.x/340, y: p.y/340)
            }
        }
        let bottom = occupied.map(\.maxY).max() ?? 0
        return LayerPoint(x: PaperBoardGeometry.clamp(centerX/340),
                          y: PaperBoardGeometry.clamp((bottom + halfH + 18)/340))
    }

    static func stableID(_ input: String) -> UUID {
        let bytes = Array(SHA256.hash(data: Data(input.utf8)))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}

struct PersonalSticker: Identifiable, Codable, Equatable {
    var id: String
    let sourcePhoto: String?
    var day: String
    let created: Date
    var name: String?
    var lastUsed: Date?
    var collectionID: UUID? = nil
    var sourceFraming: StickerSourceFraming? = nil
    var dynamicSticker:JournalDynamicSticker?=nil
    var deferredMotion:JournalDeferredStickerMotion?=nil
    var receivedAppearance: WorkStickerAppearance? = nil
    var freeImportBaseEdge: Double? = nil
    var listBackdrop: StickerListBackdrop? = nil
    var artOrigin: StickerArtOrigin? = nil
    var collectionArt: CollectionArtPresentation? = nil
    var sharePreferences: StickerSharePreferences? = nil
    var originalAsset: String { artOrigin?.original ?? id }
    var displayAsset: String { collectionArt?.asset ?? id }
    var currentRecipe: StickerArtRecipe? {
        if let collectionArt { return collectionArt.recipe }
        return artOrigin?.recipe
    }
    func snapshotLayer(id: UUID = UUID(), source: String?, at: LayerPoint) -> PersonalLayer {
        var layer = PersonalLayer(id:id,sticker:displayAsset,at:at,sourcePhoto:source)
        if displayAsset != self.id { layer.collectionStickerID = self.id }
        if displayAsset != originalAsset {
            layer.artOriginal = originalAsset
            if currentRecipe?.style == .colorOnly, let recipe=currentRecipe {
                let base=artInput(for:recipe)
                if base != displayAsset {layer.artColorBase=base}
            }
        }
        if displayAsset==self.id {layer.dynamicSticker=dynamicSticker;layer.deferredMotion=deferredMotion}
        receivedAppearance?.apply(to:&layer)
        if layer.templateStickerBaseEdge == nil {layer.templateStickerBaseEdge = freeImportBaseEdge}
        return layer
    }
}

struct StickerSharePreferences: Codable, Equatable {
    var lastFormat: String? = nil
    var placements: [String: StickerSharePlacement] = [:]
    var backgrounds: [String: JournalRGB] = [:]
    static let formats = Set(["Original + Sticker", "PNG", "Card"])
    var valid: Bool {
        (lastFormat.map(Self.formats.contains) ?? true) &&
        placements.allSatisfy { Self.formats.contains($0.key) && $0.value.valid } &&
        backgrounds.allSatisfy { Self.formats.contains($0.key) && $0.value.valid }
    }
}

struct CollectionArtPresentation: Codable, Equatable {
    let asset: String
    let recipe: StickerArtRecipe?
    let version: Int
    var input: String? = nil
}

struct StickerCollection: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
}

/// A daily reference is independent of the library's asset identity and any
/// journal placement. One immutable cutout can occur on multiple days.
struct DailyStickerRecord: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let day: String
    let asset: String
    let source: String
    let recorded: Date
    var metadata: DailyPhotoMetadata
}

/// The journal instance records its exact daily origin, not a guessed
/// asset match. Snapshot the clock only; live place is authoritative so
/// a removed location cannot reappear on a subsequent composition.
struct DailyPlacementEvent: Codable, Equatable {
    let recordID:UUID
    let day:String
    let recorded:Date
    let clock:DailyPhotoMetadata
    init(_ record:DailyStickerRecord) {
        recordID=record.id;day=record.day;recorded=record.recorded
        clock=DailyPhotoMetadata(capturedAt:record.metadata.capturedAt,
            localTime:record.metadata.localTime,offset:record.metadata.offset)
    }
    var valid:Bool {
        PersonalDay.date(day) != nil && recorded.timeIntervalSinceReferenceDate.isFinite &&
        clock.valid && clock.latitude==nil && clock.longitude==nil && clock.place==nil
    }
}

enum DailyJournalGenerationError: Error { case overflow }

struct PersonalNotebook: Codable, Equatable {
    // Local disk checkpoint identity only; never part of the live document,
    // undo history, backup or export. Old manifests decode without it.
    var localCheckpointID:UUID? = nil
    var spacePalette: SpacePalette?
    var activeSpaceThemeID: String?
    var spaceThemeBaseline: SpaceThemeSnapshot?
    var savedSpaceThemes: [SpaceThemeRecord]?
    var defaultPaperColor: JournalRGB?
    var homeAppearance: HomeAppearance?
    var libraryAppearance: HomeAppearance?
    var savedAppearancePhotos: [PaperBackgroundAsset]?
    var notebookCoverAppearances: [String: NotebookCoverAppearance]?
    var appearanceAssets: [PaperBackgroundAsset] {
        [homeAppearance?.photo, libraryAppearance?.photo].compactMap { $0 } + (savedAppearancePhotos ?? []) + (notebookCoverAppearances ?? [:]).values.compactMap(\.photo) + spaceThemeAssets
    }
    var dailyStickers: [DailyStickerRecord]? = nil
    var dailyRepresentatives:[String:UUID]? = nil
    // A removed library item can still be referenced by an independent day.
    var retainedDailyStickers:[String:PersonalSticker]? = nil
    var deferredMotionCheckpoints:[JournalDeferredMotionCheckpoint]? = nil
    var paperBackgrounds:[PaperBackgroundAsset]?
    var savedLayouts:[JournalSavedLayout]?
    var savedCalendars:[JournalSavedCalendar]?
    var requiresCoffeeMotionReader:Bool {pages.values.contains(where: \.requiresCoffeeMotionReader) || (deletedPages ?? [:]).values.contains(where: \.requiresCoffeeMotionReader)}
    var requiresSystemMotionReader:Bool {pages.values.contains(where: \.requiresSystemMotionReader) || (deletedPages ?? [:]).values.contains(where: \.requiresSystemMotionReader)}
    var requiresElementMaskReader:Bool {pages.values.contains(where: \.requiresElementMaskReader) || (deletedPages ?? [:]).values.contains(where: \.requiresElementMaskReader)}
    var requiresOffPaperReader:Bool {
        pages.values.contains{!$0.offPaperMedia.isEmpty} || (deletedPages ?? [:]).values.contains{!$0.offPaperMedia.isEmpty}
    }
    var requiresEditorReader:Bool {
        !(savedLayouts ?? []).isEmpty || !(savedCalendars ?? []).isEmpty || (Array(pages.values)+Array((deletedPages ?? [:]).values)).contains(where: \.requiresEditorReader) || (Array(stickers.values)+Array((retainedDailyStickers ?? [:]).values)).contains{$0.dynamicSticker != nil || $0.deferredMotion != nil}
    }
    var requiresPaperBackgroundReader:Bool {
        !appearanceAssets.isEmpty || !(paperBackgrounds ?? []).isEmpty || (Array(pages.values)+Array((deletedPages ?? [:]).values)).contains{$0.paperBackground != nil}
    }
    var requiresCaptureReader: Bool {
        requiresPaperBackgroundReader || !(dailyStickers ?? []).isEmpty || !(dailyRepresentatives ?? [:]).isEmpty ||
        !(retainedDailyStickers ?? [:]).isEmpty ||
        stickers.values.contains { $0.collectionArt != nil || $0.sharePreferences != nil } ||
        (Array(pages.values) + Array((deletedPages ?? [:]).values)).contains { $0.paperRatio != nil || $0.paperColor != nil || $0.items.contains { $0.collectionStickerID != nil } }
    }
    var pages: [String: PersonalPage] = [:]
    var drafts: [String: String] = [:]
    var stickers: [String: PersonalSticker] = [:]
    var theme: PaperTheme = .coffee
    var draftFinishes: [String: PaperFinish]?
    var deletedPages: [String: PersonalPage]?
    var defaultFinish: PaperFinish?
    var timeTimeline: Bool?
    var stickerCollections: [StickerCollection]? = nil
    var books: [JournalBook]? = nil
    var pageNames: [String: String]? = nil
    var diaryLastPage: String? = nil
    var receivedWorkIDs: [UUID]? = nil
    var requiresArtReader:Bool {
        let records=Array(stickers.values)+Array((retainedDailyStickers ?? [:]).values)
        return records.contains { record in
            record.artOrigin?.input != nil || record.collectionArt?.input != nil ||
            (record.artOrigin.map{!$0.recipe.isLegacy} ?? false) ||
            (record.collectionArt?.recipe.map{!$0.isLegacy} ?? false)
        } || (Array(pages.values)+Array((deletedPages ?? [:]).values)).contains { page in
            page.items.contains{$0.artColorBase != nil}
        }
    }
    var requiresCompositionReader:Bool {
        (Array(pages.values)+Array((deletedPages ?? [:]).values)).contains{$0.requiresCompositionReader}
    }
    var requiresV31Reader: Bool {
        if requiresCompositionReader {return true}
        if !(books ?? []).isEmpty || !(pageNames ?? [:]).isEmpty || !(receivedWorkIDs ?? []).isEmpty || stickers.values.contains(where: { $0.receivedAppearance != nil || $0.artOrigin != nil }) { return true }
        return (Array(pages.values)+Array((deletedPages ?? [:]).values)).contains { page in
            page.items.contains { item in
                item.artOriginal != nil || item.isDecoration || item.templateCompactText == true || item.templateStickerBaseEdge != nil || item.templateStickerTrim != nil || item.fontPostScriptName != nil || item.outlinePattern != nil ||
                item.photoFrame == .vintage || item.photoFrame == .film || item.photoFrame == .tape
            }
        }
    }
}

struct PersonalBackup: Codable {
    var version = 2
    let notebook: PersonalNotebook
    let media: [String: Data]
}

enum PersonalStorageError: LocalizedError {
    case invalid, unavailable, backupTooLarge, paperOverflow
    var errorDescription: String? {
        switch self {
        case .backupTooLarge: "This notebook exceeds the 180 MB backup limit."
        case .invalid: "This file could not be read."
        case .unavailable: "The notebook could not be saved. Try again."
        case .paperOverflow: MomentL10n.text("Not enough space. Reduce the selection or use another page.")
        }
    }
}

@MainActor
final class PersonalStore: ObservableObject {
    struct Placement {
        let day: String
        let layer: PersonalLayer
        let automaticallyCollected: Bool
    }

    struct PendingPlacement: Codable, Equatable {
        let id: UUID
        let day: String
        let point: LayerPoint
        let media: String
        let original: String?
        let reuse: Bool
    }

    @Published private(set) var pendingPlacement: PendingPlacement?
    private var pendingURL: URL { root.appendingPathComponent("PendingPlacement.json") }

    private var stagingPlacement = false
    // One foreground-lifetime worker, owned by the canonical store rather
    // than an import sheet. Background/lock leaves durable requests intact.
    private var deferredMotionTask:Task<Void,Never>?
    private var deferredMotionEpoch=UUID()
    private var deferredMotionEnabled=false
    private var deferredMotionCommitAllowed=false
    private var deferredMotionBlocked=Set<String>()

    func deferredStickerJobs() -> [JournalDeferredStickerMotion] {Self.deferredStickerJobs(in:notebook)}
    private nonisolated static func deferredStickerJobs(in notebook:PersonalNotebook) -> [JournalDeferredStickerMotion] {
        var jobs:[JournalDeferredStickerMotion]=[]
        func add(_ job:JournalDeferredStickerMotion?,poster:String,source:String?) {
            guard let job,job.valid,job.matches(poster:poster,original:source),!jobs.contains(job) else{return}
            jobs.append(job)
        }
        let records=Array(notebook.stickers.values)+Array((notebook.retainedDailyStickers ?? [:]).values)
        for record in records.sorted(by:{$0.created<$1.created}) {add(record.deferredMotion,poster:record.id,source:record.sourcePhoto)}
        for page in Array(notebook.pages.values)+Array((notebook.deletedPages ?? [:]).values) {
            for layer in page.retainedItems where layer.isSticker {add(layer.deferredMotion,poster:layer.sticker,source:layer.sourcePhoto)}
        }
        return jobs
    }
    private var canPublishDeferredMotion:Bool {
        deferredMotionCommitAllowed && !historyActive && newPageDraft==nil && pendingPlacement==nil && !stagingPlacement
    }
    private var nextDeferredMotion:JournalDeferredStickerMotion? {
        let checkpoints=notebook.deferredMotionCheckpoints ?? []
        return deferredStickerJobs().first{job in
            !job.failed && !deferredMotionBlocked.contains(job.poster) && !checkpoints.contains(where:{$0.job==job})
        }
    }

    func setDeferredMotionActivity(enabled:Bool,commitAllowed:Bool) {
        deferredMotionCommitAllowed=commitAllowed
        if !enabled {
            deferredMotionEnabled=false;deferredMotionEpoch=UUID()
            deferredMotionTask?.cancel();deferredMotionTask=nil
            deferredMotionBlocked.removeAll()
            return
        }
        deferredMotionEnabled=true
        scheduleDeferredMotion()
    }

    private func scheduleDeferredMotion() {
        guard deferredMotionEnabled,deferredMotionTask==nil,openingError==nil,pendingPlacement==nil,!stagingPlacement,
              nextDeferredMotion != nil || (canPublishDeferredMotion && !(notebook.deferredMotionCheckpoints ?? []).isEmpty) else{return}
        let epoch=UUID()
        deferredMotionEpoch=epoch
        deferredMotionTask=Task { @MainActor [weak self] in
            guard let self else{return}
            defer {if self.deferredMotionEpoch==epoch {self.deferredMotionTask=nil}}
            while !Task.isCancelled,self.deferredMotionEnabled,self.deferredMotionEpoch==epoch {
                if self.canPublishDeferredMotion,!(self.notebook.deferredMotionCheckpoints ?? []).isEmpty {
                    do {try self.publishDeferredCheckpoints()}
                    catch {return} // keep durable ready frames until another safe activation
                }
                guard self.pendingPlacement==nil,!self.stagingPlacement,let job=self.nextDeferredMotion else{return}
                var generated:DynamicStickerResult?
                do {
                    guard let posterURL=self.thumbnailURL(job.poster),let sourceURL=self.thumbnailURL(job.original),
                          let movieURL=self.thumbnailURL(job.sourceMovie) else{throw PersonalStorageError.invalid}
                    let reader=Task.detached(priority:.utility) {
                        try Task.checkCancellation()
                        let poster=try Data(contentsOf:posterURL,options:.mappedIfSafe)
                        let original=try Data(contentsOf:sourceURL,options:.mappedIfSafe)
                        let movie=try Data(contentsOf:movieURL,options:.mappedIfSafe)
                        guard Self.digest(poster)==job.poster,Self.digest(original)==job.original,Self.digest(movie)==job.sourceMovie,
                              PaperBackgroundAsset.validMovie(movie) else{throw PersonalStorageError.invalid}
                        return (poster,original,movie)
                    }
                    let (poster,original,movie)=try await withTaskCancellationHandler(operation:{try await reader.value},onCancel:{reader.cancel()})
                    try Task.checkCancellation()
                    generated=try await DynamicStickerSession.generateDeferred(job,poster:poster,original:original,movie:movie)
                } catch {
                    if Task.isCancelled || self.deferredMotionEpoch != epoch {return}
                }
                // Persist completed frames immediately, even while editing,
                // without touching the page baseline. Continue the next job.
                // Publish the checkpoints at the next safe interaction boundary.
                guard !Task.isCancelled,self.deferredMotionEpoch==epoch,self.deferredMotionEnabled else{return}
                guard self.deferredStickerJobs().contains(job) else{continue}
                // A live placement has its own durable transaction. Do not misclassify
                // its temporary ownership as disk failure or permanently block this job.
                guard self.pendingPlacement==nil,!self.stagingPlacement else{return}
                do {
                    try self.checkpointDeferredMotion(job,result:generated)
                } catch {
                    // Disk failure keeps the exact durable request intact,
                    // stops hot retries and permits retry on next activation.
                    self.deferredMotionBlocked.insert(job.poster)
                }
                await Task.yield()
            }
        }
    }

    private enum DeferredMotionAction {case fail,retry,keepStill,complete(JournalDynamicSticker)}
    private static func applyDeferredMotion(_ job:JournalDeferredStickerMotion,action:DeferredMotionAction,to value:inout PersonalNotebook) {
        func same(_ candidate:JournalDeferredStickerMotion?) -> Bool {
            guard var candidate else{return false}
            var expected=job
            candidate.failed=false;expected.failed=false
            return candidate==expected
        }
        func update(_ pending:inout JournalDeferredStickerMotion?,_ motion:inout JournalDynamicSticker?,matches:Bool) {
            guard same(pending) else{return}
            switch action {
            case .fail: pending?.failed=true
            case .retry: pending?.failed=false
            case .keepStill: pending=nil
            case .complete(let sequence):
                if matches,motion==nil {motion=sequence}
                pending=nil
            }
        }
        func sticker(_ record:inout PersonalSticker) {
            let matches=job.matches(poster:record.id,original:record.sourcePhoto)
            var pending=record.deferredMotion,motion=record.dynamicSticker
            update(&pending,&motion,matches:matches)
            record.deferredMotion=pending;record.dynamicSticker=motion
        }
        func layer(_ item:inout PersonalLayer) {
            let matches=item.isSticker && job.matches(poster:item.sticker,original:item.sourcePhoto)
            var pending=item.deferredMotion,motion=item.dynamicSticker
            update(&pending,&motion,matches:matches)
            item.deferredMotion=pending;item.dynamicSticker=motion
        }
        for key in Array(value.stickers.keys) {if var record=value.stickers[key] {sticker(&record);value.stickers[key]=record}}
        for key in Array((value.retainedDailyStickers ?? [:]).keys) {
            if var record=value.retainedDailyStickers?[key] {sticker(&record);value.retainedDailyStickers?[key]=record}
        }
        func page(_ page:inout PersonalPage) {
            for index in page.items.indices {layer(&page.items[index])}
            for index in page.offPaperMedia.indices {layer(&page.offPaperMedia[index])}
        }
        for key in Array(value.pages.keys) {if var item=value.pages[key] {page(&item);value.pages[key]=item}}
        for key in Array((value.deletedPages ?? [:]).keys) {
            if var item=value.deletedPages?[key] {page(&item);value.deletedPages?[key]=item}
        }
    }

    private func changeDeferredMotion(_ job:JournalDeferredStickerMotion,action:DeferredMotionAction)throws {
        try write(record:false) {value in
            Self.applyDeferredMotion(job,action:action,to:&value)
            value.deferredMotionCheckpoints?.removeAll{$0.job==job}
            if value.deferredMotionCheckpoints?.isEmpty==true {value.deferredMotionCheckpoints=nil}
            try Self.validateNotebook(value)
        }
    }

    func retryDeferredMotion(_ job:JournalDeferredStickerMotion)throws {
        guard !historyActive else{throw PersonalStorageError.unavailable}
        try changeDeferredMotion(job,action:.retry)
        deferredMotionBlocked.remove(job.poster);scheduleDeferredMotion()
    }

    func keepDeferredMotionStill(_ job:JournalDeferredStickerMotion)throws {
        guard !historyActive else{throw PersonalStorageError.unavailable}
        try changeDeferredMotion(job,action:.keepStill)
        deferredMotionEpoch=UUID();deferredMotionTask?.cancel();deferredMotionTask=nil;scheduleDeferredMotion()
    }

    private func checkpointDeferredMotion(_ job:JournalDeferredStickerMotion,result:DynamicStickerResult?)throws {
        guard deferredStickerJobs().contains(job) else{return}
        guard pendingPlacement==nil,!stagingPlacement else{throw PersonalStorageError.unavailable}
        let sequence:JournalDynamicSticker?
        var stills:[String:Data]=[:]
        if let result {
            guard result.deferred==nil,(2...36).contains(result.frames.count),let first=result.frames.first,
                  Self.digest(first)==job.poster,Self.digest(result.still)==job.original,Self.digest(result.movie)==job.sourceMovie,
                  result.frames.reduce(0,{$0+$1.count})<=24_000_000 else{throw PersonalStorageError.invalid}
            let keys=result.frames.map{frame in let key=Self.digest(frame);stills[key]=frame;return key}
            let motion=JournalDynamicSticker(frames:keys,fps:result.fps,sourceMovie:job.sourceMovie)
            guard motion.valid else{throw PersonalStorageError.invalid}
            sequence=motion
        } else {sequence=nil}
        let checkpoint=JournalDeferredMotionCheckpoint(job:job,sequence:sequence)
        func insert(_ value:inout PersonalNotebook) {
            guard Self.deferredStickerJobs(in:value).contains(job) else{return}
            var checkpoints=value.deferredMotionCheckpoints ?? []
            checkpoints.removeAll{$0.job==job};checkpoints.append(checkpoint)
            value.deferredMotionCheckpoints=checkpoints
        }
        try withDurableMediaFiles(stills:stills,movies:[:],recoverableImport:true) {
            try write(record:false) {value in
                insert(&value)
                try Self.validateNotebook(value)
            }
        }
        // Undo/redo must not undo background generation. Merge only snapshots
        // which already contain the user's confirmed request.
        for index in undoHistory.indices {insert(&undoHistory[index])}
        for index in redoHistory.indices {insert(&redoHistory[index])}
    }

    private func publishDeferredCheckpoints() throws {
        guard canPublishDeferredMotion else{return}
        try write(record:false) {value in
            for checkpoint in value.deferredMotionCheckpoints ?? [] {
                Self.applyDeferredMotion(checkpoint.job,action:checkpoint.sequence.map(DeferredMotionAction.complete) ?? .fail,to:&value)
            }
            value.deferredMotionCheckpoints=nil
            try Self.validateNotebook(value)
        }
    }

    // All matching placements retain their ID, poster and authored geometry.
    func completeDeferredMotion(_ job:JournalDeferredStickerMotion,result:DynamicStickerResult)throws {
        guard !historyActive,deferredStickerJobs().contains(job),result.deferred==nil,
              (2...36).contains(result.frames.count),let first=result.frames.first,Self.digest(first)==job.poster,
              Self.digest(result.still)==job.original,Self.digest(result.movie)==job.sourceMovie,
              result.frames.reduce(0,{$0+$1.count})<=24_000_000 else{throw PersonalStorageError.invalid}
        var stills:[String:Data]=[:]
        let keys=result.frames.map{frame in let key=Self.digest(frame);stills[key]=frame;return key}
        let sequence=JournalDynamicSticker(frames:keys,fps:result.fps,sourceMovie:job.sourceMovie)
        guard let reference=Self.previewCGImage(first),result.frames.allSatisfy({frame in
            guard let image=Self.previewCGImage(frame) else{return false}
            return image.width==reference.width && image.height==reference.height
        }),sequence.valid else{throw PersonalStorageError.invalid}
        try withDurableMediaFiles(stills:stills,movies:[:],recoverableImport:true) {
            try changeDeferredMotion(job,action:.complete(sequence))
        }
    }

    /// Heavy encoding, hashing and immutable media writes are off-main.
    /// The manifest and pending sidecar still have a single main-actor
    /// authority. No acknowledgement until the durable transaction commits.
    func preparePendingAsync(id: UUID, bitmap: CGImage?, original: Data?, key: String?,
                             day: String, point: LayerPoint) async throws -> PendingPlacement {
        if let pendingPlacement {
            guard pendingPlacement.id == id else { throw PersonalStorageError.invalid }
            return pendingPlacement
        }
        guard !stagingPlacement, openingError == nil, canOpen(day),
              point.x.isFinite, point.y.isFinite, PaperBoardGeometry.limit.contains(point.x),
              PaperBoardGeometry.limit.contains(point.y) else { throw PersonalStorageError.invalid }
        if key != nil { return try preparePending(id: id, data: nil, original: nil, key: key, day: day, point: point) }
        guard let bitmap else { throw PersonalStorageError.invalid }
        stagingPlacement = true
        defer { stagingPlacement = false; scheduleDeferredMotion() }
        let directory = mediaDirectory
        let staged = try await Task.detached(priority: .userInitiated) {
            let span = JournalTrace.begin("StagePlacementMedia")
            defer { JournalTrace.end(span) }
            let encoded = NSMutableData()
            guard let encoder = CGImageDestinationCreateWithData(encoded as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
                throw PersonalStorageError.invalid
            }
            CGImageDestinationAddImage(encoder, bitmap, nil)
            guard CGImageDestinationFinalize(encoder) else { throw PersonalStorageError.invalid }
            let media = try Self.stageImmutable(encoded as Data, in: directory)
            let source = try original.map { try Self.stageImmutable($0, in: directory) }
            return (media, source)
        }.value
        try Task.checkCancellation()
        guard pendingPlacement == nil, canOpen(day) else { throw PersonalStorageError.unavailable }
        return try recordPending(PendingPlacement(id: id, day: day, point: point, media: staged.0,
                                                  original: staged.1, reuse: false))
    }

    nonisolated private static func stageImmutable(_ data: Data, in directory: URL) throws -> String {
        guard !data.isEmpty, data.count <= 40_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0 else { throw PersonalStorageError.invalid }
        let key = digest(data)
        let url = directory.appendingPathComponent(key)
        try writeImmutableBytes(data,to:url)
        return key
    }

    /// A content-addressed filename is not evidence that its bytes are intact.
    /// Never overwrite a corrupt destination or follow a symbolic link.
    nonisolated private static func writeImmutableBytes(_ data:Data,to url:URL) throws {
        let fm=FileManager.default
        if (try? fm.destinationOfSymbolicLink(atPath:url.path)) != nil {
            throw PersonalStorageError.invalid
        }
        if fm.fileExists(atPath:url.path) {
            let values=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard values.isRegularFile==true,values.isSymbolicLink != true,
                  values.fileSize==data.count,
                  try Data(contentsOf:url,options:.mappedIfSafe)==data else{throw PersonalStorageError.invalid}
        } else {
            try data.write(to:url,options:.atomic)
        }
    }

    private func verifyPlacementImage(_ key:String)throws {
        guard WorkPackageCodec.validDigest(key) else{throw PersonalStorageError.invalid}
        let url=mediaDirectory.appendingPathComponent(key)
        let values=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard values.isRegularFile==true,values.isSymbolicLink != true,
              let size=values.fileSize,(1...40_000_000).contains(size) else{throw PersonalStorageError.invalid}
        let data=try Data(contentsOf:url,options:.mappedIfSafe)
        guard data.count==size,Self.digest(data)==key,
              let image=CGImageSourceCreateWithData(data as CFData,nil),
              CGImageSourceGetCount(image)>0 else{throw PersonalStorageError.invalid}
    }

    private func recordPending(_ value: PendingPlacement) throws -> PendingPlacement {
        try verifyPlacementImage(value.media)
        if let original=value.original {try verifyPlacementImage(original)}
        try JSONEncoder().encode(value).write(to: pendingURL, options: .atomic)
        pendingPlacement = value
        return value
    }

    func preparePending(id: UUID, data: Data?, original: Data?, key: String?, day: String, point: LayerPoint) throws -> PendingPlacement {
        if let pendingPlacement {
            guard pendingPlacement.id == id else { throw PersonalStorageError.invalid }
            return pendingPlacement
        }
        guard !stagingPlacement, canOpen(day), point.x.isFinite, point.y.isFinite,
              PaperBoardGeometry.limit.contains(point.x), PaperBoardGeometry.limit.contains(point.y) else { throw PersonalStorageError.invalid }
        let media: String
        let source: String?
        if let key {
            guard let sticker = notebook.stickers[key], bytes(key) != nil else { throw PersonalStorageError.invalid }
            media = key; source = sticker.sourcePhoto
        } else {
            guard let data else { throw PersonalStorageError.invalid }
            media = try stage(data)
            source = try original.map(stage)
        }
        return try recordPending(PendingPlacement(id: id, day: day, point: point, media: media,
                                                   original: source, reuse: key != nil))
    }

    func commitPending(_ value: PendingPlacement) throws -> Placement {
        guard pendingPlacement == value, canOpen(value.day) else { throw PersonalStorageError.invalid }
        try verifyPlacementImage(value.media)
        if let original=value.original {try verifyPlacementImage(original)}
        let result: Placement
        if let existing = page(value.day).layers.first(where: { $0.id == value.id }) {
            guard (existing.collectionStickerID ?? existing.sticker) == value.media else { throw PersonalStorageError.invalid }
            result = Placement(day: value.day, layer: existing, automaticallyCollected: false)
        } else {
            if value.reuse && notebook.stickers[value.media] == nil { throw PersonalStorageError.invalid }
            result = try insert(value.media, source: value.original, day: value.day, at: value.point, id: value.id)
        }
        // A completed manifest is authoritative even if removal of the
        // sidecar is interrupted. Reload recognizes the committed ID.
        try? FileManager.default.removeItem(at: pendingURL)
        pendingPlacement = nil
        scheduleDeferredMotion()
        return result
    }

    func discardPending() throws {
        if FileManager.default.fileExists(atPath: pendingURL.path) { try FileManager.default.removeItem(at: pendingURL) }
        pendingPlacement = nil
        scheduleDeferredMotion()
    }

    private func loadPending() {
        guard let data = try? Data(contentsOf: pendingURL),
              let value = try? JSONDecoder().decode(PendingPlacement.self, from: data) else { return }
        if page(value.day).layers.contains(where: { $0.id == value.id && ($0.collectionStickerID ?? $0.sticker) == value.media }) {
            try? FileManager.default.removeItem(at: pendingURL)
            pendingPlacement = nil
        } else { pendingPlacement = value }
    }

    // Canonical value, not a second document. A durable navigation anchor
    // does not affect content, so it must not invalidate every store observer.
    // Content mutations retain the existing will-change notification contract.
    private var suppressNotebookPublication=false
    private(set) var notebook = PersonalNotebook() {
        willSet {
            if !suppressNotebookPublication {objectWillChange.send()}
        }
    }
    private(set) var manifestRevision:UInt64=0
    // Navigation anchor persistence is not a visual document revision.
    private(set) var contentRevision:UInt64=0
    private(set) var previewCacheEpoch:UInt64=0
    private var diskCheckpointID:UUID?
    private var diskCheckpointStamp:JournalCheckpointStamp?
    private var pageJournal:JournalPageEditLog?
    private var pageJournalBytes:Data?
    private var checkpointTask:Task<Void,Never>?
    private var checkpointToken:UUID?
    private var pageJournalURL:URL {root.appendingPathComponent("NotebookPageEdits.json")}
    private var pageIndexRevision:UInt64?
    private var pageKeyCache:[NotebookRef:[String]]=[:]
    private var fullscreenBookCache:[NotebookRef:Bool]=[:]
    private var visibleDayCache:[String]?
    private var dailyIndexRevision: UInt64?
    private var dailyIndex: [String: [DailyStickerRecord]] = [:]
    private var dailyRibbonIndex:[String:[DailyStickerRecord]]=[:]
    private var dailyDateIndex: [String] = []
    private var dailyFirstByAsset: [String: DailyStickerRecord] = [:]
    private var movieIndexRevision:UInt64?
    private var movieIndex:Set<String>=[]
    @Published private(set) var openingError: String?
    private var hasTextMaskRecoveryNotice = false
    @Published private(set) var canUndoEdit = false
    @Published private(set) var canRedoEdit = false
    private(set) var historyActive = false
    private var undoHistory: [PersonalNotebook] = []
    private var redoHistory: [PersonalNotebook] = []
    private var lastDraftDay: String?

    func beginHistory() {
        guard !historyActive else { return }
        historyActive = true
        clearHistory()
    }

    func endHistory() {
        historyActive = false
        clearHistory()
        scheduleDeferredMotion()
    }

    private func clearHistory() {
        undoHistory.removeAll(); redoHistory.removeAll()
        lastDraftDay = nil
        publishHistory()
    }

    private func publishHistory() {
        let undo = !undoHistory.isEmpty, redo = !redoHistory.isEmpty
        if canUndoEdit != undo { canUndoEdit = undo }
        if canRedoEdit != redo { canRedoEdit = redo }
    }

    func closeDraftGroup() { lastDraftDay = nil }

    /// The checkpoint belongs to one target and page. Normal editing keeps
    /// using the existing global undo stack; only explicit discard rolls it back.
    struct TextSessionCheckpoint {
        let day:String
        let id:UUID
        fileprivate let affectedIDs:Set<UUID>
        fileprivate let before:PersonalNotebook
        fileprivate let undo:[PersonalNotebook]
        fileprivate let redo:[PersonalNotebook]

        /// Copy inside the specialist stays in the same cancellable session.
        /// The new object becomes the active target, but the original
        /// baseline and all created identities remain part of the transaction.
        func followingDuplicate(_ copy:UUID)->Self {
            Self(day:day,id:copy,affectedIDs:affectedIDs.union([copy]),before:before,undo:undo,redo:redo)
        }

        func withPresentTarget(in page:PersonalPage)->Self? {
            guard let active=page.items.last(where:{affectedIDs.contains($0.id) && $0.isText && $0.locked != true}) else{return nil}
            return Self(day:day,id:active.id,affectedIDs:affectedIDs,before:before,undo:undo,redo:redo)
        }
    }

    func textSessionCheckpoint(_ id:UUID,day:String)->TextSessionCheckpoint {
        TextSessionCheckpoint(day:day,id:id,affectedIDs:[id],before:notebook,undo:undoHistory,redo:redoHistory)
    }

    func discardTextSession(_ checkpoint:TextSessionCheckpoint,expected:PersonalLayer,allowSticker:Bool=false,allowArtwork:Bool=false)throws {
        let day=checkpoint.day,id=checkpoint.id,affected=checkpoint.affectedIDs
        guard expected.id==id,(expected.isText || ((allowSticker && expected.isSticker || allowArtwork && expected.supportsEraser) && affected.count==1)),expected.locked != true,affected.contains(id),
              displayPage(day).items.first(where:{$0.id==id})==expected else{throw PersonalStorageError.invalid}
        let initial=Self.openPage(day,in:checkpoint.before)
        var beforePage=initial
        var currentPage=Self.openPage(day,in:notebook)
        beforePage.items.removeAll{affected.contains($0.id)}
        currentPage.items.removeAll{affected.contains($0.id)}

        // Restore the original history only if nothing outside the session
        // changed. Otherwise restore just the participating text objects in
        // one atomic command, preserving unrelated media, edits and history.
        var normalized=notebook
        normalized.pages[day]=checkpoint.before.pages[day]
        normalized.drafts[day]=checkpoint.before.drafts[day]
        normalized.draftFinishes?[day]=checkpoint.before.draftFinishes?[day]
        if case .notebook(let bookID,_)?=PageRef(key:day),
           let index=normalized.books?.firstIndex(where:{$0.id==bookID}),
           let old=checkpoint.before.books?.first(where:{$0.id==bookID}) {
            normalized.books?[index].updated=old.updated
        }
        if beforePage==currentPage && normalized==checkpoint.before {
            if notebook != checkpoint.before {try persist(checkpoint.before)}
            notebook=checkpoint.before
            if historyActive {
                undoHistory=checkpoint.undo
                redoHistory=checkpoint.redo
            }
            lastDraftDay=nil;manifestRevision &+= 1;contentRevision &+= 1;publishHistory()
        } else {
            try write {value in
                var page=Self.openPage(day,in:value)
                guard page.items.first(where:{$0.id==id})==expected,
                      page.items.filter({affected.contains($0.id)}).allSatisfy({$0.isText || ((allowSticker && $0.isSticker || allowArtwork && $0.supportsEraser) && $0.id==id)}) else{throw PersonalStorageError.invalid}
                page.items.removeAll{affected.contains($0.id)}
                for (index,original) in initial.items.enumerated() where affected.contains(original.id) {
                    page.items.insert(original,at:min(index,page.items.count))
                }
                try Self.save(page,day:day,in:&value)
            }
        }
    }

    func undoEdit() throws {
        guard historyActive, var previous = undoHistory.last else { return }
        if let assets=notebook.paperBackgrounds {previous.paperBackgrounds=assets}
        previous.savedLayouts=notebook.savedLayouts
        previous.savedCalendars=notebook.savedCalendars
        previous.homeAppearance=notebook.homeAppearance
        previous.libraryAppearance=notebook.libraryAppearance
        previous.savedAppearancePhotos=notebook.savedAppearancePhotos
        previous.spacePalette=notebook.spacePalette
        previous.activeSpaceThemeID=notebook.activeSpaceThemeID
        previous.spaceThemeBaseline=notebook.spaceThemeBaseline
        previous.savedSpaceThemes=notebook.savedSpaceThemes
        previous.defaultPaperColor=notebook.defaultPaperColor
        previous.defaultFinish=notebook.defaultFinish
        previous.notebookCoverAppearances=notebook.notebookCoverAppearances?.filter { key, _ in
            key == NotebookRef.diary.id || previous.books?.contains(where: { NotebookRef.custom($0.id).id == key }) == true
        }
        let current = notebook
        try persist(previous)
        undoHistory.removeLast()
        redoHistory.append(current)
        lastDraftDay = nil
        notebook = previous
        manifestRevision &+= 1;contentRevision &+= 1
        publishHistory()
    }

    func redoEdit() throws {
        guard historyActive, var next = redoHistory.last else { return }
        if let assets=notebook.paperBackgrounds {next.paperBackgrounds=assets}
        next.savedLayouts=notebook.savedLayouts
        next.savedCalendars=notebook.savedCalendars
        next.homeAppearance=notebook.homeAppearance
        next.libraryAppearance=notebook.libraryAppearance
        next.savedAppearancePhotos=notebook.savedAppearancePhotos
        next.spacePalette=notebook.spacePalette
        next.activeSpaceThemeID=notebook.activeSpaceThemeID
        next.spaceThemeBaseline=notebook.spaceThemeBaseline
        next.savedSpaceThemes=notebook.savedSpaceThemes
        next.defaultPaperColor=notebook.defaultPaperColor
        next.defaultFinish=notebook.defaultFinish
        next.notebookCoverAppearances=notebook.notebookCoverAppearances?.filter { key, _ in
            key == NotebookRef.diary.id || next.books?.contains(where: { NotebookRef.custom($0.id).id == key }) == true
        }
        let current = notebook
        try persist(next)
        redoHistory.removeLast()
        undoHistory.append(current)
        lastDraftDay = nil
        notebook = next
        manifestRevision &+= 1;contentRevision &+= 1
        publishHistory()
        scheduleDeferredMotion()
    }
    let root: URL
    private static let backupLimit = 180_000_000
    private let cache = NSCache<NSString, UIImage>()
    private let thumbnailLoader = JournalThumbnailLoader()

    func thumbnailURL(_ key: String) -> URL? {
        guard key.count == 64, key.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        return mediaDirectory.appendingPathComponent(key)
    }

    // Picker pixels are for the same content-addressed original and may
    // appear only after successful durable publication. Do not hash again.
    func primeCommittedImportPreview(_ image:CGImage,key:String) {
        guard max(image.width,image.height)<=JournalPreviewTier.small.rawValue,
              let url=thumbnailURL(key),FileManager.default.fileExists(atPath:url.path),
              thumbnailLoader.cached(url,tier:.small)==nil else{return}
        thumbnailLoader.prime(UIImage(cgImage:image),at:url,tier:.small)
    }

    func cachedThumbnail(_ key: String, tier: JournalPreviewTier) -> UIImage? {
        guard let url = thumbnailURL(key) else { return nil }
        return thumbnailLoader.cached(url, tier: tier)
    }

    func thumbnail(_ key: String, tier: JournalPreviewTier, prefetch: Bool = false) async -> UIImage? {
        guard let url = thumbnailURL(key) else { return nil }
        return await thumbnailLoader.image(url, tier: tier, prefetch: prefetch)
    }
    private var templateAlphaCache: [String:KitStickerVisibleGeometry] = [:]
    private var manifest: URL { root.appendingPathComponent("Notebook.json") }
    private var mediaDirectory: URL { root.appendingPathComponent("Media", isDirectory: true) }
    private var importRecoveryURL:URL {root.appendingPathComponent("PendingImportedMedia.json")}

    init(root: URL) {
        self.root = root
        cache.countLimit = 36
        cache.totalCostLimit = 48 * 1024 * 1024
        reload()
    }

    func reload() {
        deferredMotionEpoch=UUID();deferredMotionTask?.cancel();deferredMotionTask=nil;deferredMotionBlocked.removeAll()
        cancelCheckpoint()
        do {
            try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: manifest.path) {
                let data = try Data(contentsOf: manifest)
                var decoded = try openLocalNotebook(data)
                let checkpoint=decoded.localCheckpointID
                decoded.localCheckpointID=nil
                let recovered=try JournalPageEditLog.read(at:pageJournalURL,checkpoint:checkpoint)
                if let recovered {
                    try recovered.apply(to:&decoded)
                    try Self.validateNotebook(decoded)
                }
                notebook = hydrateLegacyPhotoGeometry(decoded)
                diskCheckpointID=checkpoint
                diskCheckpointStamp=try JournalCheckpointStamp.read(manifest)
                pageJournal=recovered
                pageJournalBytes=try recovered.map{_ in try Data(contentsOf:pageJournalURL)}
            } else if FileManager.default.fileExists(atPath:pageJournalURL.path) {
                // Never silently open an empty notebook over recovered edits.
                throw PersonalStorageError.invalid
            }
            manifestRevision &+= 1;contentRevision &+= 1
            openingError = nil
            loadPending()
            // Never sweep the whole library. Only files named by a prior
            // interrupted import are eligible; a committed manifest wins.
            try? recoverInterruptedImportedMedia()
            if pageJournal != nil {scheduleCheckpoint()}
            scheduleDeferredMotion()
        } catch {
            openingError = "The notebook could not be opened."
        }
    }

    private func openLocalNotebook(_ data: Data) throws -> PersonalNotebook {
        let decoder = JSONDecoder()
        do {
            let value = try decoder.decode(PersonalNotebook.self, from: data)
            if value.requiresEditorReader || value.requiresArtReader || value.requiresCompositionReader ||
                value.requiresCaptureReader || value.dailyStickers != nil || value.dailyRepresentatives != nil ||
                value.retainedDailyStickers != nil || value.books != nil ||
                value.homeAppearance != nil || value.libraryAppearance != nil || value.savedAppearancePhotos != nil || value.notebookCoverAppearances != nil ||
                value.spacePalette != nil || value.activeSpaceThemeID != nil || value.spaceThemeBaseline != nil || value.savedSpaceThemes != nil || value.defaultPaperColor != nil ||
                (Array(value.pages.values) + Array((value.deletedPages ?? [:]).values))
                    .contains(where: { $0.items.contains { $0.decoration?.isKitArtwork == true } }) {
                try Self.validateNotebook(value)
            }
            return value
        } catch {
            // Recover only invalid text mask fields from our local manifest.
            // Imports and backups continue to use the strict validator.
            guard let recovered = try Self.recoverLocalTextMasks(data, decoder: decoder) else { throw error }
            let original = root.appendingPathComponent("Notebook-mask-recovery-" + Self.digest(data) + ".json")
            if !FileManager.default.fileExists(atPath: original.path) {
                try data.write(to: original, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
            hasTextMaskRecoveryNotice = true
            return recovered
        }
    }

    private static func recoverLocalTextMasks(_ data: Data, decoder: JSONDecoder) throws -> PersonalNotebook? {
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var recovered = false
        func sanitize(_ item:inout [String:Any]) {
            for field in ["textMask","stickerMask","elementMask"] {
                guard let rawMask=item[field],!(rawMask is NSNull) else{continue}
                let kind=item["kind"] as? String
                let compatible:Bool
                switch field {
                case "textMask": compatible = kind == PaperObjectKind.text.rawValue
                case "stickerMask": compatible = kind == nil || kind == PaperObjectKind.sticker.rawValue
                default: compatible = (kind == PaperObjectKind.photo.rawValue && (item["emptyPhotoFrame"] as? Bool) != true) || (kind == PaperObjectKind.decoration.rawValue && item["decoration"] != nil)
                }
                if compatible,let array=rawMask as? [Any],
                   let encoded=try? JSONSerialization.data(withJSONObject:array),
                   let strokes=try? decoder.decode([JournalTextMaskStroke].self,from:encoded),
                   JournalTextMaskStroke.validHistory(strokes) {continue}
                item.removeValue(forKey:field)
                recovered=true
            }
        }
        // UUID-keyed dictionaries encode as alternating key/value arrays;
        // accept object form as well without touching any unrelated fields.
        func sanitizeOverride(_ raw:Any)->Any {
            guard var override=raw as? [String:Any],var style=override["style"] as? [String:Any] else{return raw}
            sanitize(&style);override["style"]=style
            return override
        }
        for key in ["pages", "deletedPages"] {
            guard var pages = root[key] as? [String: [String: Any]] else { continue }
            for day in Array(pages.keys) {
                guard var page = pages[day] else { continue }
                for collection in ["items", "layers", "offPaperMedia"] {
                    guard var items = page[collection] as? [[String: Any]] else { continue }
                    for index in items.indices {sanitize(&items[index])}
                    page[collection] = items
                }
                if var studio=page["studio"] as? [String:Any] {
                    if var fixed=studio["fixed"] as? [[String:Any]] {
                        for index in fixed.indices {sanitize(&fixed[index])}
                        studio["fixed"]=fixed
                    }
                    if var overrides=studio["foregroundOverrides"] as? [String:Any] {
                        for key in Array(overrides.keys) {if let value=overrides[key] {overrides[key]=sanitizeOverride(value)}}
                        studio["foregroundOverrides"]=overrides
                    } else if var overrides=studio["foregroundOverrides"] as? [Any] {
                        for index in stride(from:1,to:overrides.count,by:2) {overrides[index]=sanitizeOverride(overrides[index])}
                        studio["foregroundOverrides"]=overrides
                    }
                    page["studio"]=studio
                }
                pages[day] = page
            }
            root[key] = pages
        }
        guard recovered else { return nil }
        let value = try decoder.decode(PersonalNotebook.self, from: JSONSerialization.data(withJSONObject: root))
        try validateNotebook(value)
        return value
    }

    func consumeTextMaskRecoveryNotice() -> Bool {
        let needsNotice = hasTextMaskRecoveryNotice
        hasTextMaskRecoveryNotice = false
        return needsNotice
    }

    // MARK: Notebook identities (one existing manifest / renderer / editor)
    nonisolated static func storedKey(_ key: String, in value: PersonalNotebook) -> Bool {
        guard let ref = PageRef(key: key) else { return false }
        switch ref {
        case .daily: return true
        case .notebook(let bookID, let pageID):
            return value.books?.contains { $0.id == bookID && $0.pageOrder.contains(pageID) } == true
        }
    }

    nonisolated static func canEdit(_ key: String, in value: PersonalNotebook) -> Bool {
        guard let ref = PageRef(key: key) else { return false }
        switch ref {
        case .daily(let day): return day <= PersonalDay.today
        case .notebook(let bookID, let pageID):
            return value.pages[key] != nil && value.books?.contains {
                $0.id == bookID && !$0.archived && $0.pageOrder.contains(pageID)
            } == true
        }
    }

    private struct NewPageDraft {
        let key:String
        let ref:NotebookRef
        let day:String
        let newBook:JournalBook?
        let page:PersonalPage
    }
    private var newPageDraft:NewPageDraft?

    func canOpen(_ key: String) -> Bool {
        if let draft=newPageDraft,draft.key==key {return (try? seededNotebook(for:draft)) != nil}
        return Self.canEdit(key,in:notebook)
    }

    func beginCreationDraft(in ref:NotebookRef,day:String,newBook:JournalBook?=nil,
                            template:MomentTemplate?=nil, copying source:String?=nil)throws->String {
        guard (template == nil || source == nil),newPageDraft==nil,openingError==nil,PersonalDay.date(day) != nil,day<=PersonalDay.today else {
            throw PersonalStorageError.invalid
        }
        let book:JournalBook
        switch ref {
        case .diary:
            guard newBook==nil else{throw PersonalStorageError.invalid}
            book=JournalBook(id:JournalBook.diaryID,name:"Diary",finish:notebook.defaultFinish ?? .fine,paperRatio:bookPaperRatio(.diary))
        case .custom(let id):
            guard let existing=newBook ?? books.first(where:{$0.id==id}),existing.id==id else{throw PersonalStorageError.invalid}
            book=existing
        }
        let key=PageRef.notebook(bookID:book.id,pageID:UUID()).key
        var page=PersonalPage(finish:book.finish)
        if template==nil {Self.applyCreationColor(&page,in:notebook)}
        page.paperRatio=book.fixedPaperRatio
        if let template {page=try studioProposal(template,source:page)}
        if let source {
            guard canOpen(source), bookRef(source) == ref else { throw PersonalStorageError.invalid }
            page = Self.independentPageCopy(displayPage(source))
        }
        let draft=NewPageDraft(key:key,ref:ref,day:day,newBook:newBook,page:page)
        _=try seededNotebook(for:draft)
        newPageDraft=draft
        return key
    }

    func isCreationDraft(_ key:String)->Bool {newPageDraft?.key==key}

    func cancelCreationDraft(_ key:String) {
        if newPageDraft?.key==key {newPageDraft=nil}
    }

    func saveCreationDraft(_ key:String)throws {
        guard let draft=newPageDraft,draft.key==key else{return}
        let next=try seededNotebook(for:draft)
        try Self.validateNotebook(next)
        try persist(next)
        newPageDraft=nil
        notebook=next
        manifestRevision &+= 1;contentRevision &+= 1
        publishHistory()
    }

    private func seededNotebook(for draft:NewPageDraft)throws->PersonalNotebook {
        guard case .notebook(let bookID,let pageID)?=PageRef(key:draft.key) else{throw PersonalStorageError.invalid}
        var value=notebook
        if let newBook=draft.newBook {
            guard newBook.id==bookID,!newBook.archived,newBook.pageOrder.isEmpty,
                  !(value.books ?? []).contains(where:{$0.id==bookID}) else{throw PersonalStorageError.invalid}
            value.books=(value.books ?? [])+[newBook]
        } else if draft.ref == .diary,!(value.books ?? []).contains(where:{$0.id==bookID}) {
            value.books=(value.books ?? [])+[JournalBook(id:bookID,name:"Diary",finish:value.defaultFinish ?? .fine)]
        }
        guard let index=value.books?.firstIndex(where:{$0.id==bookID && !$0.archived}),
              value.pages[draft.key]==nil else{throw PersonalStorageError.invalid}
        value.books?[index].pageOrder.append(pageID)
        value.books?[index].lastPage=pageID
        value.books?[index].updated = .now
        value.pages[draft.key]=draft.page
        if draft.ref == .diary {
            value.pageNames=(value.pageNames ?? [:]).merging([draft.key:draft.day]){_,new in new}
            value.diaryLastPage=draft.key
        }
        return value
    }
    var books: [JournalBook] { (notebook.books ?? []).filter { !$0.archived && $0.id != JournalBook.diaryID }.sorted { $0.updated > $1.updated } }
    var archivedBooks: [JournalBook] { (notebook.books ?? []).filter(\.archived) }

    func bookRef(_ key: String) -> NotebookRef {
        if case .notebook(let id, _)? = PageRef(key: key) { return id == JournalBook.diaryID ? .diary : .custom(id) }
        return .diary
    }

    func bookName(_ ref: NotebookRef) -> String {
        switch ref {
        case .diary: return MomentL10n.text("Diary")
        case .custom(let id): return notebook.books?.first { $0.id == id }?.name ?? MomentL10n.text("Notebook")
        }
    }

    private func refreshPageIndex() {
        guard pageIndexRevision != contentRevision else{return}
        pageIndexRevision=contentRevision
        pageKeyCache.removeAll();fullscreenBookCache.removeAll();visibleDayCache=nil
    }

    func pageKeys(_ ref: NotebookRef) -> [String] {
        refreshPageIndex()
        if let cached=pageKeyCache[ref] {return cached}
        let value=uncachedPageKeys(ref)
        pageKeyCache[ref]=value
        return value
    }

    // Resolve once per book and content revision. A mixed archive must never
    // switch scroll physics or page width in the middle of a swipe.
    func supportsFullScreenPaging(_ ref:NotebookRef) -> Bool {
        refreshPageIndex()
        if let cached=fullscreenBookCache[ref] {return cached}
        let keys=pageKeys(ref)
        let eligible = !keys.isEmpty && bookPaperRatio(ref) == .story &&
            keys.allSatisfy { notebook.pages[$0]?.paperRatio == .story }
        fullscreenBookCache[ref]=eligible
        return eligible
    }

    private func uncachedPageKeys(_ ref: NotebookRef) -> [String] {
        switch ref {
        case .diary:
            let dated = (notebook.books ?? []).first { $0.id == JournalBook.diaryID }?.pageOrder ?? []
            let live = dated.reversed().map { PageRef.notebook(bookID: JournalBook.diaryID, pageID: $0).key }.filter { notebook.pages[$0] != nil }
            return live + visibleDays
        case .custom(let id):
            guard let book = notebook.books?.first(where: { $0.id == id && !$0.archived && $0.id != JournalBook.diaryID }) else { return [] }
            return book.pageOrder.map { PageRef.notebook(bookID: id, pageID: $0).key }.filter { notebook.pages[$0] != nil }
        }
    }

    private var browserLabelRevision:UInt64?
    private var browserLabelKeys:[String]=[]
    private var browserLabelCache:[String:String]=[:]

    /// Resolve browser labels once for bulk search rather than computing the
    /// full live page order for each result row.
    func browserLabels(_ keys: [String]) -> [String: String] {
        if browserLabelRevision==contentRevision && browserLabelKeys==keys {return browserLabelCache}
        let result=Dictionary(keys.enumerated().map { index, key in
            let named = notebook.pageNames?[key]
            let fallback = PageRef.isCustom(key) ? MomentL10n.format("Page %lld", Int64(index + 1)) : PersonalDay.label(key)
            return (key, named.flatMap { $0.isEmpty ? nil : $0 } ?? fallback)
        }, uniquingKeysWith: { first, _ in first })
        browserLabelRevision=contentRevision;browserLabelKeys=keys;browserLabelCache=result
        return result
    }

    // Browse indices are disposable, revision-keyed projections of the
    // canonical notebook, never another source of truth. Keep search/scope
    // caching bounded even while a user types many distinct queries.
    private struct LibraryStickerQuery:Hashable {
        let scope:UUID?
        let query:String
        let recent:Bool
        let oldestFirst:Bool
    }
    private var libraryIndexRevision:UInt64?
    private var libraryItemCache:[LibraryStickerQuery:[PersonalSticker]]=[:]
    private var librarySampleCache:[UUID:[PersonalSticker]]?
    private func refreshLibraryIndex() {
        guard libraryIndexRevision != contentRevision else{return}
        libraryIndexRevision=contentRevision
        libraryItemCache.removeAll()
        librarySampleCache=nil
    }
    func libraryStickerItems(scope:UUID?,query:String,recent:Bool,oldestFirst:Bool)->[PersonalSticker] {
        refreshLibraryIndex()
        let key=LibraryStickerQuery(scope:scope,query:query,recent:recent,oldestFirst:oldestFirst)
        if let cached=libraryItemCache[key] {return cached}
        let items=notebook.stickers.values.filter {item in
            StickerLibraryScope.matches(item.collectionID,scope:scope) &&
            (!recent || item.lastUsed != nil) &&
            (query.isEmpty || (item.name ?? "").localizedCaseInsensitiveContains(query) ||
             item.day.localizedCaseInsensitiveContains(query) || pageLabel(item.day).localizedCaseInsensitiveContains(query))
        }.sorted {
            if recent {
                let a=$0.lastUsed ?? .distantPast,b=$1.lastUsed ?? .distantPast
                if a != b {return a>b}
            }
            return StickerLibraryScope.ordered($0,$1,oldestFirst:oldestFirst)
        }
        if libraryItemCache.count>=12 {libraryItemCache.removeAll(keepingCapacity:true)}
        libraryItemCache[key]=items
        return items
    }
    func libraryStickerSamples(_ id:UUID)->[PersonalSticker] {
        refreshLibraryIndex()
        if librarySampleCache==nil {
            var groups:[UUID:[PersonalSticker]]=[:]
            for item in notebook.stickers.values {
                guard let group=item.collectionID else{continue}
                var top=groups[group] ?? []
                top.append(item)
                top.sort {$0.created>$1.created}
                if top.count>3 {top.removeLast()}
                groups[group]=top
            }
            librarySampleCache=groups
        }
        return librarySampleCache?[id] ?? []
    }

    func pageLabel(_ key: String) -> String {
        if let name = notebook.pageNames?[key], !name.isEmpty { return name }
        if PageRef.isCustom(key) {
            let liveIndex = pageKeys(bookRef(key)).firstIndex(of: key)
            if let liveIndex { return MomentL10n.format("Page %lld", Int64(liveIndex + 1)) }
            if case .notebook(let bookID, let pageID)? = PageRef(key: key),
               let index = notebook.books?.first(where: { $0.id == bookID })?.pageOrder.firstIndex(of: pageID) { return MomentL10n.format("Page %lld", Int64(index + 1)) }
            return MomentL10n.text("Page")
        }
        return PersonalDay.label(key)
    }

    func lastPage(_ ref: NotebookRef) -> String? {
        let keys = pageKeys(ref)
        switch ref {
        case .diary: return notebook.diaryLastPage.flatMap { keys.contains($0) ? $0 : nil } ?? keys.first
        case .custom(let id):
            let last = books.first { $0.id == id }?.lastPage.map { PageRef.notebook(bookID: id, pageID: $0).key }
            return last.flatMap { keys.contains($0) ? $0 : nil } ?? keys.first
        }
    }

    func rememberPage(_ key: String) throws {
        guard !isCreationDraft(key) else{return}
        guard canOpen(key) else { return }
        // Browsing must not add an empty diary day or rewrite the manifest
        // when the persisted anchor already points at the same page.
        if PageRef.isCustom(key) {
            if bookRef(key) == .diary {
                guard notebook.diaryLastPage != key else { return }
                try write(record: false,navigationOnly:true) { $0.diaryLastPage = key }
                return
            }
            if case .notebook(let id, let page)? = PageRef(key: key),
               notebook.books?.first(where: { $0.id == id })?.lastPage == page { return }
        } else {
            guard hasVisibleContent(key), notebook.diaryLastPage != key else { return }
        }
        try write(record: false,navigationOnly:true) {
            if case .notebook(let id, let page)? = PageRef(key: key),
               let index = $0.books?.firstIndex(where: { $0.id == id }) {
                $0.books?[index].lastPage = page
            } else { $0.diaryLastPage = key }
        }
    }

    func createBook(name: String, finish: PaperFinish, ratio: JournalPaperRatio = .newNotebook) throws -> String {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw PersonalStorageError.invalid }
        let page = UUID()
        let book = JournalBook(name: String(title.prefix(80)), finish: finish, pageOrder: [page], lastPage: page, paperRatio: ratio)
        let key = PageRef.notebook(bookID: book.id, pageID: page).key
        try write(record: false) {
            $0.books = ($0.books ?? []) + [book]
            var fixed = PersonalPage(finish: finish)
            Self.applyCreationColor(&fixed,in:$0)
            fixed.paperRatio = ratio
            $0.pages[key] = fixed
        }
        return key
    }

    private static func independentPageCopy(_ original: PersonalPage) -> PersonalPage {
        var page = original
        var ids:[UUID:UUID]=[:]
        page.remapDirectLayoutGroups()
        // Generated foreground IDs are semantic, scoped to a page.
        // Changing them on copy breaks period rebasing and tombstones.
        let generatedIDs=page.studioSemanticForegroundIDs
        for i in page.items.indices {
            let old=page.items[i].id
            let new=generatedIDs.contains(old) ? old:UUID()
            ids[old]=new;page.items[i].id=new
        }
        for i in page.offPaperMedia.indices {
            let old=page.offPaperMedia[i].id,new=UUID()
            ids[old]=new;page.offPaperMedia[i].id=new
        }
        page.representative=page.representative.flatMap{ids[$0]}
        page.studioMediaOrder=page.studioMediaOrder?.compactMap{ids[$0]}
        if let layout=page.frozenLayout {
            let copied=JournalFrozenLayout(settings:layout.settings,members:layout.members.compactMap{ids[$0]})
            page.frozenLayout=copied.valid ? copied:nil
        }
        return page
    }

    func appendBookPage(_ ref: NotebookRef, copying source: String? = nil) throws -> String {
        if ref == .diary {
            guard source == nil else { throw PersonalStorageError.invalid }
            let pageID = UUID(), id = JournalBook.diaryID
            let key = PageRef.notebook(bookID: id, pageID: pageID).key
            try write(record: false) { value in
                if !(value.books ?? []).contains(where: { $0.id == id }) {
                    value.books = (value.books ?? []) + [JournalBook(id: id, name: "Diary", finish: value.defaultFinish ?? .fine)]
                }
                guard let index = value.books?.firstIndex(where: { $0.id == id }) else { throw PersonalStorageError.invalid }
                value.books?[index].pageOrder.append(pageID)
                value.books?[index].lastPage = pageID
                value.books?[index].updated = .now
                var page = PersonalPage(finish: value.defaultFinish ?? .fine)
                Self.applyCreationColor(&page,in:value)
                page.paperRatio = Self.diaryPaperRatio(in:value)
                value.pages[key] = page
                var names = value.pageNames ?? [:]
                names[key] = PersonalDay.today
                value.pageNames = names
                value.diaryLastPage = key
            }
            return key
        }
        guard case .custom(let id) = ref, let book = books.first(where: { $0.id == id }),
              source.map({ canOpen($0) }) ?? true else { throw PersonalStorageError.invalid }
        let pageID = UUID(), key = PageRef.notebook(bookID: id, pageID: pageID).key
        let sourcePage = source.map { Self.openPage($0, in: notebook) }
        if let sourcePage, let ratio=book.paperRatio, sourcePage.paperRatio != ratio {throw PersonalStorageError.invalid}
        if let sourcePage, let ratio=sourcePage.paperRatio, ratio != book.fixedPaperRatio {throw PersonalStorageError.invalid}
        try write(record: false) {
            guard let index = $0.books?.firstIndex(where: { $0.id == id }) else { throw PersonalStorageError.invalid }
            $0.books?[index].pageOrder.append(pageID)
            $0.books?[index].lastPage = pageID
            $0.books?[index].updated = .now
            var page = sourcePage ?? PersonalPage(finish: book.finish)
            if source == nil { page.paperRatio = book.fixedPaperRatio;Self.applyCreationColor(&page,in:$0) }
            if source != nil { page = Self.independentPageCopy(page) }
            $0.pages[key] = page
            if let source, let title = $0.pageNames?[source] {
                var names = $0.pageNames ?? [:]; names[key] = title; $0.pageNames = names
            }
        }
        return key
    }

    func moveBookPage(_ key: String, to id: UUID) throws -> String {
        guard pendingPlacement == nil, !stagingPlacement, canOpen(key),
              case .notebook(let sourceID, let pageID)? = PageRef(key: key),
              sourceID != id, books.contains(where: { $0.id == id })
        else { throw PersonalStorageError.invalid }
        let target = PageRef.notebook(bookID: id, pageID: pageID).key
        try write(record: false) {
            guard let sourceIndex = $0.books?.firstIndex(where: { $0.id == sourceID }),
                  let targetIndex = $0.books?.firstIndex(where: { $0.id == id }),
                  $0.pages[target] == nil, $0.deletedPages?[target] == nil
            else { throw PersonalStorageError.invalid }
            let page = Self.openPage(key, in: $0)
            guard let targetBook=$0.books?[targetIndex],
                  targetBook.paperRatio.map({page.paperRatio==$0}) ?? (page.paperRatio == nil || page.paperRatio == targetBook.fixedPaperRatio) else {throw PersonalStorageError.invalid}
            $0.books?[sourceIndex].pageOrder.removeAll { $0 == pageID }
            if $0.books?[sourceIndex].lastPage == pageID { $0.books?[sourceIndex].lastPage = nil }
            $0.books?[sourceIndex].updated = .now
            $0.books?[targetIndex].pageOrder.append(pageID)
            $0.books?[targetIndex].lastPage = pageID
            $0.books?[targetIndex].updated = .now
            $0.pages[key] = nil
            $0.drafts[key] = nil
            $0.draftFinishes?[key] = nil
            $0.pages[target] = page
            if let name = $0.pageNames?[key] {
                $0.pageNames?[key] = nil
                $0.pageNames?[target] = name
            }
            for sticker in Array($0.stickers.keys) where $0.stickers[sticker]?.day == key {
                $0.stickers[sticker]?.day = target
            }
        }
        return target
    }

    func renameBook(_ id: UUID, name: String) throws {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw PersonalStorageError.invalid }
        try write(record: false) {
            guard let i = $0.books?.firstIndex(where: { $0.id == id && !$0.archived }) else { throw PersonalStorageError.invalid }
            $0.books?[i].name = String(title.prefix(80))
            $0.books?[i].updated = .now
        }
    }

    func renamePage(_ key: String, name: String) throws {
        guard canOpen(key) else { throw PersonalStorageError.invalid }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        try write(record: false) {
            var names = $0.pageNames ?? [:]
            names[key] = title.isEmpty ? nil : String(title.prefix(100))
            $0.pageNames = names
            if case .notebook(let id, _)? = PageRef(key: key),
               let index = $0.books?.firstIndex(where: { $0.id == id }) {
                $0.books?[index].updated = .now
            }
        }
    }

    func reorderPage(_ key: String, delta: Int) throws {
        guard canOpen(key), case .notebook(let book, let page)? = PageRef(key: key),
              let index = notebook.books?.firstIndex(where: { $0.id == book }) else { throw PersonalStorageError.invalid }
        let live = pageKeys(.custom(book))
        guard let from = live.firstIndex(of: key), live.indices.contains(from + delta),
              case .notebook(_, let other)? = PageRef(key: live[from + delta]) else { return }
        try write(record: false) {
            guard let a = $0.books?[index].pageOrder.firstIndex(of: page),
                  let b = $0.books?[index].pageOrder.firstIndex(of: other) else { return }
            $0.books?[index].pageOrder.swapAt(a,b)
            $0.books?[index].updated = .now
        }
    }

    func archiveBook(_ id: UUID, archived: Bool) throws {
        guard pendingPlacement == nil, !stagingPlacement else { throw PersonalStorageError.unavailable }
        try write(record: false) {
            guard let i = $0.books?.firstIndex(where: { $0.id == id }) else { throw PersonalStorageError.invalid }
            $0.books?[i].archived = archived
            $0.books?[i].updated = .now
        }
    }

    func page(_ day: String) -> PersonalPage {
        if let draft=newPageDraft,draft.key==day {return draft.page}
        var page = notebook.pages[day] ?? PersonalPage(finish: notebook.defaultFinish ?? .fine)
        if notebook.pages[day] == nil {
            page.paperRatio=Self.ratio(for:day,in:notebook)
            if notebook.drafts[day]==nil && notebook.draftFinishes?[day]==nil {Self.applyCreationColor(&page,in:notebook)}
        }
        if let finish = notebook.draftFinishes?[day] { page.finish = finish }
        return page
    }

    func displayPage(_ day: String) -> PersonalPage {
        var value = page(day)
        if let draft = notebook.drafts[day] { value.text = draft }
        return value
    }

    func text(_ day: String) -> String { notebook.drafts[day] ?? page(day).text }

    // Include persisted, unfinished writing in every date-based entry point.
    // An untouched blank editor still does not become a journal.
    func hasVisibleContent(_ day: String) -> Bool {
        page(day).hasContent ||
        !(notebook.drafts[day] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var visibleDays: [String] {
        refreshPageIndex()
        if let cached=visibleDayCache {return cached}
        let value=Set(notebook.pages.keys).union(notebook.drafts.keys)
            .filter { PersonalDay.date($0) != nil && hasVisibleContent($0) }.sorted(by: >)
        visibleDayCache=value
        return value
    }

    private func cancelCheckpoint() {
        checkpointToken=nil
        checkpointTask?.cancel();checkpointTask=nil
    }

    private func installFullCheckpoint(_ value:PersonalNotebook) throws {
        cancelCheckpoint()
        let span=JournalTrace.begin("ManifestPersist")
        defer{JournalTrace.end(span)}
        let id=UUID()
        var disk=value;disk.localCheckpointID=id
        let data:Data = try {
            let encode=JournalTrace.begin("ManifestEncode")
            defer {JournalTrace.end(encode)}
            return try JSONEncoder().encode(disk)
        }()
        let atomicWrite=JournalTrace.begin("ManifestAtomicWrite")
        defer{JournalTrace.end(atomicWrite)}
        try data.write(to:manifest,options:.atomic)
        // Atomic checkpoint replacement precedes journal cleanup. A crash
        // between them leaves a harmless log for an older checkpoint.
        diskCheckpointStamp=try? JournalCheckpointStamp.read(manifest)
        diskCheckpointID=diskCheckpointStamp == nil ? nil:id
        pageJournal=nil;pageJournalBytes=nil
        try? FileManager.default.removeItem(at:pageJournalURL)
    }

    private func persist(_ value: PersonalNotebook) throws {
        guard openingError == nil else { throw PersonalStorageError.unavailable }
        try installFullCheckpoint(value)
    }

    /// Opt-in only for existing page edits whose entire mutation fits the
    /// checked patch. Unknown/new fields fall back to the original full write.
    private func persistPageEdit(_ value:PersonalNotebook,day:String) throws {
        guard openingError==nil else{throw PersonalStorageError.unavailable}
        // A journal must never acknowledge an edit over a missing/blocked
        // base manifest. Preserve the existing storage failure contract.
        if diskCheckpointID != nil {
            guard let stamp=diskCheckpointStamp,(try? JournalCheckpointStamp.read(manifest))==stamp else{
                throw PersonalStorageError.unavailable
            }
        }
        if let bytes=pageJournalBytes {
            guard (try? Data(contentsOf:pageJournalURL))==bytes else{throw PersonalStorageError.unavailable}
        }
        guard let id=diskCheckpointID,
              let patch=JournalPageEditLog.Patch.make(day:day,before:notebook,after:value) else {
            try persist(value);return
        }
        var next=pageJournal ?? JournalPageEditLog(checkpoint:id)
        guard next.checkpoint==id else{throw PersonalStorageError.invalid}
        next.pages[day]=patch
        if let book=patch.book {next.books[book.id]=book}
        next.hasDraftFinishes=value.draftFinishes != nil
        try writePageJournal(next,checkpointValue:value)
    }

    private func persistNavigation(_ value:PersonalNotebook)throws {
        var projected=notebook
        projected.books=value.books;projected.diaryLastPage=value.diaryLastPage
        guard projected==value,let id=diskCheckpointID else{try persist(value);return}
        guard let stamp=diskCheckpointStamp,(try? JournalCheckpointStamp.read(manifest))==stamp else{throw PersonalStorageError.unavailable}
        if let bytes=pageJournalBytes {
            guard (try? Data(contentsOf:pageJournalURL))==bytes else{throw PersonalStorageError.unavailable}
        }
        var next=pageJournal ?? JournalPageEditLog(checkpoint:id)
        guard next.checkpoint==id else{throw PersonalStorageError.invalid}
        if value.diaryLastPage != notebook.diaryLastPage {next.diaryAnchor = .init(key:value.diaryLastPage)}
        for book in value.books ?? [] where notebook.books?.first(where:{$0.id==book.id}) != book {
            next.books[book.id]=book
        }
        next.hasDraftFinishes=value.draftFinishes != nil
        try writePageJournal(next,checkpointValue:value)
    }

    private func writePageJournal(_ next:JournalPageEditLog,checkpointValue value:PersonalNotebook)throws {
        // Bound recovery time and journal size; large structural edits retain
        // the original fully validated snapshot transaction.
        if next.pages.count>8 || next.books.count>16 {try persist(value);return}
        let span=JournalTrace.begin("PageEditJournal")
        defer{JournalTrace.end(span)}
        let data=try JSONEncoder().encode(next)
        guard data.count<=JournalPageEditLog.maximumBytes else{try persist(value);return}
        cancelCheckpoint()
        try data.write(to:pageJournalURL,options:.atomic)
        pageJournal=next;pageJournalBytes=data
    }

    /// The journal is already durable when this task starts. Background
    /// compaction never publishes a document, alters history or races a newer
    /// edit: the main actor installs only an unchanged revision/token.
    private func scheduleCheckpoint() {
        cancelCheckpoint()
        guard pageJournal != nil else{return}
        let token=UUID();checkpointToken=token
        checkpointTask=Task { @MainActor [weak self] in
            do {try await Task.sleep(for:.seconds(2))} catch{return}
            guard let self,self.checkpointToken==token,self.pageJournal != nil,self.openingError==nil,
                  let journalBytes=self.pageJournalBytes,let stamp=self.diskCheckpointStamp else{return}
            let revision=self.manifestRevision
            let id=UUID()
            var disk=self.notebook;disk.localCheckpointID=id
            let snapshot=disk
            let temp=self.root.appendingPathComponent("NotebookCheckpoint-"+token.uuidString+".tmp")
            defer{try? FileManager.default.removeItem(at:temp)}
            let worker=Task.detached(priority:.utility) {
                let span=JournalTrace.begin("ManifestBackgroundCheckpoint")
                defer{JournalTrace.end(span)}
                try Task.checkCancellation()
                let data=try JSONEncoder().encode(snapshot)
                try Task.checkCancellation()
                try data.write(to:temp,options:.atomic)
            }
            do {
                try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
                try Task.checkCancellation()
                guard self.checkpointToken==token,self.manifestRevision==revision,self.pageJournal != nil,
                      (try? Data(contentsOf:self.pageJournalURL))==journalBytes,
                      (try? JournalCheckpointStamp.read(self.manifest))==stamp else{return}
                let status=temp.path.withCString {src in self.manifest.path.withCString {dst in Darwin.rename(src,dst)}}
                guard status==0 else{throw PersonalStorageError.unavailable}
                self.diskCheckpointStamp=try? JournalCheckpointStamp.read(self.manifest)
                self.diskCheckpointID=self.diskCheckpointStamp == nil ? nil:id
                self.pageJournal=nil;self.pageJournalBytes=nil
                try? FileManager.default.removeItem(at:self.pageJournalURL)
                self.checkpointToken=nil;self.checkpointTask=nil
            } catch {
                // The already-acknowledged journal remains the authority.
                // Retry on the next edit, reload or full checkpoint.
                if self.checkpointToken==token {self.checkpointToken=nil;self.checkpointTask=nil}
            }
        }
    }

    private func write(record: Bool = true, draftDay: String? = nil, pageEditDay:String?=nil,navigationOnly:Bool=false, _ operation: (inout PersonalNotebook) throws -> Void) throws {
        guard openingError == nil else { throw PersonalStorageError.unavailable }
        let draft=record ? newPageDraft:nil
        let baseline=try draft.map{try seededNotebook(for:$0)} ?? notebook
        var next = baseline
        try operation(&next)
        if let checkpoints=next.deferredMotionCheckpoints,!checkpoints.isEmpty {
            let jobs=Self.deferredStickerJobs(in:next)
            let retained=checkpoints.filter{jobs.contains($0.job)}
            next.deferredMotionCheckpoints=retained.isEmpty ? nil:retained
        }
        guard next != baseline else { return }
        var materialized=false
        if let draft {
            if next.pages[draft.key] != draft.page || next.drafts[draft.key] != nil || next.draftFinishes?[draft.key] != nil {
                try Self.validateNotebook(next)
                materialized=true
            } else {
                // An unrelated write while an untouched editor is open keeps
                // the surrounding changes without materializing the page.
                next.pages[draft.key]=nil
                next.pageNames?[draft.key]=nil
                next.diaryLastPage=notebook.diaryLastPage
                if case .notebook(let id,_)?=PageRef(key:draft.key),
                   let index=next.books?.firstIndex(where:{$0.id==id}) {
                    if let original=notebook.books?.first(where:{$0.id==id}) {
                        next.books?[index].pageOrder=original.pageOrder
                        next.books?[index].lastPage=original.lastPage
                        next.books?[index].updated=original.updated
                    } else {next.books?.remove(at:index)}
                }
            }
        }
        guard next != notebook else{return}
        if navigationOnly {try persistNavigation(next)}
        else if let day=pageEditDay,draft==nil {try persistPageEdit(next,day:day)}
        else {try persist(next)}
        if materialized {newPageDraft=nil}
        if historyActive && record {
            if draftDay == nil || draftDay != lastDraftDay {
                undoHistory.append(materialized ? baseline:notebook)
                if undoHistory.count > 60 { undoHistory.removeFirst() }
            }
            redoHistory.removeAll()
            lastDraftDay = draftDay
        }
        if navigationOnly {
            suppressNotebookPublication=true
            notebook=next
            suppressNotebookPublication=false
        } else {
            notebook=next
        }
        manifestRevision &+= 1
        if !navigationOnly {contentRevision &+= 1}
        publishHistory()
        if pageJournal != nil {scheduleCheckpoint()}
    }

    func draft(_ text: String, day: String, template: PersonalLayer? = nil) throws {
        guard canOpen(day) else { throw PersonalStorageError.invalid }
        guard text != self.text(day) else { return }
        try write(draftDay: day,pageEditDay:day) {
            if let template, template.isPrimary, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               !Self.openPage(day, in: $0).items.contains(where: \.isPrimary) {
                var page = Self.openPage(day, in: $0)
                page.text = text
                if let index = page.items.firstIndex(where: \.isPrimary) {
                    var item = template.reflowingText(text)
                    item.id = page.items[index].id
                    page.items[index] = item
                    try Self.save(page, day: day, in: &$0)
                    return
                }
            }
            // Persist the draft only if it still fits the fixed paper.
            // The previous valid draft remains recoverable on rejection.
            $0.drafts[day]=text
            guard Self.openPage(day,in:$0).fitsPaper else {throw PersonalStorageError.paperOverflow}
        }
    }

    func finish(_ day: String) throws {
        guard notebook.drafts[day] != nil else { return }
        try write(record: false,pageEditDay:day) { try Self.save(Self.openPage(day, in: $0), day: day, in: &$0) }
    }

    private static func diaryPaperRatio(in notebook:PersonalNotebook)->JournalPaperRatio {
        notebook.books?.first(where:{$0.id==JournalBook.diaryID})?.paperRatio ?? .newNotebook
    }

    private static func ratio(for day:String,in notebook:PersonalNotebook)->JournalPaperRatio {
        if case .notebook(let bookID,_)?=PageRef(key:day),bookID != JournalBook.diaryID {
            return notebook.books?.first(where:{$0.id==bookID})?.fixedPaperRatio ?? .portrait
        }
        return diaryPaperRatio(in:notebook)
    }

    func bookPaperRatio(_ ref:NotebookRef)->JournalPaperRatio {
        switch ref {case .diary:return Self.diaryPaperRatio(in:notebook);case .custom(let id):return books.first(where:{$0.id==id})?.fixedPaperRatio ?? .portrait}
    }

    private static func openPage(_ day: String, in notebook: PersonalNotebook) -> PersonalPage {
        var page = notebook.pages[day] ?? PersonalPage(finish: notebook.defaultFinish ?? .fine)
        if notebook.pages[day] == nil {
            page.paperRatio=Self.ratio(for:day,in:notebook)
            if notebook.drafts[day]==nil && notebook.draftFinishes?[day]==nil {Self.applyCreationColor(&page,in:notebook)}
        }
        if let draft = notebook.drafts[day] { page.text = draft }
        if let finish = notebook.draftFinishes?[day] { page.finish = finish }
        return page
    }

    private static func save(_ incoming: PersonalPage, day: String, in notebook: inout PersonalNotebook) throws {
        var page=incoming
        page.normalizeDirectLayoutGroups()
        if let old=notebook.pages[day],old.calendarSheet==page.calendarSheet,page.calendarSheet != nil {
            let byID=Dictionary(grouping:old.items,by:\.id)
            for i in page.items.indices {
                let layer=page.items[i]
                guard layer.calendarSlotDate != nil || layer.calendarLabelDate != nil || layer.calendarHeaderRole != nil,
                      let prior=byID[layer.id]?.first else{continue}
                if layer.at != prior.at || layer.scale != prior.scale || layer.angle != prior.angle ||
                    layer.photoFrameWidth != prior.photoFrameWidth || layer.photoFrameHeight != prior.photoFrameHeight {
                    page.items[i].calendarGeometryEdited=true
                }
            }
        }
        page.resolveStyleBeforeSave(previous:notebook.pages[day])
        guard Self.canEdit(day,in:notebook),page.paperColor?.valid ?? true,
              page.compositionPaper?.valid ?? true,
              page.paperGeometryValid else {throw PersonalStorageError.invalid}
        guard page.fitsPaper else {throw PersonalStorageError.paperOverflow}
        if case .notebook(let id,_)?=PageRef(key:day),let ratio=notebook.books?.first(where:{$0.id==id})?.paperRatio, page.paperRatio != ratio {throw PersonalStorageError.invalid}
        if let previous=page.studioMediaOrder {
            let media=page.retainedItems.filter(\.studioMedia).map(\.id)
            let live=Set(media), known=Set(previous)
            let order=previous.filter{live.contains($0)}+media.filter{!known.contains($0)}
            page.studioMediaOrder=order.isEmpty ? nil:order
        }
        if let recipe=page.calendarSheet {
            let filled=Set(page.items.filter{$0.calendarSlotDate != nil && !$0.isEmptyPhotoFrame && $0.hasMedia}.compactMap(\.calendarSlotDate))
            for i in page.items.indices {
                if let key=page.items[i].calendarLabelDate {
                    page.items[i].objectOpacity=filled.contains(key) ? recipe.kind.filledOpacity:recipe.kind.emptyOpacity
                }
            }
        }
        if let old=notebook.pages[day],old.requiresCompositionReader {
            let previous=Dictionary(grouping:old.items,by:\.id)
            for i in page.items.indices where page.items[i].compositionGenerated == true {
                if let before=previous[page.items[i].id]?.first,before != page.items[i] {page.items[i].compositionGenerated=nil}
            }
        }
        if let old=notebook.pages[day],let studio=old.studio,studio==page.studio,studio.editableForeground == true,let paper=old.fixedBounds {
            let generated=Set(studio.generatedForeground(in:paper).map(\.id))
            let present=Set(page.items.map(\.id))
            let removed=Set(old.items.map(\.id)).subtracting(present).intersection(generated)
            let tombstones=(old.studioForegroundTombstones ?? []).union(removed).subtracting(present.intersection(generated))
            page.studioForegroundTombstones=tombstones.isEmpty ? nil:tombstones
        }
        page.refreshStudioDateOpacity()
        if let old=notebook.pages[day],old.studio != nil {
            let before=Dictionary(grouping:old.items,by:\.id)
            for i in page.items.indices where page.items[i].studioOrnament==true {
                if let prior=before[page.items[i].id]?.first,prior != page.items[i] {
                    page.items[i].studioInstanceMember=true
                    if page.studio?.editableForeground != true {page.items[i].studioOrnament=nil}
                }
            }
        }
        notebook.pages[day] = page.hasContent || page.elementStyleDefaults?.isEmpty == false || PageRef.isCustom(day) ? page : nil
        if case .notebook(let bookID, _)? = PageRef(key: day),
           let index = notebook.books?.firstIndex(where: { $0.id == bookID }) {
            notebook.books?[index].updated = .now
        }
        notebook.drafts[day] = nil
        notebook.draftFinishes?[day] = nil
    }

    func theme(_ theme: PaperTheme) throws { try write { $0.theme = theme } }

    private static func installSpace(_ snapshot:SpaceThemeSnapshot,in value:inout PersonalNotebook) {
        for asset in snapshot.assets { Self.retainAppearancePhoto(asset,in:&value) }
        Self.retainAppearancePhoto(value.homeAppearance?.photo,in:&value)
        Self.retainAppearancePhoto(value.libraryAppearance?.photo,in:&value)
        value.spacePalette=snapshot.palette
        value.homeAppearance=snapshot.home.appearance(over:value.homeAppearance ?? HomeAppearance())
        value.libraryAppearance=snapshot.library.appearance(over:value.libraryAppearance ?? HomeAppearance())
    }

    private func checkSpace(_ snapshot:SpaceThemeSnapshot) throws {
        guard snapshot.valid, snapshot.assets.allSatisfy({notebook.appearanceAssets.contains($0) || paperBackgroundAssets.contains($0)}),
              pendingPlacement==nil,!stagingPlacement else {throw PersonalStorageError.invalid}
    }

    func editSpaceTheme(_ snapshot:SpaceThemeSnapshot) throws {
        try checkSpace(snapshot)
        guard snapshot != notebook.currentSpaceTheme else{return}
        try write(record:false) { value in
            if value.spaceThemeBaseline==nil {value.spaceThemeBaseline=value.currentSpaceTheme}
            Self.installSpace(snapshot,in:&value)
        }
    }

    func applySpaceTheme(_ id:String) throws {
        guard let record=notebook.spaceThemes.first(where:{$0.id==id}) else{throw PersonalStorageError.invalid}
        try checkSpace(record.snapshot)
        try write(record:false) {value in
            Self.installSpace(record.snapshot,in:&value)
            value.activeSpaceThemeID=id
            value.spaceThemeBaseline=record.snapshot
        }
    }

    @discardableResult
    func saveSpaceTheme(_ name:String,snapshot:SpaceThemeSnapshot?=nil,select:Bool=true) throws -> String {
        let title=String(name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(80))
        let snapshot=snapshot ?? notebook.currentSpaceTheme
        try checkSpace(snapshot)
        guard !title.isEmpty,(notebook.savedSpaceThemes ?? []).count<200 else{throw PersonalStorageError.invalid}
        let record=SpaceThemeRecord(id:UUID().uuidString,name:title,snapshot:snapshot)
        try write(record:false) {value in
            value.savedSpaceThemes=(value.savedSpaceThemes ?? [])+[record]
            for asset in snapshot.assets {Self.retainAppearancePhoto(asset,in:&value)}
            if select {
                Self.installSpace(snapshot,in:&value)
                value.activeSpaceThemeID=record.id;value.spaceThemeBaseline=snapshot
            }
        }
        return record.id
    }

    func renameSpaceTheme(_ id:String,name:String) throws {
        let title=String(name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(80))
        guard !title.isEmpty else{throw PersonalStorageError.invalid}
        try write(record:false) {value in
            guard let index=value.savedSpaceThemes?.firstIndex(where:{$0.id==id}) else{throw PersonalStorageError.invalid}
            value.savedSpaceThemes?[index].name=title
        }
    }

    func updateSelectedSpaceTheme() throws {
        let snapshot=notebook.currentSpaceTheme
        try checkSpace(snapshot)
        try write(record:false) {value in
            guard let index=value.savedSpaceThemes?.firstIndex(where:{$0.id==value.activeSpaceThemeID}) else{throw PersonalStorageError.invalid}
            value.savedSpaceThemes?[index].snapshot=snapshot
            value.spaceThemeBaseline=snapshot
            for asset in snapshot.assets {Self.retainAppearancePhoto(asset,in:&value)}
        }
    }

    func deleteSpaceTheme(_ id:String) throws {
        try write(record:false) {value in
            guard let index=value.savedSpaceThemes?.firstIndex(where:{$0.id==id}) else{throw PersonalStorageError.invalid}
            value.savedSpaceThemes?.remove(at:index)
            if value.activeSpaceThemeID==id {value.activeSpaceThemeID=nil;value.spaceThemeBaseline=nil}
        }
    }

    func setSpatialMotion(_ enabled:Bool) throws {
        try write(record:false) {value in
            var appearance=value.homeAppearance ?? HomeAppearance()
            appearance.motion=enabled;value.homeAppearance=appearance
        }
    }

    func setDefaultPaper(finish:PaperFinish,color:JournalRGB?) throws {
        guard color?.valid ?? true else{throw PersonalStorageError.invalid}
        try write(record:false) {$0.defaultFinish=finish;$0.defaultPaperColor=color}
    }

    func defaultPaperColor(_ color:JournalRGB?) throws {
        guard color?.valid ?? true else{throw PersonalStorageError.invalid}
        try write(record:false) {$0.defaultPaperColor=color}
    }

    /// Apply only to newly created paper, before any explicit template/style.
    private static func applyCreationColor(_ page:inout PersonalPage,in value:PersonalNotebook) {
        let color=value.defaultPaperColor ?? CreationPaperAppearance.warmIvory
        page.paperColor=color
        page.paperMaterial=CreationPaperAppearance.material(for:page.finish)
        page.creationPaperMaterial=page.paperMaterial
    }


    func setHomeAppearance(_ appearance: HomeAppearance, library: Bool = false) throws {
        guard appearance.valid, appearance.photo.map({ notebook.appearanceAssets.contains($0) || paperBackgroundAssets.contains($0) }) ?? true,
              pendingPlacement == nil, !stagingPlacement else { throw PersonalStorageError.invalid }
        try write(record: false) { value in
            if value.spaceThemeBaseline==nil {value.spaceThemeBaseline=value.currentSpaceTheme}
            Self.retainAppearancePhoto(value.homeAppearance?.photo, in: &value)
            Self.retainAppearancePhoto(value.libraryAppearance?.photo, in: &value)
            Self.retainAppearancePhoto(appearance.photo, in: &value)
            if library { value.libraryAppearance = appearance } else { value.homeAppearance = appearance }
        }
    }

    func setNotebookCoverAppearance(_ appearance: NotebookCoverAppearance, for ref: NotebookRef) throws {
        guard appearance.valid, appearance.photo.map({ notebook.appearanceAssets.contains($0) || paperBackgroundAssets.contains($0) }) ?? true,
              ref == .diary || notebook.books?.contains(where: { NotebookRef.custom($0.id) == ref }) == true,
              pendingPlacement == nil, !stagingPlacement else { throw PersonalStorageError.invalid }
        try write(record: false) { value in
            var covers = value.notebookCoverAppearances ?? [:]
            Self.retainAppearancePhoto(covers[ref.id]?.photo,in:&value)
            Self.retainAppearancePhoto(appearance.photo,in:&value)
            covers[ref.id] = appearance
            value.notebookCoverAppearances = covers
        }
    }

    /// Appearance photos share the same immutable media directory and atomic
    /// manifest transaction. They do not become journal pages or library stickers.
    private static func retainAppearancePhoto(_ asset: PaperBackgroundAsset?, in value: inout PersonalNotebook) {
        guard let asset else { return }
        var saved = value.savedAppearancePhotos ?? []
        if !saved.contains(asset) { saved.append(asset); value.savedAppearancePhotos = saved }
    }

    var reusableAppearancePhotos: [PaperBackgroundAsset] {
        var seen = Set<PaperBackgroundAsset>()
        return notebook.appearanceAssets.filter { seen.insert($0).inserted }
    }

    func importHomeAppearancePhoto(_ data: Data, draft: HomeAppearance, library: Bool = false, sceneID:String?=nil) throws -> HomeAppearance {
        guard PaperBackgroundAsset.validImage(data), pendingPlacement == nil, !stagingPlacement else {
            throw PersonalStorageError.invalid
        }
        let asset = PaperBackgroundAsset(still: Self.digest(data), movie: nil)
        var next = draft
        next.photo = asset
        next.sceneID=sceneID
        next.source = .photo
        guard next.valid else { throw PersonalStorageError.invalid }
        try withDurableMediaFiles(stills: [asset.still: data], movies: [:]) {
            try write(record: false) { value in
                if value.spaceThemeBaseline==nil {value.spaceThemeBaseline=value.currentSpaceTheme}
                Self.retainAppearancePhoto(value.homeAppearance?.photo, in: &value)
                Self.retainAppearancePhoto(value.libraryAppearance?.photo, in: &value)
                Self.retainAppearancePhoto(asset, in: &value)
                if library { value.libraryAppearance = next } else { value.homeAppearance = next }
            }
        }
        return next
    }

    func importNotebookCoverPhoto(_ data: Data, draft: NotebookCoverAppearance, for ref: NotebookRef) throws -> NotebookCoverAppearance {
        guard PaperBackgroundAsset.validImage(data), pendingPlacement == nil, !stagingPlacement,
              ref == .diary || notebook.books?.contains(where: { NotebookRef.custom($0.id) == ref }) == true else {
            throw PersonalStorageError.invalid
        }
        let asset = PaperBackgroundAsset(still: Self.digest(data), movie: nil)
        var next = draft
        next.photo = asset
        next.source = draft.source == .framed ? .framed : .photo
        guard next.valid else { throw PersonalStorageError.invalid }
        try withDurableMediaFiles(stills: [asset.still: data], movies: [:]) {
            try write(record: false) { value in
                var covers = value.notebookCoverAppearances ?? [:]
                Self.retainAppearancePhoto(covers[ref.id]?.photo,in:&value)
                Self.retainAppearancePhoto(next.photo,in:&value)
                covers[ref.id] = next
                value.notebookCoverAppearances = covers
            }
        }
        return next
    }

    func paper(_ finish: PaperFinish, day: String) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            guard Self.canEdit(day, in: $0) else { throw PersonalStorageError.invalid }
            guard page.hasContent || PageRef.isCustom(day) else {
                var finishes = $0.draftFinishes ?? [:]
                finishes[day] = finish
                $0.draftFinishes = finishes
                return
            }
            page.finish = finish
            if var style=page.compositionPaper,style.background == .color {
                switch finish {case .fine:style.grain=2;case .rough:style.grain=5;case .frosted:style.grain=0.7}
                page.compositionPaper=style
            }
            try Self.save(page, day: day, in: &$0)
        }
    }

    nonisolated static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    var paperBackgroundAssets:[PaperBackgroundAsset] {notebook.paperBackgrounds ?? []}

    /// Removing a library entry never deletes the underlying bytes here.
    /// Active, deleted and undo/redo pages all retain their original references.
    func canRemovePaperBackground(_ asset:PaperBackgroundAsset)->Bool {
        guard openingError==nil,pendingPlacement==nil,!stagingPlacement,
              paperBackgroundAssets.contains(asset) else{return false}
        for key in [MomentTemplate.defaultKey, MomentTemplate.savedKey] {
            if let data = UserDefaults.standard.data(forKey:key),
               let recipe = try? JSONDecoder().decode(MomentTemplate.self,from:data),
               recipe.background == asset { return false }
        }
        return !([notebook]+undoHistory+redoHistory).contains { snapshot in
            snapshot.appearanceAssets.contains(asset) || snapshot.pages.values.contains{$0.paperBackground==asset} ||
            (snapshot.deletedPages ?? [:]).values.contains{$0.paperBackground==asset}
        }
    }

    func removePaperBackground(_ asset:PaperBackgroundAsset)throws {
        guard canRemovePaperBackground(asset) else{throw PersonalStorageError.invalid}
        try write(record:false) {value in
            value.paperBackgrounds=(value.paperBackgrounds ?? []).filter{$0 != asset}
            try Self.validateNotebook(value)
        }
    }

    func paperMovieURL(_ key:String)->URL? {
        guard WorkPackageCodec.validDigest(key) else{return nil}
        if movieIndexRevision != contentRevision {
            movieIndex=Self.paperMovieKeys(notebook)
            movieIndexRevision=contentRevision
        }
        guard movieIndex.contains(key) else{return nil}
        let url=mediaDirectory.appendingPathComponent(key)
        return FileManager.default.fileExists(atPath:url.path) ? url:nil
    }

    /// Reopen a locally stored Live Photo as a picker-equivalent source for
    /// dynamic-sticker extraction. Both files remain content-addressed.
    func pickedLivePhoto(for layer:PersonalLayer)->PickedPaperBackground? {
        guard layer.isPhoto,let movieKey=layer.photoMovie,
              let still=bytes(layer.sticker),let movie=bytes(movieKey),
              PaperBackgroundAsset.validMovie(movie) else{return nil}
        return PickedPaperBackground(still:still,movie:movie)
    }

    @discardableResult
    func importPaperBackground(_ picked:PickedPaperBackground,day:String,framing:PaperBackgroundFraming = .initial) throws ->PaperBackgroundAsset {
        guard framing.valid,canOpen(day),!stagingPlacement,pendingPlacement==nil,
              picked.still.count<=40_000_000,let poster=Self.previewImage(picked.still) else {throw PersonalStorageError.invalid}
        if let movie=picked.movie {guard PaperBackgroundAsset.validMovie(movie) else {throw PersonalStorageError.invalid}}
        let asset=PaperBackgroundAsset(still:Self.digest(picked.still),movie:picked.movie.map(Self.digest))
        guard asset.valid else {throw PersonalStorageError.invalid}
        var movies:[String:Data]=[:]
        if let key=asset.movie,let movie=picked.movie {movies[key]=movie}
        // Once confirmed the asset joins the library permanently (undoEdit
        // deliberately preserves that library). Failed imports join neither
        // the library nor the page and leave no newly written media behind.
        try withDurableMediaFiles(stills:[asset.still:picked.still],movies:movies) {
            try write {value in
                var assets=value.paperBackgrounds ?? []
                if !assets.contains(asset){assets.append(asset);value.paperBackgrounds=assets}
                var page=Self.openPage(day,in:value)
                page.paperBackground=asset
                page.backgroundFraming=framing == .initial ? nil : framing
                page.paperColor=nil;page.compositionPaper=nil
                try Self.save(page,day:day,in:&value)
                try Self.validateNotebook(value)
            }
        }
        // The first saved render must already have its still. Warm the
        // same bounded cache used by editor/reader, only after durable save.
        if let url=thumbnailURL(asset.still) {thumbnailLoader.prime(poster,at:url,tier:.detail)}
        return asset
    }

    private func stage(_ data: Data) throws -> String {
        guard !data.isEmpty, data.count <= 40_000_000, UIImage(data: data) != nil else {
            throw PersonalStorageError.invalid
        }
        let key = Self.digest(data)
        let url = mediaDirectory.appendingPathComponent(key)
        try Self.writeImmutableBytes(data,to:url)
        return key
    }

    func bytes(_ key: String) -> Data? {
        guard key.count == 64, key.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        return try? Data(contentsOf: mediaDirectory.appendingPathComponent(key))
    }

    private nonisolated static func previewCGImage(_ data:Data)->CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
    static func previewImage(_ data: Data) -> UIImage? {
        guard let thumbnail=previewCGImage(data) else{return nil}
        return UIImage(cgImage:thumbnail)
    }

    func releasePaperPreviewMemory() {
        cache.removeAllObjects()
        thumbnailLoader.releaseMemory()
    }

    func cachedPaperImage(_ key: String) -> UIImage? {
        cache.object(forKey: key as NSString) ?? cachedThumbnail(key, tier: .detail)
    }

    func cachePaperImage(_ image: UIImage, key: String) {
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 1
        cache.setObject(image, forKey: key as NSString, cost: cost)
    }

    func paperImage(_ key: String, tier: JournalPreviewTier = .detail) async -> UIImage? {
        if tier == .detail {
            if let cached = cachedPaperImage(key) { return cached }
            guard let image = await thumbnail(key, tier: .detail), !Task.isCancelled else { return nil }
            cachePaperImage(image, key: key)
            return image
        }
        if let cached = cachedThumbnail(key, tier: tier) { return cached }
        // Editor entry can reuse a resident higher-resolution decode of the
        // same immutable asset; do not enqueue a redundant decode merely to
        // shrink a texture that is already visible and resident.
        if tier == .medium,let cached=cachedPaperImage(key) {return cached}
        return await thumbnail(key, tier: tier)
    }

    /// Each nearby sheet receives an initial resource budget before any
    /// single dense sheet fills the entire queue. No writes or extra caches.
    nonisolated static func interleavedPreviewKeys(_ rows:[[String]],limit:Int)->[String] {
        guard limit>0 else{return []}
        var seen=Set<String>(),result:[String]=[]
        let count=rows.map(\.count).max() ?? 0
        for index in 0..<count {
            for row in rows where row.indices.contains(index) {
                let key=row[index]
                if !key.isEmpty,seen.insert(key).inserted {
                    result.append(key)
                    if result.count>=limit {return result}
                }
            }
        }
        return result
    }
    private func warmPreviewRows(_ pages:[PersonalPage],limit:Int,screenPixels:CGFloat) async {
        var medium=Set<String>()
        let rows=pages.map { page -> [String] in
            var result:[String]=[]
            if let background=page.paperBackground {result.append(background.still);medium.insert(background.still)}
            let bounds=page.compositionExtent()
            let unit=screenPixels/max(1,bounds.width)
            for item in page.items where item.hasMedia && item.displayOpacity>0.04 {
                guard PaperBoardGeometry.occupied([item]).intersects(bounds) else{continue}
                result.append(item.sticker)
                if unit<=0 || NotebookReaderImageBudget.editorTier(item,unit:unit,scale:1,cropping:false) != .small {
                    medium.insert(item.sticker)
                }
            }
            return result
        }
        for key in Self.interleavedPreviewKeys(rows,limit:limit) {
            guard !Task.isCancelled else{return}
            let tier:JournalPreviewTier=medium.contains(key) ? .medium:.small
            if cachedThumbnail(key,tier:tier) != nil {continue}
            _=await thumbnail(key,tier:tier,prefetch:true)
        }
    }
    func prefetchBookCovers(_ keys:[String],around current:String,screenPixels:CGFloat=0) async {
        guard let index=keys.firstIndex(of:current) else {return}
        let neighbours=[index,index+1,index-1].filter{keys.indices.contains($0)}
        await warmPreviewRows(neighbours.map{displayPage(keys[$0])},limit:48,screenPixels:screenPixels)
    }

    func prefetchPaperNeighbours(_ day:String,screenPixels:CGFloat=0) async {
        let days=pageKeys(bookRef(day))
        guard let index=days.firstIndex(of:day) else{return}
        let neighbours=[index+1,index-1].filter{days.indices.contains($0)}
        await warmPreviewRows(neighbours.map{displayPage(days[$0])},limit:32,screenPixels:screenPixels)
    }

    nonisolated static func stickerPixelEdge(_ data: Data) -> Double? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let h = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              w > 0, h > 0 else { return nil }
        return max(w, h)
    }

    nonisolated static func freeStickerBaseEdge(cutout: Data, source: Data) -> Double? {
        if let image=CGImageSourceCreateWithData(cutout as CFData,nil),
           let props=CGImageSourceCopyPropertiesAtIndex(image,0,nil) as? [CFString:Any],
           let png=props[kCGImagePropertyPNGDictionary] as? [String:Any],
           let description=png["Description"] as? String,
           description.hasPrefix("MomentsStickerEdgeV1:"),
           let edge=Double(description.dropFirst("MomentsStickerEdgeV1:".count)),
           edge.isFinite,(0.5...108.8).contains(edge) {return edge}
        guard let cutoutEdge = stickerPixelEdge(cutout), let sourceEdge = stickerPixelEdge(source) else { return nil }
        return JournalFreeStickerImport.baseEdge(subjectPixels: cutoutEdge, sourcePixels: sourceEdge)
    }

    private let originalAspectCache=NSCache<NSString,NSNumber>()
    private func mediaAspect(_ key: String,preferCache:Bool=true) -> Double? {
        if !preferCache,let aspect=originalAspectCache.object(forKey:key as NSString) {return aspect.doubleValue}
        if preferCache,let image = cachedPaperImage(key) {
            return Double(image.size.width / max(1, image.size.height))
        }
        guard let url = thumbnailURL(key), let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let h = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              w > 0, h > 0 else { return nil }
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let aspect=(5...8).contains(orientation) ? h / w : w / h
        originalAspectCache.countLimit=512
        originalAspectCache.setObject(NSNumber(value:aspect),forKey:key as NSString)
        return aspect
    }

    func image(_ key: String) -> UIImage? {
        if let image = cachedPaperImage(key) { return image }
        guard let data = bytes(key), let image = Self.previewImage(data) else { return nil }
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 1
        cache.setObject(image, forKey: key as NSString, cost: cost)
        return image
    }

    // V1 photos were stored as bare media references. Recover their real
    // proportions from metadata; never rewrite the original file.
    private func hydrateLegacyPhotoGeometry(_ value: PersonalNotebook) -> PersonalNotebook {
        func pageGeometry(_ page: PersonalPage) -> PersonalPage {
            var result = page
            var shift: Double = 0
            for index in result.items.indices {
                var item = result.items[index]
                guard item.isPhoto, item.photoAspect == nil else { continue }
                guard let source = CGImageSourceCreateWithURL(mediaDirectory.appendingPathComponent(item.sticker) as CFURL, nil),
                      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                      let w = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
                      let h = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
                      w > 0, h > 0 else { continue }
                let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
                let oldHeight = Double(item.logicalSize().height)
                item.photoAspect = (5...8).contains(orientation) ? h / w : w / h
                let newHeight = Double(item.logicalSize().height)
                item.at.y += (shift + (newHeight - oldHeight) / 2) / 340
                shift += newHeight - oldHeight
                result.items[index] = item
            }
            return result
        }
        var next = value
        next.pages = value.pages.mapValues(pageGeometry)
        next.deletedPages = value.deletedPages?.mapValues(pageGeometry)
        return next
    }

    @discardableResult
    func keepLivePhoto(_ picked:PickedPaperBackground,day:String)throws->PersonalLayer {
        guard let first=try keepLivePhotos([picked],day:day).first else{throw PersonalStorageError.invalid}
        return first
    }

    /// Stage all successfully loaded pairs, then insert in one page/undo transaction.
    /// A failure must not leave newly written unreferenced media.
    func keepLivePhotos(_ picked:[PickedPaperBackground],day:String,cameraAspect:JournalCameraAspect?=nil,automatic:Bool=false)throws->[PersonalLayer] {
        guard picked.allSatisfy({$0.movie != nil}) else{throw PersonalStorageError.invalid}
        return try keepMediaBatch(picked,day:day,cameraAspect:cameraAspect,automatic:automatic)
    }

    /// Static, Live Photo and ordinary video all share one durable transaction.
    func keepMediaBatch(_ picked:[PickedPaperBackground],day:String,cameraAspect:JournalCameraAspect?=nil,automatic:Bool=true,natural:Bool=false)throws->[PersonalLayer] {
        guard canOpen(day) else{throw PersonalStorageError.invalid}
        let (stills,movies,incoming)=try prepareImportedMedia(picked,cameraAspect:cameraAspect)
        var added:[PersonalLayer]=[]
        try withDurableMediaFiles(stills:stills,movies:movies,recoverableImport:true,prevalidatedStills:true) {
            try write {value in
                var page=Self.openPage(day,in:value)
                added=try insertOrdinaryBatch(incoming,page:&page,automatic:automatic,natural:natural)
                try Self.save(page,day:day,in:&value)
                try Self.validateNotebook(value)
            }
        }
        return added
    }

    private func prepareImportedMedia(_ picked:[PickedPaperBackground],cameraAspect:JournalCameraAspect?=nil,maximumCount:Int=12)throws->([String:Data],[String:Data],[PersonalLayer]) {
        guard !stagingPlacement,pendingPlacement==nil else{throw PersonalStorageError.invalid}
        return try Self.prepareImportedBytes(picked,cameraAspect:cameraAspect,maximumCount:maximumCount)
    }

    private nonisolated static func prepareImportedBytes(_ picked:[PickedPaperBackground],cameraAspect:JournalCameraAspect?=nil,maximumCount:Int=12,cancellable:Bool=false)throws->([String:Data],[String:Data],[PersonalLayer]) {
        guard (1...maximumCount).contains(picked.count),
              picked.reduce(0,{$0+$1.still.count+($1.movie?.count ?? 0)})<=128_000_000 else{throw PersonalStorageError.invalid}
        var stills:[String:Data]=[:],movies:[String:Data]=[:]
        var incoming:[PersonalLayer]=[]
        for pair in picked {
            if cancellable {try Task.checkCancellation()}
            let geometry=try pair.preparingImportGeometry().importGeometry
            guard let geometry else{throw PersonalStorageError.invalid}
            let aspect=geometry.aspect,stillKey=geometry.stillKey
            stills[stillKey]=pair.still
            var layer=PersonalLayer(sticker:stillKey,at:.center,kind:.photo)
            layer.photoAspect=aspect
            if let cameraAspect=pair.cameraAspect ?? cameraAspect,let window=cameraAspect.window(source:layer.photoAspect ?? 1) {
                layer.crop=PhotoCrop(x:window.minX,y:window.minY,width:window.width,height:window.height)
            }
            if let movie=pair.movie {
                guard let movieKey=geometry.movieKey else{throw PersonalStorageError.invalid}
                movies[movieKey]=movie;layer.photoMovie=movieKey
            }
            incoming.append(layer)
        }
        return (stills,movies,incoming)
    }

    /// The destination and imported resources become visible in one manifest
    /// transaction. An import failure cannot leave an empty page or mutate
    /// the legacy dated Diary entry.
    func createImportedPage(_ picked:[PickedPaperBackground],in ref:NotebookRef,
                            day:String=PersonalDay.today,newBook:JournalBook?=nil,automatic:Bool=true,
                            template:MomentTemplate?=nil,stickerIDs:[String]=[],
                            extracted:[JournalLayoutPreparedMedia]=[],collect:Bool=false,mediaOrder:[Int]?=nil,
                            layoutChoice:JournalDirectLayout.Choice?=nil,dailyRecords:[DailyStickerRecord]=[],
                            month:JournalCreationMonth?=nil)throws->(key:String,layers:[PersonalLayer]) {
        guard layoutChoice==nil || (automatic && template==nil) else{throw PersonalStorageError.invalid}
        let containsOriginal = !picked.isEmpty || extracted.contains { item in
            if case .photo = item {return true}
            return false
        }
        let limit=template != nil ? 100 : (!automatic && !containsOriginal ? JournalFreeStickerImport.limit : 12)
        // A collection may contain planned stickers. Generating a notebook
        // page from that day's own records must preserve their day key.
        let fromDaily = !dailyRecords.isEmpty && picked.isEmpty && extracted.isEmpty &&
            stickerIDs.isEmpty && dailyRecords.allSatisfy{$0.day==day}
        guard PersonalDay.date(day) != nil,day<=PersonalDay.today || fromDaily,
              !stagingPlacement,pendingPlacement==nil,
              picked.count+stickerIDs.count+extracted.count+dailyRecords.count+(month?.journalMarks.count ?? 0)<=limit,
              month==nil || (template != nil && picked.isEmpty && stickerIDs.isEmpty && extracted.isEmpty && (!dailyRecords.isEmpty || month?.journalMarks.isEmpty == false) && mediaOrder==nil)
              else{throw PersonalStorageError.invalid}
        if !picked.isEmpty && !extracted.isEmpty {
            let all=picked.map{JournalLayoutPreparedMedia.photo($0)}+extracted
            guard JournalImportBudget.fits(adding:0,occupied:JournalLayoutPreparedMedia.uniqueByteCounts(all)) else{throw PersonalStorageError.invalid}
        }
        var (stills,movies,incoming)=picked.isEmpty ? ([:],[:],[]) : try prepareImportedMedia(picked,maximumCount:template == nil ? 12:100)
        let prepared=try prepareCreationMedia(extracted)
        stills.merge(prepared.stills){current,_ in current}
        movies.merge(prepared.movies){current,_ in current}
        incoming.append(contentsOf:prepared.layers)
        incoming.append(contentsOf:try creationStickerLayers(stickerIDs))
        incoming.append(contentsOf:try creationDailyLayers(dailyRecords))
        incoming.append(contentsOf:try journalMonthLayers(month))
        incoming=try Self.orderedCreationLayers(incoming,order:mediaOrder)
        guard !incoming.isEmpty || template != nil else{throw PersonalStorageError.invalid}
        let id:UUID
        switch ref {
        case .diary:
            guard newBook==nil else{throw PersonalStorageError.invalid}
            id=JournalBook.diaryID
        case .custom(let bookID):
            guard newBook.map({$0.id==bookID && !$0.archived && !$0.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && $0.pageOrder.isEmpty && $0.lastPage==nil && bookID != JournalBook.diaryID}) ?? books.contains(where:{$0.id==bookID}) else{throw PersonalStorageError.invalid}
            id=bookID
        }
        let pageID=UUID(),key=PageRef.notebook(bookID:id,pageID:pageID).key
        var added:[PersonalLayer]=[]
        try withDurableMediaFiles(stills:stills,movies:movies,recoverableImport:true,prevalidatedStills:extracted.isEmpty) {
            try write(record:false) { value in
                if let newBook {
                    guard !(value.books ?? []).contains(where:{$0.id==id}) else{throw PersonalStorageError.invalid}
                    value.books=(value.books ?? [])+[newBook]
                } else if ref == .diary,!(value.books ?? []).contains(where:{$0.id==id}) {
                    value.books=(value.books ?? [])+[JournalBook(id:id,name:"Diary",finish:value.defaultFinish ?? .fine)]
                }
                guard let index=value.books?.firstIndex(where:{$0.id==id && !$0.archived}),
                      let book=value.books?[index] else{throw PersonalStorageError.invalid}
                var page=PersonalPage(finish:ref == .diary ? (value.defaultFinish ?? .fine):book.finish)
                if template==nil {Self.applyCreationColor(&page,in:value)}
                page.paperRatio=ref == .diary ? Self.diaryPaperRatio(in:value):book.fixedPaperRatio
                if let template {
                    let slots=try creationTemplateSlotPlan(template,source:page,incomingCount:incoming.count,
                        month:month,dateKeys:dailyRecords.map(\.day)+(month?.journalDays ?? []),types:incoming.map(\.isSticker))
                    let assigned=slots.assignments(for:incoming)
                    page.items=incoming
                    page=try studioProposal(template,source:page,keeping:Set(assigned.keys),slotAssignments:assigned)
                    let ids=Set(incoming.map(\.id))
                    added=page.retainedItems.filter{ids.contains($0.id)}
                } else {
                    added=try insertOrdinaryBatch(incoming,page:&page,automatic:automatic,natural:!automatic,layoutChoice:layoutChoice)
                }
                guard added.count==incoming.count else{throw PersonalStorageError.invalid}
                for key in stickerIDs+dailyRecords.map(\.asset) {value.stickers[key]?.lastUsed = .now}
                if collect {try registerCreationStickers(prepared.records,in:&value,scope:nil,day:day)}
                try recordNewPageExtractions(prepared.records,stills:prepared.stills,day:day,in:&value)
                value.books?[index].pageOrder.append(pageID)
                value.books?[index].lastPage=pageID
                value.books?[index].updated = .now
                value.pages[key]=page
                if ref == .diary {
                    var names=value.pageNames ?? [:]
                    names[key]=day;value.pageNames=names;value.diaryLastPage=key
                }
                try Self.save(page,day:key,in:&value)
                try Self.validateNotebook(value)
            }
        }
        return (key,added)
    }

    func keepDynamicSticker(_ result:DynamicStickerResult,day:String)throws->PersonalLayer {
        guard let first=try keepDynamicStickers([result],day:day).first else{throw PersonalStorageError.invalid}
        return first
    }

    func keepDynamicStickers(_ results:[DynamicStickerResult],day:String,collection:UUID?=nil,
                             insertIntoPage:Bool=true,recordDaily:Bool=true,assignDefault:Bool=false,automatic:Bool=true)throws->[PersonalLayer] {
        guard (1...JournalFreeStickerImport.limit).contains(results.count),canOpen(day),!stagingPlacement,pendingPlacement==nil,
              !(assignDefault && collection != nil),
              collection.map({id in (notebook.stickerCollections ?? []).contains(where:{$0.id==id})}) ?? true else {
            throw PersonalStorageError.invalid
        }
        var created:[URL]=[]
        func staged(_ data:Data)throws->String {
            let key=Self.digest(data),url=mediaDirectory.appendingPathComponent(key)
            let existed=FileManager.default.fileExists(atPath:url.path)
            let digest=try stage(data)
            if !existed {created.append(url)}
            return digest
        }
        do {
            var incoming:[PersonalLayer]=[]
            var records:[(String,String,JournalDynamicSticker)]=[]
            for result in results {
                guard (2...36).contains(result.frames.count),
                      result.frames.reduce(0,{$0+$1.count})<=24_000_000,
                      PaperBackgroundAsset.validMovie(result.movie) else{throw PersonalStorageError.invalid}
                let keys=try result.frames.map(staged),still=try staged(result.still)
                let movie=Self.digest(result.movie),url=mediaDirectory.appendingPathComponent(movie)
                let existed=FileManager.default.fileExists(atPath:url.path)
                try Self.writeImmutableBytes(result.movie,to:url)
                if !existed {created.append(url)}
                let sequence=JournalDynamicSticker(frames:keys,fps:result.fps,sourceMovie:movie)
                guard sequence.valid,let key=keys.first,let image=UIImage(data:result.frames[0]),image.size.height>0 else{throw PersonalStorageError.invalid}
                var layer=PersonalLayer(sticker:key,at:.center,sourcePhoto:still)
                layer.stickerAspect=Double(image.size.width/image.size.height);layer.dynamicSticker=sequence
                layer.templateStickerBaseEdge=Self.freeStickerBaseEdge(cutout:result.frames[0],source:result.still)
                incoming.append(layer);records.append((key,still,sequence))
            }
            var added:[PersonalLayer]=[]
            try write {value in
                if insertIntoPage {
                    var page=Self.openPage(day,in:value)
                    added=try insertOrdinaryBatch(incoming,page:&page,automatic:false,natural:true)
                    try Self.save(page,day:day,in:&value)
                }
                for (key,still,sequence) in records {
                    // A first-frame digest can also belong to a static sticker
                    // or another clip. Never overwrite that record's provenance.
                    if let existing=value.stickers[key] {
                        guard existing.dynamicSticker==sequence,existing.sourcePhoto==still else{throw PersonalStorageError.invalid}
                        value.stickers[key]?.lastUsed = .now
                        if let collection {value.stickers[key]?.collectionID=collection}
                        else if assignDefault {value.stickers[key]?.collectionID=nil}
                    } else {
                        guard value.retainedDailyStickers?[key]==nil else{throw PersonalStorageError.invalid}
                        var record=PersonalSticker(id:key,sourcePhoto:still,day:day,created:.now)
                        if let cutout=bytes(key),let original=bytes(still) {record.freeImportBaseEdge=Self.freeStickerBaseEdge(cutout:cutout,source:original)}
                        record.dynamicSticker=sequence
                        if let collection {record.collectionID=collection}
                        value.stickers[key]=record
                    }
                }
                if recordDaily,PersonalDay.date(day) != nil {
                    var daily=value.dailyStickers ?? []
                    var seen=Set(daily.filter{$0.day==day}.map{"\($0.asset):\($0.source)"})
                    var bySource=Self.dailySourceMetadata(daily,day:day)
                    for (key,still,_) in records where seen.insert("\(key):\(still)").inserted {
                        let details=bySource[still] ?? DailyPhotoMetadata.camera(at:.now,zone:.current)
                        bySource[still]=details
                        daily.append(DailyStickerRecord(id:UUID(),day:day,asset:key,source:still,
                            recorded:.now,metadata:details))
                    }
                    value.dailyStickers=daily
                }
                try Self.validateNotebook(value)
            }
            return added
        } catch {
            let retained=Self.referencedKeys(notebook)
            for url in created where !retained.contains(url.lastPathComponent) {try? FileManager.default.removeItem(at:url)}
            throw error
        }
    }

    func addEmptyPhotoFrame(day:String)throws->PersonalLayer {
        var layer=PersonalLayer(sticker:"",at:.center,kind:.photo)
        layer.emptyPhotoFrame=true;layer.photoAspect=1;layer.photoFrameWidth=118;layer.photoFrameHeight=118
        layer.photoRatioLocked=true;layer.photoFrame = .white
        try write {value in
            var page=Self.openPage(day,in:value)
            let requested=page.nextPosition(size:layer.logicalSize(),topIfEmpty:true)
            if page.fixedBounds != nil {
                guard let position=page.clampedFixedPosition(for:layer,near:LayerPoint(x:0.5,y:Double(page.fixedBounds!.midY)/340)) else{throw PersonalStorageError.paperOverflow}
                layer.at=position
            } else {layer.at=requested}
            page.items.append(layer);try Self.save(page,day:day,in:&value)
            try Self.validateNotebook(value)
        }
        return layer
    }

    func keepPhoto(_ data: Data, day: String) throws {
        _ = try keepPhotos([data], day: day)
    }

    /// Ordinary layout changes are one notebook transaction. Regenerate from
    /// the exact saved page, and never accept caller-authored geometry.
    func commitStagedDirectBatch(_ staged:StagedLayoutMedia,day:String,group:UUID?=nil)throws->[PersonalLayer] {
        var added:[PersonalLayer]=[]
        try withDurableLayoutFiles(staged) {
            try write {value in
                try validateLayoutMedia(staged,source:staged.source,day:day,in:value)
                var page=Self.openPage(day,in:value)
                if let group {
                    page=try JournalDirectLayout.expanded(page,group:group,incoming:staged.layers)
                    let ids=Set(staged.layers.map(\.id))
                    added=page.items.filter{ids.contains($0.id)}
                } else {
                    added=try insertOrdinaryBatch(staged.layers,page:&page,automatic:true)
                }
                try Self.save(page,day:day,in:&value)
                for key in staged.keys {value.stickers[key]?.lastUsed = .now}
                try Self.validateNotebook(value)
            }
        }
        return added
    }

    private typealias CreationStickerRecord=(String,String,JournalDynamicSticker?,JournalDeferredStickerMotion?)

    private func prepareCreationMedia(_ prepared:[JournalLayoutPreparedMedia])throws->
        (stills:[String:Data],movies:[String:Data],layers:[PersonalLayer],records:[CreationStickerRecord]) {
        if prepared.contains(where:{if case .photo = $0 {return true};return false}) {
            guard !stagingPlacement,pendingPlacement==nil else{throw PersonalStorageError.invalid}
        }
        return try Self.prepareCreationBytes(prepared)
    }

    private nonisolated static func prepareCreationBytes(_ prepared:[JournalLayoutPreparedMedia],cancellable:Bool=false)throws->
        (stills:[String:Data],movies:[String:Data],layers:[PersonalLayer],records:[CreationStickerRecord]) {
        if cancellable {try Task.checkCancellation()}
        guard JournalImportBudget.fits(adding:0,occupied:JournalLayoutPreparedMedia.uniqueByteCounts(prepared)) else{throw PersonalStorageError.invalid}
        var stills:[String:Data]=[:],movies:[String:Data]=[:]
        var incoming:[PersonalLayer]=[]
        var records:[CreationStickerRecord]=[]
        for item in prepared {
            if cancellable {try Task.checkCancellation()}
            let sticker:JournalLayoutPreparedSticker
            switch item {
            case .photo(let asset):
                // Original fallback uses the same lossless source geometry and
                // camera framing as a regular import, including still captures.
                guard asset.still.count<=40_000_000 else{throw PersonalStorageError.invalid}
                let (photoStills,photoMovies,photoLayers)=try Self.prepareImportedBytes([asset],cancellable:cancellable)
                guard let layer=photoLayers.first else{throw PersonalStorageError.invalid}
                stills.merge(photoStills){_,new in new}
                movies.merge(photoMovies){_,new in new}
                incoming.append(layer);continue
            case .sticker(let extracted):sticker=extracted
            }
            let original:Data,firstFrame:Data,sequence:JournalDynamicSticker?
            var deferred:JournalDeferredStickerMotion?=nil
            switch sticker {
            case .still(let source,let cutout):
                original=source;firstFrame=cutout;sequence=nil
            case .motion(let result):
                guard let first=result.frames.first,PaperBackgroundAsset.validMovie(result.movie) else{throw PersonalStorageError.invalid}
                let movieKey=Self.digest(result.movie);movies[movieKey]=result.movie
                original=result.still;firstFrame=first
                if let job=result.deferred {
                    guard result.frames.count==1,job.valid,!job.failed,job.poster==Self.digest(first),
                          job.original==Self.digest(original),job.sourceMovie==movieKey else{throw PersonalStorageError.invalid}
                    sequence=nil;deferred=job
                } else {
                    guard (2...36).contains(result.frames.count),result.frames.reduce(0,{$0+$1.count})<=24_000_000 else{throw PersonalStorageError.invalid}
                    let keys=result.frames.map{data in
                        let key=Self.digest(data);stills[key]=data;return key
                    }
                    let motion=JournalDynamicSticker(frames:keys,fps:result.fps,sourceMovie:movieKey)
                    guard motion.valid else{throw PersonalStorageError.invalid}
                    sequence=motion
                }
            }
            guard let image=Self.previewCGImage(firstFrame),image.height>0,
                  Self.previewCGImage(original) != nil else{throw PersonalStorageError.invalid}
            let key=Self.digest(firstFrame),source=Self.digest(original)
            stills[key]=firstFrame;stills[source]=original
            var layer=PersonalLayer(sticker:key,at:.center,sourcePhoto:source)
            layer.stickerAspect=Double(image.width)/Double(image.height);layer.dynamicSticker=sequence
            layer.templateStickerBaseEdge=Self.freeStickerBaseEdge(cutout:firstFrame,source:original)
            layer.deferredMotion=deferred
            incoming.append(layer);records.append((key,source,sequence,deferred))
        }
        return (stills,movies,incoming,records)
    }

    private nonisolated static func orderedCreationLayers(_ layers:[PersonalLayer],order:[Int]?)throws->[PersonalLayer] {
        guard let order else{return layers}
        guard order.count==layers.count,Set(order)==Set(layers.indices) else{throw PersonalStorageError.invalid}
        return order.map{layers[$0]}
    }

    private func creationAssetAvailable(_ key:String,preview:Bool)->Bool {
        if !preview {return bytes(key) != nil}
        guard let url=thumbnailURL(key) else{return false}
        return FileManager.default.fileExists(atPath:url.path)
    }

    private func creationStickerLayers(_ ids:[String],preview:Bool=false)throws->[PersonalLayer] {
        try ids.map { id in
            guard let item=notebook.stickers[id] ?? notebook.retainedDailyStickers?[id],
                  creationAssetAvailable(item.displayAsset,preview:preview) else{throw PersonalStorageError.invalid}
            var layer=item.snapshotLayer(source:item.sourcePhoto,at:.center)
            layer.stickerAspect=mediaAspect(layer.sticker,preferCache:false).map{min(100,max(0.01,$0))}
            return layer
        }
    }

    /// Resolve record UUIDs against the live manifest, not the asset hash.
    /// A collection deletion retains the daily asset; a record deletion fails.
    private func creationDailyLayers(_ records:[DailyStickerRecord],preview:Bool=false)throws->[PersonalLayer] {
        guard Set(records.map(\.id)).count==records.count else{throw PersonalStorageError.invalid}
        guard !records.isEmpty else{return []}
        let live=Dictionary(grouping:notebook.dailyStickers ?? [],by:\.id)
        var checked=Set<String>()
        func available(_ key:String)->Bool {
            if checked.contains(key) {return true}
            guard creationAssetAvailable(key,preview:preview) else{return false}
            checked.insert(key)
            return true
        }
        return try records.map { snapshot in
            guard let record=live[snapshot.id]?.first,record==snapshot,available(record.asset),
                  available(record.source) else{throw PersonalStorageError.invalid}
            let sticker=notebook.stickers[record.asset] ?? notebook.retainedDailyStickers?[record.asset]
            var layer=sticker?.snapshotLayer(source:record.source,at:.center) ??
                PersonalLayer(sticker:record.asset,at:.center,sourcePhoto:record.source)
            guard available(layer.sticker) else{throw PersonalStorageError.invalid}
            layer.stickerAspect=mediaAspect(layer.sticker,preferCache:false).map{min(100,max(0.01,$0))}
            layer.dailyPlacementEvent=DailyPlacementEvent(record)
            return layer
        }
    }

    func creationReferenceSnapshot(stickers:[String],records:[DailyStickerRecord])throws->JournalCreationReferenceSnapshot {
        let layers=try creationStickerLayers(stickers,preview:true)+creationDailyLayers(records,preview:true)
        return JournalCreationReferenceSnapshot(stickerIDs:stickers,dailyIDs:records.map(\.id),layers:layers)
    }

    func creationTargetRatio(_ submission:JournalCreationSubmission)->JournalPaperRatio {
        if let baseline=submission.baseline {return baseline.paperRatio ?? .portrait}
        return submission.newBook?.fixedPaperRatio ?? bookPaperRatio(submission.notebook)
    }

    /// Called on MainActor immediately before the existing durable transaction.
    /// A changed target or referenced appearance cannot silently substitute
    /// different input or shift a calendar slot after the user chose a card.
    func validateCreationIntent(_ submission:JournalCreationSubmission)throws {
        if let ratio=submission.expectedPaperRatio,creationTargetRatio(submission) != ratio {throw PersonalStorageError.invalid}
        if let key=submission.page {
            guard canOpen(key),bookRef(key)==submission.notebook,displayPage(key)==submission.baseline else{throw PersonalStorageError.invalid}
        } else if case .custom(let id)=submission.notebook,submission.newBook==nil {
            guard books.contains(where:{$0.id==id}) else{throw PersonalStorageError.invalid}
        }
        if let expected=submission.referenceSnapshot {
            guard expected.matches(stickers:submission.stickers,records:submission.dailyRecords),
                  try creationReferenceSnapshot(stickers:submission.stickers,records:submission.dailyRecords)==expected else{throw PersonalStorageError.invalid}
        }
        if let expected=submission.expectedSlots {
            guard let recipe=submission.template else{throw PersonalStorageError.invalid}
            var source=submission.baseline ?? PersonalPage()
            if submission.baseline==nil {source.paperRatio=creationTargetRatio(submission)}
            let count=submission.originals.count+submission.extracted.count+submission.stickers.count+submission.dailyRecords.count
            let days=submission.dailyRecords.map(\.day)+(submission.month?.journalDays ?? [])
            let actual=try creationTemplateSlotPlan(recipe,source:source,incomingCount:count+(submission.month?.journalMarks.count ?? 0),month:submission.month,dateKeys:days,types:submission.orderedStudioTypes,liftable:submission.liftableStudioInputs)
            guard actual==expected else{throw PersonalStorageError.invalid}
        }
    }

    func creationTemplateSlotPlan(_ recipe:MomentTemplate,source:PersonalPage,incomingCount:Int,
                                  month:JournalCreationMonth?=nil,dateKeys:[String]=[],types:[Bool]?=nil,liftable:Set<Int>=[])throws->JournalCreationTemplateSlotPlan {
        guard recipe.valid,(0...100).contains(incomingCount) else{throw PersonalStorageError.invalid}
        let paper=source.fixedBounds ?? JournalPaperRatio.portrait.extent
        if let definition=recipe.calendarDefinition {
            guard definition.slots(in:paper)?.count==recipe.capacity else{throw PersonalStorageError.paperOverflow}
        }
        var slots=studioAvailableSlots(recipe,source:source)
        let previous=source.studio == nil ? []:source.studioMediaCandidates.filter{
            $0.studioSlotIndex != nil || $0.studioInstanceMember == true
        }
        var result=JournalCreationTemplateSlotPlan()
        if let month {
            guard dateKeys.count==incomingCount,let dateSlots=month.slotIndices(recipe:recipe,paper:paper) else{throw PersonalStorageError.invalid}
            for (offset,day) in dateKeys.enumerated() {
                guard let index=dateSlots[day],
                      let position=slots.firstIndex(of:index) else{throw PersonalStorageError.invalid}
                result.incoming[offset]=index
                slots.remove(at:position)
            }
        }
        // Date slots represent dates, not arbitrary spare capacity. When
        // replacing an existing template with a month, its prior members
        // remain recoverable in the tray rather than filling missing days.
        if month==nil {
            if recipe.hasTypedSlots,let types {
                guard types.count==incomingCount else{throw PersonalStorageError.invalid}
                let mapping=recipe.routes(previous.map(\.isSticker)+types,available:slots,existing:previous,
                    keep:source.studio==recipe,canLift:Set(liftable.map{$0+previous.count}))
                for (offset,slot) in mapping {
                    if offset<previous.count {result.previous[previous[offset].id]=slot}
                    else {result.incoming[offset-previous.count]=slot}
                }
                return result
            }
            let positions=JournalTemplateSelection.positions(slots,for:recipe,existing:previous,
                sameTemplate:source.studio==recipe,additional:incomingCount)
            for (prior,slot) in zip(previous,positions) {result.previous[prior.id]=slot}
            for (offset,slot) in positions.dropFirst(previous.count).enumerated() {result.incoming[offset]=slot}
        }
        return result
    }

    /// Snapshot geometry for the existing native layout gallery. No files or
    /// manifest are written; real store validation still runs at commit.
    func creationLayoutPreview(_ submission:JournalCreationSubmission)throws->PersonalPage {
        guard submission.originals.count+submission.extracted.count+submission.stickers.count+submission.dailyRecords.count<=100 else{
            throw PersonalStorageError.invalid
        }
        var page=PersonalPage()
        page.paperRatio=submission.baseline?.paperRatio ?? submission.newBook?.fixedPaperRatio ?? bookPaperRatio(submission.notebook)
        let originals=submission.originals.isEmpty ? [] : try prepareImportedMedia(submission.originals,maximumCount:100).2
        let subjects=try prepareCreationMedia(submission.extracted).layers
        let stickers=try creationStickerLayers(submission.stickers)
        let records=try creationDailyLayers(submission.dailyRecords)
        page.items=try Self.orderedCreationLayers(originals+subjects+stickers+records,order:submission.mediaOrder)
        return page
    }

    /// Capture reference metadata on the store actor. Decode and solve using
    /// immutable values away from the UI; the durable commit revalidates.
    func prepareCreationStylePreview(_ submission:JournalCreationSubmission,reusing:PersonalPage?=nil) async throws->(page:PersonalPage,allowed:Set<String>,placementBounds:[String:CGRect]) {
        let count=submission.originals.count+submission.extracted.count+submission.stickers.count+submission.dailyRecords.count
        guard (1...100).contains(count),!stagingPlacement,pendingPlacement==nil else{throw PersonalStorageError.invalid}
        try validateCreationIntent(submission)
        let ratio=creationTargetRatio(submission)
        let referenceLayers:[PersonalLayer]
        if reusing == nil {
            if let snapshot=submission.referenceSnapshot {referenceLayers=snapshot.placementLayers()}
            else {referenceLayers=try creationStickerLayers(submission.stickers,preview:true)+creationDailyLayers(submission.dailyRecords,preview:true)}
        } else {referenceLayers=[]}
        let originals=submission.originals,subjects=submission.extracted,order=submission.mediaOrder,baseline=submission.baseline
        let worker=Task.detached(priority:.userInitiated) { () throws -> (page:PersonalPage,allowed:Set<String>,placementBounds:[String:CGRect]) in
            try Task.checkCancellation()
            var page=reusing ?? PersonalPage()
            page.paperRatio=ratio
            if reusing==nil {
                let photos=originals.isEmpty ? [] : try Self.prepareImportedBytes(originals,maximumCount:100,cancellable:true).2
                let extracted=try Self.prepareCreationBytes(subjects,cancellable:true).layers
                page.items=try Self.orderedCreationLayers(photos+extracted+referenceLayers,order:order)
            }
            var target=baseline ?? page
            if baseline==nil {target.items=[]}
            let members=page.items,paper=page.fixedBounds ?? JournalPaperRatio.portrait.extent
            let choices=members.count==1 ? JournalDirectLayout.singleChoices(members[0],in:paper):JournalDirectLayout.allCatalogChoices(count:members.count)
            var allowed=Set<String>(),placementBounds:[String:CGRect]=[:]
            for choice in choices {
                try Task.checkCancellation()
                if let placed=try? JournalDirectLayout.initial(members,on:target,choice:choice) {
                    allowed.insert(choice.id)
                    if baseline != nil,let bounds=placed.first?.directLayoutOuterBounds {
                        placementBounds[choice.id]=bounds
                    }
                }
            }
            try Task.checkCancellation()
            return (page,allowed,placementBounds)
        }
        return try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
    }

    private static func creationMotionMatches(_ record:PersonalSticker,motion:JournalDynamicSticker?,deferred:JournalDeferredStickerMotion?,source:String)->Bool {
        if let deferred {
            guard record.sourcePhoto==source else{return false}
            if var pending=record.deferredMotion {
                pending.failed=false
                return pending==deferred
            }
            return record.dynamicSticker?.sourceMovie==deferred.sourceMovie && record.dynamicSticker?.frames.first==deferred.poster
        }
        return record.deferredMotion==nil && record.dynamicSticker==motion && (motion==nil || record.sourcePhoto==source)
    }

    private func registerCreationStickers(_ records:[CreationStickerRecord],in value:inout PersonalNotebook,
                                          scope:UUID?,day:String,assignDefault:Bool=false)throws {
        guard scope.map({id in (value.stickerCollections ?? []).contains{$0.id==id}}) ?? true else {
            throw PersonalStorageError.invalid
        }
        for (key,source,motion,deferred) in records {
            if let existing=value.stickers[key] {
                guard Self.creationMotionMatches(existing,motion:motion,deferred:deferred,source:source) else {
                    throw PersonalStorageError.invalid
                }
                if let scope,existing.collectionID != scope {
                    value.stickers[key]?.collectionID=scope
                } else if assignDefault {value.stickers[key]?.collectionID=nil}
            } else {
                // Explicit Collect can promote a daily-only asset without
                // dropping its display settings or changing earlier records.
                if var retained=value.retainedDailyStickers?[key] {
                    guard Self.creationMotionMatches(retained,motion:motion,deferred:deferred,source:source) else{throw PersonalStorageError.invalid}
                    retained.collectionID=scope
                    value.retainedDailyStickers?[key]=nil
                    value.stickers[key]=retained
                } else {
                    var record=PersonalSticker(id:key,sourcePhoto:source,day:day,created:.now)
                    if let cutout=bytes(key),let original=bytes(source) {record.freeImportBaseEdge=Self.freeStickerBaseEdge(cutout:cutout,source:original)}
                    record.dynamicSticker=motion;record.deferredMotion=deferred;record.collectionID=scope
                    value.stickers[key]=record
                }
            }
        }
    }

    // Re-extracting another subject from the same original must not undo a
    // place edit (including a removal). Never share metadata between days.
    private static func dailySourceMetadata(_ records:[DailyStickerRecord],day:String)->[String:DailyPhotoMetadata] {
        var result:[String:DailyPhotoMetadata]=[:]
        for record in records where record.day==day && result[record.source]==nil {result[record.source]=record.metadata}
        return result
    }

    // Called inside the same durable page transaction. The daily collection
    // records new extraction, not every ordinary photo or library reference.
    private func recordNewPageExtractions(_ extracted:[CreationStickerRecord],stills:[String:Data],
                                          day:String,in value:inout PersonalNotebook)throws {
        guard !extracted.isEmpty else{return}
        guard PersonalDay.date(day) != nil,day<=PersonalDay.today else{throw PersonalStorageError.invalid}
        var records=value.dailyStickers ?? []
        var seen=Set(records.filter{$0.day==day}.map{$0.asset+":"+$0.source})
        var retained=value.retainedDailyStickers ?? [:]
        var bySource=Self.dailySourceMetadata(records,day:day)
        for (key,source,motion,deferred) in extracted {
            if let existing=value.stickers[key] ?? retained[key] {
                guard Self.creationMotionMatches(existing,motion:motion,deferred:deferred,source:source) else{throw PersonalStorageError.invalid}
            }
            guard seen.insert(key+":"+source).inserted else{continue}
            guard let original=stills[source] else{throw PersonalStorageError.invalid}
            let now=Date()
            if value.stickers[key]==nil,retained[key]==nil {
                var sticker=PersonalSticker(id:key,sourcePhoto:source,day:day,created:now)
                if let cutout=stills[key] {sticker.freeImportBaseEdge=Self.freeStickerBaseEdge(cutout:cutout,source:original)}
                sticker.dynamicSticker=motion;sticker.deferredMotion=deferred
                retained[key]=sticker
            }
            let details=bySource[source] ?? DailyPhotoMetadata.read(original,override:nil)
            bySource[source]=details
            records.append(DailyStickerRecord(id:UUID(),day:day,asset:key,source:source,recorded:now,metadata:details))
        }
        value.dailyStickers=records
        if !retained.isEmpty {value.retainedDailyStickers=retained}
    }

    func collectCreationStickers(_ prepared:[JournalLayoutPreparedMedia],scope:UUID?,day:String,assignDefault:Bool=false)throws->[String] {
        guard (1...30).contains(prepared.count),!stagingPlacement,pendingPlacement==nil else{throw PersonalStorageError.invalid}
        let staged=try prepareCreationMedia(prepared)
        guard staged.records.count==prepared.count else{throw PersonalStorageError.invalid}
        try withDurableMediaFiles(stills:staged.stills,movies:staged.movies,recoverableImport:true) {
            try write(record:false) { value in
                try registerCreationStickers(staged.records,in:&value,scope:scope,day:day,assignDefault:assignDefault)
                try Self.validateNotebook(value)
            }
        }
        var seen=Set<String>()
        return staged.records.map{$0.0}.filter{seen.insert($0).inserted}
    }

    @discardableResult
    func recordCreationStickers(_ prepared:[JournalLayoutPreparedMedia],day:String,
                                metadata:[DailyPhotoMetadata?])throws->Int {
        // A calendar sticker does not open or edit a dated journal.
        guard PersonalDay.date(day) != nil,(1...30).contains(prepared.count),
              prepared.count==metadata.count,!stagingPlacement,pendingPlacement==nil else{throw PersonalStorageError.invalid}
        let staged=try prepareCreationMedia(prepared)
        guard staged.records.count==prepared.count else{throw PersonalStorageError.invalid}
        var added=0
        try withDurableMediaFiles(stills:staged.stills,movies:staged.movies,recoverableImport:true) {
            try write(record:false) { value in
                let newRecords=staged.records.filter{value.retainedDailyStickers?[$0.0]==nil}
                try registerCreationStickers(newRecords,in:&value,scope:nil,day:day)
                var records=value.dailyStickers ?? []
                var seen=Set(records.filter{$0.day==day}.map{$0.asset+":"+$0.source})
                var bySource=Self.dailySourceMetadata(records,day:day)
                for (index,entry) in staged.records.enumerated() {
                    let (key,source,motion,deferred)=entry
                    if let retained=value.retainedDailyStickers?[key] {
                        guard Self.creationMotionMatches(retained,motion:motion,deferred:deferred,source:source) else {
                            throw PersonalStorageError.invalid
                        }
                    }
                    guard seen.insert(key+":"+source).inserted,let bytes=staged.stills[source] else{continue}
                    let details=bySource[source] ?? DailyPhotoMetadata.read(bytes,override:metadata[index])
                    bySource[source]=details
                    records.append(DailyStickerRecord(id:UUID(),day:day,asset:key,source:source,recorded:.now,metadata:details))
                    added+=1
                }
                value.dailyStickers=records
                try Self.validateNotebook(value)
            }
        }
        return added
    }

    func appendCreationMedia(_ prepared:[JournalLayoutPreparedMedia],stickerIDs:[String],day:String,
                             expected:PersonalPage,automatic:Bool,template:MomentTemplate?=nil,collect:Bool=false,mediaOrder:[Int]?=nil,
                             layoutChoice:JournalDirectLayout.Choice?=nil,dailyRecords:[DailyStickerRecord]=[],
                             month:JournalCreationMonth?=nil)throws->[PersonalLayer] {
        guard month==nil || (template != nil && prepared.isEmpty && stickerIDs.isEmpty && (!dailyRecords.isEmpty || month?.journalMarks.isEmpty == false) && mediaOrder==nil) else{throw PersonalStorageError.invalid}
        guard layoutChoice==nil || (automatic && template==nil) else{throw PersonalStorageError.invalid}
        guard canOpen(day),displayPage(day)==expected,
              (1...(template != nil ? 100 : (!automatic ? JournalFreeStickerImport.limit : 12))).contains(prepared.count+stickerIDs.count+dailyRecords.count+(month?.journalMarks.count ?? 0)),
              !stagingPlacement,pendingPlacement==nil else{throw PersonalStorageError.invalid}
        let staged=try prepareCreationMedia(prepared)
        var entries=try staged.layers + creationStickerLayers(stickerIDs) + creationDailyLayers(dailyRecords)
        entries.append(contentsOf:try journalMonthLayers(month))
        let incoming=try Self.orderedCreationLayers(entries,order:mediaOrder)
        var added:[PersonalLayer]=[]
        let historyCount=undoHistory.count
        try withDurableMediaFiles(stills:staged.stills,movies:staged.movies,recoverableImport:true) {
            try write {value in
                var page=Self.openPage(day,in:value)
                guard page==expected else{throw PersonalStorageError.invalid}
                if let template {
                    let slots=try creationTemplateSlotPlan(template,source:page,incomingCount:incoming.count,
                        month:month,dateKeys:dailyRecords.map(\.day)+(month?.journalDays ?? []),types:incoming.map(\.isSticker))
                    let assigned=slots.assignments(for:incoming)
                    let ids=Set(incoming.map(\.id))
                    let previous=page.studio == nil ? []:page.studioMediaCandidates.filter{
                        $0.studioSlotIndex != nil || $0.studioInstanceMember == true
                    }.map(\.id)
                    let participating=ids.union(previous)
                    page.offPaperMedia.append(contentsOf:incoming)
                    page=try studioProposal(template,source:page,keeping:Set(assigned.keys),participating:participating,slotAssignments:assigned)
                    added=page.retainedItems.filter{ids.contains($0.id)}
                    guard added.count==incoming.count else{throw PersonalStorageError.invalid}
                } else if !dailyRecords.isEmpty && prepared.isEmpty && stickerIDs.isEmpty && !automatic {
                    // Preserve the original daily append contract: fit the
                    // selected records into vacant paper without moving old
                    // objects, or fail atomically so the user can retry.
                    do {
                        added=try page.arrangedBatch(incoming,columns:3)
                        page.items.append(contentsOf:added)
                        guard page.fitsPaper else{throw PersonalStorageError.paperOverflow}
                    } catch PersonalStorageError.paperOverflow {
                        throw PersonalStorageError.paperOverflow
                    }
                } else {
                    added=try insertOrdinaryBatch(incoming,page:&page,automatic:automatic,natural:!automatic,layoutChoice:layoutChoice)
                }
                let namedDay=value.pageNames?[day]
                let recordDay=PersonalDay.date(day) != nil ? day :
                    (namedDay.flatMap{PersonalDay.date($0) != nil && $0<=PersonalDay.today ? $0:nil} ?? PersonalDay.today)
                if collect {try registerCreationStickers(staged.records,in:&value,scope:nil,day:recordDay)}
                try recordNewPageExtractions(staged.records,stills:staged.stills,day:recordDay,in:&value)
                for key in stickerIDs+dailyRecords.map(\.asset) {value.stickers[key]?.lastUsed = .now}
                try Self.save(page,day:day,in:&value)
                try Self.validateNotebook(value)
            }
        }
        if collect,historyActive,undoHistory.count>=historyCount,!added.isEmpty {
            for (key,_,_,_) in staged.records where notebook.stickers[key] != nil {
                for index in undoHistory.indices {undoHistory[index].stickers[key]=notebook.stickers[key]}
            }
        }
        return added
    }

    /// One ordered mixed static/dynamic sticker import, one page transaction.
    /// Nothing is persisted before the original page and target group are checked.
    func commitImportedLayoutStickers(_ prepared:[JournalLayoutPreparedSticker],day:String,group:UUID?,expected:PersonalPage)throws->[PersonalLayer] {
        try commitImportedLayoutMedia(prepared.map{.sticker($0)},day:day,group:group,expected:expected)
    }
    func commitImportedLayoutMedia(_ prepared:[JournalLayoutPreparedMedia],day:String,group:UUID?,expected:PersonalPage)throws->[PersonalLayer] {
        guard (1...12).contains(prepared.count),displayPage(day)==expected,canOpen(day),
              !stagingPlacement,pendingPlacement==nil,
              JournalImportBudget.fits(adding:0,occupied:JournalLayoutPreparedMedia.uniqueByteCounts(prepared)) else{throw PersonalStorageError.invalid}
        let (stills,movies,incoming,records)=try prepareCreationMedia(prepared)
        var added:[PersonalLayer]=[]
        var collected:[String:PersonalSticker]=[:]
        // Keep the existing validation of all generated frames, but journal
        // their new files as well so an interrupted manifest write is safe.
        try withDurableMediaFiles(stills:stills,movies:movies,recoverableImport:true) {
            try write {value in
                var page=Self.openPage(day,in:value)
                guard page==expected else{throw PersonalStorageError.invalid}
                if let group {
                    page=try JournalDirectLayout.expanded(page,group:group,incoming:incoming)
                    let ids=Set(incoming.map(\.id));added=page.items.filter{ids.contains($0.id)}
                } else {added=try insertOrdinaryBatch(incoming,page:&page,stickers:true,automatic:true)}
                for (key,source,sequence,deferred) in records {
                    if let existing=value.stickers[key] {
                        guard Self.creationMotionMatches(existing,motion:sequence,deferred:deferred,source:source) else{throw PersonalStorageError.invalid}
                        value.stickers[key]?.lastUsed = .now
                    } else {
                        guard value.retainedDailyStickers?[key]==nil else{throw PersonalStorageError.invalid}
                        var record=PersonalSticker(id:key,sourcePhoto:source,day:day,created:.now)
                        record.dynamicSticker=sequence;record.deferredMotion=deferred;value.stickers[key]=record;collected[key]=record
                    }
                }
                try Self.save(page,day:day,in:&value)
                try Self.validateNotebook(value)
            }
        }
        // As with ordinary extracted stickers, undoing placement need not
        // remove the reusable collected asset.
        for index in undoHistory.indices {
            for (key,record) in collected where undoHistory[index].stickers[key]==nil {
                undoHistory[index].stickers[key]=record
            }
        }
        return added
    }

    func swapDirectLayoutSlots(_ first:UUID,_ second:UUID,day:String,expected:PersonalPage)throws {
        try write {value in
            let current=Self.openPage(day,in:value)
            guard current==expected else{throw PersonalStorageError.invalid}
            let next=try JournalDirectLayout.swapped(current,first:first,second:second)
            try Self.save(next,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    func removeDirectLayoutGroup(_ group:UUID,day:String,expected:PersonalPage)throws {
        try write {value in
            var current=Self.openPage(day,in:value)
            guard current==expected else{throw PersonalStorageError.invalid}
            let members=current.items.filter{$0.directLayoutGroup==group}
            guard !members.isEmpty,members.allSatisfy({$0.hasMedia && $0.locked != true}) else{throw PersonalStorageError.invalid}
            current.items.removeAll{$0.directLayoutGroup==group}
            try Self.save(current,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    func applyDirectLayoutParameter(_ parameter:JournalDirectLayout.Parameter,value:Double,ids:Set<UUID>,day:String,expected:PersonalPage)throws {
        try write {valueStore in
            let current=Self.openPage(day,in:valueStore)
            guard current==expected else{throw PersonalStorageError.invalid}
            let next=try JournalDirectLayout.styled(current,ids:ids,parameter:parameter,value:value)
            try Self.save(next,day:day,in:&valueStore)
            try Self.validateNotebook(valueStore)
        }
    }

    func applyDirectLayoutPosition(x:Double?,y:Double?,ids:Set<UUID>,day:String,expected:PersonalPage)throws {
        let next=try JournalDirectLayout.positioned(expected,ids:ids,x:x,y:y)
        try applySelectionTransform(next,source:expected,ids:ids,day:day)
    }

    func applyDirectLayout(_ choice:JournalDirectLayout.Choice,ids:Set<UUID>,day:String,expected:PersonalPage)throws {
        try write {value in
            let current=Self.openPage(day,in:value)
            guard current==expected else{throw PersonalStorageError.invalid}
            guard ids.isDisjoint(with:current.editableTemplateMemberIDs) else{throw PersonalStorageError.invalid}
            let next=try JournalDirectLayout.reflow(current,ids:ids,choice:choice)
            try Self.save(next,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    /// Add media and its first layout in the same write. Preserve existing
    /// artwork; if there is no non-overlapping fit, retain the new batch in
    /// the page's existing recoverable off-paper tray.
    private func insertOrdinaryBatch(_ incoming:[PersonalLayer],page:inout PersonalPage,stickers:Bool=false,automatic:Bool,natural:Bool=false,
                                     layoutChoice:JournalDirectLayout.Choice?=nil)throws->[PersonalLayer] {
        guard !incoming.isEmpty else{return []}
        if !automatic && incoming.contains(where: \.isSticker) {
            let stickerLayers=incoming.filter(\.isSticker)
            let other=incoming.filter{!$0.isSticker}
            guard stickerLayers.count<=JournalFreeStickerImport.limit else{throw PersonalStorageError.invalid}
            guard other.count<=12 else{throw PersonalStorageError.invalid}
            let start=page.items.count
            let others=other.isEmpty ? [] : try insertOrdinaryBatch(other,page:&page,automatic:false,natural:natural)
            let placed=try JournalFreeStickerImport.place(stickerLayers,on:page)
            page.items.append(contentsOf:placed)
            let byID=Dictionary(uniqueKeysWithValues:(others+placed).map{($0.id,$0)})
            let ordered=incoming.compactMap{byID[$0.id]}
            // Preserve original layers and the established photo/sticker
            // geometry, but retain an explicitly ordered batch on disk.
            if natural && !other.isEmpty {
                let onPaper=Set(page.items.dropFirst(start).map(\.id))
                page.items.replaceSubrange(start..<page.items.count,with:ordered.filter{onPaper.contains($0.id)})
            }
            return ordered
        }
        let empty = !page.hasContent && page.items.isEmpty
        if natural {
            do {
                let placed=try JournalNaturalLayout.place(incoming,on:page)
                page.items.append(contentsOf:placed)
                return placed
            } catch PersonalStorageError.paperOverflow where !empty {
                page.offPaperMedia.append(contentsOf:incoming)
                return incoming
            }
        }
        if automatic {
            guard incoming.count<=12 else{throw PersonalStorageError.paperOverflow}
            do {
                let placed=try JournalDirectLayout.initial(incoming,on:page,choice:layoutChoice)
                if empty && page.paperColor==nil && page.paperBackground==nil && page.compositionPaper==nil {
                    page.paperColor=JournalRGB(r:1,g:1,b:1)
                }
                page.items.append(contentsOf:placed)
                return placed
            } catch {
                // An empty page should never silently present an empty result.
                guard !empty,layoutChoice==nil else{throw error}
                page.offPaperMedia.append(contentsOf:incoming)
                return incoming
            }
        }
        let placed=try page.studioBatch(incoming,stickers:stickers,automatic:automatic)
        page.items.append(contentsOf:placed)
        return placed
    }

    func keepPhotos(_ data: [Data], day: String, automatic: Bool = false) throws -> [PersonalLayer] {
        guard !data.isEmpty else {return []}
        guard canOpen(day) else{throw PersonalStorageError.invalid}
        if displayPage(day).fixedBounds != nil && data.count>30 {throw PersonalStorageError.paperOverflow}
        var created:[URL]=[]
        var committed=false
        defer {
            if !committed {
                let retained=Self.referencedKeys(notebook)
                for url in created where !retained.contains(url.lastPathComponent) {try? FileManager.default.removeItem(at:url)}
            }
        }
        let staged = try data.map { bytes -> (String, Double) in
            guard let image = UIImage(data: bytes), image.size.height > 0 else { throw PersonalStorageError.invalid }
            let digest=Self.digest(bytes),url=mediaDirectory.appendingPathComponent(digest)
            let existed=FileManager.default.fileExists(atPath:url.path)
            let key=try stage(bytes)
            if !existed {created.append(url)}
            return (key, Double(image.size.width / image.size.height))
        }
        var added: [PersonalLayer] = []
        try write {
            var page = Self.openPage(day, in: $0)
            var seen = Set(page.photos)
            var incoming: [PersonalLayer] = []
            // Fixed pages allow deliberate repeated instances of immutable media.
            for (key, aspect) in staged where page.fixedBounds != nil || seen.insert(key).inserted {
                var object = PersonalLayer(sticker: key, at: .center)
                object.kind = .photo
                object.photoAspect = aspect
                incoming.append(object)
            }
            added = try insertOrdinaryBatch(incoming,page:&page,automatic:automatic)
            try Self.save(page, day: day, in: &$0)
        }
        committed=true
        return added
    }

    func addDecoration(_ value: JournalDecoration, day: String,motion:JournalDecorationMotion?=nil,stagger:Bool=false) throws -> PersonalLayer {
        guard VectorKitBundle.valid(value) else { throw PersonalStorageError.invalid }
        if let id=value.kitAssetID,JournalDecoration.isSupplementalArtworkID(id) {
            guard let asset=VectorKitBundle.asset(id),UIImage(named:asset.xcodeAssetName) != nil else {throw PersonalStorageError.invalid}
        }
        var object = PersonalLayer(sticker:"",at:.center,kind:.decoration)
        guard motion?.valid ?? true else{throw PersonalStorageError.invalid}
        object.decoration = value;object.decorationMotion=motion
        try write {
            var page = Self.openPage(day,in:$0)
            let requested = page.nextPosition(size: object.logicalSize(), topIfEmpty: true)
            if page.fixedBounds != nil {
                // Decorations may deliberately overlap existing artwork.
                // Fixed-paper continuous placement: small deterministic offsets,
                // no changes to earlier layers or the camera/zoom.
                let offsets:[(Double,Double)]=[(0,0),(-0.10,-0.08),(0.10,0.08),(0.10,-0.08),(-0.10,0.08),(0,-0.16),(0,0.16),(-0.19,0),(0.19,0)]
                let offset=stagger ? offsets[page.items.filter(\.isDecoration).count % offsets.count]:(0,0)
                let center=LayerPoint(x:0.5+offset.0,y:Double(page.fixedBounds!.midY)/340+offset.1)
                guard let position = page.clampedFixedPosition(for: object, near: center) else {
                    throw PersonalStorageError.paperOverflow
                }
                object.at = position
            } else { object.at = requested }
            page.items.append(object)
            try Self.save(page,day:day,in:&$0)
        }
        return object
    }

    func addText(_ text: String, day: String) throws -> PersonalLayer {
        var object = PersonalLayer(sticker: "", at: .center)
        object.kind = .text
        object.content = text
        object.autoTextWidth = true
        object.explicitTextLines = true
        return try addTextObject(object, day: day)
    }

    func addTextObject(_ value: PersonalLayer, day: String) throws -> PersonalLayer {
        guard value.isText, !(value.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PersonalStorageError.invalid
        }
        var object = value
        object.id = UUID()
        object.primaryNote = false
        try write {
            var page = Self.openPage(day, in: $0)
            let requested = page.nextPosition(size: object.logicalSize(), topIfEmpty: true)
            if page.fixedBounds != nil {
                let center=LayerPoint(x:0.5,y:Double(page.fixedBounds!.midY)/340)
                guard let free = page.clampedFixedPosition(for: object, near: center) else {
                    throw PersonalStorageError.paperOverflow
                }
                object.at = free
            } else { object.at = requested }
            page.items.append(object)
            try Self.save(page, day: day, in: &$0)
        }
        return object
    }

    // A sticker is fitted inside its slot. Its visible silhouette is not
    // the next replacement's frame. Recover the frame with the same aspect
    // and the current scale, including user adjustments and group zoom.
    static func replacementBounds(_ target:PersonalLayer,page:PersonalPage)->CGSize {
        let visible=target.logicalSize()
        guard target.isSticker,let index=target.studioSlotIndex,
              let recipe=page.studio,(0..<recipe.capacity).contains(index) else{return visible}
        let paper=page.fixedBounds ?? JournalPaperRatio.portrait.extent
        let slot=recipe.slot(index,in:paper).frame
        let w=slot.width*paper.width,h=slot.height*paper.height
        guard w>0,h>0 else{return visible}
        let scale=max(visible.width/w,visible.height/h)
        guard scale.isFinite,scale>0 else{return visible}
        return CGSize(width:w*scale,height:h*scale)
    }

    private static func fitReplacement(_ replacement:PersonalLayer,to target:PersonalLayer,page:PersonalPage)throws->PersonalLayer {
        var next=replacement
        let box=replacementBounds(target,page:page),natural=next.logicalSize()
        guard natural.width>0,natural.height>0 else{throw PersonalStorageError.paperOverflow}
        let fit=Double(min(box.width/natural.width,box.height/natural.height))
        let scale=next.displayScale*fit
        guard scale.isFinite,scale>0 else{throw PersonalStorageError.paperOverflow}
        if target.supportsFreeStickerSizing && next.supportsFreeStickerSizing {
            next=JournalFreeStickerImport.resized(next,to:next.stickerLongestEdge*fit,paper:page.fixedBounds,importing:true)
            return PaperBoardGeometry.authoredPlacement(next,in:page.fixedBounds)
        }
        let bound=target.studioSlotIndex != nil || target.calendarSlotDate != nil
        guard bound || scale>=0.25 else{throw PersonalStorageError.paperOverflow}
        next.scale=min(2.5,max(0.25,scale))
        if bound && (scale<0.25 || scale>2.5) {
            let edge=(next.templateStickerBaseEdge ?? 108.8)*scale/next.displayScale
            guard edge<=JournalFreeStickerImport.maximumStoredEdge else{throw PersonalStorageError.paperOverflow}
            next.templateStickerBaseEdge=max(JournalFreeStickerImport.minimumStoredEdge,edge)
        }
        return next
    }

    // Only template instances acquire a trim. Keep the original bytes and
    // the canvas shared by every frame of a dynamic sticker intact.
    private func templateSubject(_ layer:PersonalLayer,bytes:Data?=nil)->PersonalLayer {
        guard layer.isSticker,layer.dynamicSticker==nil,layer.templateStickerTrim==nil,
              layer.elementMask==nil,layer.stickerMask==nil,layer.refinement==nil else{return layer}
        let key=layer.sticker
        var geometry=templateAlphaCache[key]
        if geometry==nil {
            if let bytes {geometry=try? JournalStickerAlpha.analyzeCutout(bytes)}
            else if let url=thumbnailURL(key) {geometry=try? JournalStickerAlpha.analyze(url)}
            if let geometry {
                if templateAlphaCache.count>=256 {templateAlphaCache.removeAll(keepingCapacity:true)}
                templateAlphaCache[key]=geometry
            }
        }
        guard let geometry,let trim=geometry.trim else{return layer}
        var result=layer
        result.templateStickerTrim=trim;result.stickerAspect=geometry.aspect
        return result
    }

    func prepareTemplateSubjects(_ plan:JournalCreationSubmission) async {
        guard plan.template != nil else{return}
        // Keep only one full-resolution alpha scan in memory at a time.
        var layers=plan.referenceSnapshot?.layers ?? []
        if let month=plan.month {layers.append(contentsOf:month.journalMarks.values)}
        _=await dailyVisibleGeometry(layers.filter{$0.isSticker && $0.dynamicSticker==nil}.map(\.sticker))
        guard !Task.isCancelled,!plan.extracted.isEmpty else{return}
        let inputs=plan.extracted
        let work=Task.detached(priority:.userInitiated) { () -> [String:KitStickerVisibleGeometry] in
            var scanned=[String:KitStickerVisibleGeometry]()
            for item in inputs {
                if Task.isCancelled {break}
                guard case .sticker(.still(_,let cutout))=item else{continue}
                let key=Self.digest(cutout)
                if scanned[key]==nil {scanned[key]=autoreleasepool {try? JournalStickerAlpha.analyzeCutout(cutout)}}
            }
            return scanned
        }
        let geometry=await withTaskCancellationHandler(operation:{await work.value},onCancel:{work.cancel()})
        guard !Task.isCancelled else{return}
        if templateAlphaCache.count+geometry.count>256 {templateAlphaCache.removeAll(keepingCapacity:true)}
        templateAlphaCache.merge(geometry){_,current in current}
    }

    private func stickerReplacement(_ incoming:PersonalLayer,target:PersonalLayer,page:PersonalPage,bytes:Data?=nil)throws->PersonalLayer {
        var next=target.studioSlotIndex==nil ? incoming:templateSubject(incoming,bytes:bytes)
        next.id=target.id;next.at=target.at;next.angle=target.angle
        next.calendarSlotDate=target.calendarSlotDate
        next.studioSlotIndex=target.studioSlotIndex;next.studioInstanceMember=target.studioInstanceMember
        next.directLayoutGroup=target.directLayoutGroup
        next.directLayoutChoice=target.directLayoutChoice;next.directLayoutOrder=target.directLayoutOrder
        next.directLayoutGap=target.directLayoutGap;next.directLayoutMargin=target.directLayoutMargin
        next.directLayoutSlotFit=target.directLayoutSlotFit;next.directLayoutOuterBounds=target.directLayoutOuterBounds
        next.directLayoutGroupContain=target.directLayoutGroupContain
        next.directLayoutContainOverride=target.directLayoutContainOverride
        if let index=target.studioSlotIndex,let recipe=page.studio,!recipe.fitsRole(index,sticker:true) {throw PersonalStorageError.invalid}
        if target.studioSlotIndex != nil && target.isSticker {
            next.decorationMotion=target.decorationMotion
            next=next.applyingStickerAppearance(target)
            next.stickerFilter=target.stickerFilter;next.material=target.material
            next.flippedX=target.flippedX;next.flippedY=target.flippedY
            next.localStyleProperties=target.localStyleProperties
        } else if let index=target.studioSlotIndex,let recipe=page.studio {
            let bounds=page.fixedBounds ?? JournalPaperRatio.portrait.extent
            let styled=try recipe.arranged(next,index:index,in:bounds)
            next=next.applyingStickerAppearance(styled);next.stickerFilter=styled.stickerFilter
            next.flippedX=target.flippedX ?? styled.flippedX;next.flippedY=target.flippedY ?? styled.flippedY
        }
        next.objectOpacity=target.objectOpacity ?? next.objectOpacity
        next.motionPaused=next.dynamicSticker == nil ? nil:target.motionPaused
        return try Self.fitReplacement(next,to:target,page:page)
    }

    func replaceWithCollectedSticker(_ key:String,target:PersonalLayer,day:String)throws {
        guard let record=notebook.stickers[key],target.locked != true,
              target.hasMedia || target.isEmptyPhotoFrame else{throw PersonalStorageError.invalid}
        var next=record.snapshotLayer(id:target.id,source:record.sourcePhoto,at:target.at)
        next.stickerAspect=mediaAspect(next.sticker).map{min(100,max(0.01,$0))}
        next=try stickerReplacement(next,target:target,page:displayPage(day))
        try write {value in
            var page=Self.openPage(day,in:value)
            guard let i=page.items.firstIndex(where:{$0==target}),value.stickers[key]==record else{throw PersonalStorageError.invalid}
            page.items[i]=next
            try Self.save(page,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    func replaceWithReviewedSticker(_ prepared:JournalLayoutPreparedMedia,target:PersonalLayer,day:String,expected:PersonalPage)throws {
        guard canOpen(day),displayPage(day)==expected,target.locked != true,
              target.hasMedia || target.isEmptyPhotoFrame,case .sticker=prepared else{throw PersonalStorageError.invalid}
        let staged=try prepareCreationMedia([prepared])
        guard var next=staged.layers.first else{throw PersonalStorageError.invalid}
        next=try stickerReplacement(next,target:target,page:expected,bytes:staged.stills[next.sticker])
        try withDurableMediaFiles(stills:staged.stills,movies:staged.movies,recoverableImport:true) {
            try write {value in
                var page=Self.openPage(day,in:value)
                guard page==expected,let i=page.items.firstIndex(of:target) else{throw PersonalStorageError.invalid}
                page.items[i]=next
                try Self.save(page,day:day,in:&value)
                try Self.validateNotebook(value)
            }
        }
    }

    /// Mixed still/motion outcomes from the explicit dynamic review retain the
    /// existing collection and daily semantics in one durable transaction.
    func keepReviewedStickers(_ prepared:[JournalLayoutPreparedMedia],day:String,collection:UUID?=nil,
                              insertIntoPage:Bool=true,recordDaily:Bool=true,assignDefault:Bool=false)throws->[PersonalLayer] {
        guard (1...JournalFreeStickerImport.limit).contains(prepared.count),canOpen(day),!stagingPlacement,pendingPlacement==nil,
              !(assignDefault && collection != nil) else{throw PersonalStorageError.invalid}
        let staged=try prepareCreationMedia(prepared)
        guard staged.records.count==prepared.count else{throw PersonalStorageError.invalid}
        var added:[PersonalLayer]=[]
        try withDurableMediaFiles(stills:staged.stills,movies:staged.movies,recoverableImport:true) {
            try write {value in
                if insertIntoPage {
                    var page=Self.openPage(day,in:value)
                    added=try insertOrdinaryBatch(staged.layers,page:&page,automatic:false,natural:true)
                    try Self.save(page,day:day,in:&value)
                }
                try registerCreationStickers(staged.records,in:&value,scope:collection,day:day,assignDefault:assignDefault)
                if recordDaily,PersonalDay.date(day) != nil {
                    var daily=value.dailyStickers ?? []
                    var seen=Set(daily.filter{$0.day==day}.map{$0.asset+":"+$0.source})
                    var bySource=Self.dailySourceMetadata(daily,day:day)
                    for (key,source,_,_) in staged.records where seen.insert(key+":"+source).inserted {
                        let details=bySource[source] ?? DailyPhotoMetadata.camera(at:.now,zone:.current)
                        bySource[source]=details
                        daily.append(DailyStickerRecord(id:UUID(),day:day,asset:key,source:source,recorded:.now,metadata:details))
                    }
                    value.dailyStickers=daily
                }
                try Self.validateNotebook(value)
            }
        }
        return added
    }

    func replacePhoto(_ data: Data, objectID: UUID, day: String, movie:Data?=nil) throws {
        guard data.count<=40_000_000,let image=Self.previewImage(data),image.size.height>0 else{throw PersonalStorageError.invalid}
        guard movie.map(PaperBackgroundAsset.validMovie) ?? true else{throw PersonalStorageError.invalid}
        let key=Self.digest(data),movieKey=movie.map(Self.digest)
        var movies:[String:Data]=[:]
        if let movie,let movieKey {movies[movieKey]=movie}
        try withDurableMediaFiles(stills:[key:data],movies:movies) {
            try write {
                var page = Self.openPage(day, in: $0)
                guard let i = page.items.firstIndex(where: { $0.id == objectID && ($0.isPhoto || ($0.isSticker && $0.studioSlotIndex != nil)) && $0.locked != true }) else { throw PersonalStorageError.invalid }
                let original = page.items[i]
                if let index=original.studioSlotIndex,let recipe=page.studio,!recipe.fitsRole(index,sticker:false) {throw PersonalStorageError.invalid}
                let aspect = Double(image.size.width / image.size.height)
                if original.isSticker {
                    let size=Self.replacementBounds(original,page:page)
                    var replacement=PersonalLayer(id:original.id,sticker:key,at:original.at,angle:original.angle,kind:.photo)
                    replacement.photoAspect=aspect;replacement.photoMovie=movieKey
                    replacement.motionPaused=movieKey==nil ? nil:original.motionPaused
                    replacement.photoRatioLocked=true;replacement.studioSlotIndex=original.studioSlotIndex
                    replacement.studioInstanceMember=original.studioInstanceMember
                    replacement.objectOpacity=original.objectOpacity;replacement.shadow=original.shadow;replacement.material=original.material
                    replacement.flippedX=original.flippedX;replacement.flippedY=original.flippedY
                    if let recipe=page.studio,let index=original.studioSlotIndex,let paper=page.fixedBounds {
                        let spec=recipe.slot(index,in:paper)
                        replacement.photoShape=spec.shape;replacement.photoContour=spec.contour;replacement.cornerFraction=spec.corner
                        replacement.photoFrame=spec.style ?? .original
                        replacement.crop=spec.crop;replacement.photoGrade=spec.grade
                        replacement.photoFilter=spec.filter;replacement.photoBrightness=spec.brightness
                        replacement.photoSaturation=spec.saturation
                        replacement.photoBorderWidth=spec.border;replacement.photoBorderColor=spec.borderColor
                    }
                    // The recovered box includes the authored paper border.
                    let pad=replacement.photoPadding
                    let insetX=2*pad.side,insetY=pad.side+pad.bottom
                    let lower=max(0.25,max(size.width/(680+insetX),size.height/(680+insetY)))
                    let upper=min(2.5,min(size.width/(12+insetX),size.height/(12+insetY)))
                    guard lower<=upper else{throw PersonalStorageError.paperOverflow}
                    let scale=max(lower,min(1,upper))
                    replacement.scale=scale
                    replacement.photoFrameWidth=min(680,max(12,size.width/scale-insetX))
                    replacement.photoFrameHeight=min(680,max(12,size.height/scale-insetY))
                    page.items[i]=replacement
                    try Self.save(page,day:day,in:&$0)
                    try Self.validateNotebook($0)
                    return
                }
                var replacement = original
                replacement.sticker = key
                if original.sticker != key {replacement.elementMask=nil} // A different source starts un-erased; Undo restores the old source and mask.
                replacement.emptyPhotoFrame=nil
                replacement.photoMovie=movieKey;replacement.motionPaused=movieKey==nil ? nil:original.motionPaused
                replacement.photoAspect = aspect
                let prior = original.effectivePhotoCrop
                let target = original.logicalAspect
                if original.crop == nil && original.displayPhotoShape == .original && abs(aspect-target) < 0.00001 {
                    replacement.crop = nil
                } else if let rect = EditorV3Geometry.replacementWindow(prior,sourceAspect:aspect,targetAspect:target) {
                    replacement.crop = PhotoCrop(x:rect.minX,y:rect.minY,width:rect.width,height:rect.height)
                } else {
                    // A source beyond the normalized safety floor has no exact
                    // representable crop. Keep the original placement instead.
                    throw PersonalStorageError.invalid
                }
                page.items[i] = replacement
                try Self.save(page, day: day, in: &$0)
                try Self.validateNotebook($0)
            }
        }
    }

    func place(_ data: Data, original: Data?, day: String, at: LayerPoint, id: UUID = UUID()) throws -> Placement {
        guard canOpen(day) else { throw PersonalStorageError.invalid }
        let key = try stage(data)
        if let layer = page(day).layers.first(where: { $0.id == id }) {
            guard (layer.collectionStickerID ?? layer.sticker) == key else { throw PersonalStorageError.invalid }
            return Placement(day: day, layer: layer, automaticallyCollected: false)
        }
        let source = try original.map(stage) ?? notebook.stickers[key]?.sourcePhoto
        return try insert(key, source: source, day: day, at: at, id: id)
    }

    func reuse(_ key: String, day: String, at: LayerPoint, id: UUID = UUID()) throws -> Placement {
        guard let sticker = notebook.stickers[key], bytes(key) != nil else { throw PersonalStorageError.invalid }
        if let layer = page(day).layers.first(where: { $0.id == id }) {
            guard (layer.collectionStickerID ?? layer.sticker) == key else { throw PersonalStorageError.invalid }
            return Placement(day: day, layer: layer, automaticallyCollected: false)
        }
        return try insert(key, source: sticker.sourcePhoto, day: day, at: at, id: id)
    }

    private func insert(_ key: String, source: String?, day: String, at: LayerPoint, id: UUID) throws -> Placement {
        var layer = notebook.stickers[key]?.snapshotLayer(id:id,source:source,at:at)
            ?? PersonalLayer(id:id,sticker:key,at:at,sourcePhoto:source)
        // Reuse can select an edited collection asset distinct from the
        // original sticker key. Validate both, plus its retained source.
        for asset in Set([key,layer.sticker,source,layer.sourcePhoto].compactMap{$0}) {
            try verifyPlacementImage(asset)
        }
        layer.stickerAspect = mediaAspect(layer.sticker).map { min(100,max(0.01,$0)) }
        let newlyCollected=notebook.stickers[key]==nil
        let page=Self.openPage(day,in:notebook)
        layer=JournalFreeStickerImport.normalized([layer],paper:page.fixedBounds)[0]
        guard let position=page.clampedFixedPosition(for:layer,near:at) else {throw PersonalStorageError.paperOverflow}
        layer.at=position
        try write {
            if newlyCollected { $0.stickers[key] = PersonalSticker(id: key, sourcePhoto: source, day: day, created: .now) }
            $0.stickers[key]?.lastUsed = .now
            var page = Self.openPage(day, in: $0)
            page.items.append(layer)
            try Self.save(page, day: day, in: &$0)
        }
        return Placement(day: day, layer: layer, automaticallyCollected: newlyCollected)
    }

    func undo(_ placement: Placement) throws {
        try write {
            var page = Self.openPage(placement.day, in: $0)
            guard page.layers.contains(where: { $0.id == placement.layer.id }) else { return }
            page.items.removeAll { $0.id == placement.layer.id }
            try Self.save(page, day: placement.day, in: &$0)
            if placement.automaticallyCollected,
               !(Array($0.pages.values) + Array(($0.deletedPages ?? [:]).values)).contains(where: { $0.layers.contains { $0.sticker == placement.layer.sticker } }) {
                $0.stickers[placement.layer.sticker] = nil
            }
        }
    }

    /// The keyboard commits exactly one text transaction, with identity and
    /// revision checked inside the store's atomic write. Blank input is not
    /// an implicit delete. Only newly authored text chooses a paper position.
    @discardableResult
    func commitTextInput(_ original:PersonalLayer,text:String,creating:Bool,day:String)throws->PersonalLayer? {
        guard original.isText,original.locked != true else{throw PersonalStorageError.invalid}
        var result:PersonalLayer?
        try write { value in
            var page=Self.openPage(day,in:value)
            let index=page.items.firstIndex(where:{$0.id==original.id})
            if creating {
                guard index==nil,!original.isPrimary else{throw PersonalStorageError.invalid}
            } else {
                guard let index,page.items[index]==original else{throw PersonalStorageError.invalid}
            }
            if text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                result=creating ? nil:original
                return
            }
            var next=original
            next.content=text
            if creating {
                next=page.initialTextPlacement(next)
            }
            guard next.editorPropertiesValid else{throw PersonalStorageError.invalid}
            if let index {
                guard next != page.items[index] else{result=next;return}
                page.items[index]=next
            } else {
                page.items.append(next)
            }
            try Self.save(page,day:day,in:&value)
            result=next
        }
        return result
    }

    func editIndependentText(_ layer: PersonalLayer, day: String, index: Int) throws {
        guard layer.isText, !layer.isPrimary, layer.locked != true else { throw PersonalStorageError.invalid }
        try write(draftDay: day + ":" + layer.id.uuidString) {
            var page = Self.openPage(day, in: $0)
            let existing = page.items.firstIndex(where: { $0.id == layer.id })
            if (layer.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if let existing { page.items.remove(at: existing) }
            } else if let existing { page.items[existing] = layer }
            else { page.items.insert(layer, at: min(max(0, index), page.items.count)) }
            try Self.save(page, day: day, in: &$0)
        }
    }

    /// A preview is read-only. Apply once through the existing atomic
    /// manifest/history path; reject a stale proposal rather than overwrite edits.
    func applyPageStyle(_ draft:PageStyleDraft,day:String,rendered:[String:URL]=[:]) throws {
        let source=draft.source,proposed=draft.page
        guard displayPage(day)==source,source.items.map(\.id)==proposed.items.map(\.id),
              source.representative==proposed.representative,source.paperRatio==proposed.paperRatio,
              (draft.selected.isEmpty || (proposed.pageGrade==source.pageGrade && proposed.paperMaterial==source.paperMaterial)),
              proposed.paperGeometryValid,proposed.fitsPaper else {throw PersonalStorageError.invalid}
        for (before,after) in zip(source.items,proposed.items) {
            guard before.sticker==after.sticker,before.photoMovie==after.photoMovie,before.emptyPhotoFrame==after.emptyPhotoFrame,before.dynamicSticker==after.dynamicSticker,before.artOriginal==after.artOriginal,before.artColorBase==after.artColorBase,
                  before.content==after.content,before.sourcePhoto==after.sourcePhoto,
                  before.locked==after.locked,(before.at==after.at || (before.isText && before.anchoredLayout(after).at==after.at)),before.angle==after.angle,
                  before.scale==after.scale,
                  (before.locked != true && (draft.selected.isEmpty || draft.selected.contains(before.id))) || before==after else {
                throw PersonalStorageError.invalid
            }
        }
        if let art=draft.art {
            guard art.selected.isSubset(of:Set(draft.targets(.stickers).map(\.id))) else {throw PersonalStorageError.invalid}
            try commitArtPresentation(source:source,proposed:proposed,day:day,selected:art.selected,
                recipe:art.recipe,rendered:rendered)
            return
        }
        guard rendered.isEmpty else {throw PersonalStorageError.invalid}
        try write {value in
            guard Self.openPage(day,in:value)==source else {throw PersonalStorageError.invalid}
            try Self.save(proposed,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    var savedLayouts:[JournalSavedLayout] {notebook.savedLayouts ?? []}
    func saveLayout(name:String,settings:JournalRecipeGeometry.Settings)throws {
        let item=JournalSavedLayout(name:name.trimmingCharacters(in:.whitespacesAndNewlines),settings:settings)
        guard item.valid,savedLayouts.count+savedCalendars.count<200 else{throw PersonalStorageError.invalid}
        try write(record:false) {value in
            var entries=value.savedLayouts ?? [];entries.append(item);value.savedLayouts=entries
        }
    }
    func renameLayout(_ id:UUID,name:String)throws {
        try write(record:false) {value in
            guard var entries=value.savedLayouts,let index=entries.firstIndex(where:{$0.id==id}) else{throw PersonalStorageError.invalid}
            entries[index].name=name.trimmingCharacters(in:.whitespacesAndNewlines)
            guard entries[index].valid else{throw PersonalStorageError.invalid}
            value.savedLayouts=entries
        }
    }
    func removeLayout(_ id:UUID)throws {
        try write(record:false) {value in value.savedLayouts=(value.savedLayouts ?? []).filter{$0.id != id}}
    }
    var savedCalendars:[JournalSavedCalendar] {notebook.savedCalendars ?? []}
    func saveCalendar(name:String,recipe:JournalCalendarRecipe)throws {
        let item=JournalSavedCalendar(name:name.trimmingCharacters(in:.whitespacesAndNewlines),recipe:recipe)
        guard item.valid,savedCalendars.count+savedLayouts.count<200 else{throw PersonalStorageError.invalid}
        try write(record:false) {value in
            var entries=value.savedCalendars ?? [];entries.append(item);value.savedCalendars=entries
        }
    }
    func renameCalendar(_ id:UUID,name:String)throws {
        try write(record:false) {value in
            guard var entries=value.savedCalendars,let index=entries.firstIndex(where:{$0.id==id}) else{throw PersonalStorageError.invalid}
            entries[index].name=name.trimmingCharacters(in:.whitespacesAndNewlines)
            guard entries[index].valid else{throw PersonalStorageError.invalid}
            value.savedCalendars=entries
        }
    }
    func removeCalendar(_ id:UUID)throws {
        try write(record:false) {value in value.savedCalendars=(value.savedCalendars ?? []).filter{$0.id != id}}
    }

    /// Library media chosen inside a layout exists only in this value
    /// until confirmed. Stable IDs are shared by preview and final placement.
    struct OrderedLayoutImport {
        private(set) var entries:[Int:PickedPaperBackground]=[:]
        var ordered:[PickedPaperBackground] {entries.sorted{$0.key<$1.key}.map(\.value)}
        var byteCount:Int {entries.values.reduce(0){$0+$1.still.count+($1.movie?.count ?? 0)}}
        mutating func insert(_ picked:PickedPaperBackground,at index:Int)->Bool {
            guard index>=0,entries[index]==nil,
                  picked.still.count+(picked.movie?.count ?? 0)<=128_000_000-byteCount else{return false}
            entries[index]=picked;return true
        }
    }

    struct StagedLayoutMedia {
        let day:String
        let baseline:PersonalPage
        fileprivate let libraryEntries:[UUID:String]
        fileprivate let layers:[PersonalLayer]
        fileprivate var keys:[String] {Array(libraryEntries.values)}
        fileprivate let paperRatio:JournalPaperRatio
        fileprivate var transientStills:[String:Data]=[:]
        fileprivate var transientMovies:[String:Data]=[:]
        fileprivate var transientPreviews:[String:UIImage]=[:]
        // Explicit assignments belong to a staged transaction, not its preset.
        fileprivate var studioPreviewRecipe:MomentTemplate?
        fileprivate var studioPreviewSlots:[UUID:Int]=[:]
        func previewImage(_ key:String)->UIImage? {transientPreviews[key]}
        var source:PersonalPage {
            var page=baseline
            if page.paperRatio == nil {page.paperRatio=paperRatio}
            page.items.append(contentsOf:layers)
            return page
        }
    }

    private func layoutLibraryLayer(_ key:String,in value:PersonalNotebook) throws -> PersonalLayer {
        guard let item=value.stickers[key],bytes(key) != nil else {throw PersonalStorageError.invalid}
        var layer=item.snapshotLayer(source:item.sourcePhoto,at:.center)
        guard bytes(layer.sticker) != nil else {throw PersonalStorageError.invalid}
        layer.stickerAspect=mediaAspect(layer.sticker).map{min(100,max(0.01,$0))}
        return layer
    }

    /// Rebase only the ephemeral inputs; never overwrite new saved artwork
    /// with the baseline captured before another edit completed.
    func rebaseLayoutStage(_ previous:StagedLayoutMedia,day:String)throws->StagedLayoutMedia {
        guard previous.day==day,canOpen(day) else{throw PersonalStorageError.invalid}
        let current=displayPage(day)
        let incomingIDs=Set(previous.layers.map(\.id))
        guard incomingIDs.isDisjoint(with:Set(current.retainedItems.map(\.id))) else{throw PersonalStorageError.invalid}
        var next=StagedLayoutMedia(day:day,baseline:current,libraryEntries:previous.libraryEntries,
            layers:previous.layers,paperRatio:current.paperRatio ?? bookPaperRatio(bookRef(day)))
        next.transientStills=previous.transientStills;next.transientMovies=previous.transientMovies
        next.transientPreviews=previous.transientPreviews
        next.studioPreviewRecipe=previous.studioPreviewRecipe;next.studioPreviewSlots=previous.studioPreviewSlots
        try validateLayoutMedia(next,source:next.source,day:day)
        return next
    }

    private func mergeLayoutStage(_ previous:StagedLayoutMedia?, _ incoming:StagedLayoutMedia) throws -> StagedLayoutMedia {
        guard let previous else{return incoming}
        guard previous.day==incoming.day,previous.baseline==incoming.baseline,
              previous.layers.count+incoming.layers.count<=100 else {throw PersonalStorageError.invalid}
        let stills=previous.transientStills.merging(incoming.transientStills){old,_ in old}
        let movies=previous.transientMovies.merging(incoming.transientMovies){old,_ in old}
        guard stills.values.reduce(0,{$0+$1.count})+movies.values.reduce(0,{$0+$1.count})<=128_000_000 else {throw PersonalStorageError.invalid}
        var result=StagedLayoutMedia(day:previous.day,baseline:previous.baseline,
            libraryEntries:previous.libraryEntries.merging(incoming.libraryEntries){old,_ in old},
            layers:previous.layers+incoming.layers,paperRatio:previous.paperRatio)
        result.transientStills=stills;result.transientMovies=movies
        result.transientPreviews=previous.transientPreviews.merging(incoming.transientPreviews){old,_ in old}
        result.studioPreviewRecipe=previous.studioPreviewRecipe;result.studioPreviewSlots=previous.studioPreviewSlots
        return result
    }

    func stageLayoutMedia(_ keys:[String],day:String,appending previous:StagedLayoutMedia?=nil) throws -> StagedLayoutMedia {
        guard canOpen(day),(1...100).contains(keys.count) else {throw PersonalStorageError.invalid}
        let source=displayPage(day)
        let layers=try keys.map{try layoutLibraryLayer($0,in:notebook)}
        let entries=Dictionary(uniqueKeysWithValues:zip(layers.map(\.id),keys))
        let incoming=StagedLayoutMedia(day:day,baseline:source,libraryEntries:entries,layers:layers,
                                 paperRatio:source.paperRatio ?? bookPaperRatio(bookRef(day)))
        return try mergeLayoutStage(previous,incoming)
    }

    func stageReviewedLayoutMedia(_ prepared:[JournalLayoutPreparedMedia],day:String,appending previous:StagedLayoutMedia?=nil)throws->StagedLayoutMedia {
        guard canOpen(day),(1...100).contains(prepared.count) else{throw PersonalStorageError.invalid}
        let baseline=displayPage(day)
        let media=try prepareCreationMedia(prepared)
        var staged=StagedLayoutMedia(day:day,baseline:baseline,libraryEntries:[:],layers:media.layers,
            paperRatio:baseline.paperRatio ?? bookPaperRatio(bookRef(day)))
        staged.transientStills=media.stills;staged.transientMovies=media.movies
        for layer in media.layers {
            if let bytes=media.stills[layer.sticker],let image=Self.previewImage(bytes) {staged.transientPreviews[layer.sticker]=image}
        }
        return try mergeLayoutStage(previous,staged)
    }

    func stageLayoutPhotos(_ picked:[PickedPaperBackground],day:String,appending previous:StagedLayoutMedia?=nil,cameraAspect:JournalCameraAspect?=nil) throws -> StagedLayoutMedia {
        guard canOpen(day),(1...30).contains(picked.count) else {throw PersonalStorageError.invalid}
        let baseline=displayPage(day)
        var budget=128_000_000
        var made:[PersonalLayer]=[]
        var stills:[String:Data]=[:],movies:[String:Data]=[:],previews:[String:UIImage]=[:]
        for asset in picked {
            let count=asset.still.count+(asset.movie?.count ?? 0)
            guard count<=budget,asset.still.count<=40_000_000,let display=Self.previewImage(asset.still),
                  display.size.height>0 else {throw PersonalStorageError.invalid}
            budget-=count
            let key=Self.digest(asset.still)
            var layer=PersonalLayer(sticker:key,at:.center,kind:.photo)
            layer.photoAspect=Double(display.size.width/display.size.height)
            stills[key]=asset.still;previews[key]=display
            if let cameraAspect=asset.cameraAspect ?? cameraAspect,let window=cameraAspect.window(source:layer.photoAspect ?? 1) {
                layer.crop=PhotoCrop(x:window.minX,y:window.minY,width:window.width,height:window.height)
            }
            if let movie=asset.movie {
                guard PaperBackgroundAsset.validMovie(movie) else {throw PersonalStorageError.invalid}
                let movieKey=Self.digest(movie)
                movies[movieKey]=movie;layer.photoMovie=movieKey
            }
            made.append(layer)
        }
        var staged=StagedLayoutMedia(day:day,baseline:baseline,libraryEntries:[:],layers:made,paperRatio:baseline.paperRatio ?? bookPaperRatio(bookRef(day)))
        staged.transientStills=stills;staged.transientMovies=movies;staged.transientPreviews=previews
        return try mergeLayoutStage(previous,staged)
    }

    private func withDurableLayoutFiles(_ staged:StagedLayoutMedia?,operation:() throws -> Void) throws {
        guard let staged, !staged.transientStills.isEmpty else {try operation();return}
        try withDurableMediaFiles(stills:staged.transientStills,movies:staged.transientMovies,recoverableImport:true,operation:operation)
        // Stage previews were decoded at the normal 1600px detail tier.
        // Admit only after the durable transaction returns successfully.
        // No second copy or cache entry for a rolled-back import.
        for (key,image) in staged.transientPreviews {
            if let url=thumbnailURL(key),cachedPaperImage(key)==nil {
                thumbnailLoader.prime(image,at:url,tier:.detail)
            }
        }
    }

    /// A sidecar is written before new content-addressed files. If killed
    /// before the manifest commits, recovery removes only those exact files
    /// which did not exist before this transaction and remain unreferenced.
    private func recoverInterruptedImportedMedia() throws {
        let fm=FileManager.default
        guard fm.fileExists(atPath:importRecoveryURL.path) else{return}
        guard openingError==nil,pendingPlacement==nil,!stagingPlacement else{throw PersonalStorageError.unavailable}
        let retained=([notebook]+undoHistory+redoHistory).reduce(into:Set<String>()){$0.formUnion(Self.referencedKeys($1))}
        try JournalImportRecovery.recover(marker:importRecoveryURL,media:mediaDirectory,retained:retained)
    }

    private func withDurableMediaFiles(stills:[String:Data],movies:[String:Data],recoverableImport:Bool=false,prevalidatedStills:Bool=false,operation:() throws -> Void) throws {
        let span=JournalTrace.begin("ImportDurableMedia")
        defer {JournalTrace.end(span)}
        let fm=FileManager.default
        if recoverableImport {
            try recoverInterruptedImportedMedia()
            let absent=Set(stills.keys).union(movies.keys).filter{!fm.fileExists(atPath:mediaDirectory.appendingPathComponent($0).path)}
            guard absent.count<=JournalImportRecovery.maximumKeys,absent.allSatisfy(WorkPackageCodec.validDigest) else{throw PersonalStorageError.invalid}
            try JSONEncoder().encode(absent.sorted()).write(to:importRecoveryURL,options:.atomic)
        }
        var created:[URL]=[]
        var committed=false
        defer {
            if recoverableImport {
                if committed {try? fm.removeItem(at:importRecoveryURL)}
                else {try? recoverInterruptedImportedMedia()}
            } else if !committed {
                let retained=([notebook]+undoHistory+redoHistory).reduce(into:Set<String>()){$0.formUnion(Self.referencedKeys($1))}
                for path in created where !retained.contains(path.lastPathComponent) {try? FileManager.default.removeItem(at:path)}
            }
        }
        // Existing paths may be directories or corrupt files; content-addressed
        // deduplication is safe only when the existing bytes are identical.
        for (key,data) in stills {
            guard Self.digest(data)==key else {throw PersonalStorageError.invalid}
            let path=mediaDirectory.appendingPathComponent(key)
            if FileManager.default.fileExists(atPath:path.path) {
                try Self.writeImmutableBytes(data,to:path)
            } else {
                if recoverableImport && prevalidatedStills {
                    // The immutable original was already decoded and checked
                    // by prepareImportedMedia; avoid decoding it again here.
                    try Self.writeImmutableBytes(data,to:path)
                } else {_=try stage(data)}
                created.append(path)
            }
        }
        for (key,data) in movies {
            guard Self.digest(data)==key else {throw PersonalStorageError.invalid}
            let path=mediaDirectory.appendingPathComponent(key)
            let existed=FileManager.default.fileExists(atPath:path.path)
            try Self.writeImmutableBytes(data,to:path)
            if !existed {created.append(path)}
        }
        try operation()
        committed=true
        if !movies.isEmpty {scheduleDeferredMotion()}
    }

    /// Preflight the same in-memory page that write(record:) will validate.
    /// An untouched creation draft deliberately has no entry in the manifest.
    /// Never seed the manifest or bypass the second guard inside the transaction.
    private func validateLayoutMedia(_ staged:StagedLayoutMedia?,source:PersonalPage,day:String) throws {
        let snapshot:PersonalNotebook
        if let draft=newPageDraft,draft.key==day {
            snapshot=try seededNotebook(for:draft)
        } else {
            guard Self.canEdit(day,in:notebook) else { throw PersonalStorageError.invalid }
            snapshot=notebook
        }
        try validateLayoutMedia(staged,source:source,day:day,in:snapshot)
    }

    private func validateLayoutMedia(_ staged:StagedLayoutMedia?,source:PersonalPage,day:String,
                                     in value:PersonalNotebook) throws {
        guard let staged else {
            guard Self.openPage(day,in:value)==source else {throw PersonalStorageError.invalid}
            return
        }
        guard staged.day==day,staged.source==source,
              Self.openPage(day,in:value)==staged.baseline,
              Set(staged.layers.map(\.id)).count==staged.layers.count,
              Set(staged.libraryEntries.keys).isSubset(of:Set(staged.layers.map(\.id))) else {throw PersonalStorageError.invalid}
        for snapshot in staged.layers {
            if let key=staged.libraryEntries[snapshot.id] {
                var current=try layoutLibraryLayer(key,in:value)
                current.id=snapshot.id
                guard current==snapshot else {throw PersonalStorageError.invalid}
            } else {
                guard staged.transientStills[snapshot.sticker] != nil else{throw PersonalStorageError.invalid}
                if snapshot.isPhoto {
                    guard snapshot.photoMovie.map({staged.transientMovies[$0] != nil}) ?? true else{throw PersonalStorageError.invalid}
                } else if snapshot.isSticker {
                    guard let original=snapshot.sourcePhoto,staged.transientStills[original] != nil else{throw PersonalStorageError.invalid}
                    if let motion=snapshot.dynamicSticker {
                        guard motion.valid,motion.frames.first==snapshot.sticker,
                              motion.frames.allSatisfy({staged.transientStills[$0] != nil}),
                              staged.transientMovies[motion.sourceMovie] != nil else{throw PersonalStorageError.invalid}
                    }
                } else {throw PersonalStorageError.invalid}
            }
        }
    }

    /// Regenerate from the exact baseline rather than trusting a UI-authored
    /// proposal; the only permitted changed layers are the recipe's targets.
    func applyLayoutRecipe(_ options:JournalFixedLayout.Options,source:PersonalPage,day:String,
                           staged:StagedLayoutMedia?=nil)throws {
        try validateLayoutMedia(staged,source:source,day:day)
        guard var recipe=options.recipe,let ratio=source.paperRatio else{throw PersonalStorageError.invalid}
        switch options.composition {
        case .grid:recipe.kind = .grid
        case .cluster:recipe.kind = .cluster
        case .stack:recipe.kind = .stack
        default:throw PersonalStorageError.invalid
        }
        let originals=Set(source.items.map(\.id))
        let priorMembers=Set(source.frozenLayout?.members ?? [])
        var next=try JournalFixedLayout.arrange(source,ratio:ratio,options:options)
        let ids=next.items.filter {item in
            let selected=options.selected?.contains(item.id) ?? true
            return item.locked != true && ((item.hasMedia && selected) ||
                (item.isEmptyPhotoFrame && ((priorMembers.contains(item.id) && selected) || !originals.contains(item.id))))
        }.map(\.id)
        let instance=JournalFrozenLayout(settings:recipe,members:ids)
        guard instance.valid else{throw PersonalStorageError.invalid}
        next.frozenLayout=instance
        try withDurableLayoutFiles(staged) {
            try write {value in
                try validateLayoutMedia(staged,source:source,day:day,in:value)
                try Self.save(next,day:day,in:&value)
                if let staged { for key in staged.keys {value.stickers[key]?.lastUsed = .now} }
                try Self.validateNotebook(value)
            }
        }
    }

    private func calendarMedia(_ source:PersonalLayer,in slot:PersonalLayer)throws->PersonalLayer {
        var next=slot
        next.sticker=source.sticker
        next.sourcePhoto=source.sourcePhoto
        next.artOriginal=source.artOriginal
        next.artColorBase=source.artColorBase
        next.collectionStickerID=source.collectionStickerID
        next.stickerMask=source.isSticker ? source.stickerMask:nil
        next.elementMask=source.isPhoto && !source.isEmptyPhotoFrame ? source.elementMask:nil
        next.material=source.hasMedia ? source.material:nil
        next.flippedX=source.flippedX
        next.flippedY=source.flippedY
        next.angle=source.angle
        next.objectOpacity=source.objectOpacity
        next.shadow=source.shadow
        next.dailyPlacementEvent=source.dailyPlacementEvent
        next.localStyleProperties=source.resolvedLocalStyle
        next.deferredMotion=source.isSticker ? source.deferredMotion:nil
        if source.isEmptyPhotoFrame {
            next.kind = .photo
            next.emptyPhotoFrame=true
            next.photoAspect=slot.logicalAspect
            next.photoMovie=nil
            next.dynamicSticker=nil
            next.crop=nil
            return next
        }
        if source.isPhoto {
            next.kind = .photo
            next.stickerFilter=nil
            next.emptyPhotoFrame=nil
            next.photoMovie=source.photoMovie
            next.motionPaused=source.motionPaused
            next.photoBrightness=source.photoBrightness
            next.photoSaturation=source.photoSaturation
            next.photoGrade=source.photoGrade
            next.photoFilter=source.photoFilter
            next.photoContour=source.photoContour
            next.photoBorderWidth=source.photoBorderWidth
            next.photoBorderColor=source.photoBorderColor
            next.dynamicSticker=nil
            next.photoAspect=source.photoAspect
            for property in source.resolvedLocalStyle where property.category.accepts(source) {
                property.write(property.value(source),to:&next)
            }
            // Like Studio arrangement, retain the source-space authored crop.
            // The renderer derives its effective window for the destination
            // frame. Baking that window into crop loses content on each switch.
            next.crop=source.crop
            return next
        }
        guard source.isSticker else {throw PersonalStorageError.invalid}
        next.kind = .sticker
        next.dynamicSticker=source.dynamicSticker
        next.motionPaused=source.motionPaused
        next.stickerAspect=source.stickerAspect
        next.whiteEdge=source.whiteEdge
        next.edge=source.edge
        next.edgeWidth=source.edgeWidth
        next.shadow=source.shadow
        next.customEdge=source.customEdge
        next.outlinePattern=source.outlinePattern
        next.outlineGap=source.outlineGap
        next.backing=source.backing
        next.raisedShadow=source.raisedShadow
        next.refinement=source.refinement
        next.stickerFilter=source.stickerFilter
        next.templateStickerBaseEdge=source.templateStickerBaseEdge
        next.templateStickerTrim=source.templateStickerTrim
        next.photoMovie=nil
        next.photoAspect=nil
        next.photoFrameWidth=nil
        next.photoFrameHeight=nil
        next.photoRatioLocked=nil
        next.photoGrade=nil
        next.photoFilter=nil
        next.photoContour=nil
        next.photoBrightness=nil
        next.photoSaturation=nil
        next.photoBorderWidth=nil
        next.photoBorderColor=nil
        next.photoFrame=nil
        next.photoShape=nil
        next.layoutPhotoShapePinned=nil
        next.cornerFraction=nil
        next.emptyPhotoFrame=nil
        next.crop=nil
        for property in source.resolvedLocalStyle where property.category.accepts(source) {
            property.write(property.value(source),to:&next)
        }
        var natural=next
        natural.scale=1
        let base=natural.logicalSize()
        let target=slot.logicalSize()
        let fit=min(target.width/max(1,base.width),target.height/max(1,base.height))
        // Free import now starts at 40% of paper width; narrow calendar slots
        // can require an effective scale below the legacy 0.25 floor. Rebase
        // the instance edge instead of rejecting valid media or clipping it.
        guard fit.isFinite,fit>0 else{throw PersonalStorageError.paperOverflow}
        let fitted=min(source.displayScale,fit)
        if fitted<0.25 {
            let edge=(natural.templateStickerBaseEdge ?? 108.8)*fitted/0.25
            guard (JournalFreeStickerImport.minimumStoredEdge...JournalFreeStickerImport.maximumStoredEdge).contains(edge) else{throw PersonalStorageError.paperOverflow}
            next.templateStickerBaseEdge=edge
            next.scale=0.25
        } else {next.scale=fitted}
        return next
    }

    /// Calendar creation uses ordinary editable media and text layers. Date
    /// identity is persisted independently of photo identity and slot fill.
    /// Edit slot assignments in the preview only. When a placed item moves to
    /// another occupied slot, its occupant takes the former slot. No IDs vanish.
    static func calendarDraftSlot(at point:LayerPoint,in page:PersonalPage,excluding id:UUID)->String? {
        let p=CGPoint(x:point.x*340,y:point.y*340)
        let targets=page.items.filter{$0.id != id && $0.calendarSlotDate != nil && $0.locked != true}
        return targets.reversed().first{PaperBoardGeometry.occupied([$0]).contains(p)}?.calendarSlotDate
    }

    static func calendarDraftAssignments(_ current:[String:UUID],moving id:UUID,to target:String)->[String:UUID] {
        var next=current
        let former=current.first(where:{$0.value==id})?.key
        if former==target {return current}
        let occupant=current[target]
        if let former {
            next.removeValue(forKey:former)
            if let occupant {next[former]=occupant}
        }
        next[target]=id
        return next
    }

    func calendarProposal(_ recipe:JournalCalendarRecipe,source:PersonalPage,autoFill:Bool,
                          rebuilding:Bool=false,draftID:UUID=UUID(),assignments:[String:UUID]=[:],overflowIDs:Set<UUID>=[],preservingEdits:Bool=false)throws->PersonalPage {
        guard (!preservingEdits || (rebuilding && assignments.isEmpty && overflowIDs.isEmpty && source.calendarSheet?.kind==recipe.kind)),(source.calendarSheet != nil)==rebuilding,let paper=source.fixedBounds,
              let slots=recipe.slots(in:paper) else{throw PersonalStorageError.invalid}
        let keys=Set(slots.map(\.key))
        // Calendar dates label the cells; existing media follows its visual slot
        // position when the period or calendar variant changes.
        let previousSlots=source.calendarSheet?.slots(in:paper) ?? []
        let rebuiltSlotKeys=Dictionary(uniqueKeysWithValues:zip(previousSlots.map(\.key),slots.map(\.key)))
        let assignedIDs=Set(assignments.values)
        guard assignedIDs.count==assignments.count,
              assignedIDs.isDisjoint(with:overflowIDs),
              overflowIDs.isSubset(of:Set(source.retainedItems.filter(\.studioMedia).map(\.id))),
              assignments.keys.allSatisfy({keys.contains($0)}),
              assignedIDs.allSatisfy({id in
                  guard let item=source.retainedItems.first(where:{$0.id==id}) else{return false}
                  let isAssignable=item.calendarSlotDate == nil || rebuilding
                  return item.hasMedia && !item.isEmptyPhotoFrame && item.locked != true &&
                      isAssignable && item.calendarLabelDate==nil && item.calendarHeaderRole==nil
              }) else{throw PersonalStorageError.invalid}
        var prior:[String:PersonalLayer]=[:]
        var preserved:[PersonalLayer]=[]
        var overflow=source.offPaperMedia.filter{!assignedIDs.contains($0.id)}
        let hiddenIDs=Set(source.offPaperMedia.map(\.id))
        for original in source.items {
            if overflowIDs.contains(original.id) {
                overflow.append(original)
                continue
            }
            if rebuilding {
                if original.calendarHeaderRole != nil || original.calendarLabelDate != nil {
                    guard original.locked != true else{throw PersonalStorageError.invalid}
                    continue
                }
                if let date=original.calendarSlotDate {
                    guard (original.isPhoto || original.isSticker),original.locked != true else{throw PersonalStorageError.invalid}
                    // Empty frames are regenerated from the recipe and must not
                    // compete with actual media occupying the same visual slot.
                    if original.isEmptyPhotoFrame || assignedIDs.contains(original.id) {continue}
                    if let key=rebuiltSlotKeys[date] {
                        guard prior[key]==nil else{throw PersonalStorageError.invalid}
                        prior[key]=original
                        continue
                    }
                    // Shorter periods keep the complete instance in the same
                    // page's non-rendered shelf, including its prior slot.
                    overflow.append(original)
                    continue
                }
            }
            if assignedIDs.contains(original.id) {continue}
            preserved.append(original)
        }
        if rebuilding {
            // Returning to a larger period reuses previously hidden calendar
            // media in visual order, but never consumes unrelated template
            // overflow or displaces an explicitly chosen/occupied slot.
            let vacant=slots.map(\.key).filter{assignments[$0]==nil && prior[$0]==nil}
            let recovering=source.offPaperMedia.filter{$0.calendarSlotDate != nil && !assignedIDs.contains($0.id) && !overflowIDs.contains($0.id)}
            let ordered=recovering.sorted{($0.calendarSlotDate ?? "")<($1.calendarSlotDate ?? "")}
            for (key,item) in zip(vacant,ordered) {
                prior[key]=item
                overflow.removeAll{$0.id==item.id}
            }
        }
        var page=source
        page.items=[]
        page.studio=nil;page.studioInstanceTransform=nil;page.calendarSheet=recipe
        let ink:JournalRGB
        let paperTint:JournalRGB
        switch recipe.kind {
        case .quiet:ink=JournalRGB(r:0.231,g:0.282,b:0.251);paperTint=JournalRGB(r:0.929,g:0.941,b:0.914)
        case .blue:ink=JournalRGB(r:1,g:0.973,b:0.925);paperTint=JournalRGB(r:0.396,g:0.353,b:0.302)
        case .week:ink=JournalRGB(r:0.353,g:0.294,b:0.255);paperTint=JournalRGB(r:0.953,g:0.933,b:0.902)
        case .year:ink=JournalRGB(r:0.322,g:0.282,b:0.235);paperTint=JournalRGB(r:0.945,g:0.929,b:0.898)
        }
        if source.items.isEmpty && page.paperBackground==nil && page.compositionPaper==nil && page.paperColor==nil {page.paperColor=paperTint}
        func label(_ value:String,center:CGPoint,width:Double,fontSize:Double,font:String?=nil,dateKey:String?=nil,opacity:Double=1,header:String?=nil)->PersonalLayer {
            var text=PersonalLayer(sticker:"",at:LayerPoint(x:center.x/340,y:center.y/340),kind:.text)
            text.id=JournalDraftIdentity.id(seed:draftID,key:"calendar-label-"+(dateKey ?? header ?? value))
            text.content=value;text.primaryNote=false;text.templateCompactText=true;text.autoTextWidth=false
            text.typeface=font.flatMap(JournalFontCatalog.fallbackTypeface(for:)) ?? (fontSize>16 ? .serif:.mono);text.fontPostScriptName=font;text.customInk=ink;text.alignment = .center
            let size=max(11,min(36,fontSize));text.fontSize=size;text.scale=max(0.25,fontSize/size)
            text.textWidth=min(320,max(36,width/text.displayScale));text.objectOpacity=opacity
            text.calendarLabelDate=dateKey;text.calendarHeaderRole=header
            return text
        }
        let titleBounds=recipe.safeRect(in:paper)
        let titleY=titleBounds.minY+22
        let titleSize=recipe.kind == .blue ? 24.0:29.0
        page.items.append(label(recipe.title,center:CGPoint(x:titleBounds.midX,y:titleY),width:titleBounds.width,fontSize:titleSize,font:recipe.kind.titleFont,header:"title"))
        page.items.append(label(recipe.subtitle,center:CGPoint(x:titleBounds.midX,y:titleY+24),width:titleBounds.width,fontSize:8,font:recipe.kind == .year ? "CourierNewPSMT":nil,opacity:0.75,header:"subtitle"))
        if recipe.kind == .quiet || recipe.kind == .blue {
            let labels=recipe.kind == .quiet ? ["MON","TUE","WED","THU","FRI","SAT","SUN"]:["SUN","MON","TUE","WED","THU","FRI","SAT"]
            let safe=recipe.safeRect(in:paper)
            let width=safe.width*recipe.size
            let cw=(width-6*recipe.gapX)/7
            let y=(slots.map{ $0.frame.minY }.min() ?? titleY+64)-7
            for i in 0..<7 {
                let x=safe.midX-width/2+Double(i)*(cw+recipe.gapX)+cw/2
                page.items.append(label(labels[i],center:CGPoint(x:x,y:y),width:cw,fontSize:7,opacity:0.85,header:"weekday-\(i)"))
            }
        }
        var labels:[PersonalLayer]=[]
        for slot in slots {
            // Keep the true logical size even when a weekly/monthly slot is small.
            let scale=min(1,max(0.25,min(slot.frame.width,slot.frame.height)/12))
            let width=slot.frame.width/scale,height=slot.frame.height/scale
            guard (12...680).contains(width),(12...680).contains(height) else{throw PersonalStorageError.paperOverflow}
            var frame=PersonalLayer(sticker:"",at:LayerPoint(x:slot.frame.midX/340,y:slot.frame.midY/340),kind:.photo)
            frame.emptyPhotoFrame=true;frame.photoAspect=width/height;frame.photoFrameWidth=width;frame.photoFrameHeight=height
            frame.scale=scale;frame.photoRatioLocked=true;frame.photoFrame = .original
            frame.photoShape=recipe.kind == .quiet ? .circle:recipe.kind == .blue ? .square:.original
            frame.cornerFraction=recipe.kind == .week || recipe.kind == .year ? 0.12:0
            if let shape=recipe.shape,shape != .natural {
                frame.photoShape=shape == .circle ? .circle:shape == .star ? .star:shape == .square ? .square:.original
                frame.cornerFraction=shape == .rounded ? recipe.corner ?? 0.15:0
            }
            frame.calendarSlotDate=slot.key
            frame.id=JournalDraftIdentity.id(seed:draftID,key:"calendar-slot-"+slot.key)
            if let assignedID=assignments[slot.key],let assigned=source.retainedItems.first(where:{$0.id==assignedID}) {
                // Replacing an occupied visual slot is a swap, not a deletion:
                // return its previous media to the position vacated by the
                // explicitly assigned item. Empty placeholders carry no data.
                if let previous=prior[slot.key],!previous.isEmptyPhotoFrame {
                    if hiddenIDs.contains(assigned.id) {overflow.append(previous)}
                    else {
                        var returned=previous
                        returned.calendarSlotDate=nil
                        returned.at=assigned.at
                        returned.scale=assigned.scale
                        preserved.append(returned)
                    }
                }
                frame=try calendarMedia(assigned,in:frame)
                frame.id=assigned.id
            } else if let previous=prior[slot.key] {
                frame.id=previous.id
                frame=try calendarMedia(previous,in:frame)
            }
            frame.calendarSlotDate=slot.key
            page.items.append(frame)
            let fontSize=recipe.kind == .week ? 9.0:recipe.kind == .year ? 8.0:7.0
            let labelWidth=recipe.kind == .week ? 78.0:recipe.kind == .year ? 36.0:min(22,slot.frame.width)
            let dateLabel=label(slot.label,center:slot.labelCenter,width:labelWidth,fontSize:fontSize,font:recipe.kind == .year ? "CourierNewPSMT":nil,dateKey:slot.key,opacity:frame.isEmptyPhotoFrame ? recipe.kind.emptyOpacity:recipe.kind.filledOpacity)
            labels.append(dateLabel)
        }
        page.items.append(contentsOf:labels)
        if let transform=recipe.draftTransform {
            page=try JournalFixedLayout.transformDraft(page,ids:Set(page.items.map(\.id)),
                translation:CGSize(width:transform.dx,height:transform.dy),rotation:transform.rotation,scale:transform.scale ?? 1)
        }
        if preservingEdits,let oldRecipe=source.calendarSheet,oldRecipe.kind==recipe.kind {
            let oldHeaders=Dictionary(grouping:source.items.filter{$0.calendarHeaderRole != nil},by:{$0.calendarHeaderRole!})
            let oldLabels=Dictionary(grouping:source.items.filter{$0.calendarLabelDate != nil},by:{$0.calendarLabelDate!})
            let inverse=Dictionary(uniqueKeysWithValues:rebuiltSlotKeys.map{($0.value,$0.key)})
            let oldMedia=Dictionary(grouping:source.retainedItems,by:\.id)
            // Restore actual instance geometry after the recipe transform;
            // edited layers already contain that transform, so never apply twice.
            for i in page.items.indices {
                let generated=page.items[i]
                if let role=generated.calendarHeaderRole,let prior=oldHeaders[role]?.first {
                    var retained=prior
                    if role=="title",prior.content==oldRecipe.title {retained.content=recipe.title}
                    if role=="subtitle",prior.content==oldRecipe.subtitle {retained.content=recipe.subtitle}
                    page.items[i]=retained
                } else if let date=generated.calendarLabelDate,let oldDate=inverse[date],let prior=oldLabels[oldDate]?.first {
                    var retained=prior;retained.calendarLabelDate=date
                    let oldText=previousSlots.first(where:{$0.key==oldDate})?.label
                    if prior.content==oldText {retained.content=generated.content}
                    page.items[i]=retained
                } else if let date=generated.calendarSlotDate,let prior=oldMedia[generated.id]?.first,prior.calendarGeometryEdited==true {
                    var retained=prior;retained.calendarSlotDate=date
                    page.items[i]=retained
                }
            }
            // Missing old headers/date labels are deliberate deletions. New
            // dates beyond the prior period still receive their own labels.
            page.items.removeAll{item in
                if let role=item.calendarHeaderRole {return oldHeaders[role]==nil}
                if let key=item.calendarLabelDate,let oldKey=inverse[key] {return oldLabels[oldKey]==nil}
                return false
            }
        }
        // Keep existing artwork, ordering, group membership, and resource IDs.
        // Explicitly assigned items now occupy a visual slot.
        page.items.append(contentsOf:preserved)
        page.offPaperMedia=overflow
        if let representative=page.representative,!page.items.contains(where:{$0.id==representative}) {page.representative=nil}
        guard Set(page.retainedItems.map(\.id)).count==page.retainedItems.count,page.fitsPaper,page.paperGeometryValid else{throw PersonalStorageError.paperOverflow}
        return page
    }

    func navigateCalendar(_ day:String,delta:Int)throws {
        let source=displayPage(day)
        guard var recipe=source.calendarSheet,let date=recipe.date else{throw PersonalStorageError.invalid}
        let component:Calendar.Component=recipe.kind == .week ? .weekOfYear:recipe.kind == .year ? .year:.month
        guard let next=recipe.calendar.date(byAdding:component,value:delta,to:date) else{throw PersonalStorageError.invalid}
        let parts=recipe.calendar.dateComponents([.year,.month,.day],from:next)
        guard let year=parts.year,let month=parts.month,let dayPart=parts.day else{throw PersonalStorageError.invalid}
        recipe.year=year;recipe.month=month;recipe.day=dayPart
        let result=try calendarProposal(recipe,source:source,autoFill:false,rebuilding:true,preservingEdits:true)
        try write {value in
            guard Self.openPage(day,in:value)==source else{throw PersonalStorageError.invalid}
            try Self.save(result,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    func applyCalendarRecipe(_ recipe:JournalCalendarRecipe,source:PersonalPage,day:String,autoFill:Bool,
                             rebuilding:Bool=false,draftID:UUID=UUID(),assignments:[String:UUID]=[:],
                             overflowIDs:Set<UUID>=[],staged:StagedLayoutMedia?=nil)throws {
        try validateLayoutMedia(staged,source:source,day:day)
        let result=try calendarProposal(recipe,source:source,autoFill:autoFill,rebuilding:rebuilding,draftID:draftID,assignments:assignments,overflowIDs:overflowIDs)
        try withDurableLayoutFiles(staged) {
            try write {value in
                try validateLayoutMedia(staged,source:source,day:day,in:value)
                try Self.save(result,day:day,in:&value)
                if let staged { for key in staged.keys {value.stickers[key]?.lastUsed = .now} }
                try Self.validateNotebook(value)
            }
        }
    }

    func studioFile(_ recipe:MomentTemplate) throws -> Data {
        let asset=recipe.background
        if asset == nil && !recipe.requiresElementMaskReader && !recipe.requiresSystemMotionReader {return try JSONEncoder().encode(recipe)}
        let package=StudioPackage(version:recipe.motionExchangeVersion,template:recipe,still:asset.flatMap{bytes($0.still)},movie:asset?.movie.flatMap{bytes($0)})
        try package.validate()
        let data=try JSONEncoder().encode(package)
        guard data.count<=StudioPackage.limit else {throw PersonalStorageError.backupTooLarge}
        return data
    }

    /// Validate and decode an imported background without touching media or the manifest.
    func previewStudioPackage(_ package:StudioPackage) throws -> UIImage? {
        try package.validate()
        guard let still=package.still else{return nil}
        guard let image=Self.previewImage(still) else {throw PersonalStorageError.invalid}
        return image
    }

    func registerStudio(_ package:StudioPackage) throws {
        try package.validate()
        guard let asset=package.template.background,let still=package.still else{return}
        _ = try stage(still)
        if let movie=package.movie,let key=asset.movie {
            let url=mediaDirectory.appendingPathComponent(key)
            if !FileManager.default.fileExists(atPath:url.path){try movie.write(to:url,options:.atomic)}
        }
        if !paperBackgroundAssets.contains(asset) {
            try write(record:false) {value in
                value.paperBackgrounds=(value.paperBackgrounds ?? [])+[asset]
                try Self.validateNotebook(value)
            }
        }
    }

    func studioAvailableSlots(_ recipe:MomentTemplate, source:PersonalPage) -> [Int] {
        source.studioAvailableIndices(for:recipe,usingInstance:false)
    }

    private func studioArranged(_ recipe:MomentTemplate,item:PersonalLayer,index:Int,bounds:CGRect,defaults:[PageElementStyleProperty:Data],previous:MomentTemplate?=nil) throws -> PersonalLayer {
        var result=try recipe.arranged(templateSubject(item),index:index,in:bounds)
        // Preserve explicit media appearance; only the destination slot's
        // geometry and compatible crop are allowed to override it.
        result.objectOpacity=item.objectOpacity ?? result.objectOpacity
        result.flippedX=item.flippedX ?? result.flippedX
        result.flippedY=item.flippedY ?? result.flippedY
        result.shadow=item.shadow ?? result.shadow
        result.outlinePattern=item.outlinePattern ?? result.outlinePattern
        if item.isPhoto {
            // Move a custom adjustment with its photo. A grade inherited from
            // the old template is replaced by the destination's own recipe.
            let inherited:Bool
            if recipe.hasTypedSlots,let prior=previous,let i=item.studioSlotIndex,prior.slots.indices.contains(i) {
                inherited=prior.slots[i].grade==item.photoGrade
            } else {inherited=false}
            if !inherited {result.photoGrade=item.photoGrade ?? result.photoGrade}
            result.photoFilter=item.photoFilter ?? result.photoFilter
            result.photoBrightness=item.photoBrightness ?? result.photoBrightness
            result.photoSaturation=item.photoSaturation ?? result.photoSaturation
        } else if recipe.petLife == nil && !recipe.hasTypedSlots {
            result.whiteEdge=item.whiteEdge
            result.edge=item.edge ?? result.edge
            result.edgeWidth=item.edgeWidth ?? result.edgeWidth
            result.customEdge=item.customEdge ?? result.customEdge
        } else {
            // A raw source sticker's collection defaults are not a local
            // override of the newly selected template's visual contract.
            result.shadow=recipe.slot(index,in:bounds).shadow
            result.outlinePattern=recipe.slot(index,in:bounds).outlinePattern
        }
        // Includes explicitly stored none/zero; nil does not mean inherit
        // when this individual property is marked as overridden.
        let local=(recipe.hasTypedSlots || (recipe.petLife != nil && item.studioSlotIndex == nil)) ? (item.localStyleProperties ?? []):item.resolvedLocalStyle
        let slot=recipe.slot(index,in:bounds)
        for property in PageElementStyleProperty.allCases where property.category.accepts(item) {
            if local.contains(property) {
                property.write(property.value(item),to:&result)
                continue
            }
            // Slot declarations are per destination, never silently promoted
            // to a new page default; absent declarations keep current defaults.
            let declared:Bool
            switch property {
            case .photoShape:declared=slot.shape != nil || slot.contour != nil
            case .photoCorners:declared=slot.corner != nil
            case .photoBorderWidth:declared=slot.border != nil
            case .photoBorderColor:declared=slot.borderColor != nil
            case .photoShadow,.stickerShadow:declared=slot.shadow != nil
            case .photoOpacity,.stickerOpacity:declared=slot.opacity != nil
            case .stickerEdge:declared=slot.outline != nil
            case .stickerEdgeWidth:declared=slot.outlineWidth != nil
            case .stickerEdgeColor:declared=slot.outlineColor != nil
            case .stickerPattern:declared=slot.outlinePattern != nil
            default:declared=false
            }
            if !declared,property.supports(result),let value=defaults[property] {
                property.write(value,to:&result)
            }
        }
        if recipe.hasTypedSlots {
            if result.isSticker && !local.contains(.stickerEdge) {result.whiteEdge=slot.whiteEdge ?? false}
        }
        result.localStyleProperties=local
        result.studioSlotIndex=index;result.clearDirectLayoutGroup()
        return result
    }

    /// Side-effect-free preview. Always recompute from the unmodified page
    /// snapshot, never from the preceding preview's partially filled paper.
    func studioProposal(_ recipe:MomentTemplate, source:PersonalPage, keeping:Set<UUID>?=nil,
                        preserveLamplightGrid:Bool=false,participating:Set<UUID>?=nil,
                        slotAssignments:[UUID:Int]?=nil) throws -> PersonalPage {
        guard recipe.valid else {throw PersonalStorageError.invalid}
        if preserveLamplightGrid,keeping==nil,let old=source.studio,
           old.kind==recipe.kind,old.calendarDefinition?.kind==recipe.calendarDefinition?.kind,
           old.editableForeground == true,recipe.periodDriven {
            return try studioPeriodProposal(recipe,old:old,source:source)
        }
        if preserveLamplightGrid,keeping==nil,recipe.periodDriven,let old=source.studio,old.kind==recipe.kind {
            // The month arrows are period navigation, not template application.
            // Preserve all authored objects, background, deleted grid and shelf.
            var next=source
            next.studio=recipe
            // Preserve exact placement for retained slots, and keep any slots
            // that no longer exist on this period in the recoverable shelf.
            let overflow=next.items.filter{item in item.locked != true && (item.studioSlotIndex ?? -1)>=recipe.capacity}
            let overflowIDs=Set(overflow.map(\.id))
            next.items.removeAll{overflowIDs.contains($0.id)}
            next.offPaperMedia.append(contentsOf:overflow)
            let used=Set(next.items.compactMap(\.studioSlotIndex))
            var restored=Set<UUID>(),occupied=used
            for item in next.offPaperMedia {
                guard let index=item.studioSlotIndex,index>=0,index<recipe.capacity,!occupied.contains(index),item.locked != true else{continue}
                var candidate=next;candidate.items.append(item)
                guard candidate.fitsPaper else{continue}
                next.items.append(item);occupied.insert(index);restored.insert(item.id)
            }
            next.offPaperMedia.removeAll{restored.contains($0.id)}
            if let rep=next.representative,!next.items.contains(where:{$0.id==rep}) {next.representative=nil}
            if let i=next.items.firstIndex(where:\.isLamplightGrid) {
                next.items[i].decoration?.lamplightGridRows=recipe.rows
            }
            guard next.fitsPaper else{throw PersonalStorageError.paperOverflow}
            return next
        }
        // A theme switch on an existing template owns only its bound media.
        // A user can explicitly include another item in the selection sheet;
        // ordinary free additions must otherwise keep their current placement.
        let allCandidates=source.studioMediaCandidates
        let scope:Set<UUID>
        if let participating {scope=participating}
        else if source.studio != nil {
            scope=Set(allCandidates.filter{$0.studioSlotIndex != nil || $0.studioInstanceMember == true}.map(\.id))
                .union(keeping ?? [])
        } else if source.calendarSheet != nil {
            scope=Set(allCandidates.filter{$0.calendarSlotDate != nil}.map(\.id)).union(keeping ?? [])
        } else {scope=Set(allCandidates.map(\.id))}
        let candidates=allCandidates.filter{scope.contains($0.id)}
        let slots=studioAvailableSlots(recipe,source:source)
        let selected:[PersonalLayer]
        var routed=slotAssignments
        if recipe.hasTypedSlots && slotAssignments==nil {
            let pool=candidates.filter{keeping?.contains($0.id) ?? true}
            let mapping=recipe.routes(pool.map(\.isSticker),available:slots,existing:pool,keep:source.studio==recipe)
            selected=pool.indices.compactMap{mapping[$0] == nil ? nil:pool[$0]}
            routed=Dictionary(uniqueKeysWithValues:mapping.map{(pool[$0.key].id,$0.value)})
        } else if let keeping {
            let available=Set(candidates.map(\.id))
            guard keeping.isSubset(of:available), keeping.count<=slots.count else {throw PersonalStorageError.invalid}
            selected=candidates.filter{keeping.contains($0.id)}
        } else {
            selected=Array(candidates.prefix(slots.count))
        }
        let selectedIDs=Set(selected.map(\.id))
        var base=source
        let candidateIDs=Set(candidates.map(\.id))
        let nonparticipants=base.items.filter{$0.studioMedia && !candidateIDs.contains($0.id)}
        base.items.removeAll(where:\.studioMedia)
        if base.calendarSheet != nil {
            // A legacy calendar can explicitly switch to the common template
            // system. Preserve locked and unrelated authored layers.
            base.items.removeAll{ $0.locked != true && ($0.isEmptyPhotoFrame && $0.calendarSlotDate != nil || $0.calendarLabelDate != nil || $0.calendarHeaderRole != nil) }
            base.calendarSheet=nil
        }
        var next=try recipe.apply(to:base,preserveLamplightGrid:preserveLamplightGrid)
        next.items.append(contentsOf:nonparticipants)
        let bounds=next.paperRatio?.extent ?? JournalPaperRatio.portrait.extent
        let placement:[(Int,PersonalLayer)]
        if let slotAssignments=routed {
            guard Set(slotAssignments.keys)==selectedIDs,
                  Set(slotAssignments.values).count==selected.count,
                  Set(slotAssignments.values).isSubset(of:Set(slots)) else{throw PersonalStorageError.invalid}
            placement=try selected.map { item in
                guard let index=slotAssignments[item.id] else{throw PersonalStorageError.invalid}
                return (index,item)
            }
        } else {
            let chosen=JournalTemplateSelection.positions(slots,for:recipe,existing:selected,sameTemplate:source.studio==recipe)
            placement=Array(zip(chosen,selected))
        }
        let byID=Dictionary(uniqueKeysWithValues:try placement.map { index,item in
            var placed=try studioArranged(recipe,item:item,index:index,bounds:bounds,defaults:next.elementStyleDefaults ?? [:],previous:source.studio)
            if let transform=next.studioInstanceTransform {placed=try transform.applying(to:placed)}
            placed.calendarSlotDate=nil;placed.calendarGeometryEdited=nil
            return (item.id,placed)
        })
        let unchanged=Dictionary(uniqueKeysWithValues:next.items.map{($0.id,$0)})
        let originalIDs=Set(source.items.map(\.id))
        let paperItems=source.items.compactMap{byID[$0.id] ?? unchanged[$0.id]}
        let restored=selected.filter{!originalIDs.contains($0.id)}.compactMap{byID[$0.id]}
        let ornaments=next.items.filter{!originalIDs.contains($0.id)}
        next.items=next.items.filter(\.isLamplightGrid) + (paperItems+restored+ornaments).filter { !$0.isLamplightGrid }
        if let i=next.items.firstIndex(where:{$0.id == PersonalPage.stableID("studio-foreground-cafe-rain-map-art-0") && $0.locked != true}) {
            let route=next.items.remove(at:i);next.items.insert(route,at:0)
        }
        recipe.orderPetBackdrop(in:&next)
        let retainedShelf=source.offPaperMedia.filter{!candidateIDs.contains($0.id)}
        // A first-time overflow has no slot identity yet, but still belongs
        // to the explicitly selected template media scope. Without this bit,
        // 3 photos -> 1 slot -> 3 slots silently leaves 2 photos in the tray.
        // Do not classify unrelated shelf media as template members.
        next.offPaperMedia=candidates.filter{!selectedIDs.contains($0.id)}.map { item in
            var member=item
            member.studioInstanceMember=true
            return member
        } + retainedShelf
        let allMedia=source.studioMediaCandidates
        next.studioMediaOrder=allMedia.isEmpty ? nil:allMedia.map(\.id)
        if let rep=next.representative,!next.items.contains(where:{$0.id==rep}) {next.representative=nil}
        next.refreshStudioDateOpacity()
        guard next.fitsPaper,next.paperGeometryValid else {throw PersonalStorageError.paperOverflow}
        return next
    }

    /// Rebase default geometry onto the new period while retaining local edits,
    /// tombstones, the actual instance transform and unrelated page content.
    private func studioPeriodProposal(_ recipe:MomentTemplate,old:MomentTemplate,source:PersonalPage)throws->PersonalPage {
        guard let paper=source.fixedBounds,!source.studioHasLockedMembers else{throw PersonalStorageError.invalid}
        if let definition=recipe.calendarDefinition {
            guard definition.slots(in:paper)?.count==recipe.capacity,recipe.capacity>0 else{throw PersonalStorageError.paperOverflow}
        }
        let transform=source.studioInstanceTransform ?? StudioInstanceTransform()
        var next=source
        next.studio=recipe
        let oldGenerated=Dictionary(uniqueKeysWithValues:try old.generatedForeground(in:paper).map{($0.id,try transform.applying(to:$0))})
        let newGenerated=Dictionary(uniqueKeysWithValues:try recipe.generatedForeground(in:paper).map{($0.id,try transform.applying(to:$0))})
        let existing=Set(source.items.map(\.id))
        func rebase(_ item:PersonalLayer,from prior:PersonalLayer,to target:PersonalLayer)->PersonalLayer {
            var value=item
            value.at=LayerPoint(x:target.at.x+item.at.x-prior.at.x,y:target.at.y+item.at.y-prior.at.y)
            value.angle=target.angle+item.angle-prior.angle
            value.scale=min(2.5,max(0.25,target.displayScale*item.displayScale/prior.displayScale))
            if item.content==prior.content {value.content=target.content}
            value.calendarLabelDate=target.calendarLabelDate
            if item.photoFrameWidth==prior.photoFrameWidth {value.photoFrameWidth=target.photoFrameWidth}
            if item.photoFrameHeight==prior.photoFrameHeight {value.photoFrameHeight=target.photoFrameHeight}
            // A structural shape/corner adjustment affects inherited slot
            // appearance, not a photo's explicit local style.
            if item.photoShape==prior.photoShape && item.photoContour==prior.photoContour {
                value.photoShape=target.photoShape;value.photoContour=target.photoContour
            }
            if item.cornerFraction==prior.cornerFraction {value.cornerFraction=target.cornerFraction}
            if item.templateStickerBaseEdge==prior.templateStickerBaseEdge {value.templateStickerBaseEdge=target.templateStickerBaseEdge}
            if item.isLamplightGrid,let newGrid=target.decoration,let oldGrid=prior.decoration {
                if item.decoration?.width==oldGrid.width {value.decoration?.width=newGrid.width}
                if item.decoration?.height==oldGrid.height {value.decoration?.height=newGrid.height}
                value.decoration?.lamplightGridRows=newGrid.lamplightGridRows
            }
            return value
        }
        var changed:[PersonalLayer]=[],overflow=next.offPaperMedia
        for item in next.items {
            if let prior=oldGenerated[item.id] {
                if let target=newGenerated[item.id] {changed.append(rebase(item,from:prior,to:target))}
                continue
            }
            if let index=item.studioSlotIndex,item.studioMedia {
                if index>=recipe.capacity {overflow.append(item);continue}
                if index<old.capacity {
                    let prior=try transform.applying(to:studioArranged(old,item:item,index:index,bounds:paper,defaults:source.elementStyleDefaults ?? [:]))
                    let target=try transform.applying(to:studioArranged(recipe,item:item,index:index,bounds:paper,defaults:source.elementStyleDefaults ?? [:]))
                    changed.append(rebase(item,from:prior,to:target))
                } else {changed.append(item)}
                continue
            }
            if item.isLamplightGrid,recipe.kind == .lamp {
                let prior=try transform.applying(to:old.lamplightGrid(in:paper))
                let target=try transform.applying(to:recipe.lamplightGrid(in:paper))
                changed.append(rebase(item,from:prior,to:target))
            } else {changed.append(item)}
        }
        // A role which was present in the old definition but is absent on
        // paper is a tombstone, not permission to regenerate it.
        for layer in recipe.generatedForeground(in:paper) where oldGenerated[layer.id]==nil && !existing.contains(layer.id) && !(source.studioForegroundTombstones ?? []).contains(layer.id) {
            changed.append(try transform.applying(to:layer))
        }
        next.items=changed
        var vacant=Set(next.studioVacantIndices)
        var remaining:[PersonalLayer]=[]
        for item in overflow {
            guard let index=item.studioSlotIndex,vacant.contains(index),item.locked != true else{remaining.append(item);continue}
            let placed=try transform.applying(to:studioArranged(recipe,item:item,index:index,bounds:paper,defaults:source.elementStyleDefaults ?? [:]))
            var candidate=next;candidate.insertStudioBoundMedia([placed])
            // Never cover a locked obstruction, take an explicitly occupied
            // slot, or reject the whole period just because a shelf item
            // cannot safely return to the new paper geometry.
            guard candidate.fitsPaper,candidate.paperGeometryValid else{remaining.append(item);continue}
            next.insertStudioBoundMedia([placed]);vacant.remove(index)
        }
        next.offPaperMedia=remaining
        if let rep=next.representative,!next.items.contains(where:{$0.id==rep}) {next.representative=nil}
        next.refreshStudioDateOpacity()
        guard next.fitsPaper,next.paperGeometryValid else{throw PersonalStorageError.paperOverflow}
        return next
    }

    private func studioForegroundMetadata(_ recipe:MomentTemplate,old:MomentTemplate,source:PersonalPage)throws->PersonalPage {
        guard let paper=source.fixedBounds else{throw PersonalStorageError.invalid}
        var next=source
        next.studio=recipe
        let transform=source.studioInstanceTransform ?? StudioInstanceTransform()
        let previous=Dictionary(uniqueKeysWithValues:old.generatedForeground(in:paper).map{($0.id,$0)})
        let generated=Dictionary(uniqueKeysWithValues:recipe.generatedForeground(in:paper).map{($0.id,$0)})
        next.items=source.items.compactMap { item in
            guard let prior=previous[item.id],item.locked != true else{return item}
            guard let value=generated[item.id] else{return nil}
            var revised=item
            if revised.content==prior.content {revised.content=value.content}
            return revised
        }
        let existing=Set(next.items.map(\.id))
        for layer in recipe.generatedForeground(in:paper) where previous[layer.id]==nil && !existing.contains(layer.id) && !(source.studioForegroundTombstones ?? []).contains(layer.id) {
            next.items.append(try transform.applying(to:layer))
        }
        next.refreshStudioDateOpacity()
        guard next.fitsPaper else{throw PersonalStorageError.paperOverflow}
        return next
    }

    func studioAdjustedProposal(_ recipe:MomentTemplate,source:PersonalPage)throws->PersonalPage {
        guard let previous=source.studio,previous.calendarDefinition?.kind==recipe.calendarDefinition?.kind,
              previous.kind==recipe.kind,recipe.valid else{throw PersonalStorageError.invalid}
        return try studioPeriodProposal(recipe,old:previous,source:source)
    }

    /// Keep the preview's existing placements and exact new targets through
    /// subsequent fills and the final atomic application.
    func assigningStudioPreviewFill(_ staged:StagedLayoutMedia,preview:PersonalPage,slot:Int?)throws->StagedLayoutMedia {
        guard let recipe=preview.studio else{throw PersonalStorageError.invalid}
        try validateLayoutMedia(staged,source:staged.source,day:staged.day)
        let known=Set(preview.retainedItems.map(\.id))
        let incoming=staged.layers.filter{!known.contains($0.id)}
        let vacant=preview.studioVacantIndices
        let targets=slot.map{vacant.contains($0) ? [$0]:[]} ?? vacant
        guard !incoming.isEmpty,incoming.count<=targets.count else{throw PersonalStorageError.paperOverflow}
        var assignments:[UUID:Int]=[:]
        if let prior=staged.studioPreviewRecipe,prior.periodDriven,
           prior.settingPeriod(recipe.calendarDefinition?.date ?? recipe.first)==recipe {
            // Keep dormant higher ordinals when a preview shrinks, even if
            // the user fills another empty slot before growing it again.
            assignments=staged.studioPreviewSlots.filter{$0.value>=recipe.capacity && known.contains($0.key)}
        }
        for item in preview.items where item.studioMedia {
            if let index=item.studioSlotIndex {assignments[item.id]=index}
        }
        for (index,item) in zip(try recipe.targets(targets,for:incoming),incoming) {assignments[item.id]=index}
        guard Set(assignments.values).count==assignments.count else{throw PersonalStorageError.invalid}
        var result=staged
        result.studioPreviewRecipe=recipe;result.studioPreviewSlots=assignments
        return result
    }

    /// Preview moves use the same slot placement rule as a saved template,
    /// but persist only the staged mapping until the user chooses Use template.
    func stagingStudioPreviewMove(_ id:UUID,to target:Int,day:String,preview:PersonalPage,
                                  expected:PersonalPage,staged:StagedLayoutMedia?)throws->StagedLayoutMedia {
        guard displayPage(day)==expected,let recipe=preview.studio else{throw PersonalStorageError.invalid}
        var result=staged ?? StagedLayoutMedia(day:day,baseline:expected,libraryEntries:[:],layers:[],
            paperRatio:expected.paperRatio ?? bookPaperRatio(bookRef(day)))
        guard result.baseline==expected else{throw PersonalStorageError.invalid}
        try validateLayoutMedia(result,source:result.source,day:day)
        let moved=try studioMovedMediaProposal(preview,id:id,to:target)
        let known=Set(result.source.studioMediaCandidates.map(\.id))
        var assignments:[UUID:Int]=[:]
        if let prior=result.studioPreviewRecipe,prior.periodDriven,
           prior.settingPeriod(recipe.calendarDefinition?.date ?? recipe.first)==recipe {
            assignments=result.studioPreviewSlots.filter{$0.value>=recipe.capacity && known.contains($0.key)}
        }
        for item in moved.items where item.studioMedia {
            if let index=item.studioSlotIndex {
                guard known.contains(item.id) else{throw PersonalStorageError.invalid}
                assignments[item.id]=index
            }
        }
        guard Set(assignments.values).count==assignments.count else{throw PersonalStorageError.invalid}
        result.studioPreviewRecipe=recipe;result.studioPreviewSlots=assignments
        return result
    }

    func studioStagedProposal(_ recipe:MomentTemplate,staged:StagedLayoutMedia,keeping:Set<UUID>?=nil)throws->PersonalPage {
        try validateLayoutMedia(staged,source:staged.source,day:staged.day)
        return try studioProposalIncludingStage(recipe,staged:staged,keeping:keeping)
    }

    private func studioProposalIncludingStage(_ recipe:MomentTemplate,staged:StagedLayoutMedia,keeping:Set<UUID>?)throws->PersonalPage {
        let baseline=staged.baseline
        let assigned:[UUID:Int]?
        if keeping==nil,let prior=staged.studioPreviewRecipe,
           prior==recipe || (prior.periodDriven && prior.settingPeriod(recipe.calendarDefinition?.date ?? recipe.first)==recipe) {
            let available=Set(studioAvailableSlots(recipe,source:staged.source))
            let known=Set(staged.source.studioMediaCandidates.map(\.id))
            assigned=staged.studioPreviewSlots.filter{available.contains($0.value) && known.contains($0.key)}
        } else {assigned=nil}
        let selected=assigned.map{Set($0.keys)} ?? keeping
        let eligible=baseline.studioMediaCandidates.filter {item in
            if baseline.studio != nil {return item.studioSlotIndex != nil || item.studioInstanceMember == true || selected?.contains(item.id)==true}
            if baseline.calendarSheet != nil {return item.calendarSlotDate != nil || selected?.contains(item.id)==true}
            return true
        }
        let incoming=Set(staged.layers.map(\.id))
        let scope=Set(eligible.map(\.id)).union(incoming)
        return try studioProposal(recipe,source:staged.source,keeping:selected,participating:scope,slotAssignments:assigned)
    }

    /// Fill an in-memory proposal at its actual transformed slots. The stage
    /// is still the sole owner of imported bytes until the explicit Use action.
    func studioFilledPreview(_ staged:StagedLayoutMedia,preview:PersonalPage,slot:Int?)throws->PersonalPage {
        try validateLayoutMedia(staged,source:staged.source,day:staged.day)
        guard let recipe=preview.studio,let paper=preview.fixedBounds else{throw PersonalStorageError.invalid}
        let known=Set(preview.retainedItems.map(\.id))
        let incoming=staged.layers.filter{!known.contains($0.id)}
        let vacant=studioVacantSlots(in:preview)
        let targets=slot.map{vacant.contains($0) ? [$0]:[]} ?? vacant
        guard !incoming.isEmpty,incoming.count<=targets.count else{throw PersonalStorageError.paperOverflow}
        let transform=preview.studioInstanceTransform ?? StudioInstanceTransform()
        let placed=try zip(recipe.targets(targets,for:incoming),incoming).map {index,item in
            try transform.applying(to:studioArranged(recipe,item:item,index:index,bounds:paper,defaults:preview.elementStyleDefaults ?? [:]))
        }
        var next=preview
        next.insertStudioBoundMedia(placed)
        if let order=next.studioMediaOrder {next.studioMediaOrder=order+placed.map(\.id)}
        next.refreshStudioDateOpacity()
        guard next.fitsPaper,next.paperGeometryValid else{throw PersonalStorageError.paperOverflow}
        return next
    }

    func studioTransformedPreview(_ proposed:PersonalPage,source:PersonalPage,ids:Set<UUID>)throws->PersonalPage {
        guard source.items.map(\.id)==proposed.items.map(\.id),
              source.offPaperMedia==proposed.offPaperMedia,
              zip(source.items,proposed.items).allSatisfy({ids.contains($0.0.id) || $0.0==$0.1})
        else{throw PersonalStorageError.invalid}
        var next=proposed
        next.studioInstanceTransform=try source.studioTransform(after:proposed,ids:ids)
        guard next.fitsPaper,next.paperGeometryValid else{throw PersonalStorageError.paperOverflow}
        return next
    }

    /// Exact previews originate from the side-effect-free store operations.
    /// Validate baseline, media identity, locks, unique bindings and geometry
    /// before committing the same reviewed snapshot, including staged bytes.
    private func validateStudioPreview(_ preview:PersonalPage,recipe:MomentTemplate,source:PersonalPage)throws {
        guard preview.studio==recipe,preview.fitsPaper,preview.paperGeometryValid,
              Set(preview.retainedItems.map(\.id)).count==preview.retainedItems.count
        else{throw PersonalStorageError.invalid}
        let before=source.retainedItems.filter(\.hasMedia),after=preview.retainedItems.filter(\.hasMedia)
        guard Set(before.map(\.id))==Set(after.map(\.id)) else{throw PersonalStorageError.invalid}
        let byID=Dictionary(uniqueKeysWithValues:preview.retainedItems.map{($0.id,$0)})
        for prior in before {
            guard let item=byID[prior.id],item.hasMedia,item.sticker==prior.sticker,
                  item.photoMovie==prior.photoMovie,item.sourcePhoto==prior.sourcePhoto,
                  item.artOriginal==prior.artOriginal,item.artColorBase==prior.artColorBase,
                  item.dynamicSticker==prior.dynamicSticker else{throw PersonalStorageError.invalid}
        }
        for prior in source.retainedItems where prior.locked == true {
            guard byID[prior.id]==prior else{throw PersonalStorageError.invalid}
        }
        let slots=preview.items.filter(\.hasMedia).compactMap(\.studioSlotIndex)
        guard Set(slots).count==slots.count,slots.allSatisfy({(0..<recipe.capacity).contains($0)}) else{throw PersonalStorageError.invalid}
    }

    func applyStudio(_ recipe: MomentTemplate?, day: String, keeping:Set<UUID>?=nil, metadata:Bool=false,
                     expected:PersonalPage?=nil,importedPackage:StudioPackage?=nil,preserveLamplightGrid:Bool=false,
                     staged:StagedLayoutMedia?=nil,preparedPreview:PersonalPage?=nil) throws {
        if let preparedPreview {
            guard let recipe,let expected,!metadata else{throw PersonalStorageError.invalid}
            try validateStudioPreview(preparedPreview,recipe:recipe,source:staged?.source ?? expected)
        }
        if let expected,expected != displayPage(day) {throw PersonalStorageError.invalid}
        var stills:[String:Data]=[:],movies:[String:Data]=[:]
        if let importedPackage {
            guard !metadata,recipe==importedPackage.template else {throw PersonalStorageError.invalid}
            try importedPackage.validate()
            if let asset=importedPackage.template.background,let still=importedPackage.still {
                stills[asset.still]=still
                if let key=asset.movie,let movie=importedPackage.movie {movies[key]=movie}
            }
        }
        if let staged {
            guard recipe != nil,!metadata,!preserveLamplightGrid else{throw PersonalStorageError.invalid}
            try validateLayoutMedia(staged,source:staged.source,day:day)
        }
        try withDurableLayoutFiles(staged) {
        try withDurableMediaFiles(stills:stills,movies:movies) {
        try write { value in
            var page = Self.openPage(day,in:value)
            if let staged {try validateLayoutMedia(staged,source:staged.source,day:day,in:value)}
            if let expected,expected != page {throw PersonalStorageError.invalid}
            if let recipe {
                guard recipe.valid else {throw PersonalStorageError.invalid}
                if metadata,let previous=page.studio,previous.kind==recipe.kind {
                    if previous.year != recipe.year || previous.month != recipe.month || previous.calendarDefinition != recipe.calendarDefinition || previous.lampMediaSettings != recipe.lampMediaSettings {
                        if previous.lampMediaSettings != recipe.lampMediaSettings {
                            page=try studioAdjustedProposal(recipe,source:page)
                        } else {page=try studioProposal(recipe,source:page,preserveLamplightGrid:true)}
                    } else if previous.editableForeground == true && (previous.caption != recipe.caption || previous.ornaments != recipe.ornaments) {
                        page=try studioForegroundMetadata(recipe,old:previous,source:page)
                    } else {page.studio=recipe}
                    if recipe.kind == .lamp, let index=page.items.firstIndex(where: \.isLamplightGrid) {
                        page.items[index].decoration?.lamplightGridRows=recipe.rows
                    }
                } else {
                    if let asset=recipe.background {
                        if importedPackage != nil {
                            if !(value.paperBackgrounds ?? []).contains(asset) {value.paperBackgrounds=(value.paperBackgrounds ?? [])+[asset]}
                        } else {
                            guard (value.paperBackgrounds ?? []).contains(asset) || page.paperBackground==asset else {throw PersonalStorageError.unavailable}
                        }
                    }
                    if let preparedPreview {
                        try validateStudioPreview(preparedPreview,recipe:recipe,source:staged?.source ?? page)
                        page=preparedPreview
                    } else if let staged {page=try studioProposalIncludingStage(recipe,staged:staged,keeping:keeping)}
                    else {page = try studioProposal(recipe,source:page,keeping:keeping,preserveLamplightGrid:preserveLamplightGrid)}
                }
            } else {
                page.studio = nil
                page.studioInstanceTransform=nil
                page.studioForegroundTombstones=nil
                page.lamplightGridManaged = nil
                page.items.removeAll(where: \.isLamplightGrid)
                for i in page.items.indices {page.items[i].studioOrnament=nil;page.items[i].studioSlotIndex=nil;page.items[i].studioInstanceMember=nil}
                for i in page.offPaperMedia.indices {page.offPaperMedia[i].studioSlotIndex=nil;page.offPaperMedia[i].studioInstanceMember=nil}
            }
            try Self.save(page,day:day,in:&value)
            for key in staged?.keys ?? [] {value.stickers[key]?.lastUsed = .now}
            try Self.validateNotebook(value)
        }
        }
        }
    }

    @discardableResult
    func restoreOffPaperMedia(_ id:UUID, day:String, at:LayerPoint?=nil,expected:PersonalPage?=nil) throws -> PersonalLayer {
        var restored:PersonalLayer?
        try write { value in
            var page=Self.openPage(day,in:value)
            guard expected.map({$0==page}) ?? true,
                  let index=page.offPaperMedia.firstIndex(where:{$0.id==id}),page.offPaperMedia[index].locked != true else {throw PersonalStorageError.invalid}
            var item=page.offPaperMedia.remove(at:index)
            // Free restore is not an implicit calendar-slot assignment.
            item.calendarSlotDate=nil;item.calendarGeometryEdited=nil;item.studioSlotIndex=nil;item.studioInstanceMember=nil
            let requested=at ?? item.at
            guard requested.x.isFinite,requested.y.isFinite,
                  let target=page.clampedFixedPosition(for:item,near:requested) else {throw PersonalStorageError.paperOverflow}
            item.at=target
            page.items.append(item)
            try Self.save(page,day:day,in:&value)
            try Self.validateNotebook(value)
            restored=item
        }
        guard let restored else {throw PersonalStorageError.invalid}
        return restored
    }

    /// Explicit fill does not reapply a preset or rearrange existing layers.
    func studioVacantSlots(in page:PersonalPage)->[Int] {
        page.studioVacantIndices
    }

    /// Explicit template fill never reflows already placed objects, nor changes
    /// the user's current preset. Import and manifest commit are one transaction.
    @discardableResult
    func fillStudioFromStage(_ staged:StagedLayoutMedia,day:String,slot:Int?=nil) throws -> [PersonalLayer] {
        try validateLayoutMedia(staged,source:staged.source,day:day)
        let page=staged.baseline
        guard let recipe=page.studio,let paper=page.fixedBounds else{throw PersonalStorageError.invalid}
        let vacant=studioVacantSlots(in:page)
        let slots=slot.map{vacant.contains($0) ? [$0]:[]} ?? vacant
        guard !staged.layers.isEmpty,staged.layers.count<=slots.count else{throw PersonalStorageError.paperOverflow}
        let placed=try zip(recipe.targets(slots,for:staged.layers),staged.layers).map {index,item in
            let placed=try studioArranged(recipe,item:item,index:index,bounds:paper,defaults:page.elementStyleDefaults ?? [:])
            return try (page.studioInstanceTransform ?? StudioInstanceTransform()).applying(to:placed)
        }
        try withDurableLayoutFiles(staged) {
            try write {value in
                try validateLayoutMedia(staged,source:staged.source,day:day,in:value)
                var next=page
                next.insertStudioBoundMedia(placed)
                if let order=next.studioMediaOrder {next.studioMediaOrder=order+placed.map(\.id)}
                try Self.save(next,day:day,in:&value)
                for key in staged.keys {value.stickers[key]?.lastUsed = .now}
                try Self.validateNotebook(value)
            }
        }
        return placed
    }

    /// Explicit slot editing is separate from ordinary object movement. The
    /// source-space crop and media identity travel with the object, while the
    /// destination's actual instance geometry supplies the new outer frame.
    func studioMovedMediaProposal(_ source:PersonalPage,id:UUID,to target:Int)throws->PersonalPage {
        guard let recipe=source.studio,let paper=source.fixedBounds,
              let fromIndex=source.items.firstIndex(where:{$0.id==id && $0.studioMedia}),
              let origin=source.items[fromIndex].studioSlotIndex,
              origin != target,(0..<recipe.capacity).contains(origin),
              source.studioAvailableIndices(for:recipe,usingInstance:true).contains(target),
              source.studioAvailableIndices(for:recipe,usingInstance:true).contains(origin)
        else{throw PersonalStorageError.invalid}
        guard recipe.fitsRole(target,sticker:source.items[fromIndex].isSticker) else{throw PersonalStorageError.invalid}
        let occupied=source.items.indices.filter{source.items[$0].hasMedia && source.items[$0].studioSlotIndex==target}
        guard occupied.count<=1,occupied.allSatisfy({source.items[$0].studioMedia}) else{throw PersonalStorageError.invalid}
        let transform=source.studioInstanceTransform ?? StudioInstanceTransform()
        func place(_ item:PersonalLayer,_ slot:Int)throws->PersonalLayer {
            try transform.applying(to:studioArranged(recipe,item:item,index:slot,bounds:paper,defaults:source.elementStyleDefaults ?? [:],previous:recipe))
        }
        var next=source
        next.items[fromIndex]=try place(source.items[fromIndex],target)
        if let other=occupied.first {
            next.items[other]=try place(source.items[other],origin)
            if recipe.hasTypedSlots {next.items.swapAt(fromIndex,other)}
        } else if recipe.hasTypedSlots {
            let moved=next.items.remove(at:fromIndex)
            next.insertStudioBoundMedia([moved])
        }
        // Retain the media ordering for unrelated items, while the moved
        // template members now follow their explicit visual slot order.
        let bound=next.items.filter{$0.studioMedia && $0.studioSlotIndex != nil}
            .sorted{($0.studioSlotIndex ?? 0)<($1.studioSlotIndex ?? 0)}.map(\.id)
        let boundIDs=Set(bound)
        var iterator=bound.makeIterator()
        next.studioMediaOrder=source.studioMediaCandidates.map{item in
            boundIDs.contains(item.id) ? iterator.next() ?? item.id:item.id
        }
        next.refreshStudioDateOpacity()
        guard next.fitsPaper,next.paperGeometryValid else{throw PersonalStorageError.paperOverflow}
        return next
    }

    func moveStudioMedia(_ id:UUID,to slot:Int,day:String,expected:PersonalPage)throws {
        let proposed=try studioMovedMediaProposal(expected,id:id,to:slot)
        try write {value in
            guard Self.openPage(day,in:value)==expected else{throw PersonalStorageError.invalid}
            try Self.save(proposed,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    func fillStudioFromOffPaper(_ ids:[UUID],day:String,slot:Int?=nil,expected:PersonalPage?=nil) throws {
        guard !ids.isEmpty,Set(ids).count==ids.count else {throw PersonalStorageError.invalid}
        try write { value in
            var page=Self.openPage(day,in:value)
            guard expected.map({$0==page}) ?? true,let recipe=page.studio,let paper=page.fixedBounds else {throw PersonalStorageError.invalid}
            let byID=Dictionary(uniqueKeysWithValues:page.offPaperMedia.map{($0.id,$0)})
            let selected=try ids.map { id in
                guard let item=byID[id],item.studioMedia else {throw PersonalStorageError.invalid}
                return item
            }
            let vacant=studioVacantSlots(in:page)
            let available=slot.map{vacant.contains($0) ? [$0]:[]} ?? vacant
            guard selected.count<=available.count else {throw PersonalStorageError.paperOverflow}
            for (index, item) in zip(try recipe.targets(available,for:selected),selected) {
                let placed=try studioArranged(recipe,item:item,index:index,bounds:paper,defaults:page.elementStyleDefaults ?? [:])
                page.insertStudioBoundMedia([try (page.studioInstanceTransform ?? StudioInstanceTransform()).applying(to:placed)])
            }
            let restored=Set(ids)
            page.offPaperMedia.removeAll{restored.contains($0.id)}
            try Self.save(page,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    func removeOffPaperMedia(_ id:UUID, day:String) throws {
        try write { value in
            var page=Self.openPage(day,in:value)
            guard let index=page.offPaperMedia.firstIndex(where:{$0.id==id}) else {throw PersonalStorageError.invalid}
            page.offPaperMedia.remove(at:index)
            try Self.save(page,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    func setPageReveal(_ recipe:JournalPageRevealRecipe,day:String) throws {
        try write {value in
            var page=Self.openPage(day,in:value)
            page.revealRecipe=recipe
            try Self.save(page,day:day,in:&value)
        }
    }

    /// Only legacy Free pages may be adapted; new fixed pages retain their
    /// notebook ratio. Refuse a conversion that clips locked or existing art.
    func adaptLegacyPaper(day:String)throws {
        let source=displayPage(day)
        guard source.paperRatio==nil else{throw PersonalStorageError.invalid}
        let ratio=bookPaperRatio(bookRef(day))
        let proposed=try JournalFixedLayout.fit(source,ratio:ratio)
        guard proposed.paperGeometryValid,proposed.fitsPaper else{throw PersonalStorageError.paperOverflow}
        try applyAutoLayout(proposed,source:source,day:day)
    }

    /// Translate the frozen group as one transaction, clamping only the
    /// common displacement. Individual frame geometry and spacing are stable.
    func moveLayoutGroup(day:String,delta:CGSize)throws {
        guard delta.width.isFinite,delta.height.isFinite else{throw PersonalStorageError.invalid}
        try write {value in
            var page=Self.openPage(day,in:value)
            guard let group=page.frozenLayout,let bounds=page.fixedBounds else{throw PersonalStorageError.invalid}
            let ids=Set(group.members)
            let members=page.items.filter{ids.contains($0.id)}
            guard !members.isEmpty,members.allSatisfy({$0.locked != true}) else{throw PersonalStorageError.invalid}
            let occupied=PaperBoardGeometry.occupied(members)
            guard !occupied.isNull,occupied.width<=bounds.width,occupied.height<=bounds.height else{throw PersonalStorageError.paperOverflow}
            let dx=min(bounds.maxX-occupied.maxX,max(bounds.minX-occupied.minX,delta.width))
            let dy=min(bounds.maxY-occupied.maxY,max(bounds.minY-occupied.minY,delta.height))
            for i in page.items.indices where ids.contains(page.items[i].id) {
                page.items[i].at.x+=Double(dx/340);page.items[i].at.y+=Double(dy/340)
            }
            guard page.fitsPaper else{throw PersonalStorageError.paperOverflow}
            try Self.save(page,day:day,in:&value)
        }
    }

    /// Swap within an existing frozen instance without re-running its recipe.
    /// Calendar slots keep date identity and frame geometry; only the actual
    /// media payload/crop travels. Unrelated and locked layers are immutable.
    func swapLayoutSlots(_ first:UUID,_ second:UUID,day:String)throws {
        guard first != second else{return}
        try write {value in
            var page=Self.openPage(day,in:value)
            guard let a=page.items.firstIndex(where:{$0.id==first}),
                  let b=page.items.firstIndex(where:{$0.id==second}) else{throw PersonalStorageError.invalid}
            let lhs=page.items[a],rhs=page.items[b]
            guard lhs.locked != true,rhs.locked != true else{throw PersonalStorageError.invalid}
            if lhs.calendarSlotDate != nil && rhs.calendarSlotDate != nil && lhs.isPhoto && rhs.isPhoto {
                page.items[a]=try calendarMedia(rhs,in:lhs)
                page.items[b]=try calendarMedia(lhs,in:rhs)
            } else {
                let members=Set(page.frozenLayout?.members ?? [])
                let calendar=rhs.calendarSlotDate != nil
                guard calendar || members.contains(second),
                      lhs.hasMedia || lhs.isEmptyPhotoFrame,rhs.hasMedia || rhs.isEmptyPhotoFrame else{throw PersonalStorageError.invalid}
                func fit(_ source:PersonalLayer,into slot:PersonalLayer)throws->PersonalLayer {
                    var next=source
                    let box=slot.rotatedSize(slot.logicalSize()),size=source.rotatedSize(source.logicalSize())
                    guard size.width>0,size.height>0,box.width>0,box.height>0 else{throw PersonalStorageError.invalid}
                    let scale=source.displayScale*Double(min(box.width/size.width,box.height/size.height))
                    guard scale.isFinite,scale>=0.25 else{throw PersonalStorageError.paperOverflow}
                    next.scale=min(2.5,scale);next.at=slot.at
                    return next
                }
                var outgoing=try fit(lhs,into:rhs)
                var incoming=try fit(rhs,into:lhs)
                outgoing.calendarSlotDate=rhs.calendarSlotDate
                incoming.calendarSlotDate=lhs.calendarSlotDate
                page.items[a]=outgoing
                if rhs.isEmptyPhotoFrame && !members.contains(first) && lhs.calendarSlotDate==nil {
                    page.items.remove(at:b)
                } else {
                    page.items[b]=incoming
                }
                if !members.contains(first),members.contains(second),let old=page.frozenLayout {
                    page.frozenLayout=JournalFrozenLayout(settings:old.settings,members:old.members.map{$0==second ? first:$0})
                }
            }
            guard page.fitsPaper else{throw PersonalStorageError.paperOverflow}
            try Self.save(page,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    func applyPageRatio(_ ratio:JournalPaperRatio?,day:String) throws {
        let source=displayPage(day)
        var proposed=source
        proposed.paperRatio=ratio
        if let ratio,!proposed.fitsPaper {
            guard let fitted=try? JournalFixedLayout.fit(proposed,ratio:ratio) else {throw PersonalStorageError.paperOverflow}
            proposed=fitted
        }
        try applyAutoLayout(proposed,source:source,day:day)
    }

    func applyNaturalComposition(_ composition:JournalNaturalLayout.Composition,ids:Set<UUID>,
                                 day:String,expected:PersonalPage)throws {
        let proposed=try JournalNaturalLayout.reflow(expected,ids:ids,composition:composition)
        try saveCreationLayout(proposed,expected:expected,day:day)
    }

    func restoreCollage(ids:Set<UUID>,day:String,expected:PersonalPage)throws {
        let members=expected.items.filter{ids.contains($0.id)}
        guard let group=members.first?.previousCollage?.group,!members.isEmpty,
              expected.items.filter({$0.previousCollage?.group==group}).count==members.count,
              members.allSatisfy({$0.previousCollage?.group==group && $0.directLayoutGroup==nil &&
                  $0.locked != true && !expected.editableTemplateMemberIDs.contains($0.id)}) else{throw PersonalStorageError.invalid}
        var proposed=expected
        for i in proposed.items.indices where ids.contains(proposed.items[i].id) {
            if let previous=proposed.items[i].previousCollage {proposed.items[i]=previous.applying(to:proposed.items[i])}
        }
        let occupied=expected.items.filter{!ids.contains($0.id)}.map{PaperBoardGeometry.occupied([$0])}
        let restored=proposed.items.filter{ids.contains($0.id)}
        guard restored.allSatisfy({layer in
            let box=PaperBoardGeometry.occupied([layer])
            return !occupied.contains{$0.intersects(box)}
        }) else{throw PersonalStorageError.paperOverflow}
        try saveCreationLayout(proposed,expected:expected,day:day)
    }

    func setCollageContain(_ contain:Bool?,ids:Set<UUID>,groupDefault:Bool,day:String,expected:PersonalPage)throws {
        let proposed=try JournalDirectLayout.settingContain(expected,ids:ids,contain:contain,groupDefault:groupDefault)
        try saveCreationLayout(proposed,expected:expected,day:day)
    }

    private func saveCreationLayout(_ proposed:PersonalPage,expected:PersonalPage,day:String)throws {
        try write {value in
            guard Self.openPage(day,in:value)==expected,proposed.containsNewLayoutGeometry(from:expected) else {
                throw PersonalStorageError.invalid
            }
            try Self.save(proposed,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    func detachStudioLayout(day:String,expected:PersonalPage)throws {
        try write {value in
            var page=Self.openPage(day,in:value)
            guard page==expected,page.studio != nil else{throw PersonalStorageError.invalid}
            for i in page.items.indices where page.items[i].hasMedia && page.items[i].locked != true {
                page.items[i].studioSlotIndex=nil
                page.items[i].studioInstanceMember=nil
            }
            // A detached item must not return to its former slot on expansion.
            for i in page.offPaperMedia.indices where page.offPaperMedia[i].locked != true {
                page.offPaperMedia[i].studioSlotIndex=nil
                page.offPaperMedia[i].studioInstanceMember=nil
            }
            try Self.save(page,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    func removeStudioTheme(day:String,expected:PersonalPage)throws {
        try write {value in
            var page=Self.openPage(day,in:value)
            guard page==expected,let studio=page.studio else{throw PersonalStorageError.invalid}
            page.items.removeAll{($0.isLamplightGrid || $0.studioOrnament == true) && $0.locked != true}
            for i in page.items.indices {
                page.items[i].studioSlotIndex=nil;page.items[i].studioInstanceMember=nil;page.items[i].studioOrnament=nil
            }
            for i in page.offPaperMedia.indices {
                page.offPaperMedia[i].studioSlotIndex=nil;page.offPaperMedia[i].studioInstanceMember=nil
            }
            if studio.background != nil,page.paperBackground==studio.background,page.backgroundFraming==studio.framing {
                page.paperBackground=nil;page.backgroundFraming=nil
            }
            if page.paperColor==studio.color {page.paperColor=nil}
            if page.revealRecipe==studio.motion {page.revealRecipe=nil}
            page.studio=nil;page.studioInstanceTransform=nil;page.studioForegroundTombstones=nil;page.lamplightGridManaged=nil
            try Self.save(page,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    /// A temporary multi-selection transforms only geometry; it does not
    /// create a layout group, update a template, or re-run packing.
    func applyDirectSlotCrop(_ proposed:PersonalPage,source:PersonalPage,id:UUID,day:String)throws {
        guard let i=source.items.firstIndex(where:{$0.id==id}),proposed.items.map(\.id)==source.items.map(\.id),
              source.items[i].isPhoto,source.items[i].locked != true,
              (source.items[i].directLayoutGroup != nil || source.items[i].preservesStudioPhotoFrame),
              let crop=proposed.items[i].crop,crop.valid else{throw PersonalStorageError.invalid}
        var expected=source
        expected.items[i].crop=crop
        guard expected==proposed else{throw PersonalStorageError.invalid}
        try write(pageEditDay:day) {value in
            guard Self.openPage(day,in:value)==source else{throw PersonalStorageError.invalid}
            guard proposed != source else{return}
            try Self.save(proposed,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    func applySelectionTransform(_ proposed:PersonalPage,source:PersonalPage,ids:Set<UUID>,day:String,wholeStudio:Bool=false)throws {
        if ids.isEmpty,wholeStudio,source.studio != nil {
            // An empty template still has a logical structure. No placeholder
            // media or fabricated layer is needed to persist its geometry.
            _ = try source.studioTransform(after:proposed,ids:ids)
            try write(pageEditDay:day) {value in
                guard Self.openPage(day,in:value)==source else{throw PersonalStorageError.invalid}
                guard proposed != source else{return}
                try Self.save(proposed,day:day,in:&value)
                try Self.validateNotebook(value)
            }
            return
        }
        guard !ids.isEmpty,proposed.items.map(\.id)==source.items.map(\.id),proposed.fitsPaper else{throw PersonalStorageError.invalid}
        var allowed=source
        for i in source.items.indices {
            let old=source.items[i],new=proposed.items[i]
            if ids.contains(old.id),old.locked != true {
                allowed.items[i].at=new.at;allowed.items[i].scale=new.scale;allowed.items[i].angle=new.angle
                if old.supportsAuthoredMediaOverflow,old.authoredPaperOverflow != new.authoredPaperOverflow {
                    let expected=PaperBoardGeometry.authoredPlacement(new,in:source.fixedBounds)
                    guard expected.authoredPaperOverflow==new.authoredPaperOverflow,
                          ids.count==1 || new.authoredPaperOverflow != true else{throw PersonalStorageError.invalid}
                    allowed.items[i].authoredPaperOverflow=new.authoredPaperOverflow
                }
                if old.supportsFreeStickerSizing || old.isSticker && old.directLayoutGroup != nil {
                    guard new.stickerSizeValid else{throw PersonalStorageError.invalid}
                    allowed.items[i].templateStickerBaseEdge=new.templateStickerBaseEdge
                }
            }
        }
        // The store owns outer-frame metadata. Older callers and a combined
        // one-/two-finger preview may omit it or derive it in two steps.
        var geometryOnly=proposed
        for i in source.items.indices where ids.contains(source.items[i].id) {
            geometryOnly.items[i].directLayoutOuterBounds=source.items[i].directLayoutOuterBounds
        }
        guard ids.isSubset(of:Set(source.items.filter{$0.locked != true}.map(\.id))),allowed==geometryOnly,allowed.items.allSatisfy(\.editorPropertiesValid) else{throw PersonalStorageError.invalid}
        // Individual overflow permission is not a group-layout permission.
        // Validate the actual transformed bounds at the durable write boundary,
        // including old overflow markers that did not change in the proposal.
        if ids.count>1,allowed != source,let paper=source.fixedBounds {
            let occupied=PaperBoardGeometry.occupied(allowed.items.filter{ids.contains($0.id)})
            guard JournalRecipeGeometry.contains(paper,occupied) else{throw PersonalStorageError.paperOverflow}
        }
        JournalDirectLayout.updateOuterBounds(source:source,proposed:&allowed,ids:ids)
        if wholeStudio,source.studio != nil,allowed != source {
            allowed.studioInstanceTransform=try source.studioTransform(after:allowed,ids:ids)
        }
        try write(pageEditDay:day) {value in
            guard Self.openPage(day,in:value)==source else{throw PersonalStorageError.invalid}
            guard allowed != source else{return}
            try Self.save(allowed,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    func applyAutoLayout(_ proposed: PersonalPage, source: PersonalPage, day: String, markLayout:Bool=false) throws {
        try write {
            let current = Self.openPage(day, in: $0)
            // A geometry-only proposal may not change any page metadata.
            // Copy the allowlist into the original value, rather than listing
            // forbidden fields (which silently misses later schema additions).
            var allowed=source
            allowed.items=proposed.items
            allowed.paperRatio=proposed.paperRatio
            guard current == source,
                  proposed.items.map(\.id) == source.items.map(\.id),
                  allowed == proposed,proposed.fitsPaper,proposed.containsNewLayoutGeometry(from:source) else {
                throw PersonalStorageError.invalid
            }
            for (before, after) in zip(source.items, proposed.items) {
                var expected = before
                expected.at = after.at
                expected.scale = after.scale
                guard expected == after, before.locked != true || before == after else { throw PersonalStorageError.invalid }
            }
            var saved=proposed
            if markLayout {saved.layoutApplied=true}
            try Self.save(saved, day: day, in: &$0)
        }
    }

    /// Recompute the styled alternative rather than trusting offsets or image
    /// metadata from a preview. The geometry-only API keeps its old contract.
    func applyStyledAutoLayout(_ options:JournalFixedLayout.Options,source:PersonalPage,day:String) throws {
        guard options.recipe==nil,displayPage(day)==source else {throw PersonalStorageError.invalid}
        var next=try JournalFixedLayout.arrange(source,ratio:source.paperRatio ?? .portrait,options:options)
        next.layoutApplied=true
        guard next.items.map(\.id)==source.items.map(\.id),next.fitsPaper,next.containsNewLayoutGeometry(from:source) else {throw PersonalStorageError.invalid}
        try write { value in
            guard Self.openPage(day,in:value)==source else {throw PersonalStorageError.invalid}
            try Self.save(next,day:day,in:&value)
            try Self.validateNotebook(value)
        }
    }

    private static func validateComposition(_ proposed:PersonalPage,source:PersonalPage) throws {
        let retained=Set(source.items.map(\.id))
        let after=Dictionary(grouping:proposed.items,by:\.id)
        guard after.values.allSatisfy({$0.count==1}),source.finish==proposed.finish,
              source.representative==proposed.representative,source.pageGrade==proposed.pageGrade,source.paperMaterial==proposed.paperMaterial, proposed.compositionPaper?.valid ?? true, proposed.fitsPaper,
              proposed.paperGeometryValid else {throw PersonalStorageError.invalid}
        let removed=source.items.filter{after[$0.id]==nil}
        guard removed.allSatisfy({$0.compositionGenerated==true && !$0.hasMedia && !$0.isPrimary && $0.locked != true}),
              proposed.items.filter({retained.contains($0.id)}).map(\.id)==source.items.filter({after[$0.id] != nil}).map(\.id),
              proposed.items.filter({!retained.contains($0.id)}).allSatisfy({$0.compositionGenerated==true && !$0.hasMedia && !$0.isPrimary && $0.sticker.isEmpty && $0.sourcePhoto==nil && $0.artOriginal==nil && $0.artColorBase==nil && ($0.isText || $0.isDecoration)}) else {throw PersonalStorageError.invalid}
        for before in source.items {
            guard let next=after[before.id]?.first else{continue}
            if !before.hasMedia || before.locked==true {guard before==next else{throw PersonalStorageError.invalid};continue}
            var expected=before;expected.at=next.at;expected.scale=next.scale
            if abs(before.angle)<0.001 {expected.angle=next.angle}
            if before.isSticker && before.stickerAspect==nil {expected.stickerAspect=next.stickerAspect}
            if before.isPhoto && before.photoAspect==nil {expected.photoAspect=next.photoAspect}
            if before.isSticker && JournalCompositionV3.usesDefaultStickerAppearance(before) {
                expected.edge=next.edge;expected.whiteEdge=next.whiteEdge;expected.edgeWidth=next.edgeWidth;expected.customEdge=next.customEdge;expected.outlinePattern=next.outlinePattern;expected.outlineGap=next.outlineGap
                expected.localStyleProperties=JournalCompositionV3.recipeStyleOwnership(from:before,to:expected)
            }
            guard expected==next else{throw PersonalStorageError.invalid}
        }
    }
    func applyComposition(_ proposed:PersonalPage,source:PersonalPage,day:String,selected:Set<UUID>=[],recipe:StickerArtRecipe?=nil,rendered:[String:URL]=[:]) throws {
        guard openingError==nil,pendingPlacement==nil,!stagingPlacement,canOpen(day),displayPage(day)==source else{throw PersonalStorageError.invalid}
        try Self.validateComposition(proposed,source:source)
        if !selected.isEmpty {try commitArtPresentation(source:source,proposed:proposed,day:day,selected:selected,recipe:recipe,rendered:rendered);return}
        guard recipe==nil,rendered.isEmpty else{throw PersonalStorageError.invalid}
        try write { next in
            guard Self.openPage(day,in:next)==source else{throw PersonalStorageError.invalid}
            try Self.save(proposed,day:day,in:&next)
            try Self.validateNotebook(next)
        }
    }

    /// Shared art staging contract: never trust a pre-existing file solely
    /// because its filename equals the generated digest.
    private func stageArtMedia(_ url:URL,created:inout [URL]) throws -> String {
        guard let length=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,
              (1...40_000_000).contains(length) else {throw PersonalStorageError.invalid}
        let data=try Data(contentsOf:url,options:.mappedIfSafe)
        guard data.count==length,StickerArtRenderer.isCompleteArtPNG(data) else {throw PersonalStorageError.invalid}
        let digest=Self.digest(data),target=mediaDirectory.appendingPathComponent(digest)
        let existed=FileManager.default.fileExists(atPath:target.path)
        if existed {
            guard let stored=bytes(digest),Self.digest(stored)==digest else {throw PersonalStorageError.invalid}
        }
        let key=try Self.stageImmutable(data,in:mediaDirectory)
        if !existed {created.append(target)}
        return key
    }

    /// Art is a layer-local appearance change. Source IDs and geometry stay
    /// intact; original cutouts participate in backup and media retention.
    func applyCanvasArt(source:PersonalPage,day:String,selected:Set<UUID>,recipe:StickerArtRecipe?,
                        rendered:[String:URL],layout:PersonalPage?=nil) throws {
        guard openingError==nil,pendingPlacement==nil,!stagingPlacement,
              displayPage(day)==source,!selected.isEmpty,canOpen(day) else {throw PersonalStorageError.invalid}
        let proposed=layout ?? source
        guard proposed.items.map(\.id)==source.items.map(\.id),
              proposed.finish==source.finish,proposed.representative==source.representative,proposed.paperColor==source.paperColor,proposed.paperRatio==source.paperRatio,proposed.compositionPaper==source.compositionPaper,proposed.paperBackground==source.paperBackground,proposed.pageGrade==source.pageGrade,proposed.paperMaterial==source.paperMaterial,proposed.fitsPaper else {throw PersonalStorageError.invalid}
        for (before,after) in zip(source.items,proposed.items) {
            var expected=before;expected.at=after.at;expected.scale=after.scale
            guard expected==after,before.locked != true || before==after else {throw PersonalStorageError.invalid}
        }
        try commitArtPresentation(source:source,proposed:proposed,day:day,selected:selected,recipe:recipe,rendered:rendered)
    }

    private func commitArtPresentation(source:PersonalPage,proposed:PersonalPage,day:String,selected:Set<UUID>,
                                       recipe:StickerArtRecipe?,rendered:[String:URL]) throws {
        guard openingError==nil,pendingPlacement==nil,!stagingPlacement,displayPage(day)==source,
              !selected.isEmpty,canOpen(day) else {throw PersonalStorageError.invalid}
        let targets=source.items.filter { selected.contains($0.id) }
        guard targets.count==selected.count,targets.allSatisfy({$0.isSticker && $0.locked != true}) else {throw PersonalStorageError.invalid}
        let origins=Set(targets.map{$0.artInput(for:recipe)})
        if recipe?.style == .colorOnly {
            for key in Set(targets.map{$0.artOriginal ?? $0.sticker}) {
                guard let data=bytes(key),Self.digest(data)==key else {throw PersonalStorageError.invalid}
            }
        }
        guard (recipe == nil ? rendered.isEmpty : Set(rendered.keys)==origins) else {throw PersonalStorageError.invalid}
        var replacements:[String:String]=[:],created:[URL]=[]
        do {
            for key in origins.sorted() {
                guard let original=bytes(key),Self.digest(original)==key else {throw PersonalStorageError.invalid}
                if recipe != nil {
                    guard let url=rendered[key] else {throw PersonalStorageError.invalid}
                    replacements[key]=try stageArtMedia(url,created:&created)
                } else { replacements[key]=key }
            }
            try write { next in
                let current=Self.openPage(day,in:next)
                guard current==source else {throw PersonalStorageError.invalid}
                var result=proposed
                for i in result.items.indices where selected.contains(result.items[i].id) {
                    let input=result.items[i].artInput(for:recipe)
                    guard let output=replacements[input] else {throw PersonalStorageError.invalid}
                    // For legacy layers, freeze the original effective aspect
                    // before the thumbnail decoder can round the pixel ratio.
                    if result.items[i].stickerAspect == nil {
                        result.items[i].stickerAspect=mediaAspect(result.items[i].sticker).map{min(100,max(0.01,$0))}
                    }
                    result.items[i].applyArtAppearance(output,recipe:recipe)
                }
                try Self.save(result,day:day,in:&next)
                try Self.validateNotebook(next)
            }
        } catch {
            let retained=Self.referencedKeys(notebook)
            for file in created where !retained.contains(file.lastPathComponent) {try? FileManager.default.removeItem(at:file)}
            throw error
        }
    }


    /// Generate a normal editable page without writing or updating recency.
    func prepareVectorTemplate(_ request: JournalTemplateRequest, templateID: String,atlasVariant:Int=0) async throws -> JournalTemplateProposal {
        guard canOpen(request.day), displayPage(request.day)==request.source,
              !request.keys.isEmpty, Set(request.keys).count==request.keys.count else { throw PersonalStorageError.invalid }
        // Atlas collision masks were designed in full-bitmap coordinates.
        // Keep its original aspect and untrimmed renderer in agreement; the
        // editorial families use the exact visible crop below.
        if templateID==ObjectAtlasPlanner.id {
            var records:[PersonalSticker]=[],aspects:[Double]=[],urls:[URL]=[]
            for key in request.keys {
                guard let record=notebook.stickers[key],let url=thumbnailURL(record.displayAsset),
                      let aspect=mediaAspect(record.displayAsset),aspect.isFinite,(0.01...100).contains(aspect) else {
                    throw PersonalStorageError.invalid
                }
                records.append(record);aspects.append(aspect);urls.append(url)
            }
            let inputs=urls
            let worker=Task.detached(priority:.userInitiated) { () throws -> [ObjectAtlasShape?] in
                var shapes:[ObjectAtlasShape?]=[]
                for url in inputs {
                    try Task.checkCancellation()
                    shapes.append(try autoreleasepool { ObjectAtlasShapeReader.read(try Data(contentsOf:url)) })
                }
                return shapes
            }
            let shapes=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
            try Task.checkCancellation()
            guard canOpen(request.day),displayPage(request.day)==request.source,
                  records.allSatisfy({ $0==notebook.stickers[$0.id] }) else { throw PersonalStorageError.invalid }
            let page=try JournalTemplateComposition.make(source:request.source,records:records,aspects:aspects,
                trims:Array(repeating:nil,count:records.count),template:nil,day:request.day,atlas:true,
                atlasShapes:shapes,atlasVariant:atlasVariant)
            return JournalTemplateProposal(request:request,templateID:templateID,records:records,page:try request.stablePage(page))
        }
        var records: [PersonalSticker] = []
        var missing: [String:URL] = [:]
        var geometry: [String:KitStickerVisibleGeometry] = [:]
        for key in request.keys {
            guard let record=notebook.stickers[key],let url=thumbnailURL(record.displayAsset) else { throw PersonalStorageError.invalid }
            records.append(record)
            if let cached=templateAlphaCache[record.displayAsset] { geometry[record.displayAsset]=cached }
            else { missing[record.displayAsset]=url }
        }
        if !missing.isEmpty {
            let urls=missing
            let worker=Task.detached(priority:.userInitiated) { () throws -> [String:KitStickerVisibleGeometry] in
                var output:[String:KitStickerVisibleGeometry]=[:]
                for (key,url) in urls {
                    try Task.checkCancellation()
                    output[key]=try autoreleasepool { try JournalStickerAlpha.analyze(url) }
                }
                return output
            }
            let scanned=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
            try Task.checkCancellation()
            if templateAlphaCache.count+scanned.count>256 { templateAlphaCache.removeAll(keepingCapacity:true) }
            for (key,value) in scanned { templateAlphaCache[key]=value; geometry[key]=value }
        }
        try Task.checkCancellation()
        guard canOpen(request.day),displayPage(request.day)==request.source,
              records.allSatisfy({ $0==notebook.stickers[$0.id] }) else { throw PersonalStorageError.invalid }
        let ordered=try records.map { record -> KitStickerVisibleGeometry in
            guard let value=geometry[record.displayAsset] else { throw PersonalStorageError.invalid }
            return value
        }
        let template=try VectorKitBundle.template(templateID)
        let page=try JournalTemplateComposition.make(source:request.source,records:records,
            aspects:ordered.map(\.aspect),trims:ordered.map(\.trim),template:template,day:request.day)
        return JournalTemplateProposal(request:request,templateID:templateID,records:records,page:try request.stablePage(page))
    }

    func prepareKitPhotoLayout(_ request:KitPhotoLayoutRequest,layoutID:String,data:[Data]) throws -> KitPhotoLayoutProposal {
        guard canOpen(request.day),displayPage(request.day)==request.source,
              let asset=VectorKitBundle.asset(layoutID),let layout=asset.layout,layout.valid,
              data.count==layout.slots.count else { throw PersonalStorageError.invalid }
        var records:[KitPhotoLayoutMedia]=[]
        var images:[String:UIImage]=[:]
        for bytes in data {
            guard !bytes.isEmpty,bytes.count<=40_000_000,let image=Self.previewImage(bytes),
                  let source=CGImageSourceCreateWithData(bytes as CFData,nil),
                  let props=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
                  let w=(props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
                  let h=(props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
                  w>0,h>0 else { throw PersonalStorageError.invalid }
            let orientation=(props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
            let aspect=(5...8).contains(orientation) ? h/w:w/h
            guard aspect.isFinite,(0.01...100).contains(aspect) else { throw PersonalStorageError.invalid }
            let key=Self.digest(bytes)
            records.append(KitPhotoLayoutMedia(key:key,bytes:bytes,aspect:aspect))
            images[key]=image
        }
        let occupied=PaperBoardGeometry.occupied(request.source.items)
        let preferredTop:CGFloat=occupied.isNull ? 18 : max(18,occupied.maxY+24)
        let nominalFrames=layout.frames(width:280)
        let nominalBottom=nominalFrames.map(\.maxY).max() ?? 0
        guard nominalBottom.isFinite,nominalBottom>0 else { throw PersonalStorageError.invalid }
        var top=preferredTop
        var left:CGFloat=30
        var frames=nominalFrames
        if let board=request.source.fixedBounds {
            // Fit the composition as a unit below existing content so preview
            // and commit agree on the exact paper and the original art is untouched.
            top=max(preferredTop,board.minY+18)
            let availableHeight=board.maxY-top-30
            guard board.width>60,availableHeight>0 else { throw PersonalStorageError.paperOverflow }
            let factor=min(1,(board.width-60)/280,availableHeight/nominalBottom)
            let width=280*factor
            left=board.midX-width/2
            frames=layout.frames(width:width)
        }
        var page=request.source
        for (record,frame) in zip(records,frames) {
            let target=Double(frame.width/frame.height)
            guard let crop=EditorV3Geometry.presetWindow(CGRect(x:0,y:0,width:1,height:1),
                  sourceAspect:record.aspect,targetAspect:target) else { throw PersonalStorageError.invalid }
            var layer=PersonalLayer(sticker:record.key,at:LayerPoint(x:(left+frame.midX)/340,y:(top+frame.midY)/340),kind:.photo)
            layer.photoAspect=record.aspect
            layer.crop=PhotoCrop(x:crop.minX,y:crop.minY,width:crop.width,height:crop.height)
            layer.photoFrame = .original
            let fit=Double(frame.width/layer.logicalSize().width)
            if (0.25...2.5).contains(fit) {
                layer.scale=fit
            } else {
                // A valid proportional kit can have a cell smaller than a
                // quarter of the default photo size. Store its actual frame
                // instead of changing the crop or clipping the requested size.
                let scale=min(2.5,max(0.25,fit))
                layer.photoFrameWidth=frame.width/scale
                layer.photoFrameHeight=frame.height/scale
                layer.photoRatioLocked=true
                layer.scale=scale
                guard layer.editorPropertiesValid else{throw PersonalStorageError.invalid}
            }
            let size=layer.logicalSize()
            guard (0.25...2.5).contains(layer.scale ?? 0),
                  abs(size.width-frame.width)<0.00001,abs(size.height-frame.height)<0.00001 else { throw PersonalStorageError.invalid }
            page.items.append(layer)
        }
        guard page.fitsPaper else { throw PersonalStorageError.paperOverflow }
        return KitPhotoLayoutProposal(request:request,layoutID:layoutID,records:records,page:page,images:images)
    }

    func applyKitPhotoLayout(_ proposal:KitPhotoLayoutProposal) throws {
        let request=proposal.request
        guard canOpen(request.day),Self.openPage(request.day,in:notebook)==request.source,
              Array(proposal.page.items.prefix(request.source.items.count))==request.source.items,
              proposal.page.finish==request.source.finish,proposal.page.representative==request.source.representative,
              let layout=VectorKitBundle.asset(proposal.layoutID)?.layout,
              layout.valid,layout.slots.count==proposal.records.count else { throw PersonalStorageError.invalid }
        let additions=Array(proposal.page.items.dropFirst(request.source.items.count))
        guard additions.allSatisfy(\.isPhoto),additions.map(\.sticker)==proposal.records.map(\.key) else { throw PersonalStorageError.invalid }
        // Validate every record and the candidate manifest before touching media.
        // A failed later slot must not leave earlier photos staged on disk.
        guard openingError==nil,pendingPlacement==nil,!stagingPlacement,
              proposal.records.allSatisfy({Self.digest($0.bytes)==$0.key && !$0.bytes.isEmpty && $0.bytes.count<=40_000_000 && UIImage(data:$0.bytes) != nil}) else {
            throw PersonalStorageError.invalid
        }
        var candidate=notebook
        try Self.save(proposal.page,day:request.day,in:&candidate)
        try Self.validateNotebook(candidate)
        var created:[URL]=[]
        do {
            for media in proposal.records {
                let url=mediaDirectory.appendingPathComponent(media.key)
                if FileManager.default.fileExists(atPath:url.path) {
                    guard bytes(media.key)==media.bytes else{throw PersonalStorageError.invalid}
                } else {
                    guard try stage(media.bytes)==media.key else{throw PersonalStorageError.invalid}
                    created.append(url)
                }
            }
            try write {
                guard Self.openPage(request.day,in:$0)==request.source else{throw PersonalStorageError.invalid}
                $0=candidate
            }
        } catch {
            let retained=Self.referencedKeys(notebook)
            for url in created where !retained.contains(url.lastPathComponent) {
                try? FileManager.default.removeItem(at:url)
            }
            throw error
        }
    }

    func exportTrimmedSticker(_ layer:PersonalLayer,maximum:Int) throws -> UIImage {
        guard layer.isSticker,let trim=layer.templateStickerTrim,let url=thumbnailURL(layer.sticker) else { throw PersonalStorageError.invalid }
        return try JournalStickerAlpha.exportImage(url,trim:trim,maximum:maximum)
    }

    /// Same atomic manifest/history path as existing auto-layout and sticker placement.
    func applyVectorTemplate(_ proposal: JournalTemplateProposal,selected:Set<UUID>=[],
                             recipe:StickerArtRecipe?=nil,rendered:[String:URL]=[:]) throws {
        let request=proposal.request
        guard openingError==nil,pendingPlacement==nil,!stagingPlacement,canOpen(request.day),
              displayPage(request.day)==request.source,
              proposal.records.map(\.id)==request.keys,
              proposal.records.allSatisfy({ $0==notebook.stickers[$0.id] }),
              Array(proposal.page.items.prefix(request.source.items.count))==request.source.items,
              proposal.page.finish==request.source.finish,proposal.page.representative==request.source.representative else {
            throw PersonalStorageError.invalid
        }
        let appended=Array(proposal.page.items.dropFirst(request.source.items.count))
        guard appended.filter(\.isSticker).map({ $0.collectionStickerID ?? $0.sticker })==request.keys,
              appended.allSatisfy({$0.isSticker || $0.isText || $0.isDecoration}) else {throw PersonalStorageError.invalid}
        let targets=appended.filter{selected.contains($0.id)}
        guard targets.count==selected.count,targets.allSatisfy({$0.isSticker && $0.locked != true}),
              !selected.isEmpty || (recipe==nil && rendered.isEmpty) else {throw PersonalStorageError.invalid}
        let origins=Set(targets.map{$0.artInput(for:recipe)})
        if recipe?.style == .colorOnly {
            for key in Set(targets.map{$0.artOriginal ?? $0.sticker}) {
                guard let data=bytes(key),Self.digest(data)==key else {throw PersonalStorageError.invalid}
            }
        }
        guard recipe==nil ? rendered.isEmpty : Set(rendered.keys)==origins else {throw PersonalStorageError.invalid}
        var replacements:[String:String]=[:],created:[URL]=[]
        do {
            for key in origins.sorted() {
                guard let input=bytes(key),Self.digest(input)==key else {throw PersonalStorageError.invalid}
                if recipe != nil {
                    guard let url=rendered[key] else {throw PersonalStorageError.invalid}
                    replacements[key]=try stageArtMedia(url,created:&created)
                } else {replacements[key]=key}
            }
            var page=proposal.page
            for index in page.items.indices where selected.contains(page.items[index].id) {
                let input=page.items[index].artInput(for:recipe)
                guard let output=replacements[input] else {throw PersonalStorageError.invalid}
                page.items[index].applyArtAppearance(output,recipe:recipe)
            }
            try write {
                guard Self.openPage(request.day,in:$0)==request.source else {throw PersonalStorageError.invalid}
                for key in request.keys { $0.stickers[key]?.lastUsed = .now }
                try Self.save(page,day:request.day,in:&$0)
                try Self.validateNotebook($0)
            }
        } catch {
            let retained=Self.referencedKeys(notebook)
            for file in created where !retained.contains(file.lastPathComponent) {try? FileManager.default.removeItem(at:file)}
            throw error
        }
    }

    func update(_ layer: PersonalLayer, day: String, expected:PersonalLayer?=nil) throws {
        // Keep validation local on high-frequency property commits. Full
        // notebook validation remains at archive/import and batch boundaries.
        guard layer.editorPropertiesValid else{throw PersonalStorageError.invalid}
        if layer.isDecoration {
            guard let value=layer.decoration, VectorKitBundle.valid(value) else { throw PersonalStorageError.invalid }
        }
        try write(pageEditDay:day) {
            var page = Self.openPage(day, in: $0)
            guard let index = page.items.firstIndex(where: { $0.id == layer.id }),
                  expected.map({page.items[index]==$0}) ?? true else { throw PersonalStorageError.invalid }
            if layer.isText && (layer.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                page.items.remove(at: index)
            } else {
                page.items[index] = PaperBoardGeometry.authoredEdit(layer,previous:page.items[index],in:page.fixedBounds)
            }
            try Self.save(page, day: day, in: &$0)
        }
    }

    /// Fit is an explicit object edit, independent from text-field focus.
    /// Preserve the authored anchor whenever legal and never clip the paper.
    func fitTextToContent(_ id:UUID,day:String)throws {
        try write {value in
            var page=Self.openPage(day,in:value)
            guard let index=page.items.firstIndex(where:{$0.id==id && $0.isText && $0.locked != true}),
                  !(page.items[index].content ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {throw PersonalStorageError.invalid}
            let original=page.items[index]
            var next=original
            next.autoTextWidth=true
            next=original.anchoredLayout(next)
            guard let position=page.clampedFixedPosition(for:next,near:next.at) else {throw PersonalStorageError.paperOverflow}
            next.at=position
            page.items[index]=next
            try Self.save(page,day:day,in:&value)
        }
    }

    func restoreElementStyle(_ property:PageElementStyleProperty,id:UUID,day:String) throws {
        try write {value in
            var page=Self.openPage(day,in:value)
            guard let index=page.items.firstIndex(where:{$0.id==id}),
                  page.items[index].locked != true,property.supports(page.items[index]) else{throw PersonalStorageError.invalid}
            page.restoreStyle(property,at:index)
            try Self.save(page,day:day,in:&value)
        }
    }

    func remove(_ id: UUID, day: String) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            page.items.removeAll { $0.id == id }
            try Self.save(page, day: day, in: &$0)
        }
    }

    // Restore just the removed instance, at its original stacking position.
    // Do not overwrite edits or placements made since the deletion.
    func restoreRemovedLayer(_ layer: PersonalLayer, day: String, index: Int) throws {
        guard !layer.hasMedia || bytes(layer.sticker) != nil else { throw PersonalStorageError.invalid }
        try write {
            var page = Self.openPage(day, in: $0)
            guard !page.items.contains(where: { $0.id == layer.id }) else { return }
            page.items.insert(layer, at: min(max(0, index), page.items.count))
            try Self.save(page, day: day, in: &$0)
        }
    }

    func removePhoto(_ key: String, day: String) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            page.items.removeAll { $0.isPhoto && $0.sticker == key }
            try Self.save(page, day: day, in: &$0)
        }
    }

    /// Library-only collection: same immutable media storage and atomic manifest
    /// as paper placement, but no synthetic page or layer is created.
    func collectSticker(bitmap:CGImage?,original:Data?,key:String?,day:String,collection:UUID?,assignDefault:Bool=false) async throws ->String {
        guard openingError==nil,pendingPlacement==nil,!stagingPlacement,!historyActive,
              PageRef.targetSyntax(day),
              collection==nil || collections.contains(where:{$0.id==collection})
        else { throw PersonalStorageError.invalid }
        stagingPlacement=true
        defer { stagingPlacement=false; scheduleDeferredMotion() }
        let media:String
        let source:String?
        if let key {
            guard let sticker=notebook.stickers[key],bytes(key) != nil else { throw PersonalStorageError.invalid }
            media=key;source=sticker.sourcePhoto
        } else {
            guard let bitmap else { throw PersonalStorageError.invalid }
            let directory=mediaDirectory
            let staged=try await Task.detached(priority:.userInitiated) {
                let data=NSMutableData()
                guard let encoder=CGImageDestinationCreateWithData(data as CFMutableData,UTType.png.identifier as CFString,1,nil)
                else { throw PersonalStorageError.invalid }
                CGImageDestinationAddImage(encoder,bitmap,nil)
                guard CGImageDestinationFinalize(encoder) else { throw PersonalStorageError.invalid }
                return (try Self.stageImmutable(data as Data,in:directory),try original.map{try Self.stageImmutable($0,in:directory)})
            }.value
            media=staged.0;source=staged.1
        }
        try Task.checkCancellation()
        guard pendingPlacement==nil,!historyActive,
              collection==nil || collections.contains(where:{$0.id==collection})
        else { throw PersonalStorageError.invalid }
        try write(record:false) { next in
            if next.stickers[media]==nil {
                next.stickers[media]=PersonalSticker(id:media,sourcePhoto:source,day:day,created:.now)
            }
            // All is not a request to unfile an existing sticker.
            if let collection { next.stickers[media]?.collectionID=collection }
            else if assignDefault { next.stickers[media]?.collectionID=nil }
        }
        return media
    }

    /// Derived library assets use the same immutable storage and a single
    /// manifest transaction. A repeat recipe does not create a duplicate
    /// or move a previously collected variant to another category.
    func collectArtVariants(_ records:[PersonalSticker],recipe:StickerArtRecipe,rendered:[String:URL]) throws -> [String] {
        guard openingError==nil,pendingPlacement==nil,!stagingPlacement,!historyActive,!records.isEmpty,
              Set(records.map(\.id)).count==records.count,
              records.allSatisfy({notebook.stickers[$0.id]==$0}) else {throw PersonalStorageError.invalid}
        let origins=Set(records.map{$0.artInput(for:recipe)})
        if recipe.style == .colorOnly {
            for key in Set(records.map(\.originalAsset)) {
                guard let data=bytes(key),Self.digest(data)==key else {throw PersonalStorageError.invalid}
            }
        }
        guard Set(rendered.keys)==origins else {throw PersonalStorageError.invalid}
        var keys:[String:String]=[:],created:[URL]=[]
        do {
            for origin in origins.sorted() {
                guard let original=bytes(origin),Self.digest(original)==origin,
                      let url=rendered[origin] else {throw PersonalStorageError.invalid}
                keys[origin]=try stageArtMedia(url,created:&created)
            }
            try write(record:false) { next in
                for record in records {
                    let origin=record.originalAsset,input=record.artInput(for:recipe)
                    guard let key=keys[input] else {throw PersonalStorageError.invalid}
                    if key==origin || key==record.id {continue}
                    let association=StickerArtOrigin(original:origin,recipe:recipe,version:StickerArtRenderer.version(for:recipe),input:input==origin ? nil:input)
                    if let existing=next.stickers[key] {
                        guard existing.artOrigin==association || (recipe.style == .colorOnly && existing.artOrigin?.original==origin) else {throw PersonalStorageError.invalid}
                        continue
                    }
                    next.stickers[key]=PersonalSticker(id:key,sourcePhoto:record.sourcePhoto,day:record.day,
                        created:.now,collectionID:record.collectionID,sourceFraming:record.sourceFraming,
                        receivedAppearance:record.receivedAppearance,artOrigin:association)
                }
            }
            return records.compactMap{keys[$0.artInput(for:recipe)]}
        } catch {
            let retained=Self.referencedKeys(notebook)
            for url in created where !retained.contains(url.lastPathComponent) {try? FileManager.default.removeItem(at:url)}
            throw error
        }
    }

    // Change collection presentation, never original bytes or placed layers.
    func setCollectionArt(_ records:[PersonalSticker],recipe:StickerArtRecipe?,
                          rendered:[String:URL]=[:]) throws {
        guard openingError==nil,pendingPlacement==nil,!stagingPlacement,!historyActive,
              !records.isEmpty,Set(records.map(\.id)).count==records.count,
              records.allSatisfy({notebook.stickers[$0.id]==$0}) else {throw PersonalStorageError.invalid}
        let origins=Set(records.map{$0.artInput(for:recipe)})
        if recipe?.style == .colorOnly {
            for key in Set(records.map(\.originalAsset)) {
                guard let data=bytes(key),Self.digest(data)==key else {throw PersonalStorageError.invalid}
            }
        }
        guard recipe == nil ? rendered.isEmpty : Set(rendered.keys)==origins else {throw PersonalStorageError.invalid}
        var outputs:[String:String]=[:],created:[URL]=[]
        do {
            for origin in origins {
                guard let original=bytes(origin),Self.digest(original)==origin else {throw PersonalStorageError.invalid}
                if recipe != nil {
                    guard let url=rendered[origin] else {throw PersonalStorageError.invalid}
                    outputs[origin]=try stageArtMedia(url,created:&created)
                } else { outputs[origin]=origin }
            }
            try write(record:false) { next in
                for record in records {
                    let input=record.artInput(for:recipe)
                    guard let asset=outputs[input] else {throw PersonalStorageError.invalid}
                    next.stickers[record.id]?.collectionArt=CollectionArtPresentation(asset:asset,
                        recipe:recipe,version:recipe.map{StickerArtRenderer.version(for:$0)} ?? StickerArtRenderer.version,
                        input:recipe?.style == .colorOnly && input != record.originalAsset ? input:nil)
                }
            }
        } catch {
            let retained=Self.referencedKeys(notebook)
            for url in created where !retained.contains(url.lastPathComponent) {try? FileManager.default.removeItem(at:url)}
            throw error
        }
    }

    /// Display edits must not implicitly restore a daily-only sticker to the
    /// collection, or alter any already placed journal snapshot.
    private static func editDisplaySticker(_ key:String,in next:inout PersonalNotebook,_ edit:(inout PersonalSticker)throws->Void) throws {
        if var sticker=next.stickers[key] {
            try edit(&sticker)
            next.stickers[key]=sticker
        } else if let daily=next.dailyStickers?.first(where:{$0.asset==key}) {
            var sticker=next.retainedDailyStickers?[key] ??
                PersonalSticker(id:key,sourcePhoto:daily.source,day:daily.day,created:daily.recorded)
            try edit(&sticker)
            var retained=next.retainedDailyStickers ?? [:]
            retained[key]=sticker
            next.retainedDailyStickers=retained
        } else {throw PersonalStorageError.invalid}
    }

    private func updateDisplaySticker(_ key:String,_ edit:(inout PersonalSticker)throws->Void) throws {
        try write(record:false) {next in try Self.editDisplaySticker(key,in:&next,edit)}
    }

    func applyBatchOutline(_ request:BatchStickerOutlineRequest,patch:StickerOutlinePatch,defaultWidth:Double) throws {
        guard !request.assets.isEmpty,!patch.empty,defaultWidth.isFinite else {throw PersonalStorageError.invalid}
        try write(record:false) {next in
            if let ids=request.dailyIDs {
                let records=(next.dailyStickers ?? []).filter{ids.contains($0.id)}
                guard Set(records.map(\.id))==ids,Set(records.map(\.asset))==request.assets else {throw PersonalStorageError.invalid}
            } else {
                guard request.assets.allSatisfy({next.stickers[$0] != nil}) else {throw PersonalStorageError.invalid}
            }
            for key in request.assets.sorted() {
                try Self.editDisplaySticker(key,in:&next) {sticker in
                    let appearance=patch.apply(to:sticker.receivedAppearance,defaultWidth:defaultWidth)
                    guard appearance?.valid ?? true else {throw PersonalStorageError.invalid}
                    sticker.receivedAppearance=appearance
                }
            }
        }
    }

    func saveCollectionOutline(_ key:String,appearance:WorkStickerAppearance) throws {
        guard appearance.valid else {throw PersonalStorageError.invalid}
        try updateDisplaySticker(key) {$0.receivedAppearance=appearance}
    }

    func setCollectionBackdrop(_ key:String,backdrop:StickerListBackdrop?) throws {
        try updateDisplaySticker(key) {$0.listBackdrop=backdrop}
    }

    func resetCollectionListStyle(_ key:String) throws {
        try updateDisplaySticker(key) {
            $0.receivedAppearance=nil
            $0.listBackdrop=nil
        }
    }

    func saveSharePreferences(_ key:String,preferences:StickerSharePreferences) throws {
        guard preferences.valid else {throw PersonalStorageError.invalid}
        try updateDisplaySticker(key) {$0.sharePreferences=preferences}
    }

    func dailySticker(_ id:String)->PersonalSticker? {
        if let existing=notebook.stickers[id] ?? notebook.retainedDailyStickers?[id] {return existing}
        refreshDailyIndex()
        return dailyFirstByAsset[id].map {
            PersonalSticker(id:id,sourcePhoto:$0.source,day:$0.day,created:$0.recorded)
        }
    }
    func collectionImage(_ id:String) -> UIImage? { image(dailySticker(id)?.displayAsset ?? id) }
    func collectionAspect(_ id:String)->Double {
        mediaAspect(dailySticker(id)?.displayAsset ?? id) ?? 1
    }

    // Geometry is keyed by immutable display digest, not the mutable
    // collection ID. A changed Art recipe requests a new measurement.
    // Reuse the template's exact alpha scan; never write trimmed media.
    func dailyVisibleGeometry(_ keys:[String]) async -> [String:KitStickerVisibleGeometry] {
        var result:[String:KitStickerVisibleGeometry]=[:]
        for key in Set(keys).sorted() {
            guard !Task.isCancelled else {return [:]}
            if let cached=templateAlphaCache[key] {result[key]=cached;continue}
            guard let url=thumbnailURL(key) else {continue}
            guard let scanned=try? await DailyAlphaWorker.shared.scan(url),!Task.isCancelled else {continue}
            if templateAlphaCache.count>=256 {templateAlphaCache.removeAll(keepingCapacity:true)}
            templateAlphaCache[key]=scanned
            result[key]=scanned
        }
        return Task.isCancelled ? [:]:result
    }
    func restoreDailySticker(_ id:String) throws -> PersonalSticker {
        guard let record=dailySticker(id),bytes(record.displayAsset) != nil,
              notebook.dailyStickers?.contains(where:{$0.asset==id}) == true else {throw PersonalStorageError.invalid}
        if let current=notebook.stickers[id] {return current}
        var restored=record
        if let group=restored.collectionID,!collections.contains(where:{$0.id==group}) {restored.collectionID=nil}
        try write(record:false) {value in
            value.stickers[id]=restored
            value.retainedDailyStickers?[id]=nil
        }
        return restored
    }

    func renderStickerArt(origin:String,recipe:StickerArtRecipe,maxEdge:Int) async throws -> Data {
        try Task.checkCancellation()
        guard origin.count==64,origin.allSatisfy({$0.isASCII && $0.isHexDigit}) else {throw PersonalStorageError.invalid}
        let variant:String? = maxEdge==StickerArtRenderer.saveEdge ? notebook.stickers.values.first(where:{
            $0.artInput(for:recipe)==origin && $0.currentRecipe==recipe &&
            ($0.collectionArt?.version ?? $0.artOrigin?.version)==StickerArtRenderer.version(for:recipe)
        })?.displayAsset:nil
        let checkedVariant=variant.flatMap{key in key.count==64 && key.allSatisfy({$0.isASCII && $0.isHexDigit}) ? key:nil}
        // Rendering is pure preparation (apart from a disposable cache).
        // Bound it separately from the durable artwork transaction so Cancel
        // or a stuck native filter can release the sheet without a late save.
        let input=mediaDirectory.appendingPathComponent(origin)
        let existing=checkedVariant.map{mediaDirectory.appendingPathComponent($0)}
        let cache=root.appendingPathComponent("StickerArtCache",isDirectory:true)
        let seconds:Double=maxEdge==StickerArtRenderer.saveEdge ? 60:25
        return try await JournalImportDeadline.run(seconds:seconds) {
            try await StickerArtRenderer.renderVerifiedFile(input,digest:origin,
                variant:existing,variantDigest:checkedVariant,
                recipe:recipe,maxEdge:maxEdge,cacheDirectory:cache)
        }
    }

    func removeSticker(_ key: String) throws { try removeStickers([key]) }

    func removeStickers(_ keys: Set<String>) throws {
        try write { next in
            let referenced=Set((next.dailyStickers ?? []).map(\.asset))
            for key in keys {
                if referenced.contains(key),let sticker=next.stickers[key] {
                    var retained=next.retainedDailyStickers ?? [:]
                    retained[key]=sticker;next.retainedDailyStickers=retained
                }
                next.stickers[key]=nil
            }
        }
    }

    var collections: [StickerCollection] { notebook.stickerCollections ?? [] }

    func createCollection(name: String) throws -> UUID {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw PersonalStorageError.invalid }
        let group = StickerCollection(id: UUID(), name: String(trimmed.prefix(60)))
        try write(record: false) { $0.stickerCollections = ($0.stickerCollections ?? []) + [group] }
        return group.id
    }

    func renameCollection(_ id: UUID, name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw PersonalStorageError.invalid }
        try write(record: false) { next in
            guard var groups = next.stickerCollections, let index = groups.firstIndex(where: { $0.id == id }) else { throw PersonalStorageError.invalid }
            groups[index].name = String(trimmed.prefix(60))
            next.stickerCollections = groups
        }
    }

    func assignCollection(_ keys: Set<String>, to id: UUID?) throws {
        try write(record: false) { next in
            if let id, !(next.stickerCollections ?? []).contains(where: { $0.id == id }) { throw PersonalStorageError.invalid }
            for key in keys where next.stickers[key] != nil { next.stickers[key]?.collectionID = id }
        }
    }

    func deleteCollection(_ id: UUID) throws {
        try write(record: false) { next in
            next.stickerCollections = (next.stickerCollections ?? []).filter { $0.id != id }
            for key in Array(next.stickers.keys) where next.stickers[key]?.collectionID == id {
                next.stickers[key]?.collectionID = nil
            }
        }
    }

    func saveStickerSourceFraming(_ key: String, framing: StickerSourceFraming) throws {
        guard framing.valid else { throw PersonalStorageError.invalid }
        try updateDisplaySticker(key) {
            guard $0.sourcePhoto != nil else { throw PersonalStorageError.invalid }
            $0.sourceFraming = framing == .initial ? nil : framing
        }
    }

    func renameSticker(_ key: String, name: String) throws {
        try write {
            guard $0.stickers[key] != nil else { throw PersonalStorageError.invalid }
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            $0.stickers[key]?.name = trimmed.isEmpty ? nil : String(trimmed.prefix(100))
        }
    }

    func usageDays(_ key: String) -> [String] {
        notebook.pages.keys.filter { day in canOpen(day) && page(day).layers.contains { ($0.collectionStickerID ?? $0.sticker) == key } }.sorted(by: >)
    }

    func searchDays(_ query: String) -> [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let diary = visibleDays
        let groups = books.map { ($0.name, pageKeys(.custom($0.id))) }
        guard !q.isEmpty else { return diary + groups.flatMap { $0.1 } }
        func matching(_ keys: [String], bookName: String, daily: Bool) -> [String] {
            if bookName.localizedCaseInsensitiveContains(q) { return keys }
            let labels = browserLabels(keys)
            return keys.filter { key in
                (daily && key.localizedCaseInsensitiveContains(q)) ||
                (labels[key] ?? "").localizedCaseInsensitiveContains(q) ||
                displayPage(key).allText.localizedCaseInsensitiveContains(q)
            }
        }
        return matching(diary, bookName: "Diary", daily: true) +
            groups.flatMap { matching($0.1, bookName: $0.0, daily: false) }
    }

    func representative(_ day: String, id: UUID) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            guard page.layers.contains(where: { $0.id == id }) else { throw PersonalStorageError.invalid }
            page.representative = id
            try Self.save(page, day: day, in: &$0)
        }
    }

    func representativeLayer(_ day: String) -> PersonalLayer? {
        let page = page(day)
        return page.layers.first { $0.id == page.representative } ?? page.layers.first
    }

    func defaultPaper(_ finish: PaperFinish) throws { try write(record:false) { $0.defaultFinish = finish } }
    func timeView(_ timeline: Bool) throws { try write(record: false) { $0.timeTimeline = timeline } }

    func deletePage(_ day: String) throws {
        guard pendingPlacement == nil, !stagingPlacement else { throw PersonalStorageError.unavailable }
        try write {
            let page = Self.openPage(day, in: $0)
            guard Self.canEdit(day, in: $0), (page.hasContent || PageRef.isCustom(day)), $0.deletedPages?[day] == nil else { throw PersonalStorageError.invalid }
            var deleted = $0.deletedPages ?? [:]
            deleted[day] = page
            $0.deletedPages = deleted
            $0.pages[day] = nil
            $0.drafts[day] = nil
            $0.draftFinishes?[day] = nil
        }
    }

    func restorePage(_ day: String, to destination: String? = nil) throws {
        let target = destination ?? day
        try write {
            guard let page = $0.deletedPages?[day] else { throw PersonalStorageError.invalid }
            if PageRef.isCustom(day) {
                guard target == day, Self.storedKey(day, in: $0),
                      $0.pages[day] == nil,
                      case .notebook(let bookID, _)? = PageRef(key: day),
                      $0.books?.contains(where: { $0.id == bookID && !$0.archived }) == true
                else { throw PersonalStorageError.invalid }
                $0.pages[day] = page
            } else {
                guard !PageRef.isCustom(target), !Self.openPage(target, in: $0).hasContent else { throw PersonalStorageError.invalid }
                try Self.save(page, day: target, in: &$0)
                if target != day, let name = $0.pageNames?[day] {
                    $0.pageNames?[day] = nil; $0.pageNames?[target] = name
                }
            }
            $0.deletedPages?[day] = nil
        }
    }

    func permanentlyDeletePage(_ day: String) throws {
        try write {
            guard $0.deletedPages?[day] != nil else { return }
            $0.deletedPages?[day] = nil
            $0.pageNames?[day] = nil
            if case .notebook(let bookID, let pageID)? = PageRef(key: day),
               let index = $0.books?.firstIndex(where: { $0.id == bookID }) {
                $0.books?[index].pageOrder.removeAll { $0 == pageID }
                if $0.books?[index].lastPage == pageID { $0.books?[index].lastPage = nil }
            }
        }
    }

    func duplicateLayer(_ layer: PersonalLayer, day: String) throws -> PersonalLayer {
        var copy = layer
        copy.id = UUID()
        copy.locked = false
        copy.primaryNote = false
        copy.compositionGenerated=nil
        copy.calendarSlotDate=nil;copy.calendarLabelDate=nil;copy.calendarHeaderRole=nil
        copy.studioSlotIndex=nil;copy.studioInstanceMember=nil;copy.calendarGeometryEdited=nil
        copy.clearDirectLayoutGroup()
        copy.at = LayerPoint(x: PaperBoardGeometry.clamp(layer.at.x + 0.04), y: PaperBoardGeometry.clamp(layer.at.y + 0.04))
        try write {
            var page = Self.openPage(day, in: $0)
            if layer.permitsAuthoredMediaOverflow,let paper=page.fixedBounds {
                if !PaperBoardGeometry.validAuthoredPlacement(copy,in:paper) {copy.at=LayerPoint(x:paper.midX/340,y:paper.midY/340)}
                copy=PaperBoardGeometry.authoredPlacement(copy,in:paper)
            } else {
                guard let point = page.clampedFixedPosition(for: copy, near: copy.at) else {throw PersonalStorageError.paperOverflow}
                copy.at=point;copy.authoredPaperOverflow=nil
            }
            page.items.append(copy)
            try Self.save(page, day: day, in: &$0)
        }
        return copy
    }

    func reorderLayer(_ id:UUID,before target:UUID,day:String)throws {
        guard id != target else{return}
        try write {value in
            var page=Self.openPage(day,in:value)
            guard let sourceIndex=page.items.firstIndex(where:{$0.id==id}),page.items[sourceIndex].locked != true,
                  page.items.contains(where:{$0.id==target}) else{throw PersonalStorageError.invalid}
            var layer=page.items.remove(at:sourceIndex);layer.compositionGenerated=nil
            guard let destination=page.items.firstIndex(where:{$0.id==target}) else{throw PersonalStorageError.invalid}
            page.items.insert(layer,at:destination)
            try Self.save(page,day:day,in:&value)
        }
    }
    func arrangeLayer(_ id: UUID, day: String, offset: Int) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            guard let index = page.items.firstIndex(where: { $0.id == id }) else { throw PersonalStorageError.invalid }
            let target = max(0, min(page.items.count - 1, index + offset))
            var layer = page.items.remove(at: index)
            if target != index {layer.compositionGenerated=nil}
            page.items.insert(layer, at: target)
            try Self.save(page, day: day, in: &$0)
        }
    }

    func replaceItems(_ items: [PersonalLayer], day: String) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            page.items = items
            try Self.save(page, day: day, in: &$0)
        }
    }

    func replaceLayers(_ layers: [PersonalLayer], day: String) throws {
        try write {
            var page = Self.openPage(day, in: $0)
            page.layers = layers
            try Self.save(page, day: day, in: &$0)
        }
    }

    func transferLayer(_ id: UUID, from: String, to: String, moving: Bool) throws {
        guard from != to, canOpen(from), canOpen(to) else { throw PersonalStorageError.invalid }
        try write {
            var source = Self.openPage(from, in: $0)
            var target = Self.openPage(to, in: $0)
            guard var layer = source.items.first(where: { $0.id == id }) else { throw PersonalStorageError.invalid }
            if moving { source.items.removeAll { $0.id == id } }
            else { layer.id = UUID() }
            if layer.isPrimary {
                layer.primaryNote = false
                // Primary-note IDs are page-scoped; transfer must be distinct.
                layer.id = UUID()
            }
            layer.compositionGenerated=nil
            layer.studioSlotIndex=nil;layer.studioInstanceMember=nil;layer.calendarGeometryEdited=nil;layer.calendarSlotDate=nil;layer.calendarLabelDate=nil;layer.calendarHeaderRole=nil
            layer.clearDirectLayoutGroup()
            target.items.append(layer)
            try Self.save(source, day: from, in: &$0)
            try Self.save(target, day: to, in: &$0)
        }
    }

    struct BatchReceipt {
        let layers: [PersonalLayer]
        let collected: Int
        var processed: Int = 0
        var dailyAdded: Int = 0
    }

    private struct BatchMedia: Sendable {
        let key: String
        let source: String
        let aspect: Double
        let metadata: DailyPhotoMetadata
        let freeImportBaseEdge: Double?
    }

    /// Stage each immutable media file off-main. Only the final move and one
    /// manifest write happen on the main actor. No visible partial batch.
    func collectExtractedBatch(_ sources: [JournalBatchSource], day: String, workspace: URL,
                               collection: UUID?, assignDefault: Bool = false,
                               recordDaily: Bool = false) async throws -> BatchReceipt {
        try await placeExtractedBatch(sources, day: day, workspace: workspace,
                                     libraryOnly: true, collection: collection, assignDefault: assignDefault,
                                     recordDaily: recordDaily)
    }

    func placeExtractedBatch(_ sources: [JournalBatchSource], day: String, workspace: URL,
                             libraryOnly: Bool = false, collection: UUID? = nil,
                             assignDefault: Bool = false, recordDaily: Bool = false, expectedRevision:UInt64?=nil) async throws -> BatchReceipt {
        guard !recordDaily || (libraryOnly && PersonalDay.date(day) != nil) else {
            throw PersonalStorageError.invalid
        }
        func validDestination() -> Bool {
            if libraryOnly {
                return !historyActive && (recordDaily ? PersonalDay.date(day) != nil : PageRef.targetSyntax(day)) &&
                    (collection == nil || collections.contains { $0.id == collection })
            }
            return canOpen(day)
        }
        guard !stagingPlacement, pendingPlacement == nil, openingError == nil,
              expectedRevision.map({$0==manifestRevision}) ?? true,
              validDestination() else { throw PersonalStorageError.unavailable }
        guard !sources.isEmpty else { return BatchReceipt(layers: [], collected: 0) }
        stagingPlacement = true
        defer { stagingPlacement = false; scheduleDeferredMotion() }
        let staging = workspace.appendingPathComponent("hashed", isDirectory: true)
        let worker = Task.detached(priority: .userInitiated) { () throws -> [BatchMedia] in
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
            var result: [BatchMedia] = []
            var seen = Set<String>()
            for source in sources where !source.cutouts.isEmpty {
                try Task.checkCancellation()
                let originalBytes = try Data(contentsOf: source.original, options: .mappedIfSafe)
                let original = try Self.stageImmutable(originalBytes, in: staging)
                let metadata = DailyPhotoMetadata.read(originalBytes, override: source.metadata)
                for url in source.cutouts {
                    try Task.checkCancellation()
                    let bytes = try Data(contentsOf: url)
                    guard let image = CGImageSourceCreateWithData(bytes as CFData, nil),
                          let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
                          let w = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
                          let h = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
                          w > 0, h > 0 else { throw PersonalStorageError.invalid }
                    let key = try Self.stageImmutable(bytes, in: staging)
                    let identity = recordDaily ? key + ":" + original : key
                    if seen.insert(identity).inserted {
                        result.append(BatchMedia(key: key, source: original, aspect: min(100, max(0.01, w/h)), metadata: metadata, freeImportBaseEdge: Self.freeStickerBaseEdge(cutout:bytes,source:originalBytes)))
                    }
                }
            }
            return result
        }
        let prepared = try await withTaskCancellationHandler(operation: {
            try await worker.value
        }, onCancel: { worker.cancel() })
        try Task.checkCancellation()
        guard pendingPlacement == nil, validDestination(), openingError == nil,
              expectedRevision.map({$0==manifestRevision}) ?? true else {
            throw PersonalStorageError.unavailable
        }
        guard !prepared.isEmpty else { return BatchReceipt(layers: [], collected: 0) }
        guard prepared.count<=JournalFreeStickerImport.limit else{throw PersonalStorageError.invalid}
        var moved: [URL] = []
        var inserted: [PersonalLayer] = []
        var collected: [String: PersonalSticker] = [:]
        var dailyAdded = 0
        do {
            let requiredMedia=Set(prepared.flatMap { item -> [String] in
                if libraryOnly && !recordDaily && notebook.stickers[item.key] != nil { return [item.key] }
                return [item.key,item.source]
            })
            for key in requiredMedia {
                let target = mediaDirectory.appendingPathComponent(key)
                if !FileManager.default.fileExists(atPath: target.path) {
                    try FileManager.default.moveItem(at: staging.appendingPathComponent(key), to: target)
                    moved.append(target)
                }
            }
            try write(record: !libraryOnly) {
                if libraryOnly {
                    for item in prepared {
                        if $0.stickers[item.key] == nil {
                            var sticker = $0.retainedDailyStickers?[item.key] ??
                                PersonalSticker(id:item.key,sourcePhoto:item.source,day:day,created:.now)
                            if sticker.freeImportBaseEdge == nil {sticker.freeImportBaseEdge=item.freeImportBaseEdge}
                            if let group=sticker.collectionID,!($0.stickerCollections ?? []).contains(where:{$0.id==group}) {sticker.collectionID=nil}
                            $0.stickers[item.key]=sticker
                            $0.retainedDailyStickers?[item.key]=nil
                            collected[item.key]=sticker
                        }
                        if let collection { $0.stickers[item.key]?.collectionID = collection }
                        else if assignDefault { $0.stickers[item.key]?.collectionID = nil }
                    }
                    if recordDaily {
                        var records = $0.dailyStickers ?? []
                        var seen = Set(records.filter { $0.day == day }.map { $0.asset + ":" + $0.source })
                        // Subjects from the same original on the same day
                        // share edited metadata. A retry must not resurrect
                        // a location the user has removed.
                        var metadataBySource=Self.dailySourceMetadata(records,day:day)
                        for item in prepared where seen.insert(item.key + ":" + item.source).inserted {
                            let metadata=metadataBySource[item.source] ?? item.metadata
                            metadataBySource[item.source]=metadata
                            records.append(DailyStickerRecord(id: UUID(), day: day, asset: item.key, source: item.source,
                                recorded: .now, metadata: metadata))
                            dailyAdded += 1
                        }
                        $0.dailyStickers = records
                    }
                    return
                }
                var page = Self.openPage(day, in: $0)
                for item in prepared {
                    if $0.stickers[item.key] == nil {
                        var sticker = PersonalSticker(id: item.key, sourcePhoto: item.source, day: day, created: .now, lastUsed: .now)
                        sticker.freeImportBaseEdge=item.freeImportBaseEdge
                        $0.stickers[item.key] = sticker
                        collected[item.key] = sticker
                    }
                    // Existing collection/name/source framing are never overwritten.
                    $0.stickers[item.key]?.lastUsed = .now
                    var layer = $0.stickers[item.key]?.snapshotLayer(source:item.source,at:.center)
                        ?? PersonalLayer(sticker:item.key,at:.center,sourcePhoto:item.source)
                    layer.stickerAspect = mediaAspect(layer.sticker).map { min(100,max(0.01,$0)) } ?? item.aspect
                    inserted.append(layer)
                }
                inserted = try insertOrdinaryBatch(inserted,page:&page,stickers:true,automatic:false)
                try Self.save(page, day: day, in: &$0)
            }
        } catch {
            let referenced = Self.referencedKeys(notebook)
            for url in moved where !referenced.contains(url.lastPathComponent) {
                try? FileManager.default.removeItem(at: url)
            }
            throw error
        }
        // Batch collection is durable, independent of page edit history.
        // Every earlier snapshot must keep newly collected assets too.
        for index in undoHistory.indices {
            for (key, value) in collected where undoHistory[index].stickers[key] == nil {
                undoHistory[index].stickers[key] = value
            }
        }
        return BatchReceipt(layers: inserted, collected: collected.count, processed: prepared.count, dailyAdded: dailyAdded)
    }

    private func refreshDailyIndex() {
        guard dailyIndexRevision != contentRevision else { return }
        let records=notebook.dailyStickers ?? []
        dailyIndex = Dictionary(grouping: records, by: \.day)
        dailyRibbonIndex=dailyIndex.mapValues { group in
            group.enumerated().sorted {
                if $0.element.recorded == $1.element.recorded {return $0.offset > $1.offset}
                return $0.element.recorded > $1.element.recorded
            }.map(\.element)
        }
        dailyFirstByAsset = Dictionary(records.map { ($0.asset,$0) }, uniquingKeysWith: { first,_ in first })
        dailyDateIndex = dailyIndex.keys.sorted()
        dailyIndexRevision = contentRevision
    }

    func dailyRecords(_ day: String) -> [DailyStickerRecord] {
        refreshDailyIndex()
        return dailyIndex[day] ?? []
    }

    // Rail focus is independent of the calendar's authored representative and
    // the daily collection's established storage order.
    func dailyRibbonRecords(_ day:String)->[DailyStickerRecord] {
        refreshDailyIndex()
        return dailyRibbonIndex[day] ?? []
    }

    func nearestDailyDate(_ day: String, direction: Int, today: String? = nil) -> String? {
        guard direction == -1 || direction == 1 else { return nil }
        refreshDailyIndex()
        var lo = 0, hi = dailyDateIndex.count
        while lo < hi {
            let mid = lo + (hi - lo) / 2
            if dailyDateIndex[mid] < day || (direction > 0 && dailyDateIndex[mid] == day) { lo = mid + 1 }
            else { hi = mid }
        }
        if direction < 0 {
            // Historical queries can still supply an explicit upper bound.
            if let today,day > today {
                var left = 0, right = lo
                while left < right {
                    let mid = left + (right - left) / 2
                    if dailyDateIndex[mid] <= today { left = mid + 1 } else { right = mid }
                }
                lo = left
            }
            return lo > 0 ? dailyDateIndex[lo - 1] : nil
        }
        guard lo < dailyDateIndex.count else { return nil }
        if let today,dailyDateIndex[lo] > today {return nil}
        return dailyDateIndex[lo]
    }

    func dailyRepresentative(_ day:String)->DailyStickerRecord? {
        let records=dailyRecords(day)
        return JournalCalendarRecipe.resolveDailyRepresentative(records,representativeID:notebook.dailyRepresentatives?[day])
    }

    /// The home calendar is a read-only index of daily collections, not
    /// a template media assignment. Never hide a populated date merely
    /// because the user has not explicitly chosen its representative.
    /// Use durable record order as the default; do not write a selection.
    func monthSources(_ period:JournalCreationMonth)->(JournalCreationMonth,[DailyStickerRecord]) {
        var result=period
        result.journalMarks=[:]
        var records:[DailyStickerRecord]=[]
        for day in period.days {
            if let mark=homeCalendarDailyMark(day) {records.append(mark)}
            else if let item=legacyMonthMark(day) {result.journalMarks[day]=item}
        }
        return (result,records)
    }

    private func legacyMonthMark(_ day:String)->PersonalLayer? {
        guard hasVisibleContent(day),let layer=representativeLayer(day),
              layer.isSticker,!layer.isDecoration,layer.displayOpacity>0.04,
              creationAssetAvailable(layer.sticker,preview:true) else{return nil}
        return layer
    }

    private func journalMonthLayers(_ month:JournalCreationMonth?)throws->[PersonalLayer] {
        guard let month,!month.journalMarks.isEmpty else{return []}
        let days=Set(month.days)
        return try month.journalDays.map {day in
            guard days.contains(day),homeCalendarDailyMark(day)==nil,
                  var item=legacyMonthMark(day),item==month.journalMarks[day] else{throw PersonalStorageError.invalid}
            item.id=UUID();item.at = .center;item.locked=nil
            item.dailyPlacementEvent=nil;item.compositionGenerated=nil
            item.studioSlotIndex=nil;item.studioInstanceMember=nil;item.studioOrnament=nil
            item.calendarGeometryEdited=nil;item.calendarSlotDate=nil
            item.clearDirectLayoutGroup()
            return item
        }
    }

    func homeCalendarDailyMark(_ day:String)->DailyStickerRecord? {
        let records=dailyRecords(day)
        return JournalCalendarRecipe.resolveDailyRepresentative(records,representativeID:notebook.dailyRepresentatives?[day]) ?? records.first
    }

    func setDailyRepresentative(_ id:UUID,day:String) throws {
        guard dailyRecords(day).contains(where:{$0.id==id}) else {throw PersonalStorageError.invalid}
        try write(record:false) {value in
            var representatives=value.dailyRepresentatives ?? [:];representatives[day]=id;value.dailyRepresentatives=representatives
        }
    }

    func setDailyPlace(_ id:UUID,name:String,removeLocation:Bool=false) throws {
        let trimmed=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard trimmed.count<=150 else {throw PersonalStorageError.invalid}
        try write(record:false) { value in
            guard var records=value.dailyStickers,let record=records.first(where:{$0.id==id}) else {throw PersonalStorageError.invalid}
            for index in records.indices where records[index].day==record.day && records[index].source==record.source {
                records[index].metadata.place=removeLocation || trimmed.isEmpty ? nil:trimmed
                if removeLocation {
                    records[index].metadata.latitude=nil
                    records[index].metadata.longitude=nil
                }
            }
            value.dailyStickers=records
        }
    }

    func removeDailyRecords(_ ids: Set<UUID>) throws {
        try write(record: false) { value in
            value.dailyStickers = (value.dailyStickers ?? []).filter { !ids.contains($0.id) }
            value.dailyRepresentatives=value.dailyRepresentatives?.filter{!ids.contains($0.value)}
            let referenced=Set((value.dailyStickers ?? []).map(\.asset))
            value.retainedDailyStickers=value.retainedDailyStickers?.filter{referenced.contains($0.key)}
        }
    }

    /// Generate only on explicit request. Existing diary artwork is never
    /// overwritten. The journal gets independent layer IDs, not daily references.
    @discardableResult
    func createDailyJournal(_ day:String,ids:Set<UUID>,appendExisting:Bool=false,freePage:Bool=false,
                            bookID:UUID?=nil) throws -> String {
        guard !historyActive,!stagingPlacement,pendingPlacement==nil,
              PersonalDay.date(day) != nil,canOpen(day),
              bookID != nil || appendExisting || !hasVisibleContent(day) else {throw PersonalStorageError.invalid}
        let records=dailyRecords(day).filter{ids.isEmpty || ids.contains($0.id)}
        guard !records.isEmpty,ids.isEmpty || Set(records.map(\.id))==ids else {throw PersonalStorageError.invalid}
        let book=bookID.flatMap {id -> JournalBook? in
            if id == JournalBook.diaryID {
                return (notebook.books ?? []).first(where:{$0.id==id}) ?? JournalBook(id:id,name:"Diary",finish:notebook.defaultFinish ?? .fine)
            }
            return books.first(where:{$0.id==id})
        }
        guard bookID==nil || (book != nil && !appendExisting) else {throw PersonalStorageError.invalid}
        let newPageID=UUID()
        let destination=book.map{PageRef.notebook(bookID:$0.id,pageID:newPageID).key} ?? day
        try write(record:false) {value in
            var page=book.map{PersonalPage(finish:$0.finish)} ?? Self.openPage(day,in:value)
            if let book {
                page.paperRatio=book.id == JournalBook.diaryID ? Self.diaryPaperRatio(in:value):book.fixedPaperRatio
                Self.applyCreationColor(&page,in:value)
            }
            let objects = try records.map { record -> PersonalLayer in
                guard bytes(record.asset) != nil, bytes(record.source) != nil else { throw PersonalStorageError.invalid }
                let sticker = value.stickers[record.asset] ?? value.retainedDailyStickers?[record.asset]
                var layer = sticker?.snapshotLayer(source:record.source,at:.center)
                    ?? PersonalLayer(sticker:record.asset,at:.center,sourcePhoto:record.source)
                layer.stickerAspect = mediaAspect(layer.sticker).map { min(100,max(0.01,$0)) }
                layer.dailyPlacementEvent=DailyPlacementEvent(record)
                value.stickers[record.asset]?.lastUsed = .now
                return layer
            }
            if page.hasContent || freePage {
                if freePage {page.paperRatio=nil}
                do {page.items.append(contentsOf:try page.arrangedBatch(objects,columns:3))}
                catch PersonalStorageError.paperOverflow {throw DailyJournalGenerationError.overflow}
                guard page.fitsPaper else {throw DailyJournalGenerationError.overflow}
            } else {
                page.items=objects
                guard let generated=try? JournalFixedLayout.generate(page,ratio:page.paperRatio ?? .portrait) else {
                    throw DailyJournalGenerationError.overflow
                }
                page=generated
            }
            if let book {
                if book.id == JournalBook.diaryID && !(value.books ?? []).contains(where:{$0.id==book.id}) {
                    value.books = (value.books ?? []) + [book]
                }
                guard let index=value.books?.firstIndex(where:{$0.id==book.id && !$0.archived}) else {throw PersonalStorageError.invalid}
                // Allocate the page only after all geometry/media checks succeed,
                // in the same durable transaction as its content.
                value.books?[index].pageOrder.append(newPageID)
                value.books?[index].lastPage=newPageID
                value.pages[destination]=page
                if book.id == JournalBook.diaryID {
                    var names = value.pageNames ?? [:]; names[destination] = day; value.pageNames = names
                    value.diaryLastPage = destination
                }
            }
            try Self.save(page,day:destination,in:&value)
            try Self.validateNotebook(value)
        }
        return destination
    }

    func reuseBatchForFixedLayout(_ keys:[String],day:String) throws -> [PersonalLayer] {
        guard !keys.isEmpty else {throw PersonalStorageError.invalid}
        var inserted:[PersonalLayer]=[]
        try write {
            var page=Self.openPage(day,in:$0)
            for key in keys {
                guard let item=$0.stickers[key],bytes(key) != nil else {throw PersonalStorageError.invalid}
                var layer=item.snapshotLayer(source:item.sourcePhoto,at:.center)
                layer.stickerAspect=mediaAspect(layer.sticker).map{min(100,max(0.01,$0))}
                inserted.append(layer);$0.stickers[key]?.lastUsed = .now
            }
            page.items.append(contentsOf:inserted)
            page=try JournalFixedLayout.generate(page,ratio:page.paperRatio ?? .portrait)
            try Self.save(page,day:day,in:&$0)
            let ids=Set(inserted.map(\.id))
            inserted=page.items.filter{ids.contains($0.id)}
        }
        return inserted
    }

    func reuseBatch(_ keys: [String], day: String, automatic: Bool = false) throws -> [PersonalLayer] {
        guard !keys.isEmpty else { return [] }
        guard keys.count <= (automatic ? 12 : JournalFreeStickerImport.limit) else {throw PersonalStorageError.invalid}
        var inserted: [PersonalLayer] = []
        try write {
            var page = Self.openPage(day, in: $0)
            for key in keys {
                guard let item = $0.stickers[key], bytes(key) != nil else { throw PersonalStorageError.invalid }
                var layer = item.snapshotLayer(source:item.sourcePhoto,at:.center)
                layer.stickerAspect = mediaAspect(layer.sticker).map { min(100,max(0.01,$0)) }
                inserted.append(layer)
                $0.stickers[key]?.lastUsed = .now
            }
            inserted = try insertOrdinaryBatch(inserted,page:&page,stickers:true,automatic:automatic)
            try Self.save(page, day: day, in: &$0)
        }
        return inserted
    }

    func mediaUsage() throws -> Int64 {
        try FileManager.default.contentsOfDirectory(at: mediaDirectory, includingPropertiesForKeys: [.fileSizeKey])
            .reduce(Int64(0)) { total, url in
                total + Int64((try url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
    }

    func cleanUnusedMedia() throws -> Int64 {
        guard openingError==nil,!historyActive, pendingPlacement == nil, !stagingPlacement else { throw PersonalStorageError.unavailable }
        let referenced = Self.referencedKeys(notebook)
        let files = try FileManager.default.contentsOfDirectory(at: mediaDirectory, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
        var removed: Int64 = 0
        for file in files {
            let key = file.lastPathComponent
            guard key.count == 64, key.allSatisfy({ $0.isASCII && $0.isHexDigit }), !referenced.contains(key) else { continue }
            let values = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values.isRegularFile == true else { continue }
            try FileManager.default.removeItem(at: file)
            cache.removeObject(forKey: key as NSString)
            removed += Int64(values.fileSize ?? 0)
        }
        if removed > 0 { previewCacheEpoch &+= 1; thumbnailLoader.clear(); StickerContourCache.shared.clear(); templateAlphaCache.removeAll() }
        return removed
    }

    nonisolated static func paperMovieKeys(_ notebook:PersonalNotebook)->Set<String> {
        let assets=notebook.appearanceAssets+(notebook.paperBackgrounds ?? [])+(Array(notebook.pages.values)+Array((notebook.deletedPages ?? [:]).values)).compactMap(\.paperBackground)
        let pages=Array(notebook.pages.values)+Array((notebook.deletedPages ?? [:]).values)
        let records=Array(notebook.stickers.values)+Array((notebook.retainedDailyStickers ?? [:]).values)
        var keys=Set(assets.compactMap(\.movie)+pages.flatMap{$0.retainedItems.compactMap(\.photoMovie)}+pages.flatMap{$0.retainedItems.compactMap{$0.dynamicSticker?.sourceMovie}}+records.compactMap{$0.dynamicSticker?.sourceMovie})
        keys.formUnion(records.compactMap{$0.deferredMotion?.sourceMovie})
        keys.formUnion((notebook.deferredMotionCheckpoints ?? []).map{$0.job.sourceMovie})
        for page in pages {keys.formUnion(page.retainedItems.compactMap{$0.deferredMotion?.sourceMovie})}
        return keys
    }

    nonisolated static func referencedKeys(_ notebook: PersonalNotebook) -> Set<String> {
        var result = Set(notebook.stickers.keys)
        for checkpoint in notebook.deferredMotionCheckpoints ?? [] {
            result.formUnion(checkpoint.job.keys)
            if let sequence=checkpoint.sequence {result.formUnion(sequence.keys)}
        }
        for record in Array(notebook.stickers.values)+Array((notebook.retainedDailyStickers ?? [:]).values) {
            if let motion=record.dynamicSticker{result.formUnion(motion.keys)}
            if let pending=record.deferredMotion{result.formUnion(pending.keys)}
        }
        result.formUnion(notebook.stickers.values.compactMap(\.sourcePhoto))
        result.formUnion(notebook.stickers.values.compactMap{ $0.artOrigin?.original })
        result.formUnion(notebook.stickers.values.compactMap{ $0.artOrigin?.input })
        result.formUnion(notebook.stickers.values.compactMap{ $0.collectionArt?.input })
        result.formUnion(notebook.stickers.values.compactMap{ $0.collectionArt?.asset })
        for record in notebook.dailyStickers ?? [] {
            result.insert(record.asset); result.insert(record.source)
        }
        for record in (notebook.retainedDailyStickers ?? [:]).values {
            result.insert(record.id)
            if let key=record.sourcePhoto {result.insert(key)}
            if let key=record.artOrigin?.original {result.insert(key)}
            if let key=record.artOrigin?.input {result.insert(key)}
            if let key=record.collectionArt?.input {result.insert(key)}
            if let key=record.collectionArt?.asset {result.insert(key)}
        }
        for asset in (notebook.paperBackgrounds ?? []) + notebook.appearanceAssets {result.formUnion(asset.keys)}
        for page in Array(notebook.pages.values) + Array((notebook.deletedPages ?? [:]).values) {
            if let asset=page.paperBackground {result.formUnion(asset.keys)}
            result.formUnion(page.retainedItems.filter(\.hasMedia).map(\.sticker))
            result.formUnion(page.retainedItems.compactMap(\.photoMovie))
            for item in page.retainedItems {
                if let motion=item.dynamicSticker{result.formUnion(motion.keys)}
                if let pending=item.deferredMotion{result.formUnion(pending.keys)}
            }
            result.formUnion(page.retainedItems.compactMap(\.sourcePhoto))
            result.formUnion(page.retainedItems.compactMap(\.artOriginal))
            result.formUnion(page.retainedItems.compactMap(\.artColorBase))
            result.formUnion(page.retainedItems.compactMap(\.collectionStickerID))
        }
        return result
    }

    func backup() throws -> Data {
        guard openingError == nil else { throw PersonalStorageError.unavailable }
        let media = try Dictionary(uniqueKeysWithValues: Self.referencedKeys(notebook).map { key in
            guard let data = bytes(key) else { throw PersonalStorageError.invalid }
            return (key, data)
        })
        let version=MomentsSchema.backupVersion(capture:notebook.requiresCaptureReader,composition:notebook.requiresCompositionReader,v31:notebook.requiresV31Reader,art:notebook.requiresArtReader,paperBackground:notebook.requiresPaperBackgroundReader,editor:notebook.requiresEditorReader,offPaper:notebook.requiresOffPaperReader,elementMask:notebook.requiresElementMaskReader,systemMotion:notebook.requiresSystemMotionReader,coffeeMotion:notebook.requiresCoffeeMotionReader)
        let backup = try JSONEncoder().encode(PersonalBackup(version:version, notebook:notebook, media:media))
        guard backup.count <= Self.backupLimit else { throw PersonalStorageError.backupTooLarge }
        return backup
    }

    nonisolated static func validateNotebook(_ value: PersonalNotebook) throws {
        let pages = Array(value.pages.values) + Array((value.deletedPages ?? [:]).values)
        let books = value.books ?? []
        let layouts=value.savedLayouts ?? [],calendars=value.savedCalendars ?? []
        let definitionIDs=layouts.map(\.id)+calendars.map(\.id)
        guard definitionIDs.count<=200,layouts.allSatisfy(\.valid),calendars.allSatisfy(\.valid),
              Set(definitionIDs).count==definitionIDs.count else{throw PersonalStorageError.invalid}
        let records = value.dailyStickers ?? []
        let backgroundAssets=value.appearanceAssets+(value.paperBackgrounds ?? [])+pages.compactMap(\.paperBackground)
        guard value.spaceThemeValid, value.homeAppearance?.valid ?? true, value.libraryAppearance?.valid ?? true,
              Set((value.savedAppearancePhotos ?? []).map(\.id)).count == (value.savedAppearancePhotos ?? []).count,
              (value.notebookCoverAppearances ?? [:]).allSatisfy({ key, style in
                  style.valid && (key == NotebookRef.diary.id || books.contains { NotebookRef.custom($0.id).id == key })
              }) else { throw PersonalStorageError.invalid }
        let movies=Self.paperMovieKeys(value)
        guard (Array(value.stickers.values)+Array((value.retainedDailyStickers ?? [:]).values)).allSatisfy({ ($0.dynamicSticker?.valid ?? true) && ($0.freeImportBaseEdge.map { $0.isFinite && (0.5...108.8).contains($0) } ?? true) }) else{throw PersonalStorageError.invalid}
        var imageKeys=Set(backgroundAssets.map(\.still));imageKeys.formUnion(value.stickers.keys)
        for page in pages {imageKeys.formUnion(page.retainedItems.filter(\.hasMedia).map(\.sticker));imageKeys.formUnion(page.retainedItems.compactMap(\.sourcePhoto));imageKeys.formUnion(page.retainedItems.compactMap(\.artOriginal));imageKeys.formUnion(page.retainedItems.compactMap(\.artColorBase))}
        imageKeys.formUnion(records.map(\.asset));imageKeys.formUnion(records.map(\.source))
        for sticker in Array(value.stickers.values)+Array((value.retainedDailyStickers ?? [:]).values) {
            imageKeys.formUnion([sticker.sourcePhoto,sticker.artOrigin?.original,sticker.artOrigin?.input,sticker.collectionArt?.input,sticker.collectionArt?.asset].compactMap{$0})
        }
        for page in pages {
            imageKeys.formUnion(page.retainedItems.compactMap(\.collectionStickerID))
            for item in page.retainedItems {if let sequence=item.dynamicSticker {imageKeys.formUnion(sequence.frames)}}
        }
        for record in Array(value.stickers.values)+Array((value.retainedDailyStickers ?? [:]).values) {if let sequence=record.dynamicSticker {imageKeys.formUnion(sequence.frames)}}
        for record in Array(value.stickers.values)+Array((value.retainedDailyStickers ?? [:]).values) {
            if let pending=record.deferredMotion {
                guard pending.valid,record.dynamicSticker==nil,pending.matches(poster:record.id,original:record.sourcePhoto) else{throw PersonalStorageError.invalid}
                imageKeys.formUnion([pending.poster,pending.original])
            }
        }
        for page in pages {for item in page.retainedItems {if let pending=item.deferredMotion {
            guard pending.valid else{throw PersonalStorageError.invalid}
            imageKeys.formUnion([pending.poster,pending.original])
        }}}
        let checkpoints=value.deferredMotionCheckpoints ?? []
        if !checkpoints.isEmpty {
            let jobs=Self.deferredStickerJobs(in:value)
            guard checkpoints.allSatisfy({$0.valid && jobs.contains($0.job)}) else{throw PersonalStorageError.invalid}
            for checkpoint in checkpoints {if let sequence=checkpoint.sequence {imageKeys.formUnion(sequence.frames)}}
        }
        guard backgroundAssets.allSatisfy(\.valid),Set((value.paperBackgrounds ?? []).map(\.id)).count==(value.paperBackgrounds ?? []).count,movies.isDisjoint(with:imageKeys) else {throw PersonalStorageError.invalid}
        guard (value.retainedDailyStickers ?? [:]).allSatisfy({key,record in
                  key==record.id && records.contains(where:{$0.asset==key}) &&
                  (record.receivedAppearance?.valid ?? true) &&
                  (record.sharePreferences?.valid ?? true) &&
                  (record.sourceFraming?.valid ?? true) &&
                  (record.sourceFraming==nil || record.sourcePhoto != nil) &&
                  (record.artOrigin.map{$0.original != record.id && $0.version>0 && ($0.input==nil || $0.recipe.style == .colorOnly)} ?? true) &&
                  (record.collectionArt.map{$0.version>0 && ($0.recipe != nil || $0.asset==record.originalAsset) && ($0.input==nil || $0.recipe?.style == .colorOnly)} ?? true)
              }),
              (value.dailyRepresentatives ?? [:]).allSatisfy({key,id in records.contains{$0.day==key && $0.id==id}}),
              Set(records.map(\.id)).count == records.count,
              Set(records.map { $0.day + ":" + $0.asset + ":" + $0.source }).count == records.count,
              records.allSatisfy({ PersonalDay.date($0.day) != nil && $0.recorded.timeIntervalSinceReferenceDate.isFinite && $0.metadata.valid }),
              Set(books.map(\.id)).count == books.count,
              books.allSatisfy({ book in
                  !book.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                  Set(book.pageOrder).count == book.pageOrder.count &&
                  (book.lastPage.map { book.pageOrder.contains($0) } ?? true) &&
                  book.pageOrder.allSatisfy { id in
                      let key = PageRef.notebook(bookID: book.id, pageID: id).key
                      guard (value.pages[key] != nil) != (value.deletedPages?[key] != nil) else {return false}
                      return book.paperRatio.map{(value.pages[key] ?? value.deletedPages?[key])?.paperRatio==$0} ?? true
                  }
              }),
              value.pages.keys.allSatisfy({ storedKey($0, in: value) }),
              value.drafts.keys.allSatisfy({ storedKey($0, in: value) && (!PageRef.isCustom($0) || value.pages[$0] != nil) }),
              (value.deletedPages ?? [:]).keys.allSatisfy({ storedKey($0, in: value) }),
              (value.draftFinishes ?? [:]).keys.allSatisfy({ storedKey($0, in: value) }),
              (value.pageNames ?? [:]).keys.allSatisfy({ storedKey($0, in: value) }),
              value.stickers.allSatisfy({ $0.key == $0.value.id && ($0.value.sourceFraming?.valid ?? true) && ($0.value.sourceFraming == nil || $0.value.sourcePhoto != nil) && ($0.value.receivedAppearance?.valid ?? true) }),
              value.stickers.values.allSatisfy({ sticker in
                  guard sticker.sharePreferences?.valid ?? true else {return false}
                  if let art=sticker.collectionArt {
                      guard art.version>0,art.recipe != nil || art.asset==sticker.originalAsset,
                            art.input==nil || art.recipe?.style == .colorOnly else {return false}
                  }
                  guard let art=sticker.artOrigin else {return true}
                  return art.original != sticker.id && art.version > 0 &&
                      (art.input == nil || art.recipe.style == .colorOnly) &&
                      (art.input != sticker.id || art.recipe.isIdentityColor) &&
                      (value.stickers[art.original]?.artOrigin == nil)
              }),
              Set(value.receivedWorkIDs ?? []).count == (value.receivedWorkIDs ?? []).count,
              referencedKeys(value).allSatisfy({ $0.count == 64 && $0.allSatisfy { $0.isASCII && $0.isHexDigit } })
        else { throw PersonalStorageError.invalid }
        for page in pages {
            guard page.fitsPaper,page.paperColor?.valid ?? true,page.compositionPaper?.valid ?? true,
                  page.paperGeometryValid,
                  Set(page.retainedItems.map(\.id)).count == page.retainedItems.count,
                  page.offPaperMedia.allSatisfy(\.studioMedia),
                  page.studioMediaOrder.map({Set($0).count == $0.count && Set($0).isSubset(of:Set(page.retainedItems.map(\.id)))}) ?? true,
                  page.items.filter(\.isPrimary).count <= 1 else { throw PersonalStorageError.invalid }
            for item in page.retainedItems {
                guard item.authoredPaperOverflow != true || item.supportsAuthoredMediaOverflow,
                      item.at.x.isFinite, item.at.y.isFinite, item.angle.isFinite,
                      item.material.map({item.hasMedia && $0.valid}) ?? true,
                      PaperBoardGeometry.limit.contains(item.at.x), PaperBoardGeometry.limit.contains(item.at.y),
                      item.scale.map({ $0.isFinite && (0.25...2.5).contains($0) }) ?? true,
                      item.edgeWidth.map({ $0.isFinite && (1...6).contains($0) }) ?? true,
                      item.outlineGap.map({ $0.isFinite && (0...12).contains($0) }) ?? true,
                      item.fontPostScriptName.map({ !$0.isEmpty && $0.count <= 256 }) ?? true,
                      item.isDecoration ? (item.decoration.map(VectorKitBundle.valid) == true && item.sticker.isEmpty && item.sourcePhoto == nil) : item.decoration == nil,
                      item.artOriginal == nil || (item.isSticker && item.artOriginal != item.sticker),
                      item.artColorBase == nil || (item.isSticker && item.artOriginal != nil && item.artColorBase != item.sticker),
                      item.collectionStickerID == nil || item.isSticker,
                      item.crop?.valid ?? true,
                      item.photoAspect.map({ $0.isFinite && $0 > 0 }) ?? true,
                      (item.photoFrameWidth == nil) == (item.photoFrameHeight == nil),
                      item.photoFrameWidth.map({item.isPhoto && $0.isFinite && (12...680).contains($0)}) ?? true,
                      item.photoFrameHeight.map({item.isPhoto && $0.isFinite && (12...680).contains($0)}) ?? true,
                      item.photoRatioLocked == nil || item.isPhoto,
                      item.stickerAspect.map({ $0.isFinite && (0.01...100).contains($0) }) ?? true,
                      item.textWidth.map({ $0.isFinite && (36...320).contains($0) }) ?? true,
                      item.fontSize.map({ $0.isFinite && item.noteSizeRange.contains($0) }) ?? true,
                      item.templateCompactText != true || item.isText,
                      item.compositionGenerated != true || (!item.hasMedia && !item.isPrimary && item.sticker.isEmpty && item.sourcePhoto==nil),
                      item.compositionTextCurve.map({item.isText && item.templateCompactText==true && $0.isFinite && (-1...1).contains($0)}) ?? true,
                      item.dailyPlacementEvent.map({event in
                          item.isSticker && event.valid &&
                          (records.first(where:{$0.id==event.recordID}).map{$0.day==event.day && $0.source==item.sourcePhoto} ?? true)
                      }) ?? true,
                      item.stickerSizeValid,
                      item.templateStickerTrim.map({ item.isSticker && $0.valid && item.stickerAspect != nil }) ?? true,
                      item.cornerFraction.map({ $0.isFinite && (0...0.5).contains($0) }) ?? true,
                      item.objectOpacity.map({ $0.isFinite && (0.15...1).contains($0) }) ?? true,
                      item.letterSpacing.map({ $0.isFinite && abs($0)<=(item.explicitTextLines == true ? 36:5) }) ?? true,
                      item.lineSpacing.map({ $0.isFinite && abs($0)<=(item.explicitTextLines == true ? 90:36) }) ?? true,
                      item.photoBrightness.map({ $0.isFinite && (-0.25...0.25).contains($0) }) ?? true,
                      item.photoSaturation.map({ $0.isFinite && (0...2).contains($0) }) ?? true,
                      item.photoGrade.map({item.isPhoto && $0.journalValid}) ?? true,
                      item.photoFilter.map({item.isPhoto && $0.valid}) ?? true,
                      item.stickerFilter.map({item.isSticker && $0.valid}) ?? true,
                      item.photoMovie.map({item.isPhoto && WorkPackageCodec.validDigest($0) && $0 != item.sticker}) ?? true,
                      item.photoContour.map({item.isPhoto && $0.valid}) ?? true,
                      item.emptyPhotoFrame.map({$0 && item.isPhoto && item.sticker.isEmpty && item.photoMovie==nil && item.sourcePhoto==nil && item.artOriginal==nil && item.artColorBase==nil}) ?? true,
                      item.dynamicSticker.map({item.isSticker && $0.valid}) ?? true,
                      item.motionPaused == nil || item.photoMovie != nil || item.dynamicSticker != nil,
                      item.refinement.map({item.isSticker && $0.valid}) ?? true,
                      item.textAppearance.map({item.isText && $0.valid}) ?? true,
                      item.explicitTextLines != true || item.isText,
                      item.verticalText != true || (item.isText && item.explicitTextLines == true && item.templateCompactText != true && item.compositionTextCurve == nil),
                      item.textMask.map({item.isText && JournalTextMaskStroke.validHistory($0)}) ?? true,
                       item.stickerMask.map({item.isSticker && JournalTextMaskStroke.validHistory($0)}) ?? true,
                      item.elementMask.map({item.supportsElementMask && JournalTextMaskStroke.validHistory($0)}) ?? true,
                      item.decorationMotion.map({(item.isDecoration || (item.isSticker && $0.studioLoop != nil && !$0.isSystemPreset)) && $0.valid}) ?? true,
                      item.decorationFreeRatio == nil || item.supportsDecorationRatio,
                      item.customInk?.valid ?? true, item.highlight?.valid ?? true,
                      item.textBackground?.valid ?? true, item.customEdge?.valid ?? true, item.backing?.valid ?? true,
                      item.photoBorderWidth.map({ $0.isFinite && (0...12).contains($0) }) ?? true,
                      item.photoBorderColor?.valid ?? true
                else { throw PersonalStorageError.invalid }
            }
        }
    }

    func archiveSnapshot() throws -> (PersonalNotebook, URL) {
        guard openingError == nil, pendingPlacement == nil, !stagingPlacement else { throw PersonalStorageError.unavailable }
        return (notebook, mediaDirectory)
    }


    /// Select only explicitly requested records. Related source images are opt-in;
    /// authored photos actually placed on a page are necessary page media.
    func workSelection(stickerIDs: [String] = [], pageKeys: [String] = [],
                       appearances: [String:WorkStickerAppearance] = [:],
                       includeSources: Bool = false) throws -> WorkSelection {
        guard openingError == nil, pendingPlacement == nil, !stagingPlacement,
              (1...WorkPackageCodec.maxRecords).contains(stickerIDs.count+pageKeys.count),
              Set(stickerIDs).count == stickerIDs.count, Set(pageKeys).count == pageKeys.count
        else { throw PersonalStorageError.invalid }
        var manifest = WorkPackageManifest()
        for key in stickerIDs {
            guard let sticker=dailySticker(key) else { throw PersonalStorageError.invalid }
            manifest.stickers.append(WorkStickerRecord(asset:sticker.displayAsset,name:sticker.name,
                sourcePhoto:includeSources ? sticker.sourcePhoto : nil,
                appearance:appearances[key] ?? sticker.receivedAppearance ?? WorkStickerAppearance(pattern:.solid)))
        }
        for key in pageKeys {
            guard canOpen(key), hasVisibleContent(key) || PageRef.isCustom(key) else { throw PersonalStorageError.invalid }
            var page=displayPage(key)
            page.offPaperMedia=[];page.studioMediaOrder=nil
            // Editable exchange is intentionally static and strips movie metadata.
            if var asset=page.paperBackground {asset.movie=nil;page.paperBackground=asset}
            var representative: UUID?
            let generatedIDs=page.studioSemanticForegroundIDs
            for index in page.items.indices {
                let old=page.items[index].id
                let id=generatedIDs.contains(old) ? old:UUID()
                if old == page.representative { representative=id }
                page.items[index].id=id
                if !includeSources { page.items[index].sourcePhoto=nil }
                // Work v1 transfers rendered artwork, not the private undo source.
                page.items[index].photoMovie=nil
                page.items[index].dynamicSticker=nil
                page.items[index].deferredMotion=nil
                page.items[index].motionPaused=nil
                // Static Work exchange retains the exact bundled poster, not private media.
                if page.items[index].decorationMotion?.isSystemPreset == true {page.items[index].decorationMotion?.paused=true}
                else {page.items[index].decorationMotion=nil}
                page.items[index].artOriginal=nil
                page.items[index].artColorBase=nil
                page.items[index].collectionStickerID=nil
                page.items[index].dailyPlacementEvent=nil
            }
            page.representative=representative
            manifest.pages.append(WorkPageRecord(title:String(pageLabel(key).prefix(100)),page:page))
        }
        let version=MomentsSchema.workVersion(extendedPage:manifest.pages.contains{$0.page.requiresExtendedWorkReader},paperBackground:manifest.pages.contains{$0.page.paperBackground != nil},editor:manifest.pages.contains{$0.page.requiresEditorReader},elementMask:manifest.pages.contains{$0.page.requiresElementMaskReader},systemMotion:manifest.pages.contains{$0.page.requiresSystemMotionReader},coffeeMotion:manifest.pages.contains{$0.page.requiresCoffeeMotionReader})
        manifest.version=version;manifest.minimumReader=version
        return WorkSelection(manifest:manifest,mediaDirectory:mediaDirectory)
    }

    /// One durable additive transaction. Never invoke backup restore.
    /// No import while an editor history session could undo another person's work.
    func receiveWork(_ staged:WorkPackageCodec.Staged,destination:WorkDestination)throws->WorkReceipt {
        try receiveWorkInternal(staged,destination:destination,assetsPrevalidated:false)
    }

    func receiveWorkAsync(_ staged:WorkPackageCodec.Staged,destination:WorkDestination)async throws->WorkReceipt {
        guard openingError==nil,pendingPlacement==nil,!stagingPlacement,!historyActive else {
            throw PersonalStorageError.unavailable
        }
        if (notebook.receivedWorkIDs ?? []).contains(staged.manifest.id) {
            return WorkReceipt(alreadyReceived:true)
        }
        let encodedAssets=try JSONEncoder().encode(staged.manifest.assets)
        let stagingDirectory=staged.directory,destinationDirectory=mediaDirectory
        let worker=Task.detached(priority:.userInitiated) {
            let assets=try JSONDecoder().decode([WorkAssetDescriptor].self,from:encodedAssets)
            try WorkPackageCodec.validateStagedAssets(assets,stagingDirectory:stagingDirectory,mediaDirectory:destinationDirectory)
        }
        try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
        try Task.checkCancellation()
        return try receiveWorkInternal(staged,destination:destination,assetsPrevalidated:true)
    }

    private func receiveWorkInternal(_ staged:WorkPackageCodec.Staged,destination:WorkDestination,
                                     assetsPrevalidated:Bool)throws->WorkReceipt {
        guard openingError == nil, pendingPlacement == nil, !stagingPlacement, !historyActive
        else { throw PersonalStorageError.unavailable }
        let work=staged.manifest
        guard work.pages.allSatisfy({$0.page.offPaperMedia.isEmpty && $0.page.studioMediaOrder==nil}) else {throw PersonalStorageError.invalid}
        try WorkPackageCodec.validate(work)
        if (notebook.receivedWorkIDs ?? []).contains(work.id) {
            return WorkReceipt(alreadyReceived:true)
        }
        var next=notebook
        var receipt=WorkReceipt()
        if let id=destination.collectionID, !collections.contains(where:{$0.id==id}) {
            throw PersonalStorageError.invalid
        }
        for record in work.stickers {
            if next.stickers[record.asset] != nil { receipt.skippedStickers += 1; continue }
            next.stickers[record.asset]=PersonalSticker(id:record.asset,sourcePhoto:record.sourcePhoto,
                day:PersonalDay.today,created:.now,name:record.name,collectionID:destination.collectionID,
                receivedAppearance:record.appearance)
            receipt.stickers += 1
        }
        if !work.pages.isEmpty {
            let bookID: UUID
            if let id=destination.bookID {
                guard books.contains(where:{$0.id==id}) else { throw PersonalStorageError.invalid }
                bookID=id
            } else {
                let title=destination.newBookName.trimmingCharacters(in:.whitespacesAndNewlines)
                guard !title.isEmpty else { throw PersonalStorageError.invalid }
                let firstRatio=work.pages[0].page.paperRatio
                let uniform=work.pages.allSatisfy{$0.page.paperRatio==firstRatio}
                let book=JournalBook(name:String(title.prefix(80)),finish:work.pages[0].page.finish,paperRatio:uniform ? firstRatio:nil)
                bookID=book.id
                next.books=(next.books ?? [])+[book]
            }
            guard let index=next.books?.firstIndex(where:{$0.id==bookID}) else { throw PersonalStorageError.invalid }
            for record in work.pages {
                let pageID=UUID(), key=PageRef.notebook(bookID:bookID,pageID:pageID).key
                var page=record.page
                if let ratio=next.books?[index].paperRatio, page.paperRatio != ratio {throw PersonalStorageError.invalid}
                var representative: UUID?
                let generatedIDs=page.studioSemanticForegroundIDs
                for i in page.items.indices {
                    let old=page.items[i].id
                    let newID=generatedIDs.contains(old) ? old:UUID()
                    if old==page.representative { representative=newID }
                    page.items[i].id=newID
                }
                page.representative=representative
                next.pages[key]=page
                if let title=record.title,!title.isEmpty {
                    var names=next.pageNames ?? [:]; names[key]=title; next.pageNames=names
                }
                next.books?[index].pageOrder.append(pageID)
                next.books?[index].lastPage=pageID
                next.books?[index].updated = .now
                receipt.pages += 1
            }
        }
        next.receivedWorkIDs=(next.receivedWorkIDs ?? [])+[work.id]
        try Self.validateNotebook(next)
        // Stage only required live media and never replace an existing digest.
        // On any failure remove only newly written, previously unreferenced files.
        let required=Self.referencedKeys(next)
        var created:[URL]=[]
        do {
            for asset in work.assets where required.contains(asset.digest) {
                let url=staged.directory.appendingPathComponent(asset.digest)
                let attrs=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
                guard attrs.fileSize==asset.bytes,attrs.isRegularFile==true,attrs.isSymbolicLink != true
                else { throw PersonalStorageError.invalid }
                let target=mediaDirectory.appendingPathComponent(asset.digest)
                if FileManager.default.fileExists(atPath:target.path) {
                    if !assetsPrevalidated {
                        guard let existing=bytes(asset.digest),Self.digest(existing)==asset.digest else {throw PersonalStorageError.invalid}
                    }
                } else {
                    if assetsPrevalidated {
                        // The staged file was digest- and descriptor-validated
                        // on a worker. A same-volume hard link makes commit O(1).
                        try FileManager.default.linkItem(at:url,to:target)
                    } else {
                        let data=try Data(contentsOf:url,options:.mappedIfSafe)
                        guard try WorkPackageCodec.descriptor(data)==asset else {throw PersonalStorageError.invalid}
                        try data.write(to:target,options:.atomic)
                    }
                    created.append(target)
                }
            }
            try write(record:false) { $0=next }
        } catch {
            let previous=Self.referencedKeys(notebook)
            for url in created where !previous.contains(url.lastPathComponent) { try? FileManager.default.removeItem(at:url) }
            throw error
        }
        return receipt
    }

    func commitArchive(_ value: PersonalNotebook) throws {
        guard pendingPlacement == nil, !stagingPlacement else { throw PersonalStorageError.unavailable }
        try Self.validateNotebook(value)
        for key in Self.referencedKeys(value) {
            guard FileManager.default.fileExists(atPath: mediaDirectory.appendingPathComponent(key).path) else {
                throw PersonalStorageError.invalid
            }
        }
        var hydrated = hydrateLegacyPhotoGeometry(value)
        hydrated.localCheckpointID=nil
        try installFullCheckpoint(hydrated)
        endHistory()
        notebook = hydrated
        manifestRevision &+= 1;contentRevision &+= 1
        openingError = nil
        cache.removeAllObjects()
        previewCacheEpoch &+= 1
        thumbnailLoader.clear()
        StickerContourCache.shared.clear()
        scheduleDeferredMotion()
    }

    func restore(_ data: Data) throws {
        guard data.count <= Self.backupLimit, pendingPlacement == nil, !stagingPlacement else { throw PersonalStorageError.invalid }
        let backup = try JSONDecoder().decode(PersonalBackup.self, from: data)
        guard MomentsSchema.acceptsBackup(backup.version,capture:backup.notebook.requiresCaptureReader,composition:backup.notebook.requiresCompositionReader,art:backup.notebook.requiresArtReader,paperBackground:backup.notebook.requiresPaperBackgroundReader,editor:backup.notebook.requiresEditorReader,offPaper:backup.notebook.requiresOffPaperReader,elementMask:backup.notebook.requiresElementMaskReader,systemMotion:backup.notebook.requiresSystemMotionReader,coffeeMotion:backup.notebook.requiresCoffeeMotionReader),
              Self.referencedKeys(backup.notebook) == Set(backup.media.keys) else { throw PersonalStorageError.invalid }
        try Self.validateNotebook(backup.notebook)
        let movies=Self.paperMovieKeys(backup.notebook)
        for (key, bytes) in backup.media {
            guard Self.digest(bytes) == key, bytes.count <= 40_000_000,
                  movies.contains(key) ? PaperBackgroundAsset.validMovie(bytes) : UIImage(data:bytes) != nil else {
                throw PersonalStorageError.invalid
            }
        }
        // A content-addressed name is not proof of the file's contents.
        // Repair missing/corrupt bytes from the fully validated backup, like
        // the streaming archive reader. Correct existing media is untouched.
        for (key,bytes) in backup.media {
            let url=mediaDirectory.appendingPathComponent(key)
            if let existing=try? Data(contentsOf:url,options:.mappedIfSafe),
               Self.digest(existing)==key {continue}
            try bytes.write(to:url,options:.atomic)
        }
        try commitArchive(backup.notebook)
    }

}


extension PersonalLayer {
    mutating func restoreNaturalFrame() {
        if let naturalSourceFrame {naturalSourceFrame.apply(to:&self)}
        else if isPhoto {photoFrameWidth=nil;photoFrameHeight=nil;photoRatioLocked=nil}
    }

    mutating func clearDirectLayoutGroup() {
        directLayoutGroup=nil;directLayoutChoice=nil;directLayoutOrder=nil
        directLayoutGap=nil;directLayoutMargin=nil;directLayoutSlotFit=nil;directLayoutOuterBounds=nil
        directLayoutGroupContain=nil;directLayoutContainOverride=nil;directLayoutCoverCrop=nil
        naturalSourceFrame=nil;previousCollage=nil
    }
}

extension PersonalPage {
    /// A layout is page-local metadata, not a second owner of the media.
    mutating func normalizeDirectLayoutGroups() {
        // Repair optional metadata only; never move or replace legacy objects.
        for index in items.indices {
            let item=items[index]
            guard item.directLayoutGroup != nil else{continue}
            guard item.hasMedia,
                  item.calendarSlotDate==nil,item.studioSlotIndex==nil,item.studioInstanceMember != true,
                  JournalDirectLayout.choice(item.directLayoutChoice) != nil,
                  item.directLayoutGap.map({$0.isFinite && (0...30).contains($0)}) ?? true,
                  item.directLayoutMargin.map({$0.isFinite && (0...70).contains($0)}) ?? true,
                  item.directLayoutSlotFit.map({$0.width.isFinite && $0.height.isFinite && (0.99...1000).contains($0.width) && (0.99...1000).contains($0.height)}) ?? true else{
                items[index].clearDirectLayoutGroup();continue
            }
        }
        let groups=Dictionary(grouping:items.indices.compactMap{index in items[index].directLayoutGroup.map{(id:$0,index:index)}},by:{ $0.id })
        for group in groups.values {
            guard group.count>=2 || (group.count==1 && group.first.map{
                JournalDirectLayout.choice(items[$0.index].directLayoutChoice)?.recipe?.count==1
            }==true) else {
                for entry in group {items[entry.index].clearDirectLayoutGroup()}
                continue
            }
            let sorted=group.sorted { a,b in
                let x=items[a.index].directLayoutOrder ?? a.index,y=items[b.index].directLayoutOrder ?? b.index
                return x==y ? a.index<b.index:x<y
            }
            // Recipe metadata is repeated for compatibility; use the first
            // ordered member as canonical without touching artwork geometry.
            if let first=sorted.first {
                let canonical=items[first.index]
                for entry in sorted {
                    let choice=JournalDirectLayout.choice(canonical.directLayoutChoice)
                    // A split/deleted group no longer owns its old recipe's slot count.
                    items[entry.index].directLayoutChoice=choice.flatMap { c in
                        c.recipe.map{$0.count != sorted.count} == true ? JournalDirectLayout.Choice(pattern:.balanced,ratio:c.ratio).id : c.id
                    }
                    items[entry.index].directLayoutGap=canonical.directLayoutGap
                    items[entry.index].directLayoutMargin=canonical.directLayoutMargin
                    let bounds=canonical.directLayoutOuterBounds
                    let valid=bounds.map { b in
                        [b.minX,b.minY,b.width,b.height].allSatisfy(\.isFinite) && b.width>0 && b.height>0 &&
                        b.width<=10000 && b.height<=10000 && abs(b.minX)<=10000 && abs(b.minY)<=10000
                    } ?? false
                    let sameRecipeCount=choice?.recipe.map{$0.count==sorted.count} ?? true
                    items[entry.index].directLayoutOuterBounds=(valid && sameRecipeCount) ? bounds:nil
                }
            }
            let orders=sorted.compactMap{items[$0.index].directLayoutOrder}
            if orders.count != group.count || Set(orders).count != group.count || orders.contains(where:{$0<0}) {
                for (rank,entry) in sorted.enumerated(){items[entry.index].directLayoutOrder=rank}
            }
        }
        // The tray keeps media, not stale selection/group ownership.
        for index in offPaperMedia.indices {offPaperMedia[index].clearDirectLayoutGroup()}
    }
    mutating func remapDirectLayoutGroups() {
        var mapping:[UUID:UUID]=[:]
        for i in items.indices {
            guard let old=items[i].directLayoutGroup else{continue}
            let new=mapping[old] ?? UUID()
            mapping[old]=new;items[i].directLayoutGroup=new
        }
        normalizeDirectLayoutGroups()
    }
}


extension PersonalPage {
    /// Semantic role identifiers are page-local, and must survive copying and
    /// editable exchange; ordinary layer identifiers remain independently remapped.
    var studioSemanticForegroundIDs:Set<UUID> {
        guard let studio,let paper=fixedBounds else{return []}
        return Set(studio.generatedForeground(in:paper).map(\.id))
    }

    /// New slot media belong below generated date labels, never above them.
    /// Preserve all existing layer ordering and independent additions.
    mutating func insertStudioBoundMedia(_ media:[PersonalLayer]) {
        let index=items.firstIndex{ $0.calendarLabelDate != nil && $0.studioOrnament == true } ?? items.endIndex
        if let recipe=studio,recipe.noelID != nil {
            // Insert only the new media, never reset a user-authored z-order.
            for item in media {
                let before=items
                items.append(item)
                recipe.orderStudioArtwork(in:&self)
                let position=items.firstIndex(where:{$0.id==item.id}) ?? before.count
                items=before;items.insert(item,at:min(position,items.count))
            }
        } else {items.insert(contentsOf:media,at:index)}
    }

    mutating func refreshStudioDateOpacity() {
        guard let studio,studio.timePrint==nil,studio.editableForeground == true,studio.periodDriven,fixedBounds != nil else{return}
        let filled=Set(items.filter(\.hasMedia).compactMap(\.studioSlotIndex))
        let indices=Dictionary(uniqueKeysWithValues:(0..<studio.capacity).map{(PersonalPage.stableID("studio-foreground-date-\($0)"),$0)})
        for i in items.indices {
            if let index=indices[items[i].id] {
                let faded=studio.calendarDefinition?.kind.filledOpacity ?? 0.4
                let empty=studio.calendarDefinition?.kind.emptyOpacity ?? 0.9
                guard items[i].locked != true,items[i].objectOpacity==nil || items[i].objectOpacity==empty || items[i].objectOpacity==faded else{continue}
                items[i].objectOpacity=filled.contains(index) ? faded:empty
            }
        }
    }
    func studioAvailableIndices(for recipe:MomentTemplate,usingInstance:Bool)->[Int] {
        guard recipe.valid else{return []}
        let paper=paperRatio?.extent ?? JournalPaperRatio.portrait.extent
        let resolved=recipe.calendarDefinition?.slots(in:paper)
        if recipe.calendarDefinition != nil,resolved?.count != recipe.capacity {return []}
        let transform=usingInstance ? studioInstanceTransform ?? StudioInstanceTransform():recipe.initialTransform ?? StudioInstanceTransform()
        let locked=items.filter{$0.locked == true && $0.hasMedia}
        // A new page has no collisions. Do not rebuild every calendar date
        // for every slot of every preview in the month picker.
        if locked.isEmpty {return Array(0..<recipe.capacity)}
        return (0..<recipe.capacity).filter { index in
            let spec=recipe.slot(index,in:paper,calendarSlots:resolved)
            let target=transform.slotBounds(spec,in:paper)
            return !locked.contains {
                if usingInstance,$0.studioSlotIndex==index {return true}
                return target.contains(CGPoint(x:$0.at.x*340,y:$0.at.y*340))
            }
        }
    }
    var studioOccupiedIndices:Set<Int> {
        guard let recipe=studio else{return []}
        return Set(items.filter(\.hasMedia).compactMap(\.studioSlotIndex).filter{(0..<recipe.capacity).contains($0)})
    }
    var studioVacantIndices:[Int] {
        guard let recipe=studio,fixedBounds != nil else{return []}
        let occupied=studioOccupiedIndices
        return studioAvailableIndices(for:recipe,usingInstance:true).filter{!occupied.contains($0)}
    }
    /// The structural bounds include unoccupied slots, so a template with
    /// two filled slots does not suddenly grow its group outline on next fill.
    func studioStructureBounds(transform:StudioInstanceTransform?=nil)->CGRect {
        guard let recipe=studio,let paper=fixedBounds else{return .null}
        let actual=transform ?? studioInstanceTransform ?? StudioInstanceTransform()
        return (0..<recipe.capacity).reduce(CGRect.null){box,index in
            box.union(actual.slotBounds(recipe.slot(index,in:paper),in:paper))
        }
    }
    var studioHasLockedMembers:Bool {
        studio != nil && items.contains {
            $0.locked == true && ($0.studioSlotIndex != nil || $0.studioInstanceMember == true ||
                                  $0.studioOrnament == true || $0.isLamplightGrid)
        }
    }
    func emptyStudioTransformed(anchor:CGPoint,factor:Double,rotation radians:Double,translation:CGSize)throws->PersonalPage {
        guard studio != nil,let paper=fixedBounds,editableTemplateMemberIDs.isEmpty,
              !studioHasLockedMembers,factor.isFinite,factor>0,radians.isFinite,
              [anchor.x,anchor.y,translation.width,translation.height].allSatisfy(\.isFinite)
        else{throw PersonalStorageError.invalid}
        let current=studioInstanceTransform ?? StudioInstanceTransform()
        guard current.valid else{throw PersonalStorageError.invalid}
        let pivot=LayerPoint(x:anchor.x/340,y:anchor.y/340)
        let turn=PaperPairGeometry.rotation(radians)*180/Double.pi
        func candidate(_ f:Double,_ shift:CGSize)->StudioInstanceTransform {
            var delta=StudioInstanceTransform(factor:f,angle:turn)
            let projected=delta.point(pivot)
            delta.x=pivot.x-projected.x+shift.width/340
            delta.y=pivot.y-projected.y+shift.height/340
            return current.followed(by:delta)
        }
        let rotated=studioStructureBounds(transform:candidate(1,.zero))
        guard !rotated.isNull else{throw PersonalStorageError.invalid}
        let lower=0.25/current.factor
        let upper=min(2.5/current.factor,Double(paper.width/max(0.001,rotated.width)),
                      Double(paper.height/max(0.001,rotated.height)))
        guard lower<=upper else{throw PersonalStorageError.paperOverflow}
        let applied=min(upper,max(lower,factor))
        var transform=candidate(applied,translation)
        let bounds=studioStructureBounds(transform:transform)
        transform.x += Double(min(paper.maxX-bounds.maxX,max(paper.minX-bounds.minX,0))/340)
        transform.y += Double(min(paper.maxY-bounds.maxY,max(paper.minY-bounds.minY,0))/340)
        var next=self
        next.studioInstanceTransform=transform == StudioInstanceTransform() ? nil:transform
        _ = try studioTransform(after:next,ids:[])
        return next
    }
    /// Only an explicit whole-template gesture can update the shared slot
    /// transform; individual edits and temporary multi-selection do not.
    func studioTransform(after proposed:PersonalPage,ids:Set<UUID>)throws->StudioInstanceTransform {
        guard let recipe=studio,let paper=fixedBounds,ids==editableTemplateMemberIDs,
              !studioHasLockedMembers else{throw PersonalStorageError.invalid}
        if ids.isEmpty {
            var allowed=self
            allowed.studioInstanceTransform=proposed.studioInstanceTransform
            let next=proposed.studioInstanceTransform ?? StudioInstanceTransform()
            guard allowed==proposed,next.valid,(0..<recipe.capacity).allSatisfy({
                JournalRecipeGeometry.contains(paper,next.slotBounds(recipe.slot($0,in:paper),in:paper))
            }) else{throw PersonalStorageError.invalid}
            return next
        }
        guard let first=items.first(where:{ids.contains($0.id)}),
              let changed=proposed.items.first(where:{$0.id==first.id}) else{throw PersonalStorageError.invalid}
        let delta=StudioInstanceTransform.between(first,changed)
        for old in items where ids.contains(old.id) {
            guard let new=proposed.items.first(where:{$0.id==old.id}) else{throw PersonalStorageError.invalid}
            let point=delta.point(old.at)
            let turn=(new.angle-old.angle-delta.angle)*Double.pi/180
            guard hypot(point.x-new.at.x,point.y-new.at.y)<0.0001,
                  abs(old.displayScale*delta.factor-new.displayScale)<0.0001,
                  abs(sin(turn))<0.0001,cos(turn)>0.9999 else{throw PersonalStorageError.invalid}
        }
        let next=(studioInstanceTransform ?? StudioInstanceTransform()).followed(by:delta)
        guard next.valid,(0..<recipe.capacity).allSatisfy({
            JournalRecipeGeometry.contains(paper,next.slotBounds(recipe.slot($0,in:paper),in:paper))
        }) else{throw PersonalStorageError.paperOverflow}
        return next
    }
    var editableTemplateMemberIDs:Set<UUID> {
        Set(items.filter{item in
            guard item.locked != true else{return false}
            if calendarSheet != nil {
                return item.calendarSlotDate != nil || item.calendarLabelDate != nil || item.calendarHeaderRole != nil
            }
            if studio != nil {
                return item.studioSlotIndex != nil || item.studioInstanceMember == true || item.isLamplightGrid || item.studioOrnament == true
            }
            return false
        }.map(\.id))
    }
}
