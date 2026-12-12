import SwiftUI
import UIKit
import Photos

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
    static let maxItems=100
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

@MainActor
struct BatchStickerShareSheet:View {
    @ObservedObject var store:PersonalStore
    let request:BatchStickerShareRequest
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var format:BatchStickerImageFormat = .current
    @State private var task:Task<Void,Never>?
    @State private var progress=0.0
    @State private var message:String?
    @State private var shared:JournalSharedFile?
    @State private var oversizedPrompt=false
    @State private var pendingSave=false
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
                    if task != nil { ProgressView(value:progress).tint(ink) }
                    if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                    Button { prepare(save:false) } label: {
                        Label("Share images",systemImage:"square.and.arrow.up").frame(maxWidth:.infinity,minHeight:50)
                    }.buttonStyle(.borderedProminent).tint(ink).disabled(task != nil)
                        .accessibilityIdentifier("batch-share-images")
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
                        message=MomentL10n.text("Saved to Photos.")
                    } else { shared=file }
                } catch StickerShareExportError.requiresDownsample { if !Task.isCancelled {pendingSave=save;oversizedPrompt=true} }
                catch { if !Task.isCancelled { message=error.localizedDescription } }
            }
        } catch { message=error.localizedDescription }
    }
}
