import AVFoundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

@main
@MainActor
struct MomentsPersonalApp: App {
    @StateObject private var store: PersonalStore
    @AppStorage(MomentL10n.preference) private var language = "en"

    init() {
        let files = FileManager.default
        let base = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? files.temporaryDirectory
        var root = base.appendingPathComponent("MomentsPersonal", isDirectory: true)
        #if DEBUG || (targetEnvironment(simulator) && MOMENTS_RELEASE_UI_FIXTURES)
        let environment = ProcessInfo.processInfo.environment
        if let run = environment["MOMENTS_UI_RUN"], let id = UUID(uuidString: run) {
            root = files.temporaryDirectory.appendingPathComponent("MomentsUITest-" + id.uuidString)
            let needsFixture = !files.fileExists(atPath: root.appendingPathComponent("Notebook.json").path)
            let testStore = PersonalStore(root: root)
            if needsFixture {
                if environment["MOMENTS_UI_PERFORMANCE_FIXTURE"] == "1" {
                    do { try JournalPerformanceFixture.seed(testStore,arrivalFixture:environment["MOMENTS_UI_ARRIVAL_FIXTURE"]=="1") }
                    catch { preconditionFailure("Performance fixture failed: \(error)") }
                } else if environment["MOMENTS_UI_DENSE_PHOTOS"] == "1" {
                    // Never transport multi-megabyte JPEG fixtures through a
                    // launch environment. Seed the isolated test store using
                    // the production import transaction instead.
                    do { try Self.seedDensePhotos(testStore) }
                    catch { preconditionFailure("Dense photo fixture failed: \(error)") }
                } else if let encoded = environment["MOMENTS_UI_BACKUP"],
                          let backup = Data(base64Encoded: encoded) {
                    do { try testStore.restore(backup) }
                    catch { preconditionFailure("Journal UI fixture restore failed: \(error)") }
                }
            }
            _store = StateObject(wrappedValue: testStore)
            return
        }
        #endif
        _store = StateObject(wrappedValue: PersonalStore(root: root))
    }

    #if DEBUG || (targetEnvironment(simulator) && MOMENTS_RELEASE_UI_FIXTURES)
    private static func seedDensePhotos(_ store:PersonalStore)throws {
        let format=UIGraphicsImageRendererFormat()
        format.scale=1;format.opaque=true
        var photos:[Data]=[]
        for index in 0..<12 {
            let bytes = try autoreleasepool { () -> Data in
                let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1600, height: 1200), format: format)
                let image = renderer.image { context in
                    let hue = CGFloat(index) / 12
                    UIColor(hue: hue, saturation: 0.42, brightness: 0.88, alpha: 1).setFill()
                    context.cgContext.fill(CGRect(x: 0, y: 0, width: 1600, height: 1200))
                    UIColor.white.withAlphaComponent(0.7).setFill()
                    context.cgContext.fillEllipse(in: CGRect(x: 180 + CGFloat(index) * 35, y: 160, width: 520, height: 520))
                    UIColor.black.withAlphaComponent(0.18).setStroke()
                    context.cgContext.setLineWidth(18)
                    context.cgContext.move(to: CGPoint(x: 80, y: 900))
                    context.cgContext.addLine(to: CGPoint(x: 1500, y: 300 + CGFloat(index) * 20))
                    context.cgContext.strokePath()
                }
                guard let data=image.jpegData(compressionQuality:0.72) else {throw PersonalStorageError.invalid}
                return data
            }
            photos.append(bytes)
        }
        let inserted=try store.keepPhotos(photos,day:PersonalDay.today)
        guard inserted.count==12,store.page(PersonalDay.today).photos.count==12 else {throw PersonalStorageError.invalid}
    }
    #endif

    var body: some Scene {
        WindowGroup {
            PersonalRoot(store: store)
                .environment(\.locale, MomentL10n.locale)
                .preferredColorScheme(.light)
                #if DEBUG || (targetEnvironment(simulator) && MOMENTS_RELEASE_UI_FIXTURES)
                .modifier(JournalPerformanceProbeModifier())
                #endif
        }
    }
}

struct NotebookFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw PersonalStorageError.invalid }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct PersonalCamera: UIViewControllerRepresentable {
    // Only the global capture entry needs a gallery shortcut. The editor's
    // existing camera continues to use the native camera controls.
    var onGallery: (() -> Void)? = nil
    let completion: (UIImage?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(completion: completion, onGallery:onGallery) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        if onGallery != nil {
            picker.showsCameraControls=false
            picker.cameraOverlayView=makeCaptureControls(picker,coordinator:context.coordinator)
        }
        return picker
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    private func makeCaptureControls(_ picker: UIImagePickerController, coordinator:Coordinator)->UIView {
        // UIKit still owns capture, exposure, focus, orientation and image
        // delivery. Only the minimal four controls are supplied by Moments.
        let overlay=CaptureControls(frame:picker.view.bounds)
        overlay.backgroundColor = .clear
        overlay.autoresizingMask=[.flexibleWidth,.flexibleHeight]
        overlay.picker=picker
        func control(_ symbol:String,_ label:String,_ id:String,action:@escaping ()->Void)->UIButton {
            let button=UIButton(type:.system)
            button.setImage(UIImage(systemName:symbol,withConfiguration:UIImage.SymbolConfiguration(pointSize:23,weight:.medium)),for:.normal)
            button.tintColor = .white
            button.backgroundColor=UIColor.black.withAlphaComponent(0.36)
            button.layer.cornerRadius=24
            button.accessibilityLabel=MomentL10n.text(label)
            button.accessibilityIdentifier=id
            button.translatesAutoresizingMaskIntoConstraints=false
            button.addAction(UIAction { _ in action() },for:.touchUpInside)
            overlay.addSubview(button)
            NSLayoutConstraint.activate([button.widthAnchor.constraint(equalToConstant:48),button.heightAnchor.constraint(equalToConstant:48)])
            return button
        }
        let close=control("xmark","Cancel","global-camera-close") { coordinator.finish(nil) }
        let gallery=control("photo.on.rectangle","Photo library","global-camera-gallery") { coordinator.chooseGallery() }
        let flip=control("arrow.triangle.2.circlepath.camera","Switch camera","global-camera-flip") { [weak picker] in
            guard let picker,!coordinator.capturing else { return }
            picker.cameraDevice = picker.cameraDevice == .rear ? .front : .rear
        }
        flip.isHidden = !UIImagePickerController.isCameraDeviceAvailable(.front) || !UIImagePickerController.isCameraDeviceAvailable(.rear)
        let shutter=UIButton(type:.system)
        shutter.translatesAutoresizingMaskIntoConstraints=false
        shutter.backgroundColor = .white
        shutter.layer.cornerRadius=32
        shutter.layer.borderWidth=3
        shutter.layer.borderColor=UIColor(white:0.82,alpha:1).cgColor
        shutter.accessibilityLabel=MomentL10n.text("Take photo")
        shutter.accessibilityIdentifier="global-camera-shutter"
        shutter.addAction(UIAction { [weak picker,weak shutter] _ in
            guard let picker,!coordinator.capturing,!coordinator.finished else { return }
            coordinator.capturing=true
            shutter?.isEnabled=false
            picker.takePicture()
        },for:.touchUpInside)
        overlay.addSubview(shutter)
        let safe=overlay.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            close.leadingAnchor.constraint(equalTo:safe.leadingAnchor,constant:16),
            close.topAnchor.constraint(equalTo:safe.topAnchor,constant:14),
            shutter.centerXAnchor.constraint(equalTo:safe.centerXAnchor),
            shutter.bottomAnchor.constraint(equalTo:safe.bottomAnchor,constant:-24),
            shutter.widthAnchor.constraint(equalToConstant:64),shutter.heightAnchor.constraint(equalToConstant:64),
            gallery.leadingAnchor.constraint(equalTo:safe.leadingAnchor,constant:26),
            gallery.centerYAnchor.constraint(equalTo:shutter.centerYAnchor),
            flip.trailingAnchor.constraint(equalTo:safe.trailingAnchor,constant:-26),
            flip.centerYAnchor.constraint(equalTo:shutter.centerYAnchor)
        ])
        return overlay
    }

    // Transparent preview space must not swallow native focus/exposure taps.
    private final class CaptureControls:UIView {
        weak var picker:UIImagePickerController?
        override func layoutSubviews() {
            super.layoutSubviews()
            // The native 4:3 image is still delivered unmodified. Enlarge only
            // the preview, bounded so framing is not excessively cropped.
            let portrait = bounds.height >= bounds.width
            let naturalHeight = portrait ? bounds.width*4/3 : bounds.width*3/4
            guard naturalHeight>1, bounds.height>1 else{return}
            let available=max(1,bounds.height-safeAreaInsets.bottom-96)
            let scale=min(1.18,max(1,available/naturalHeight))
            let transform=CGAffineTransform(scaleX:scale,y:scale)
            if picker?.cameraViewTransform != transform {picker?.cameraViewTransform=transform}
        }
        override func hitTest(_ point:CGPoint,with event:UIEvent?)->UIView? {
            let hit=super.hitTest(point,with:event)
            return hit === self ? nil : hit
        }
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let completion: (UIImage?) -> Void
        let onGallery: (() -> Void)?
        var capturing=false
        private(set) var finished=false
        init(completion: @escaping (UIImage?) -> Void, onGallery:(()->Void)?) {
            self.completion=completion;self.onGallery=onGallery
        }
        func finish(_ image:UIImage?) {
            guard !finished else { return }
            finished=true;completion(image)
        }
        func chooseGallery() {
            guard !finished,!capturing,let onGallery else { return }
            finished=true;onGallery()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            finish(info[.originalImage] as? UIImage)
        }
    }
}

struct PersonalPaper: View {
    let theme: PaperTheme
    let finish: PaperFinish

    var body: some View {
        let cream = Color(red: 0.985, green: 0.973, blue: 0.946)
        ZStack {
            switch finish {
            case .fine: cream
            case .rough: theme.tint
            case .frosted:
                LinearGradient(colors: [.white, theme.tint, theme.tint.opacity(0.45)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            if finish != .frosted {
                Canvas { context, size in
                    var specks = Path()
                    let count = finish == .fine ? 950 : 1750
                    for index in 0..<count {
                        let x = Double((index * 7919 + 13) % 2039) / 2039 * size.width
                        let y = Double((index * 1433 + 97) % 2089) / 2089 * size.height
                        let width = index.isMultiple(of: 5) ? 0.85 : 0.42
                        specks.addEllipse(in: CGRect(x: x, y: y, width: width, height: 0.65))
                    }
                    context.fill(specks, with: .color(theme.ink.opacity(finish == .fine ? 0.055 : 0.12)))
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .ignoresSafeArea()
    }
}

/// List display shadows reuse the same alpha-shape renderer; existing paper
/// and exported sticker styles keep their original default parameters.
struct StickerDisplayShadow {
    let color: Color
    let radius: CGFloat
    let offset: CGSize
}

struct PersonalCutout: View {
    let image: UIImage
    var whiteEdge = true
    var edge: StickerEdge? = nil
    var width: Double = 2
    var hasShadow = true
    var customTint: Color? = nil
    var backingTint: Color? = nil
    var raised = false
    var outlinePattern: JournalStrokePattern? = nil
    var outlineGap: Double = 0
    var outlineUnit: CGFloat = 1
    var material:JournalMaterial?=nil
    var materialUnit:CGFloat=1
    var displayShadow:StickerDisplayShadow?=nil
    var outerContourTint:Color?=nil
    @Environment(\.interactiveStickerOutlines) private var asynchronousOutlines
    private var style: StickerEdge { edge ?? (whiteEdge ? .white : .original) }
    private var tint: Color {
        if let customTint { return customTint }
        switch style {
        case .cream: return Color(red: 0.95, green: 0.89, blue: 0.78)
        case .ink: return Color(red: 0.36, green: 0.29, blue: 0.23)
        default: return Color.white
        }
    }
    var body: some View {
        GeometryReader { proxy in
            let inset = outlinePattern != nil ? 0 : (style == .original ? 0.0 : width+(outerContourTint == nil ? 0:0.5))
            let rect=StickerContourRequest.fittedRect(image:image,size:proxy.size,inset:inset)
            let fitted=rect.size
            ZStack {
                if let backingTint {
                    RoundedRectangle(cornerRadius: 4).fill(backingTint)
                        .frame(width: fitted.width + 2 * inset, height: fitted.height + 2 * inset)
                }
                if let pattern=outlinePattern {
                    if pattern != .none {
                        let stroke=max(0.1,width*outlineUnit)
                        let gap=max(0,outlineGap*outlineUnit)
                        let pad=gap+stroke+3
                        let expanded=CGSize(width:proxy.size.width+2*pad,height:proxy.size.height+2*pad)
                        if asynchronousOutlines {
                            InteractiveStickerOutline(request:.init(image:image,size:expanded,
                                fitted:rect.offsetBy(dx:pad,dy:pad),radius:gap+stroke/2,path:true),tint:tint,
                                stroke:StrokeStyle(lineWidth:stroke,lineCap:.round,lineJoin:.round,dash:pattern.dashArray(width:stroke)))
                                .position(x:proxy.size.width/2,y:proxy.size.height/2)
                        } else if let contour=StickerContourCache.shared.contour(image:image,size:expanded,fitted:rect.offsetBy(dx:pad,dy:pad),radius:gap+stroke/2) {
                            Path(contour).stroke(tint,style:StrokeStyle(lineWidth:stroke,lineCap:.round,lineJoin:.round,dash:pattern.dashArray(width:stroke)))
                                .frame(width:expanded.width,height:expanded.height)
                                .position(x:proxy.size.width/2,y:proxy.size.height/2)
                                .allowsHitTesting(false)
                        }
                    }
                } else if style == .card {
                    RoundedRectangle(cornerRadius: 4).fill(backingTint ?? .white)
                        .frame(width: fitted.width + 2 * inset, height: fitted.height + 2 * inset)
                } else if style != .original && asynchronousOutlines {
                    if let outerContourTint {
                        InteractiveStickerOutline(request:.init(image:image,size:proxy.size,fitted:rect,radius:inset,path:false),tint:outerContourTint)
                    }
                    InteractiveStickerOutline(request:.init(image:image,size:proxy.size,fitted:rect,radius:width,path:false),tint:tint)
                } else if style != .original {
                    // Use the padded, cached alpha dilation. Keep the previous
                    // ring renderer as a fallback if Core Image cannot render.
                    if let outerContourTint,let outer=StickerContourCache.shared.mask(image:image,size:proxy.size,fitted:rect,radius:inset) {
                        outerContourTint.mask {Image(uiImage:outer).resizable()}
                    }
                    if let mask = StickerContourCache.shared.mask(image: image, size: proxy.size, fitted: rect, radius: width) {
                        tint.mask { Image(uiImage: mask).resizable() }
                    } else {
                    tint.mask {
                        Canvas { context, _ in
                            let resolved = context.resolve(Image(uiImage: image))
                            context.draw(resolved, in: rect)
                            for ring in 1...max(1, Int(ceil(width))) {
                                let radius = min(width, Double(ring))
                                let count = max(12, Int(ceil(2 * Double.pi * radius * 2)))
                                for i in 0..<count {
                                    let angle = Double(i) / Double(count) * 2 * Double.pi
                                    context.draw(resolved, in: rect.offsetBy(dx: cos(angle) * radius, dy: sin(angle) * radius))
                                }
                            }
                        }
                    }
                    }
                }
                Image(uiImage: image).resizable().scaledToFit().frame(width: fitted.width, height: fitted.height)
                    .journalMaterial(material,unit:materialUnit)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .shadow(color: hasShadow ? (displayShadow?.color ?? .black.opacity(raised ? 0.23 : 0.15)) : .clear,
                radius: displayShadow?.radius ?? (raised ? 4 : 1),
                x: displayShadow?.offset.width ?? 0, y: displayShadow?.offset.height ?? (raised ? 4 : 2))
    }
}

struct InkTitle: View {
    let text: String
    let finish: PaperFinish

    private var typeface: Font {
        if UIFont(name: "Rockwell", size: 36) != nil {
            return .custom("Rockwell", size: 36, relativeTo: .largeTitle)
        }
        return .system(size: 36, weight: .semibold, design: .serif)
    }

    var body: some View {
        Text(text).font(typeface)
            .mask {
                if finish == .frosted { Rectangle() }
                else {
                    Canvas { context, size in
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
                        context.blendMode = .destinationOut
                        var specks = Path()
                        for index in 0..<(finish == .rough ? 220 : 105) {
                            let x = Double((index * 379 + 89) % 997) / 997 * size.width
                            let y = Double((index * 239 + 37) % 991) / 991 * size.height
                            specks.addEllipse(in: CGRect(x: x, y: y, width: 0.8, height: 0.7))
                        }
                        context.fill(specks, with: .color(.black.opacity(finish == .rough ? 0.55 : 0.35)))
                    }
                }
            }
    }
}
