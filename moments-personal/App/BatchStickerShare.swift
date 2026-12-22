import SwiftUI
import UIKit
import Photos
import ImageIO
import UniformTypeIdentifiers

struct BatchStickerShareRequest:Identifiable {
    let id=UUID()
    let keys:[String]
}

enum BatchStickerImageFormat:String,CaseIterable,Identifiable {
    case current="Current appearance"
    case original="PNG"
    case outline="Outlined"
    var id:String { rawValue }
}

@MainActor
enum BatchStickerImageExport {
    nonisolated static let maxItems=100
    static let maxBytes=200*1024*1024

    /// Only selected sticker bytes, never source photos or page manifests.
    static func make(_ selection:WorkSelection,format:BatchStickerImageFormat,
                     root:URL,downsampleLarge:Bool=false,progress:(Double)->Void = {_ in}) async throws ->JournalSharedFile {
        let records=selection.manifest.stickers
        guard selection.manifest.pages.isEmpty,(1...maxItems).contains(records.count),
              Set(records.map(\.id)).count==records.count else { throw PersonalStorageError.invalid }
        let folder=root.appendingPathComponent("MomentsExport-"+UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
        var urls:[URL]=[],total=0,complete=false
        defer { if !complete { try? FileManager.default.removeItem(at:folder) } }
        for (index,record) in records.enumerated() {
            try Task.checkCancellation()
            try autoreleasepool {
                guard WorkPackageCodec.validDigest(record.asset) else { throw PersonalStorageError.invalid }
                let path=selection.mediaDirectory.appendingPathComponent(record.asset)
                let attrs=try path.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
                guard let size=attrs.fileSize,(1...WorkPackageCodec.maxAsset).contains(size),
                      attrs.isRegularFile==true,attrs.isSymbolicLink != true else { throw PersonalStorageError.invalid }
                let bytes=try Data(contentsOf:path,options:.mappedIfSafe)
                guard PersonalStore.digest(bytes)==record.asset else { throw PersonalStorageError.invalid }
                let data:Data
                let a=record.appearance
                let noOutline=format == .original || (format == .current && a.pattern == .none)
                let style=StickerShareStyle(pattern:noOutline ? .none:(format == .outline && a.pattern == .none ? .solid:a.pattern),
                    color:a.color.color,thickness:a.thickness,gap:a.gap)
                if downsampleLarge {
                    data=try StickerShareExport.singleStickerPNGDownsampled(bytes,style:style)
                } else if noOutline {
                    data=try StickerShareExport.rawPNG(bytes)
                } else {
                    data=try StickerShareExport.singleStickerPNG(bytes,style:style)
                }
                guard data.count<=maxBytes-total else { throw PersonalStorageError.invalid }
                total+=data.count
                let url=folder.appendingPathComponent(String(format:"Sticker-%03d.png",index+1))
                try data.write(to:url,options:.atomic);urls.append(url)
            }
            progress(Double(index+1)/Double(records.count))
            await Task.yield()
        }
        try Task.checkCancellation()
        guard let first=urls.first else { throw PersonalStorageError.invalid }
        complete=true
        return JournalSharedFile(url:first,additionalURLs:Array(urls.dropFirst()))
    }
}

/// Exports the persisted transparent frames without re-tracking or using the
/// source movie. Refuse a flattened file if the encoder drops frames.
enum BatchStickerMotionExport {
    struct Item: Sendable {
        let frames:[URL]
        let fps:Int
    }

    static func write(_ items:[Item],in folder:URL) throws -> [URL] {
        guard !items.isEmpty,items.count<=BatchStickerImageExport.maxItems else{throw PersonalStorageError.invalid}
        let fileManager=FileManager.default
        try fileManager.createDirectory(at:folder,withIntermediateDirectories:false)
        var finished=false
        defer {if !finished {try? fileManager.removeItem(at:folder)}}
        var output:[URL]=[]
        var totalBytes=0
        for (index,item) in items.enumerated() {
            try Task.checkCancellation()
            let target=folder.appendingPathComponent(String(format:"Moving-Sticker-%03d.png",index+1))
            try encode(item,to:target)
            let size=try target.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
            guard size>0,size<=200*1024*1024-totalBytes else{throw PersonalStorageError.invalid}
            totalBytes+=size;output.append(target)
        }
        finished=true
        return output
    }

    private static func encode(_ item:Item,to target:URL)throws {
        guard (2...36).contains(item.frames.count),(1...12).contains(item.fps),
              let destination=CGImageDestinationCreateWithURL(target as CFURL,UTType.png.identifier as CFString,item.frames.count,nil)
        else{throw PersonalStorageError.invalid}
        let interval=1.0/Double(item.fps)
        let png=kCGImagePropertyPNGDictionary as String
        let loop=kCGImagePropertyAPNGLoopCount as String
        let delay=kCGImagePropertyAPNGDelayTime as String
        let unclamped=kCGImagePropertyAPNGUnclampedDelayTime as String
        CGImageDestinationSetProperties(destination,[png:[loop:0]] as CFDictionary)
        let properties=[png:[delay:interval,unclamped:interval]] as CFDictionary
        var size:CGSize?
        for url in item.frames {
            try Task.checkCancellation()
            try autoreleasepool {
                let attrs=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
                guard attrs.isRegularFile==true,attrs.isSymbolicLink != true,let length=attrs.fileSize,
                      (1...8_000_000).contains(length),
                      let source=CGImageSourceCreateWithURL(url as CFURL,nil),CGImageSourceGetCount(source)==1,
                      let image=CGImageSourceCreateImageAtIndex(source,0,nil),image.width<=2048,image.height<=2048
                else{throw PersonalStorageError.invalid}
                let dimensions=CGSize(width:CGFloat(image.width),height:CGFloat(image.height))
                guard size==nil || size==dimensions else{throw PersonalStorageError.invalid}
                size=dimensions
                CGImageDestinationAddImage(destination,image,properties)
            }
        }
        guard CGImageDestinationFinalize(destination),
              let exported=CGImageSourceCreateWithURL(target as CFURL,nil),
              CGImageSourceGetCount(exported)==item.frames.count else{throw PersonalStorageError.unavailable}
    }
}

@MainActor
struct BatchStickerShareSheet:View {
    @ObservedObject var store:PersonalStore
    let request:BatchStickerShareRequest
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var format:BatchStickerImageFormat = .current
    @State private var task:Task<Void,Never>?
    @State private var progress=0.0
    @State private var exportingMotion=false
    @State private var message:String?
    @State private var shared:JournalSharedFile?
    @State private var oversizedPrompt=false
    @State private var pendingSave=false
    private var pendingMotion:[PersonalSticker] {
        request.keys.compactMap(store.dailySticker).filter{$0.dynamicSticker?.valid == true}
    }
    private var deferred:[JournalDeferredStickerMotion] {
        var result:[JournalDeferredStickerMotion]=[]
        for key in request.keys {
            if let job=store.dailySticker(key)?.deferredMotion,!result.contains(job) {result.append(job)}
        }
        return result
    }
    private let ink=Color(red:0.22,green:0.21,blue:0.19)

    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4),spacing:12) {
                        ForEach(Array(request.keys.prefix(20)),id:\.self) { key in
                            if let image=store.collectionImage(key) {
                                let a=store.dailySticker(key)?.receivedAppearance ?? WorkStickerAppearance(pattern:.solid)
                                PersonalCutout(image:image,edge:.original,width:a.thickness,hasShadow:false,
                                    customTint:a.color.color,
                                    outlinePattern:format == .original ? JournalStrokePattern.none : (format == .outline && a.pattern == .none ? .solid : a.pattern),
                                    outlineGap:a.gap,outlineUnit:0.25).frame(height:68)
                            }
                        }
                    }
                    Text("\(request.keys.count) stickers").font(.title3.weight(.medium))
                        .accessibilityIdentifier("batch-share-count")
                    if request.keys.count>20 { Text("Preview shows the first 20. All selected stickers are exported.").font(.caption).foregroundStyle(.secondary) }
                    Picker("Format",selection:$format) {
                        ForEach(BatchStickerImageFormat.allCases) { Text(MomentL10n.text($0.rawValue)).tag($0) }
                    }.pickerStyle(.segmented).accessibilityIdentifier("batch-share-format").disabled(task != nil)
                    Text("Separate transparent PNG files. Source photos and journals are not included.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if task != nil {
                        if exportingMotion {ProgressView().tint(ink)}
                        else {ProgressView(value:progress).tint(ink)}
                    }
                    if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                    Button { prepare(save:false) } label: {
                        Label("Share images",systemImage:"square.and.arrow.up").frame(maxWidth:.infinity,minHeight:50)
                    }.buttonStyle(.borderedProminent).tint(ink).disabled(task != nil)
                        .accessibilityIdentifier("batch-share-images")
                    if !deferred.isEmpty {
                        let waiting=deferred.filter{!$0.failed}.count
                        let failed=deferred.count-waiting
                        HStack {
                            if waiting>0 {ProgressView().controlSize(.small)}
                            Text(waiting>0 ? studioText("动态贴纸生成中 · \(waiting) 张","Creating \(waiting) dynamic stickers")
                                 : studioText("动态贴纸未完成 · \(failed) 张","\(failed) dynamic stickers unfinished"))
                                .font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Menu {
                                if failed>0 {
                                    Button(studioText("重试未完成项","Retry unfinished")) {
                                        do {for job in deferred where job.failed {try store.retryDeferredMotion(job)}}
                                        catch {message=error.localizedDescription}
                                    }
                                }
                                Button(studioText("保留静态","Keep still")) {
                                    do {for job in deferred {try store.keepDeferredMotionStill(job)}}
                                    catch {message=error.localizedDescription}
                                }
                            } label:{Image(systemName:"ellipsis").frame(minWidth:44,minHeight:44)}
                        }
                    }
                    if !pendingMotion.isEmpty || !deferred.isEmpty {
                        Button(action:prepareMotion) {
                            Text(studioText("分享动贴（APNG） · \(pendingMotion.count) 张","Share moving stickers (APNG) · \(pendingMotion.count)"))
                                .frame(maxWidth:.infinity,minHeight:44)
                        }.buttonStyle(.bordered).tint(ink).disabled(task != nil || !deferred.isEmpty)
                            .accessibilityIdentifier("batch-share-motion")
                    }
                    Button { prepare(save:true) } label: {
                        Text("Save images").frame(maxWidth:.infinity,minHeight:44)
                    }.buttonStyle(.bordered).tint(ink).disabled(task != nil)
                        .accessibilityIdentifier("batch-save-images")
                }.padding(24)
            }.navigationTitle("Share stickers").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.cancellationAction) {
                    Button("Cancel") { task?.cancel();dismiss() }
                }}
        }
        .interactiveDismissDisabled(task != nil)
        .confirmationDialog(MomentL10n.text("Some stickers exceed the safe full-resolution export limit."),
            isPresented:$oversizedPrompt,titleVisibility:.visible) {
            Button(MomentL10n.text("Export all · max 4096px")) {prepare(save:pendingSave,downsampleLarge:true)}
            Button("Cancel",role:.cancel){}
        } message: {
            Text(MomentL10n.text("The original-size export was not reduced automatically. You can explicitly create a smaller copy of every selected sticker with a 4096px maximum edge."))
        }
        .sheet(item:$shared) { file in JournalShareSheet(url:file.url,additionalURLs:file.additionalURLs) }
        .onChange(of:phase) { _,p in if p == .background { task?.cancel() } }
        .onDisappear { task?.cancel() }
    }

    private func prepareMotion() {
        guard task==nil,deferred.isEmpty else{return}
        do {
            let items=try pendingMotion.map { record -> BatchStickerMotionExport.Item in
                guard let motion=record.dynamicSticker,motion.valid else{throw PersonalStorageError.invalid}
                let frames=try motion.frames.map { frame -> URL in
                    guard let url=store.thumbnailURL(frame) else{throw PersonalStorageError.invalid}
                    return url
                }
                return .init(frames:frames,fps:motion.fps)
            }
            let folder=FileManager.default.temporaryDirectory.appendingPathComponent("MomentsExport-"+UUID().uuidString,isDirectory:true)
            progress=0;message=nil;exportingMotion=true
            task=Task { @MainActor in
                defer {task=nil;exportingMotion=false}
                let exporter=Task.detached(priority:.userInitiated) {try BatchStickerMotionExport.write(items,in:folder)}
                do {
                    let files=try await withTaskCancellationHandler(operation:{try await exporter.value},
                        onCancel:{exporter.cancel()})
                    try Task.checkCancellation()
                    guard let first=files.first else{throw PersonalStorageError.invalid}
                    shared=JournalSharedFile(url:first,additionalURLs:Array(files.dropFirst()))
                } catch {
                    try? FileManager.default.removeItem(at:folder)
                    if !Task.isCancelled {message=error.localizedDescription}
                }
            }
        } catch {message=error.localizedDescription}
    }

    private func prepare(save:Bool,downsampleLarge:Bool=false) {
        guard task==nil else { return }
        do {
            let selection=try store.workSelection(stickerIDs:request.keys)
            let choice=format
            progress=0;message=nil
            task=Task { @MainActor in
                defer { task=nil }
                do {
                    let file=try await BatchStickerImageExport.make(selection,format:choice,
                        root:FileManager.default.temporaryDirectory,downsampleLarge:downsampleLarge,progress:{progress=$0})
                    if Task.isCancelled { try? FileManager.default.removeItem(at:file.url.deletingLastPathComponent());return }
                    if save {
                        defer { try? FileManager.default.removeItem(at:file.url.deletingLastPathComponent()) }
                        let access=await PHPhotoLibrary.requestAuthorization(for:.addOnly)
                        guard access == .authorized || access == .limited else {
                            message=MomentL10n.text("Allow photo access in Settings to save.");return
                        }
                        try Task.checkCancellation()
                        let urls=[file.url]+file.additionalURLs
                        try await PHPhotoLibrary.shared().performChanges {
                            for url in urls { PHAssetCreationRequest.forAsset().addResource(with:.photo,fileURL:url,options:nil) }
                        }
                        // Photos performs this batch as a single change transaction.
                        // Count actual written resources, never the preview selection.
                        message=studioText("已导出 \(urls.count) 张贴纸","Exported \(urls.count) stickers")
                    } else { shared=file }
                } catch StickerShareExportError.requiresDownsample { if !Task.isCancelled {pendingSave=save;oversizedPrompt=true} }
                catch { if !Task.isCancelled { message=error.localizedDescription } }
            }
        } catch { message=error.localizedDescription }
    }
}
