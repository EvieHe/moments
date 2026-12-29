import Foundation
import SwiftUI
import Photos
import PhotosUI
import AVFoundation
import UniformTypeIdentifiers
import ImageIO
import CoreImage
import CoreVideo

/// Immutable asset identity shared by the permanent local library and page
/// snapshots. The paired movie is optional; the still is always authoritative
/// for export, accessibility and playback failure.
/// Page-local viewport; never changes library identity or source bytes.
struct PaperBackgroundFraming: Codable, Equatable {
    var zoom: Double = 1
    var x: Double = 0
    var y: Double = 0
    static let initial = Self()
    var valid: Bool { [zoom,x,y].allSatisfy(\.isFinite) && (1...4).contains(zoom) && (-1...1).contains(x) && (-1...1).contains(y) }
    func offset(in size: CGSize) -> CGSize {
        guard valid else {return .zero}
        return CGSize(width:x*(zoom-1)*size.width/2,height:y*(zoom-1)*size.height/2)
    }
    func adjusted(in size:CGSize,delta:CGSize,magnification:Double,anchor:UnitPoint = .center)->Self {
        guard valid,size.width.isFinite,size.height.isFinite,size.width>0,size.height>0,magnification.isFinite,magnification>0,delta.width.isFinite,delta.height.isFinite,anchor.x.isFinite,anchor.y.isFinite else{return self}
        let next=min(4,max(1,zoom*magnification))
        let old=offset(in:size)
        let ratio=next/zoom
        let dx=old.width*ratio+(0.5-anchor.x)*size.width*(ratio-1)+delta.width
        let dy=old.height*ratio+(0.5-anchor.y)*size.height*(ratio-1)+delta.height
        let mx=(next-1)*size.width/2,my=(next-1)*size.height/2
        let result=Self(zoom:next,x:mx>0 ? min(1,max(-1,dx/mx)):0,y:my>0 ? min(1,max(-1,dy/my)):0)
        return result.valid ? result:self
    }
}

struct PaperBackgroundAsset:Codable,Equatable,Hashable,Identifiable {
    static func validImage(_ data:Data)->Bool {
        guard (1...40_000_000).contains(data.count),
              let source=CGImageSourceCreateWithData(data as CFData,nil),
              CGImageSourceGetCount(source)==1,
              CGImageSourceGetStatus(source) == .statusComplete,
              let properties=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let width=(properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height=(properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              (1...8192).contains(width),(1...8192).contains(height),width<=32_000_000/height,
              CGImageSourceCreateThumbnailAtIndex(source,0,[
                kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceCreateThumbnailWithTransform:true,
                kCGImageSourceThumbnailMaxPixelSize:1600,
                kCGImageSourceShouldCacheImmediately:true
              ] as CFDictionary) != nil else{return false}
        return true
    }
    let still:String
    var movie:String?
    var id:String {still+":"+(movie ?? "")}
    var valid:Bool {
        WorkPackageCodec.validDigest(still) &&
        (movie.map{WorkPackageCodec.validDigest($0) && $0 != still} ?? true)
    }
    var keys:Set<String> {Set([still]+(movie.map{[$0]} ?? []))}

    /// Bounded ISO base-media framing; only invoked for manifest-declared
    /// movie keys. Actual picker imports also validate duration/video track.
    static func validMovie(_ data:Data)->Bool {
        guard (24...40_000_000).contains(data.count) else {return false}
        return data.withUnsafeBytes { (raw:UnsafeRawBufferPointer) in
            var offset=0,atoms=0,hasMedia=false,hasMovie=false
            while offset+8<=raw.count {
                atoms+=1;if atoms>4096 {return false}
                let size=UInt64(raw[offset..<offset+4].reduce(UInt32(0)){($0<<8)|UInt32($1)})
                let type=String(bytes:raw[offset+4..<offset+8],encoding:.ascii)
                var length=size,header=8
                if size==1 {
                    guard offset+16<=raw.count else {return false}
                    length=raw[offset+8..<offset+16].reduce(UInt64(0)){($0<<8)|UInt64($1)}
                    header=16
                } else if size==0 {length=UInt64(raw.count-offset)}
                guard length>=UInt64(header),length<=UInt64(raw.count-offset) else {return false}
                if type=="moov" {hasMovie=true}
                if type=="mdat" && length>UInt64(header) {hasMedia=true}
                offset+=Int(length)
            }
            return offset==raw.count && hasMovie && hasMedia
        }
    }
}

struct PickedPaperBackground {
    let still:Data
    let movie:Data?
    var cameraAspect:JournalCameraAspect?=nil
    var importMetadata:DailyPhotoMetadata?=nil

    init(still:Data,movie:Data?,cameraAspect:JournalCameraAspect?=nil,importMetadata:DailyPhotoMetadata?=nil) {
        self.still=still;self.movie=movie;self.cameraAspect=cameraAspect;self.importMetadata=importMetadata
    }

    // Derived only from these immutable bytes; the UI prepares it off-main.
    private(set) var importGeometry:ImportGeometry?=nil

    struct ImportGeometry {
        let aspect:Double
        let stillKey:String
        let movieKey:String?
    }

    func preparingImportGeometry() throws -> Self {
        if importGeometry != nil {return self}
        guard (1...40_000_000).contains(still.count),
              movie.map(PaperBackgroundAsset.validMovie) ?? true,
              let image=JournalImportPreview.thumbnail(still,maxPixel:512),
              image.height>0 else {throw PersonalStorageError.invalid}
        var result=self
        result.importGeometry=ImportGeometry(aspect:Double(image.width)/Double(image.height),
            stillKey:PersonalStore.digest(still),movieKey:movie.map(PersonalStore.digest))
        return result
    }
}

enum PaperBackgroundImportKind: Equatable {
    case automatic, photo, live

    var title: String {
        switch self {
        case .automatic: return "Import background"
        case .photo: return "Import photo background"
        case .live: return "Import Live Photo background"
        }
    }

    var pickerFilter: PHPickerFilter {
        switch self {
        case .automatic: return .any(of:[.images,.livePhotos])
        case .photo: return .images
        case .live: return .livePhotos
        }
    }
}

struct PaperBackgroundImportRequest: Identifiable, Equatable {
    let id = UUID()
    let day: String
    let kind: PaperBackgroundImportKind
}

// A structured task group waits for its slowest child even after cancel.
// Provider callbacks may never finish. Resolve the UI operation exactly
// once, cancel the losing task, and ignore late results without saving.
@MainActor
enum JournalImportDeadline {
    enum Failure: LocalizedError {
        case timedOut
        var errorDescription: String? {
            NSLocalizedString("Media loading timed out. Please retry.", comment: "")
        }
    }
    @MainActor private final class Gate<Value: Sendable> {
        var continuation: CheckedContinuation<Value, Error>?
        var operation: Task<Void, Never>?
        var timer: Task<Void, Never>?
        func finish(_ result: Result<Value, Error>) {
            guard let continuation else { return }
            self.continuation=nil
            operation?.cancel();operation=nil
            timer?.cancel();timer=nil
            continuation.resume(with:result)
        }
    }
    static func run<Value: Sendable>(seconds: Double = 90,
                     _ operation: @escaping @MainActor () async throws -> Value) async throws -> Value {
        let gate=Gate<Value>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                gate.continuation=continuation
                guard !Task.isCancelled else {gate.finish(.failure(CancellationError()));return}
                gate.operation=Task { @MainActor in
                    do {gate.finish(.success(try await operation()))}
                    catch {gate.finish(.failure(error))}
                }
                gate.timer=Task { @MainActor in
                    do {try await Task.sleep(for:.seconds(seconds))}
                    catch {return}
                    gate.finish(.failure(Failure.timedOut))
                }
            }
        } onCancel: {
            Task { @MainActor in gate.finish(.failure(CancellationError())) }
        }
    }
}

@MainActor
enum PaperBackgroundLoader {
    static func load(_ provider:NSItemProvider, kind:PaperBackgroundImportKind = .automatic) async throws -> PickedPaperBackground {
        try await JournalImportDeadline.run {try await loadUnbounded(provider,kind:kind)}
    }
    private static func loadUnbounded(_ provider:NSItemProvider,kind:PaperBackgroundImportKind) async throws -> PickedPaperBackground {
        try Task.checkCancellation()
        if kind != .photo, provider.canLoadObject(ofClass:PHLivePhoto.self) {
            let live:PHLivePhoto=try await withCheckedThrowingContinuation { continuation in
                provider.loadObject(ofClass:PHLivePhoto.self) { item,error in
                    if let live=item as? PHLivePhoto {continuation.resume(returning:live)}
                    else {continuation.resume(throwing:error ?? PersonalStorageError.invalid)}
                }
            }
            try Task.checkCancellation()
            return try await loadLive(live)
        }
        guard kind != .live else {throw PersonalStorageError.invalid}
        let type=provider.registeredTypeIdentifiers.first(where:{UTType($0)?.conforms(to:.image)==true}) ?? UTType.image.identifier
        return try await loadStill(provider,type:type)
    }

    private static func loadLive(_ live:PHLivePhoto) async throws -> PickedPaperBackground {
            let resources=PHAssetResource.assetResources(for:live)
            guard let photo=resources.first(where:{$0.type == .photo || $0.type == .fullSizePhoto}),
                  let movie=resources.first(where:{$0.type == .pairedVideo || $0.type == .fullSizePairedVideo}) else {throw PersonalStorageError.invalid}
            let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:false)
            defer {try? FileManager.default.removeItem(at:directory)}
            let photoURL=directory.appendingPathComponent("still")
            let movieURL=directory.appendingPathComponent("motion.mov")
            try await write(photo,to:photoURL)
            try Task.checkCancellation()
            try await write(movie,to:movieURL)
            try Task.checkCancellation()
            let (still,motion,validStill,validMotion)=try await Task.detached(priority:.userInitiated) {
                let still=try Self.bounded(photoURL),motion=try Self.bounded(movieURL)
                return (still,motion,PaperBackgroundAsset.validImage(still),PaperBackgroundAsset.validMovie(motion))
            }.value
            let asset=AVURLAsset(url:movieURL)
            let duration=try await asset.load(.duration).seconds
            let tracks=try await asset.loadTracks(withMediaType:.video)
            guard duration.isFinite,duration>0,duration<=10,!tracks.isEmpty,validStill,validMotion else {throw PersonalStorageError.invalid}
            return PickedPaperBackground(still:still,movie:motion)
    }

    /// Only called for a PhotoKit asset selected from the authorized sweep
    /// grid. Never request read permission here; native PHPicker remains the
    /// path for limited, denied and not-determined authorization.
    static func loadSweepAsset(_ identifier:String,photosOnly:Bool,mixed:Bool) async throws -> PickedPaperBackground {
        try await JournalImportDeadline.run {
            guard PHPhotoLibrary.authorizationStatus(for:.readWrite) == .authorized,
                  let asset=PHAsset.fetchAssets(withLocalIdentifiers:[identifier],options:nil).firstObject else{throw PersonalStorageError.unavailable}
            try Task.checkCancellation()
            if !photosOnly,asset.mediaSubtypes.contains(.photoLive) {
                let options=PHLivePhotoRequestOptions()
                options.isNetworkAccessAllowed=true;options.deliveryMode = .highQualityFormat;options.version = .current
                let live:PHLivePhoto=try await withCheckedThrowingContinuation { continuation in
                    PHImageManager.default().requestLivePhoto(for:asset,targetSize:PHImageManagerMaximumSize,contentMode:.default,options:options) {photo,info in
                        if (info?[PHImageResultIsDegradedKey] as? Bool)==true {return}
                        if let photo {continuation.resume(returning:photo)}
                        else {continuation.resume(throwing:(info?[PHImageErrorKey] as? Error) ?? PersonalStorageError.invalid)}
                    }
                }
                try Task.checkCancellation()
                return try await loadLive(live)
            }
            guard photosOnly || mixed else{throw PersonalStorageError.invalid}
            if asset.mediaType == .video,!photosOnly {
                let resources=PHAssetResource.assetResources(for:asset)
                guard let resource=resources.first(where:{$0.type == .fullSizeVideo}) ?? resources.first(where:{$0.type == .video}) else{throw PersonalStorageError.invalid}
                let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
                try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:false)
                defer {try? FileManager.default.removeItem(at:directory)}
                let file=directory.appendingPathComponent("video.mov")
                try await write(resource,to:file)
                try Task.checkCancellation()
                let length=try file.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
                guard (24...40_000_000).contains(length) else{throw PersonalStorageError.invalid}
                return try await loadVideoURL(file)
            }
            guard asset.mediaType == .image else{throw PersonalStorageError.invalid}
            let options=PHImageRequestOptions()
            options.isNetworkAccessAllowed=true;options.deliveryMode = .highQualityFormat;options.version = .current
            let bytes:Data=try await withCheckedThrowingContinuation {continuation in
                PHImageManager.default().requestImageDataAndOrientation(for:asset,options:options) {data,_,_,info in
                    if (info?[PHImageResultIsDegradedKey] as? Bool)==true {return}
                    if let data {continuation.resume(returning:data)}
                    else {continuation.resume(throwing:(info?[PHImageErrorKey] as? Error) ?? PersonalStorageError.invalid)}
                }
            }
            try Task.checkCancellation()
            return try await validatedStill(bytes)
        }
    }
    private static func loadStill(_ provider:NSItemProvider,type:String,allowFileRetry:Bool=false) async throws -> PickedPaperBackground {
        try Task.checkCancellation()
        do {
            let bytes:Data=try await withCheckedThrowingContinuation { continuation in
                provider.loadDataRepresentation(forTypeIdentifier:type) { data,error in
                    if let data,!data.isEmpty {continuation.resume(returning:data)}
                    else {continuation.resume(throwing:error ?? PersonalStorageError.invalid)}
                }
            }
            return try await validatedStill(bytes)
        } catch {
            try Task.checkCancellation()
            guard allowFileRetry else {throw error}
            let originalError=error
            // The Photos file URL expires as soon as its callback returns.
            // Read the same representation under the original deadline. Do
            // not request permissions, transcode, or turn Live media into stills.
            let bytes:Data=try await withCheckedThrowingContinuation { continuation in
                provider.loadFileRepresentation(forTypeIdentifier:type) { url,_ in
                    guard let url else {continuation.resume(throwing:originalError);return}
                    do {continuation.resume(returning:try Self.bounded(url))}
                    catch {continuation.resume(throwing:error)}
                }
            }
            return try await validatedStill(bytes)
        }
    }
    private static func validatedStill(_ still:Data) async throws -> PickedPaperBackground {
        try Task.checkCancellation()
        guard still.count<=40_000_000 else{throw PersonalStorageError.invalid}
        let valid=await Task.detached(priority:.userInitiated){PaperBackgroundAsset.validImage(still)}.value
        try Task.checkCancellation()
        guard valid else{throw PersonalStorageError.invalid}
        return PickedPaperBackground(still:still,movie:nil)
    }
    static func loadForeground(_ provider:NSItemProvider,mixed:Bool,creation:Bool=false) async throws -> PickedPaperBackground {
        try await JournalImportDeadline.run {try await loadForegroundUnbounded(provider,mixed:mixed,creation:creation)}
    }
    private static func loadForegroundUnbounded(_ provider:NSItemProvider,mixed:Bool,creation:Bool) async throws -> PickedPaperBackground {
        try Task.checkCancellation()
        if !mixed {return try await loadUnbounded(provider,kind:.live)}
        if provider.canLoadObject(ofClass:PHLivePhoto.self) {return try await loadUnbounded(provider,kind:.live)}
        if provider.hasItemConformingToTypeIdentifier(UTType.livePhoto.identifier) {throw PersonalStorageError.invalid}
        if let type=provider.registeredTypeIdentifiers.first(where:{UTType($0)?.conforms(to:.movie)==true}) {
            return try await loadVideo(provider,type:type)
        }
        // A picker can offer more than one representation of the same
        // still. A failed first representation must not drop a selected
        // source. Keep the same deadline, order, validation and provider.
        // Motion sources have already returned above.
        if creation {
            let types=provider.registeredTypeIdentifiers.filter{UTType($0)?.conforms(to:.image)==true}
            if let first=types.first {
                do {return try await loadStill(provider,type:first,allowFileRetry:true)}
                catch {
                    try Task.checkCancellation()
                    // A JPEG fallback would flatten a transparent source.
                    let allowed=first==UTType.jpeg.identifier
                        ? [UTType.png.identifier,UTType.heic.identifier]:[UTType.png.identifier]
                    guard [UTType.jpeg.identifier,UTType.heic.identifier,UTType.image.identifier].contains(first),
                          let alternate=allowed.first(where:{types.dropFirst().contains($0)})
                    else {throw error}
                    return try await loadStill(provider,type:alternate,allowFileRetry:true)
                }
            }
        }
        return try await loadUnbounded(provider,kind:.photo)
    }

    private static func loadVideo(_ provider:NSItemProvider,type:String) async throws -> PickedPaperBackground {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:false)
        defer {try? FileManager.default.removeItem(at:directory)}
        let url:URL=try await withCheckedThrowingContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier:type) { temporary,error in
                guard let temporary else{continuation.resume(throwing:error ?? PersonalStorageError.invalid);return}
                do {
                    let size=try temporary.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
                    guard (24...40_000_000).contains(size) else{throw PersonalStorageError.invalid}
                    let ext=temporary.pathExtension
                    let target=directory.appendingPathComponent("original").appendingPathExtension(ext.isEmpty ? "mov":ext)
                    try FileManager.default.copyItem(at:temporary,to:target)
                    continuation.resume(returning:target)
                } catch {continuation.resume(throwing:error)}
            }
        }
        try Task.checkCancellation()
        return try await loadVideoURL(url)
    }

    private static func loadVideoURL(_ url:URL) async throws -> PickedPaperBackground {
        try Task.checkCancellation()
        let asset=AVURLAsset(url:url)
        let duration=try await asset.load(.duration).seconds
        let tracks=try await asset.loadTracks(withMediaType:.video)
        guard duration.isFinite,duration>0,!tracks.isEmpty else{throw PersonalStorageError.invalid}
        let generator=AVAssetImageGenerator(asset:asset)
        generator.appliesPreferredTrackTransform=true
        generator.maximumSize=CGSize(width:1600,height:1600)
        let frame=try await generator.image(at:.zero)
        guard let still=UIImage(cgImage:frame.image).jpegData(compressionQuality:0.92) else{throw PersonalStorageError.invalid}
        let movie=try await Task.detached(priority:.userInitiated){try Self.bounded(url)}.value
        guard PaperBackgroundAsset.validMovie(movie),PaperBackgroundAsset.validImage(still) else{throw PersonalStorageError.invalid}
        return PickedPaperBackground(still:still,movie:movie)
    }

    nonisolated private static func bounded(_ url:URL)throws->Data {
        let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
        guard (1...40_000_000).contains(size) else {throw PersonalStorageError.invalid}
        return try Data(contentsOf:url,options:.mappedIfSafe)
    }
    private static func write(_ resource:PHAssetResource,to url:URL) async throws {
        let options=PHAssetResourceRequestOptions();options.isNetworkAccessAllowed=true
        try await withCheckedThrowingContinuation { (continuation:CheckedContinuation<Void,Error>) in
            PHAssetResourceManager.default().writeData(for:resource,toFile:url,options:options) { error in
                if let error {continuation.resume(throwing:error)} else {continuation.resume(returning:())}
            }
        }
    }
}

struct PaperBackgroundPicker:UIViewControllerRepresentable {
    var kind:PaperBackgroundImportKind = .automatic
    let result:(NSItemProvider?)->Void
    func makeUIViewController(context:Context)->PHPickerViewController {
        var config=PHPickerConfiguration(photoLibrary:.shared())
        config.filter = kind.pickerFilter;config.selectionLimit=1
        config.preferredAssetRepresentationMode = .current
        let picker=PHPickerViewController(configuration:config);picker.delegate=context.coordinator
        return picker
    }
    func updateUIViewController(_ controller:PHPickerViewController,context:Context) {}
    func makeCoordinator()->Coordinator {Coordinator(result)}
    final class Coordinator:NSObject,PHPickerViewControllerDelegate {
        let result:(NSItemProvider?)->Void
        init(_ result:@escaping(NSItemProvider?)->Void){self.result=result}
        func picker(_ picker:PHPickerViewController,didFinishPicking results:[PHPickerResult]) {
            result(results.first?.itemProvider)
        }
    }
}

/// Shared physical-touch ownership for both a new background preview and
/// an existing paper. A second finger discards the tentative single-finger
/// pan, and lifting one finger never restarts that pan.
@MainActor
struct PaperBackgroundFramingInput:View {
    let size:CGSize
    let base:PaperBackgroundFraming
    let preview:(PaperBackgroundFraming?)->Void
    let commit:(PaperBackgroundFraming)->Void

    private struct Pair {
        let base:PaperBackgroundFraming
        let size:CGSize
        let anchor:UnitPoint
    }
    @State private var gate=InteractionTouchGate()
    @State private var singleBase:PaperBackgroundFraming?
    @State private var pair:Pair?
    @GestureState private var dragging=false

    var body:some View {
        Color.clear.contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:3)
                .updating($dragging){_,state,_ in state=true}
                .onChanged{value in
                    guard !gate.blocked,let start=singleBase,start==base else{return}
                    preview(start.adjusted(in:size,delta:value.translation,magnification:1))
                }
                .onEnded{value in
                    guard !gate.blocked,let start=singleBase,start==base else{return}
                    singleBase=nil
                    let result=start.adjusted(in:size,delta:value.translation,magnification:1)
                    preview(nil)
                    if result != start {commit(result)}
                })
            .background {
                InteractionTouchProbe(gate:gate,pairStartsInBounds:true,first:{
                    singleBase=base;pair=nil;preview(nil)
                },begin:{center in
                    singleBase=nil
                    guard size.width>0,size.height>0 else{return}
                    let anchor=UnitPoint(x:min(1,max(0,center.x/size.width)),
                                         y:min(1,max(0,center.y/size.height)))
                    pair=Pair(base:base,size:size,anchor:anchor)
                    preview(base)
                },changed:{scale,delta in
                    guard let session=pair,session.base==base,session.size==size else{return}
                    preview(session.base.adjusted(in:session.size,delta:delta,
                        magnification:Double(scale),anchor:session.anchor))
                },ended:{scale,delta,cancelled in
                    let session=pair
                    pair=nil;singleBase=nil;preview(nil)
                    guard !cancelled,let session,session.base==base,session.size==size else{return}
                    let result=session.base.adjusted(in:session.size,delta:delta,
                        magnification:Double(scale),anchor:session.anchor)
                    if result != session.base {commit(result)}
                })
            }
            .onChange(of:dragging){_,active in
                if !active && pair==nil {preview(nil)}
            }
            .onChange(of:base){_,_ in singleBase=nil;pair=nil;preview(nil)}
            .onChange(of:size){_,_ in singleBase=nil;pair=nil;preview(nil)}
            .onDisappear{singleBase=nil;pair=nil;preview(nil)}
    }
}

/// Selection and framing share the same sheet. Neither the media nor the page
/// is changed while the picker, loading state, or framing preview is open.
@MainActor
struct PaperBackgroundImportFlow: View {
    let kind: PaperBackgroundImportKind
    let aspect: CGFloat
    let save: (PickedPaperBackground, PaperBackgroundFraming) throws -> Void
    let close: () -> Void

    private enum Phase {
        case picker
        case loading(NSItemProvider)
        case preview(PickedPaperBackground, UIImage)
        case failure
    }
    @State private var phase: Phase = .picker
    @State private var framing = PaperBackgroundFraming.initial
    @State private var transientFraming: PaperBackgroundFraming? = nil
    @State private var saveFailed = false
    @State private var camera = false
    @State private var requestingCamera = false
    @State private var cameraError: String?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        content
            .fullScreenCover(isPresented:$camera) {
                JournalCaptureCamera(allowLive:kind != .photo,onGallery:{camera=false},onCancel:{camera=false},onPhoto:useCapture)
            }
            .alert(studioText("相机不可用","Camera unavailable"),isPresented:Binding(
                get:{cameraError != nil},set:{if !$0 {cameraError=nil}})) {
                    Button(MomentL10n.text("OK")){cameraError=nil}
                } message:{Text(cameraError ?? "")}
    }

    @ViewBuilder private var content:some View {
        switch phase {
        case .picker:
            VStack(spacing:0) {
                HStack {
                    Text(MomentL10n.text(kind.title)).font(.headline)
                    Spacer(minLength:8)
                    Button(action:requestCamera) {
                        Image(systemName:"camera").frame(width:44,height:44)
                    }.disabled(requestingCamera)
                        .accessibilityLabel(MomentL10n.text("Camera"))
                        .accessibilityIdentifier("paper-background-camera")
                }.padding(.horizontal,16)
                PaperBackgroundPicker(kind:kind) { provider in
                    if let provider { phase = .loading(provider) }
                    else { close() }
                }
            }
        case .loading(let provider):
            NavigationStack {
                ProgressView(MomentL10n.text("Importing background…"))
                    .navigationTitle(MomentL10n.text(kind.title))
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: close) }
                    }
                    .accessibilityIdentifier("paper-background-import-loading")
            }
                .task {
                    do {
                        let picked = try await PaperBackgroundLoader.load(provider,kind:kind)
                        try Task.checkCancellation()
                        guard let preview = PersonalStore.previewImage(picked.still) else {
                            phase = .failure
                            return
                        }
                        phase = .preview(picked, preview)
                    } catch {
                        if !Task.isCancelled { phase = .failure }
                    }
                }
        case .failure:
            NavigationStack {
                ContentUnavailableView {
                    Label("Could not import background", systemImage: "photo.badge.exclamationmark")
                } actions: {
                    Button("Choose another photo") { phase = .picker }
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: close) }
                }
            }
        case .preview(let picked, let image):
            NavigationStack {
                VStack(spacing: 16) {
                    preview(image)
                        .aspectRatio(aspect, contentMode: .fit)
                    Text("Drag to move. Pinch to zoom.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Reset framing") { transientFraming=nil;framing = .initial;saveFailed=false }
                    if saveFailed {
                        Text("Could not save background").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(20)
                .navigationTitle("Frame background")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: close) }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            do { try save(picked, framing); close() }
                            catch { saveFailed = true }
                        }.accessibilityIdentifier("save-imported-background")
                            .disabled(transientFraming != nil)
                    }
                }
            }
        }
    }

    private func requestCamera() {
        guard !requestingCamera,!camera else{return}
        guard AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.back) != nil else {
            cameraError=MomentL10n.text("Camera unavailable. Choose a photo from your library.")
            return
        }
        requestingCamera=true
        Task { @MainActor in
            let allowed=await AVCaptureDevice.requestAccess(for:.video)
            requestingCamera=false
            guard scenePhase == .active,case .picker=phase else{return}
            if allowed {camera=true}
            else {cameraError=MomentL10n.text("Camera access is off. Choose a photo instead.")}
        }
    }

    private func useCapture(_ shot:JournalCameraResult) {
        camera=false
        guard kind != .live || shot.movie != nil else {
            cameraError=studioText("请开启实况照片来拍摄动态背景。","Turn on Live Photo to capture a moving background.")
            return
        }
        guard let image=PersonalStore.previewImage(shot.still) else{phase = .failure;return}
        framing = .initial;transientFraming=nil;saveFailed=false
        phase = .preview(PickedPaperBackground(still:shot.still,movie:shot.movie),image)
    }

    private func preview(_ image: UIImage) -> some View {
        GeometryReader { geo in
            let current = transientFraming ?? framing
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: geo.size.width, height: geo.size.height).clipped()
                .scaleEffect(current.zoom).offset(current.offset(in: geo.size))
                .frame(width: geo.size.width, height: geo.size.height).clipped()
                .overlay {
                    PaperBackgroundFramingInput(size:geo.size,base:framing,
                        preview:{transientFraming=$0},commit:{framing=$0;saveFailed=false})
                }
                .accessibilityIdentifier("background-framing-preview")
        }
    }
}

/// Foreground imports have their own ordered multi-select contract. Background
/// selection remains single and uses the same immutable media loader.
struct LiveForegroundPicker:UIViewControllerRepresentable {
    var limit=12
    var mixed=false
    let result:([NSItemProvider])->Void
    func makeUIViewController(context:Context)->PHPickerViewController {
        var config=PHPickerConfiguration(photoLibrary:.shared())
        config.filter = mixed ? .any(of:[.images,.livePhotos,.videos]):.livePhotos
        config.selectionLimit=min(12,max(1,limit))
        config.selection = .default
        config.preferredAssetRepresentationMode = .current
        let picker=PHPickerViewController(configuration:config)
        picker.delegate=context.coordinator
        return picker
    }
    func updateUIViewController(_ controller:PHPickerViewController,context:Context) {}
    func makeCoordinator()->Coordinator {Coordinator(limit,result)}
    final class Coordinator:NSObject,PHPickerViewControllerDelegate {
        let limit:Int
        let result:([NSItemProvider])->Void
        init(_ limit:Int,_ result:@escaping([NSItemProvider])->Void){self.limit=limit;self.result=result}
        func picker(_ picker:PHPickerViewController,didFinishPicking results:[PHPickerResult]) {
            result(results.map(\.itemProvider))
        }
    }
}

/// The still stays underneath the video, including during initial buffering
/// and errors. An independent, muted looping player exists only while the
/// host is visible/active; export never constructs a player.
@MainActor
struct PaperBackgroundSurface:View {
    let asset:PaperBackgroundAsset
    var store:PersonalStore?
    var image:UIImage?
    var play=false
    var framing:PaperBackgroundFraming = .initial
    var nativePlaybackAllowed=false
    @State private var failedNativeURL:URL?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.displayScale) private var displayScale
    @Environment(\.notebookPlaybackScope) private var notebookPlayback
    var body:some View {
        GeometryReader { geo in
            let size=geo.size
            let zoom=framing.valid ? framing.zoom:1
            let maxPixel=PaperRasterMovieGeometry.previewMaxPixel(width:size.width*zoom,height:size.height*zoom,displayScale:displayScale)
            ZStack {
                if let image {
                    still(image,in:size)
                } else if let store {
                    JournalThumbnail(store:store,key:asset.still,tier:.detail,showProgress:false) { image in
                        still(image,in:size)
                    }
                }
                if (play || notebookPlayback != nil),scenePhase == .active,!reduced,let movie=asset.movie,
                   let url=store?.paperMovieURL(movie) {
                    // Native video is explicitly admitted only by a known
                    // uncomposited surface. Graded/masked/flight/reader
                    // surfaces keep real SwiftUI pixels and continuity.
                    if nativePlaybackAllowed,play,notebookPlayback==nil,failedNativeURL != url {
                        JournalNativeMovie(url:url,failed:{failedNativeURL=url})
                            .frame(width:size.width,height:size.height).clipped().id(movie)
                    } else {
                        PaperRasterMovie(url:url,maxPixel:maxPixel,playing:play)
                            .frame(width:size.width,height:size.height).clipped().id(movie)
                    }
                }
            }
            .frame(width:size.width,height:size.height)
            .scaleEffect(zoom)
            .offset(framing.offset(in:size))
            .frame(width:size.width,height:size.height).clipped()
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func still(_ image:UIImage,in size:CGSize)->some View {
        Image(uiImage:image).resizable().scaledToFill()
            .frame(width:size.width,height:size.height).clipped()
    }
}

// SwiftUI-owned pixels allow page grading without filtering a UIKit video layer.
@MainActor
struct PaperRasterMovie:View {
    let url:URL
    var maxPixel:Int = 720
    var playing=true
    // Let paired photo layouts reuse one decoder and one frame clock.
    var frameContent:((UIImage?) -> AnyView)? = nil
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var frame:UIImage?
    @State private var frameURL:URL?
    @State private var session:UUID?
    // The sample rate is not a decoder identity. Changing the number of
    // visible clips must not reopen the asset or seek the player.
    private final class Cadence { var fps=24;var maxPixel=720 }
    @State private var cadence=Cadence()
    @Environment(\.journalMotionLoad) private var motionLoad
    @Environment(\.notebookPlaybackScope) private var notebookPlayback
    private func continuityKey(_ url:URL)->String? {notebookPlayback?.key("movie|"+url.absoluteString)}
    private struct Playback:Equatable {
        let url:URL
        let active:Bool
    }
    var body:some View {
        // A zoom changes the display geometry on every frame, not the clip
        // identity. Keep a stable decoder resolution throughout a notebook
        // session to avoid reopening the video on every animation sample.
        let playback=Playback(url:url,active:playing && scenePhase == .active && !reduced)
        let renderPixels=notebookPlayback == nil ? maxPixel:960
        let fps=JournalPlaybackBudget.sampleRate(activeCount:motionLoad,preferred:24)
        let retained=continuityKey(url).flatMap { notebookPlayback?.continuity.lastFrame($0)?.image }
        Group {
            let visible = playback.active || (notebookPlayback != nil && scenePhase == .active && !reduced)
            let current = visible ? ((frameURL == url ? frame:nil) ?? retained) : nil
            if let frameContent { frameContent(current) }
            else if let current { Image(uiImage:current).resizable().scaledToFill() }
            else { Color.clear }
        }
        .onChange(of:fps,initial:true) {_,value in cadence.fps=value}
        .onChange(of:renderPixels,initial:true){_,value in cadence.maxPixel=value}
        .task(id:playback) { cadence.fps=fps;cadence.maxPixel=renderPixels;await display(playback) }
        .allowsHitTesting(false)
    }

    static func releaseRenderCaches() async {await PaperRasterFrameRenderer.shared.releaseCaches()}

    private func display(_ playback:Playback) async {
        let token=UUID()
        session=token
        let scope=notebookPlayback
        let sharedKey=continuityKey(playback.url)
        if frameURL != playback.url {frame=nil;frameURL=playback.url}
        if let scope,let sharedKey,let cached=scope.continuity.lastFrame(sharedKey) {frame=cached.image}
        defer {
            if session==token {session=nil;frame=nil;frameURL=nil}
        }
        guard playback.active else{return}
        let span=JournalTrace.begin("LivePaperPlayback")
        defer {JournalTrace.end(span)}
        let temp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".mov")
        defer {try? FileManager.default.removeItem(at:temp)}
        do {
            try FileManager.default.linkItem(at:playback.url,to:temp)
            let asset=AVURLAsset(url:temp)
            let duration=try await asset.load(.duration).seconds
            guard duration.isFinite,duration>0,
                  let track=try await asset.loadTracks(withMediaType:.video).first else{return}
            let transform=try await track.load(.preferredTransform)
            try Task.checkCancellation()
            let output=AVPlayerItemVideoOutput(pixelBufferAttributes:[
                kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA
            ])
            let item=AVPlayerItem(asset:asset)
            item.add(output)
            let player=AVPlayer(playerItem:item)
            player.isMuted=true
            player.actionAtItemEnd = .pause
            let loop=Task { @MainActor in
                for await _ in NotificationCenter.default.notifications(named:.AVPlayerItemDidPlayToEndTime,object:item) {
                    guard !Task.isCancelled else{return}
                    let reachedStart=await player.seek(to:.zero)
                    guard reachedStart,!Task.isCancelled else{return}
                    player.play()
                }
            }
            defer {loop.cancel();player.pause();item.remove(output);player.replaceCurrentItem(with:nil)}
            if let scope,let sharedKey {
                let phase=scope.continuity.elapsed(sharedKey).truncatingRemainder(dividingBy:duration)
                if phase>0.025 {
                    _=await player.seek(to:CMTime(seconds:phase,preferredTimescale:600),toleranceBefore:.zero,toleranceAfter:.zero)
                    try Task.checkCancellation()
                }
            }
            player.play()
            let clock=ContinuousClock()
            while !Task.isCancelled,session==token,item.status != .failed {
                let tick=Duration.nanoseconds(Int64(1_000_000_000/max(1,cadence.fps)))
                let deadline=clock.now+tick
                // Pull only newly available frames from the sequential decoder,
                // instead of seeking and decoding independently at each tick.
                let time=output.itemTime(forHostTime:ProcessInfo.processInfo.systemUptime)
                if time.isValid, output.hasNewPixelBuffer(forItemTime:time),
                   let pixels=output.copyPixelBuffer(forItemTime:time,itemTimeForDisplay:nil),
                   let image=await PaperRasterFrameRenderer.shared.render(.init(buffer:pixels),transform:transform,maxPixel:cadence.maxPixel,
                        expires:clock.now+max(.milliseconds(120),tick*2)) {
                    try Task.checkCancellation()
                    if session==token {
                        if frame==nil {JournalTrace.event("LivePaperFirstFrame")}
                        let rendered=UIImage(cgImage:image)
                        frame=rendered;frameURL=playback.url
                        if let scope,let sharedKey {scope.continuity.remember(rendered,frame:playback.url.absoluteString,for:sharedKey)}
                    }
                }
                // Conversion time is part of the frame interval; don't add a
                // second full sleep after rendering, or queue missed frames.
                let next=max(deadline,clock.now + tick/2)
                try await clock.sleep(until:next)
            }
        } catch {
            // The still beneath the movie remains in place if decoding fails.
        }
    }
}

// The output owns freshly decoded buffers. Retain each read-only buffer until
// one off-main Core Image conversion completes; never mutate or queue frames.
private struct PaperVideoBuffer:@unchecked Sendable {
    let buffer:CVPixelBuffer
}

enum PaperRasterMovieGeometry {
    /// AVFoundation's track matrix is in top-left video coordinates. Core
    /// Image uses a bottom-left origin: conjugate by the Y reflection.
    /// The renderer normalizes the resulting extent, including translation.
    static func coreImageTrackTransform(_ transform:CGAffineTransform)->CGAffineTransform {
        CGAffineTransform(a:transform.a,b:-transform.b,c:-transform.c,d:transform.d,
                          tx:transform.tx,ty:-transform.ty)
    }

    // Quantized display-sized conversion budgets avoid restarting a movie on
    // every small zoom/layout change. Playback remains enabled for every item.
    static func previewMaxPixel(width:CGFloat,height:CGFloat,displayScale:CGFloat)->Int {
        let edge=max(width,height)*displayScale
        guard edge.isFinite,edge>0 else{return 360}
        return [240,360,540,720].first{CGFloat($0)>=edge} ?? 720
    }
    static func scale(for extent:CGRect,maxPixel:Int=720)->CGFloat? {
        let edge=max(extent.width,extent.height)
        guard extent.width>0,extent.height>0,edge.isFinite,(240...960).contains(maxPixel) else{return nil}
        return min(1,CGFloat(maxPixel)/edge)
    }
}

private actor PaperRasterFrameRenderer {
    static let shared=PaperRasterFrameRenderer()
    private let context=CIContext(options:[.cacheIntermediates:false])

    func releaseCaches(){context.clearCaches()}
    func render(_ pixels:PaperVideoBuffer,transform:CGAffineTransform,maxPixel:Int,expires:ContinuousClock.Instant)->CGImage? {
        // At most one outstanding request per player. Skip an expired
        // queued frame instead of spending GPU/CPU on obsolete pixels.
        guard !Task.isCancelled,ContinuousClock().now<=expires else{return nil}
        let oriented=CIImage(cvPixelBuffer:pixels.buffer)
            .transformed(by:PaperRasterMovieGeometry.coreImageTrackTransform(transform))
        guard let factor=PaperRasterMovieGeometry.scale(for:oriented.extent,maxPixel:maxPixel) else{return nil}
        let normalized=oriented
            .transformed(by:CGAffineTransform(translationX:-oriented.extent.minX,y:-oriented.extent.minY))
            .transformed(by:CGAffineTransform(scaleX:factor,y:factor))
        return context.createCGImage(normalized,from:normalized.extent.integral)
    }
}
