import SwiftUI
import UIKit

extension PersonalLayer {
    func noteFont(size: CGFloat) -> Font {
        Font(JournalTextMetrics.font(size: size, typeface: typeface ?? .system, bold: bold == true, italic: italic == true, postScriptName: fontPostScriptName))
    }

    var noteColor: Color {
        if let customInk { return customInk.color }
        return switch ink ?? .black {
        case .black: Color(red: 0.18, green: 0.17, blue: 0.16)
        case .coffee: PaperTheme.coffee.ink
        case .moss: PaperTheme.moss.ink
        case .rose: PaperTheme.rose.ink
        }
    }

    var noteTextAlignment: TextAlignment {
        switch alignment ?? .leading {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }
}

enum JournalArtworkRotationGeometry {
    static func envelope(_ size:CGSize,angle:Double,scale:CGFloat=1)->CGSize {
        let w=max(0,size.width*scale),h=max(0,size.height*scale)
        let radians=angle * .pi / 180
        return CGSize(width:abs(cos(radians))*w+abs(sin(radians))*h,
                      height:abs(sin(radians))*w+abs(cos(radians))*h)
    }
}

struct JournalRotatedObjectHitShape:Shape {
    let layer:PersonalLayer
    let chosen:Bool
    let size:CGSize
    let angle:Double
    var scale:CGFloat=1
    func path(in rect:CGRect)->Path {
        let local=CGRect(x:-size.width/2,y:-size.height/2,width:size.width,height:size.height)
        let transform=CGAffineTransform(translationX:rect.midX,y:rect.midY)
            .rotated(by:angle * .pi / 180).scaledBy(x:scale,y:scale)
        return JournalObjectHitShape(layer:layer,chosen:chosen).path(in:local).applying(transform)
    }
}

// Reserve a full diagonal before rotation. Local crops and masks stay
// inside their original frame; the paper alone clips actual overflow.
struct JournalRotatedArtwork:ViewModifier {
    let size:CGSize
    let angle:Double
    var scale:CGFloat=1
    func body(content:Content)->some View {
        let diagonal=max(1,hypot(size.width,size.height))
        let envelope=JournalArtworkRotationGeometry.envelope(size,angle:angle,scale:scale)
        content
            .frame(width:size.width,height:size.height)
            .frame(width:diagonal,height:diagonal)
            .scaleEffect(scale)
            .rotationEffect(.degrees(angle))
            .frame(width:max(1,envelope.width),height:max(1,envelope.height))
    }
}

extension View {
    func journalRotatedArtwork(size:CGSize,angle:Double,scale:CGFloat=1)->AnyView {
        // Bound both sides of the shared transform: resolving its opaque
        // generic type inside the canvas can exhaust the device's stack.
        // Keep the existing modifier and its layout/rotation order intact.
        AnyView(AnyView(self).modifier(JournalRotatedArtwork(size:size,angle:angle,scale:scale)))
    }
}

struct PaperObjectArt: View {
    let layer: PersonalLayer
    let image: UIImage?
    let unit: CGFloat
    var rasterGrade=false
    var motionURL:URL?=nil
    var dynamicStore:PersonalStore?=nil
    var playDecoration=false
    var decorationSampleTime:Double?=nil
    var showCalendarSlots=false
    var cacheTextMaskHistory=false
    var playMedia=true

    var body: some View {
        switch layer.objectKind {
        case .sticker:
            if layer.decorationMotion?.studioLoop != nil {
                JournalAnimatedDecoration(recipe:layer.decorationMotion,playing:playDecoration && !rasterGrade,layer:layer,unit:unit,cacheMask:cacheTextMaskHistory,sampleTime:decorationSampleTime){
                    cutoutArtwork
                }
            } else {
                cutoutArtwork.modifier(JournalTextMaskModifier(layer:layer,unit:unit,cacheHistory:cacheTextMaskHistory))
            }
        case .photo:
            if let shade=layer.studioPhotoShade,!layer.isEmptyPhotoFrame {
                photoArtwork.overlay {
                    JournalEditorPhotoMask(shape:layer.displayPhotoShape,fraction:layer.cornerFraction,contour:layer.photoContour)
                        .fill(Color.black.opacity(shade*layer.displayOpacity)).allowsHitTesting(false)
                }
            } else {photoArtwork}
        case .decoration:
            decorationArtwork
        case .text:
            textArtwork
        }
    }
    private var cutoutArtwork:some View {
            Group {
            if let image {
                if let motion=layer.dynamicSticker,let dynamicStore,layer.sticker==motion.frames.first,!rasterGrade,layer.motionPaused != true {
                    JournalDynamicStickerFrame(motion:motion,store:dynamicStore,still:image,layer:layer,unit:unit,playing:playMedia)
                        .scaleEffect(x:layer.flippedX == true ? -1:1,y:layer.flippedY == true ? -1:1).opacity(layer.displayOpacity)
                } else if let cropped=JournalStickerAlpha.crop(image,trim:layer.templateStickerTrim) {
                let visible=JournalStickerRefineRaster.apply(cropped,recipe:layer.refinement,key:layer.sticker+String(describing:layer.templateStickerTrim))
                PersonalCutout(image: JournalStickerGradeRaster.apply(visible,layer:layer), whiteEdge: layer.whiteEdge, edge: layer.displayEdge,
                               width: layer.displayEdgeWidth, hasShadow: layer.displayShadow,
                               customTint: layer.customEdge?.color, backingTint: layer.backing?.color, raised: layer.raisedShadow == true,
                               outlinePattern:layer.outlinePattern, outlineGap:layer.outlineGap ?? 0, outlineUnit:unit*layer.displayScale,material:layer.material,materialUnit:unit*layer.displayScale)
                    .scaleEffect(x: layer.flippedX == true ? -1 : 1, y: layer.flippedY == true ? -1 : 1)
                    .opacity(layer.displayOpacity)
                } else { Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.secondary).accessibilityLabel("Missing media").accessibilityIdentifier("paper-missing-media") }
            } else { Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.secondary).accessibilityLabel("Missing media").accessibilityIdentifier("paper-missing-media") }
            }
    }
    private var photoArtwork:some View {
            Group {
            if layer.isEmptyPhotoFrame && !showCalendarSlots {
                Color.clear
            } else if layer.isEmptyPhotoFrame {
                JournalEditorPhotoMask(shape:layer.displayPhotoShape,fraction:layer.cornerFraction,contour:layer.photoContour)
                    .fill(Color.clear)
                    .overlay{JournalEditorPhotoMask(shape:layer.displayPhotoShape,fraction:layer.cornerFraction,contour:layer.photoContour).stroke(Color.secondary.opacity(0.55),style:StrokeStyle(lineWidth:1,dash:[5,3]))}
                    .overlay{Image(systemName:"photo.badge.plus").font(.system(size:20*unit)).foregroundStyle(.secondary)}
            } else if let image {
                PaperPhotoArt(image: image, crop: layer.effectivePhotoCrop, style: layer.photoFrame ?? .original,
                              shape: layer.displayPhotoShape, cornerFraction: layer.cornerFraction,contour:layer.photoContour,
                              paddingScale: unit * layer.displayScale,
                              borderWidth: layer.photoBorderWidth ?? 0,
                              borderColor: layer.photoBorderColor?.color ?? .white,
                              brightness: layer.photoBrightness ?? 0,
                              saturation: layer.photoSaturation ?? 1,
                              grade:layer.photoGrade,filter:layer.photoFilter,rasterGrade:rasterGrade,motionURL:motionURL,material:layer.material,playMotion:playMedia)
                    .opacity(layer.displayOpacity)
                    .shadow(color: layer.shadow == true ? .black.opacity(0.17) : .clear, radius: 3, y: 3)
            } else { Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.secondary).accessibilityLabel("Missing media").accessibilityIdentifier("paper-missing-media") }
            }
            .modifier(JournalTextMaskModifier(layer:layer,unit:unit,cacheHistory:cacheTextMaskHistory))
    }
    @ViewBuilder private var decorationArtwork:some View {
            if let value = layer.decoration {
                JournalAnimatedDecoration(recipe:layer.decorationMotion,playing:playDecoration && !rasterGrade,layer:layer,unit:unit,cacheMask:cacheTextMaskHistory,sampleTime:decorationSampleTime){
                    JournalDecorationArt(value:value,unit:unit*layer.displayScale,reflow:layer.usesReflowedDecoration).opacity(layer.displayOpacity)
                }
            }
    }
    private var textArtwork:some View {
            Group {
                if layer.compositionTextCurve != nil || layer.templateCompactText==true {
                    JournalSpecialStyledText(layer:layer,unit:unit)
                } else if layer.explicitTextLines == true {
                    JournalExplicitTextArt(layer:layer,unit:unit)
                } else {
                    JournalStyledText(layer:layer,unit:unit)
                }
            }
            .frame(width:layer.logicalSize().width*unit,height:layer.logicalSize().height*unit,alignment:.top)
            .modifier(JournalTextMaskModifier(layer:layer,unit:unit,cacheHistory:cacheTextMaskHistory))
            .opacity(layer.calendarLabelDate != nil || layer.permitsTextPaperClipping ? layer.displayOpacity : 1)
    }
}

struct PaperPhotoArt: View {
    let image: UIImage
    let crop: CGRect
    let style: PhotoFrameStyle
    var shape: JournalPhotoShape = .original
    var cornerFraction: Double? = nil
    var contour:JournalPhotoContour?=nil
    var paddingScale: CGFloat = 1
    var borderWidth: Double = 0
    var borderColor: Color = .white
    var brightness: Double = 0
    var saturation: Double = 1
    var grade:ArtStudioColorGrade?=nil
    var filter:JournalPhotoFilter?=nil
    var rasterGrade=false
    var motionURL:URL?=nil
    var material:JournalMaterial?=nil
    var playMotion=true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.displayScale) private var displayScale
    @ViewBuilder var body: some View {
        if let contour,contour.paired {
            GeometryReader { geometry in
                let width=geometry.size.width,height=geometry.size.height/2
                if let motionURL,scenePhase == .active,!reducedMotion,!rasterGrade {
                    let pixels = PaperRasterMovieGeometry.previewMaxPixel(
                        width:width/max(0.00001,crop.width),height:height/max(0.00001,crop.height),displayScale:displayScale)
                    PaperRasterMovie(url:motionURL,maxPixel:pixels,playing:playMotion,frameContent:{ frame in
                        AnyView(self.pair(frame ?? self.image,width:width,height:height,first:contour.positiveFirst))
                    }).id(motionURL)
                } else {
                    pair(rasterImage,width:width,height:height,first:contour.positiveFirst)
                }
            }
        } else { ordinaryPhoto }
    }
    private func pair(_ source:UIImage,width:CGFloat,height:CGFloat,first:Bool)->some View {
        VStack(spacing:0) {
            pairedTile(source,width:width,height:height,positive:first)
            pairedTile(source,width:width,height:height,positive:!first)
        }.frame(width:width,height:height*2)
    }
    private func pairedTile(_ source:UIImage,width:CGFloat,height:CGFloat,positive:Bool)->some View {
        let fullWidth=width/max(0.00001,crop.width),fullHeight=height/max(0.00001,crop.height)
        return Image(uiImage:source).resizable()
            .journalGrade(rasterGrade ? nil:filter?.grade).journalGrade(rasterGrade ? nil:grade)
            .brightness(brightness).saturation(saturation)
            .frame(width:fullWidth,height:fullHeight)
            .offset(x:-crop.minX*fullWidth,y:-crop.minY*fullHeight)
            .frame(width:width,height:height,alignment:.topLeading).clipped()
            .journalMaterial(material,unit:paddingScale)
            .mask{JournalRainPairMask(positive:positive,kind:contour?.kind ?? .rainPair).fill(.white,style:FillStyle(eoFill:true))}
    }
    private var ordinaryPhoto:some View {
        GeometryReader { geometry in
            let inset = style.padding.side * paddingScale
            let foot = style.padding.bottom * paddingScale
            let width = max(1, geometry.size.width - inset * 2)
            let height = max(1, geometry.size.height - inset - foot)
            let fullWidth = width / max(0.00001, crop.width)
            let fullHeight = height / max(0.00001, crop.height)
            ZStack(alignment: .topLeading) {
                if inset > 0 { framePaper }
                ZStack {
                    Image(uiImage:rasterImage).resizable()
                    if let motionURL,scenePhase == .active,!reducedMotion,!rasterGrade {
                        PaperRasterMovie(url:motionURL,maxPixel:PaperRasterMovieGeometry.previewMaxPixel(width:fullWidth,height:fullHeight,displayScale:displayScale),playing:playMotion)
                            .frame(width:fullWidth,height:fullHeight).clipped().id(motionURL)
                    }
                }
                    .journalGrade(rasterGrade ? nil:filter?.grade)
                    .journalGrade(rasterGrade ? nil:grade)
                    .brightness(brightness).saturation(saturation)
                    .frame(width: fullWidth, height: fullHeight)
                    .offset(x: -crop.minX * fullWidth, y: -crop.minY * fullHeight)
                    .frame(width: width, height: height, alignment: .topLeading)
                    .clipped()
                    .journalMaterial(material,unit:paddingScale)
                    .clipShape(JournalEditorPhotoMask(shape:shape,fraction:cornerFraction,legacyRadius:style == .rounded ? 12:0,contour:contour))
                    .offset(x: inset, y: inset)
            }
            .overlay {
                if style == .vintage {
                    Rectangle().strokeBorder(Color(red:0.53,green:0.43,blue:0.31).opacity(0.65),lineWidth:0.6*paddingScale)
                        .padding(3*paddingScale).allowsHitTesting(false)
                } else if style == .film {
                    HStack {
                        filmHoles(height:geometry.size.height)
                        Spacer(minLength:0)
                        filmHoles(height:geometry.size.height)
                    }.padding(.horizontal,3*paddingScale).allowsHitTesting(false)
                }
                if borderWidth > 0 {
                    JournalEditorPhotoMask(shape:shape,fraction:cornerFraction,legacyRadius:style == .rounded ? 12:0,contour:contour)
                        .stroke(borderColor, lineWidth: 2 * min(12, max(0, borderWidth)) * paddingScale)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(JournalEditorPhotoMask(shape:shape,fraction:cornerFraction,legacyRadius:style == .rounded ? 12:0,contour:contour))
        }.overlay(alignment:.top) {
            if style == .tape {
                Rectangle().fill(Color(red:0.79,green:0.71,blue:0.53).opacity(0.78))
                    .frame(width:58*paddingScale,height:15*paddingScale)
                    .rotationEffect(.degrees(-4))
                    .offset(y:-5*paddingScale)
                    .allowsHitTesting(false)
            }
        }.shadow(color: style == .original ? .clear : .black.opacity(0.12), radius: 2, y: 2)
    }
    private var rasterImage:UIImage {
        guard rasterGrade else{return image}
        let filtered=(try? JournalGradeRaster.apply(image,grade:filter?.grade)) ?? image
        return (try? JournalGradeRaster.apply(filtered,grade:grade)) ?? filtered
    }
    private var framePaper: Color {
        switch style {
        case .vintage: Color(red:0.91,green:0.85,blue:0.73)
        case .film: Color(red:0.17,green:0.16,blue:0.15)
        default: .white
        }
    }
    private func filmHoles(height:CGFloat) -> some View {
        let count = max(1,min(40,Int(height/max(1,12*paddingScale))))
        return VStack(spacing:0) {
            ForEach(0..<count,id:\.self) { _ in
                Spacer(minLength:0)
                RoundedRectangle(cornerRadius:1*paddingScale)
                    .fill(Color.white.opacity(0.85))
                    .frame(width:5*paddingScale,height:6*paddingScale)
            }
            Spacer(minLength:0)
        }
    }
}

/// Shared, unframed live artwork used in object style sheets.
/// The same renderer and logical geometry are used on the editable paper.
struct JournalObjectStylePreview: View {
    let layer: PersonalLayer
    let image: UIImage?

    var body: some View {
        let aspect = image.map { Double($0.size.width / max(1, $0.size.height)) } ?? 1
        let logical = layer.logicalSize(aspect: aspect)
        let rotated = layer.rotatedSize(logical)
        let unit = min(1, min(220 / max(1, rotated.width), 142 / max(1, rotated.height)))
        PaperObjectArt(layer: layer, image: image, unit: unit)
            .frame(width: logical.width * unit, height: logical.height * unit)
            .rotationEffect(.degrees(layer.angle))
            .frame(maxWidth: .infinity)
            .frame(height: 156)
            .accessibilityLabel("Live style preview")
            .accessibilityIdentifier("object-style-preview")
    }
}

extension View {
    func journalStylePanel() -> some View {
        background(Color(red: 254.0/255, green: 253.0/255, blue: 250.0/255).ignoresSafeArea())
            .tint(Color(red: 55.0/255, green: 53.0/255, blue: 49.0/255))
    }
}

struct PaperObjectEditor: View {
    @State var layer: PersonalLayer
    @State private var saveFailed = false
    let image: UIImage?
    let creating: Bool
    let apply: (PersonalLayer) -> Bool
    let cancel: () -> Void
    var preview: (PersonalLayer) -> Void = { _ in }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let image {
                        JournalObjectStylePreview(layer: layer, image: image)
                        PhotoCropHandles(image: image, crop: Binding(get: { layer.normalizedCrop }, set: { layer.crop = $0 }))
                            .frame(height: 200)
                        Picker("Frame", selection: Binding(get: { layer.photoFrame ?? .original }, set: { layer.photoFrame = $0 })) {
                            ForEach(PhotoFrameStyle.allCases.filter { !$0.requiresRectangle || layer.displayPhotoShape.isRectangular }, id: \.self) { Text($0.rawValue).tag($0) }
                        }.accessibilityIdentifier("photo-frame")
                        Text("Crop width")
                        Slider(value: Binding(get: { layer.normalizedCrop.width }, set: { value in
                            var c = layer.normalizedCrop; c.width = value; c.x = min(c.x, 1-value); layer.crop = c
                        }), in: 0.1...1)
                            .accessibilityLabel("Crop width")
                            .accessibilityValue(Text("\(Int((layer.normalizedCrop.width * 100).rounded()))%"))
                        Text("Crop height")
                        Slider(value: Binding(get: { layer.normalizedCrop.height }, set: { value in
                            var c = layer.normalizedCrop; c.height = value; c.y = min(c.y, 1-value); layer.crop = c
                        }), in: 0.1...1).accessibilityLabel("Crop height")
                        Text("Horizontal crop position")
                        Slider(value: Binding(get: { layer.normalizedCrop.x }, set: { value in
                            var c = layer.normalizedCrop; c.x = value; layer.crop = c
                        }), in: 0...max(0.001, 1-layer.normalizedCrop.width))
                            .disabled(layer.normalizedCrop.width >= 1)
                        Text("Vertical crop position")
                        Slider(value: Binding(get: { layer.normalizedCrop.y }, set: { value in
                            var c = layer.normalizedCrop; c.y = value; layer.crop = c
                        }), in: 0...max(0.001, 1-layer.normalizedCrop.height))
                            .disabled(layer.normalizedCrop.height >= 1)
                        Button("Reset crop") { layer.crop = nil }
                    }
                    Text("Size · \(Int(layer.displayScale * 100))%")
                    Slider(value: Binding(get: { layer.displayScale }, set: { layer.scale = $0 }), in: 0.25...2.5)
                    Text("Rotation · \(Int(layer.rotationControlAngle))°")
                    Slider(value: Binding(get: { layer.rotationControlAngle }, set: { layer.angle = $0 }), in: -360...360)
                }.padding(20)
            }
            .journalStylePanel()
            .navigationTitle("Photo style")
            .onChange(of: layer) { _, value in preview(value) }
            .alert("Could not save style", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            } message: { Text("Your changes are still here. Try Apply again or Cancel.") }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") { if !apply(layer) { saveFailed = true } }
                        .disabled(creating && (layer.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct JournalReadingPhoto: Identifiable {
    let id: String
    let image: UIImage
}

struct JournalReadingPhotoView: View {
    let photo: JournalReadingPhoto
    @Environment(\.dismiss) private var dismiss
    @GestureState private var magnify: CGFloat = 1
    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                Image(uiImage: photo.image).resizable().scaledToFit()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .scaleEffect(min(3, max(1, magnify)))
                    .gesture(MagnificationGesture().updating($magnify) { value, state, _ in state = value })
                    .accessibilityLabel("Original photograph")
            }
            .background(Color.black)
            .navigationTitle("Original photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

/// Edit normalized crop against the original photograph, not a stretched
/// cropped preview. The existing sliders remain accessible alternatives.
private struct PhotoCropHandles: View {
    let image: UIImage
    @Binding var crop: PhotoCrop
    @State private var gestureStart: PhotoCrop?
    @Namespace private var cropSpace

    var body: some View {
        GeometryReader { geometry in
            let ratio = image.size.width / max(1, image.size.height)
            let width = min(geometry.size.width, geometry.size.height * ratio)
            let height = width / max(0.01, ratio)
            let rect = CGRect(x: crop.x * width, y: crop.y * height,
                              width: crop.width * width, height: crop.height * height)
            ZStack(alignment: .topLeading) {
                Image(uiImage: image).resizable().frame(width: width, height: height)
                Path { path in
                    path.addRect(CGRect(x: 0, y: 0, width: width, height: height))
                    path.addRect(rect)
                }.fill(.black.opacity(0.35), style: FillStyle(eoFill: true))
                    .allowsHitTesting(false)
                Rectangle().strokeBorder(.white, lineWidth: 1.5)
                    .frame(width: rect.width, height: rect.height)
                    .contentShape(Rectangle())
                    .position(x: rect.midX, y: rect.midY)
                    .gesture(DragGesture(coordinateSpace: .named(cropSpace))
                        .onChanged { value in
                            if gestureStart == nil { gestureStart = crop }
                            guard let start = gestureStart else { return }
                            crop = start.translated(dx: value.translation.width / max(1, width),
                                                    dy: value.translation.height / max(1, height))
                        }.onEnded { _ in gestureStart = nil })
                ForEach(PhotoCrop.Corner.allCases.indices, id: \.self) { index in
                    let corner = PhotoCrop.Corner.allCases[index]
                    let left = corner == .topLeft || corner == .bottomLeft
                    let top = corner == .topLeft || corner == .topRight
                    Circle().fill(.white).overlay(Circle().strokeBorder(.black.opacity(0.3)))
                        .frame(width: 10, height: 10)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                        .position(x: left ? rect.minX : rect.maxX, y: top ? rect.minY : rect.maxY)
                        .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(cropSpace))
                            .onChanged { value in
                                if gestureStart == nil { gestureStart = crop }
                                guard let start = gestureStart else { return }
                                crop = start.resizing(corner, dx: value.translation.width / max(1, width),
                                                      dy: value.translation.height / max(1, height))
                            }.onEnded { _ in gestureStart = nil })
                }
            }
            .frame(width: width, height: height)
            .coordinateSpace(name: cropSpace)
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
        .accessibilityHidden(true)
    }
}

struct LamplightGridShape: Shape {
    let rows: Int
    func path(in rect: CGRect) -> Path {
        guard (4...6).contains(rows), !rect.isEmpty else { return Path() }
        var path = Path()
        for column in 0...7 {
            let x = rect.minX + rect.width * CGFloat(column) / 7
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        for row in 0...rows {
            let y = rect.minY + rect.height * CGFloat(row) / CGFloat(rows)
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}

struct JournalDecorationShape: Shape {
    let value: JournalDecoration
    func path(in rect:CGRect) -> Path {
        if let rows=value.lamplightGridRows {return LamplightGridShape(rows:rows).path(in:rect)}
        let box = rect.insetBy(dx:1,dy:1)
        if let shape=value.compositionShape {return shape.path(box,nodes:value.compositionNodes,bend:value.bend)}
        switch value.kind {
        case .rectangle:
            return RoundedRectangle(cornerRadius:min(box.width/2,box.height/2,value.corner*box.width/max(1,value.width))).path(in:box)
        case .ellipse, .stamp: return Ellipse().path(in:box)
        case .kitVector, .kitComponent: return Path(box)
        case .curve:
            var path=Path()
            path.move(to:CGPoint(x:box.minX,y:box.midY))
            path.addCurve(to:CGPoint(x:box.maxX,y:box.midY),
                control1:CGPoint(x:box.minX+box.width/3,y:box.midY-box.height*value.bend),
                control2:CGPoint(x:box.minX+box.width*2/3,y:box.midY+box.height*value.bend))
            return path
        case .star:
            var path=Path()
            for n in 0..<10 {
                let a = -Double.pi/2+Double(n)*Double.pi/5
                let radius = n.isMultiple(of:2) ? 1.0 : 0.43
                let dx = cos(a) * box.width * radius / 2
                let dy = sin(a) * box.height * radius / 2
                let pt = CGPoint(x: box.midX + dx, y: box.midY + dy)
                if n == 0 { path.move(to:pt) } else { path.addLine(to:pt) }
            }
            path.closeSubpath()
            return path
        }
    }
}
struct JournalDecorationArt: View {
    let value: JournalDecoration
    let unit: CGFloat
    var reflow=false
    var body: some View {
        if let key=value.studioBitmap,let bitmap=NoelCatalog.image(key) {
            if value.studioStretched==true { Image(uiImage:bitmap).resizable() }
            else {Image(uiImage:bitmap).resizable().scaledToFit()}
        } else if value.kind == .kitComponent {
            VectorKitComponentArt(value:value,reflow:reflow)
        } else if value.kitAssetID == "c-42", value.kitStretchRule == true {
            // The source line runs (12,60) to (288,60) inside viewBox
            // (9.8,57.8,280.4,4.4). This is the sole stretchable template rule.
            GeometryReader { geo in
                Path { path in
                    let inset=geo.size.width*2.2/280.4
                    path.move(to:CGPoint(x:inset,y:geo.size.height/2))
                    path.addLine(to:CGPoint(x:geo.size.width-inset,y:geo.size.height/2))
                }.stroke((value.kitTint ?? JournalRGB(r:25.0/255,g:25.0/255,b:25.0/255)).color,
                    style:StrokeStyle(lineWidth:max(0.1,geo.size.height*2/4.4),lineCap:.round))
            }
        } else if value.isKitVector {
            if let id=value.kitAssetID, let asset=VectorKitBundle.asset(id) {
                if let tint=value.kitTint {
                    Image(asset.xcodeAssetName).renderingMode(.template).resizable().scaledToFit().foregroundStyle(tint.color)
                } else {
                    Image(asset.xcodeAssetName).renderingMode(.original).resizable().scaledToFit()
                }
            } else {
                Image(systemName:"exclamationmark.triangle").foregroundStyle(.secondary)
            }
        } else {
        GeometryReader { geo in
            let stroke = max(0.1,value.stroke*unit)
            let shape = JournalDecorationShape(value:value)
            ZStack {
                if value.filled && value.lamplightGridRows == nil && value.kind != .curve && value.kind != .stamp {
                    shape.fill(value.color.color)
                }
                if value.pattern != .none {
                    shape.stroke(value.color.color,style:StrokeStyle(lineWidth:stroke,lineCap:.round,lineJoin:.round,
                        dash:value.pattern.dashArray(width:stroke,spacing:value.spacing)))
                }
                if value.kind == .stamp {
                    Ellipse().stroke(value.color.color,style:StrokeStyle(lineWidth:stroke*0.65,dash:[2*unit,2*unit]))
                        .padding(max(3,5*unit))
                    VStack(spacing:2*unit) {
                        if !value.caption.isEmpty { Text(value.caption).font(.system(size:10*unit,weight:.medium,design:.serif)).lineLimit(1).minimumScaleFactor(0.4) }
                        if !value.date.isEmpty { Text(value.date).font(.system(size:8*unit,design:.monospaced)).lineLimit(1).minimumScaleFactor(0.4) }
                    }.foregroundStyle(value.color.color).frame(width:geo.size.width*0.7)
                }
            }.frame(width:geo.size.width,height:geo.size.height)
        }
        }
    }
}
struct JournalObjectHitShape: Shape {
    let layer: PersonalLayer
    let chosen: Bool
    func path(in rect:CGRect) -> Path {
        if !chosen,let value=layer.decoration,let key=value.studioBitmap {
            if value.studioAmbient==true {return Path()}
            if key=="art-garlandMat" {return Path(rect).strokedPath(StrokeStyle(lineWidth:min(rect.width,rect.height)*0.30))}
            if key.hasPrefix("mat-") {return Path(rect).strokedPath(StrokeStyle(lineWidth:min(rect.width,rect.height)*0.16))}
            if key.hasPrefix("art-loop") {return Path(rect).strokedPath(StrokeStyle(lineWidth:min(rect.width,rect.height)*0.25))}
            return Path(rect)
        }
        if layer.isLamplightGrid, let value=layer.decoration {
            guard value.pattern != .none else { return Path() }
            let lines=JournalDecorationShape(value:value).path(in:rect)
            return Path(lines.cgPath.copy(strokingWithWidth:12,lineCap:.round,lineJoin:.round,miterLimit:2))
        }
        guard !chosen, layer.decorationMotion?.isSystemPreset != true, let value=layer.decoration, layer.isDecoration,
              !value.filled, value.kind != .stamp, !value.isKitArtwork else { return Path(rect) }
        let outline=JournalDecorationShape(value:value).path(in:rect)
        return Path(outline.cgPath.copy(strokingWithWidth:18,lineCap:.round,lineJoin:.round,miterLimit:2))
    }
}
