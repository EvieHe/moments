import SwiftUI
import UniformTypeIdentifiers
import UIKit

extension UTType {
    static let momentsStickers=UTType(exportedAs:"com.eviehe.moments.stickers",conformingTo:.data)
    static let momentsPage=UTType(exportedAs:"com.eviehe.moments.page",conformingTo:.data)
}

struct WorkOpenRequest:Identifiable {
    let id=UUID()
    let url:URL
    static func accepts(_ url:URL)->Bool {
        url.isFileURL && ["momentsstickers","momentspage"].contains(url.pathExtension.lowercased())
    }
}

struct WorkSendRequest: Identifiable {
    let id=UUID()
    var stickerIDs:[String]=[]
    var pageKeys:[String]=[]
    var appearances:[String:WorkStickerAppearance]=[:]
}

/// This is the file-transport implementation of the common exchange workflow.
/// No nearby transport is claimed by this view.
@MainActor
struct WorkSendSheet: View {
    @ObservedObject var store:PersonalStore
    let request:WorkSendRequest
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var includeSources=false
    @State private var task:Task<Void,Never>?
    @State private var shared:JournalSharedFile?
    @State private var nearby:NearbyOutgoing?
    @State private var error:String?
    private var busy:Bool { task != nil }

    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    HStack(spacing:12) {
                        ForEach(Array(request.stickerIDs.prefix(4)),id:\.self) { id in
                            CollectionStickerArtwork(store:store,id:id,tier:.small).frame(width:60,height:70)
                        }
                        if let key=request.pageKeys.first {
                            VStack(alignment:.leading,spacing:6) {
                                Image(systemName:"book.closed").font(.system(size:28,weight:.light))
                                Text(store.pageLabel(key)).font(.subheadline).lineLimit(2)
                            }.padding(12).background(.secondary.opacity(0.08),in:RoundedRectangle(cornerRadius:12))
                        }
                    }.frame(maxWidth:.infinity)
                    Text("\(request.stickerIDs.count) stickers · \(request.pageKeys.count) pages")
                        .font(.title3.weight(.medium)).accessibilityIdentifier("work-send-count")
                    Text("Send an editable copy. Your original work stays on your device.").font(.subheadline).foregroundStyle(.secondary)
                    Toggle("Include source photos",isOn:$includeSources).accessibilityIdentifier("work-include-sources")
                    Text("Photos already placed on selected pages are included. Live backgrounds are sent as still images. Unrelated originals and location metadata are not included by default.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if let error { Text(error).font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("work-send-error") }
                    if busy { ProgressView("Preparing work…").frame(maxWidth:.infinity) }
                    #if DEBUG
                    Button { prepare(nearby:true) } label: {
                        Label("Send nearby",systemImage:"iphone.radiowaves.left.and.right")
                            .frame(maxWidth:.infinity,minHeight:50)
                    }.buttonStyle(.borderedProminent).tint(.black)
                        .disabled(busy).accessibilityIdentifier("work-send-nearby")
                    #endif
                    Button { prepare() } label: {
                        Label("Send as file",systemImage:"square.and.arrow.up")
                            .frame(maxWidth:.infinity,minHeight:50)
                    }.buttonStyle(.borderedProminent).tint(.black)
                        .disabled(busy).accessibilityIdentifier("work-send-file")
                }.padding(24)
            }
            .navigationTitle("Send work").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    Button("Cancel") { task?.cancel(); dismiss() }
                }
            }
        }
        .interactiveDismissDisabled(busy)
        .sheet(item:$shared) { JournalShareSheet(url:$0.url) }
        .sheet(item:$nearby) { value in
            NearbyExchangeSheet(store:store,outgoing:value)
                .onDisappear { try? FileManager.default.removeItem(at:value.file.deletingLastPathComponent()) }
        }
        .onChange(of:phase) { _,p in if p == .background { task?.cancel() } }
        .onDisappear { task?.cancel() }
    }

    private func prepare(nearby useNearby:Bool = false) {
        guard !busy else { return }
        do {
            let selection=try store.workSelection(stickerIDs:request.stickerIDs,pageKeys:request.pageKeys,
                appearances:request.appearances,includeSources:includeSources)
            error=nil
            task=Task { @MainActor in
                defer { task=nil }
                let worker=Task.detached(priority:.userInitiated) {
                    try WorkPackageBuilder.build(selection,in:FileManager.default.temporaryDirectory)
                }
                do {
                    let url=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
                    if Task.isCancelled { try? FileManager.default.removeItem(at:url.deletingLastPathComponent()); return }
                    if useNearby {
                        nearby=NearbyOutgoing(id:selection.manifest.id,file:url,stickers:selection.manifest.stickers.count,pages:selection.manifest.pages.count)
                    } else { shared=JournalSharedFile(url:url) }
                } catch { if !Task.isCancelled { self.error=error.localizedDescription } }
            }
        } catch { self.error=error.localizedDescription }
    }
}

@MainActor
struct WorkReceiveSheet: View {
    @ObservedObject var store:PersonalStore
    var initialURL:URL? = nil
    @State private var openedInitial=false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var picker=false
    @State private var nearbyOpen=false
    @State private var task:Task<Void,Never>?
    @State private var previewTask:Task<Void,Never>?
    @State private var previews:[String:Data]=[:]
    @State private var fixtureURL:URL?
    @State private var fixtureDirectory:URL?
    @State private var staged:WorkPackageCodec.Staged?
    @State private var collectionID:UUID?
    @State private var bookID:UUID?
    @State private var newBookName="Received moments"
    @State private var error:String?
    @State private var receipt:WorkReceipt?
    private var busy:Bool { task != nil }

    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    if let receipt {
                        Image(systemName:"checkmark.circle").font(.system(size:46,weight:.light)).frame(maxWidth:.infinity)
                        Text(receipt.alreadyReceived ? "Already received" : "Received").font(.title2.weight(.medium)).accessibilityIdentifier("work-receive-status")
                        if !receipt.alreadyReceived {
                            Text("\(receipt.stickers) stickers · \(receipt.pages) pages").accessibilityIdentifier("work-receive-receipt-count")
                            if receipt.skippedStickers>0 {
                                Text("\(receipt.skippedStickers) existing stickers kept unchanged.").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        #if DEBUG
                        if fixtureURL != nil {
                            Button("Stage same sample again") {if let fixtureURL {open(fixtureURL)}}
                                .accessibilityIdentifier("work-receive-duplicate-fixture")
                        }
                        #endif
                        Button("Done") { dismiss() }.buttonStyle(.borderedProminent).tint(.black)
                    } else if let staged {
                        let work=staged.manifest
                        Text("\(work.stickers.count) stickers · \(work.pages.count) pages").accessibilityIdentifier("work-receive-preview-count").font(.title3.weight(.medium))
                        Text("Import a copy without replacing your journals or existing stickers.").font(.footnote).foregroundStyle(.secondary)
                        HStack(spacing:8) {
                            ForEach(Array(work.stickers.prefix(4))) { item in
                                if let data=previews[item.id],let image=UIImage(data:data) {
                                    PersonalCutout(image:image,edge:.original,hasShadow:false).frame(width:56,height:56)
                                } else {
                                    RoundedRectangle(cornerRadius:12).fill(.secondary.opacity(0.08)).frame(width:56,height:56)
                                }
                            }
                        }
                        ForEach(Array(work.pages.prefix(5))) { entry in
                            Label(entry.title ?? "Page",systemImage:"book.closed").font(.subheadline)
                        }
                        if !work.stickers.isEmpty {
                            Picker("Collection",selection:$collectionID) {
                                Text("Unfiled").tag(UUID?.none)
                                ForEach(store.collections) { Text($0.name).tag(Optional($0.id)) }
                            }
                        }
                        if !work.pages.isEmpty {
                            Picker("Notebook",selection:$bookID) {
                                Text("New notebook").tag(UUID?.none)
                                ForEach(store.books) { Text($0.name).tag(Optional($0.id)) }
                            }
                            if bookID==nil { TextField("Notebook name",text:$newBookName).textFieldStyle(.roundedBorder) }
                        }
                        Button { receive(staged) } label: {
                            Text("Receive").frame(maxWidth:.infinity,minHeight:48)
                        }.buttonStyle(.borderedProminent).tint(.black)
                            .accessibilityIdentifier("work-receive-confirm")
                            .disabled(busy || (!work.pages.isEmpty && bookID==nil && newBookName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty))
                        Button("Choose another file") { picker=true }.disabled(busy)
                    } else {
                        Image(systemName:"gift").font(.system(size:48,weight:.light)).frame(maxWidth:.infinity)
                        Text("Receive a moment").font(.title2.weight(.medium))
                        Text("Open a Moments work file to preview and choose where to keep it.").font(.subheadline).foregroundStyle(.secondary)
                        #if DEBUG
                        Button("Receive nearby") { nearbyOpen=true }.buttonStyle(.borderedProminent).tint(.black)
                            .accessibilityIdentifier("work-receive-nearby").disabled(busy)
                        Button("Load invalid file") {loadInvalidFixture()}
                            .accessibilityIdentifier("work-receive-invalid-fixture").disabled(busy)
                        Button("Load sample file") {loadFixture()}
                            .accessibilityIdentifier("work-receive-fixture").disabled(busy)
                        #endif
                        Button("Choose file") { picker=true }.buttonStyle(.borderedProminent).tint(.black)
                            .accessibilityIdentifier("work-receive-file").disabled(busy)
                    }
                    if busy { ProgressView("Working…").frame(maxWidth:.infinity) }
                    if let error { Text(error).font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("work-receive-error") }
                }.padding(24)
            }
            .navigationTitle("Receive work").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    Button("Cancel") { task?.cancel(); clearStage(); dismiss() }.accessibilityIdentifier("work-receive-cancel")
                }
            }
        }
        .interactiveDismissDisabled(busy)
        .sheet(isPresented:$nearbyOpen) { NearbyExchangeSheet(store:store) }
        .fileImporter(isPresented:$picker,allowedContentTypes:[.momentsStickers,.momentsPage]) { result in
            switch result {
            case .success(let url): open(url)
            case .failure(let e): if (e as NSError).code != NSUserCancelledError {error=e.localizedDescription}
            }
        }
        .onChange(of:phase) { _,p in
            if p == .background {task?.cancel();previewTask?.cancel()}
            else if p == .active,let staged,previews.isEmpty {loadPreviews(staged)}
        }
        .onAppear {
            if !openedInitial,let initialURL { openedInitial=true;open(initialURL) }
        }
        .onDisappear {task?.cancel();previewTask?.cancel();clearStage();if let fixtureDirectory {try? FileManager.default.removeItem(at:fixtureDirectory)}}
    }

    #if DEBUG
    private func loadInvalidFixture() {
        guard !busy else{return}
        let root=fixtureDirectory ?? FileManager.default.temporaryDirectory.appendingPathComponent("MomentsReceiveFixture-"+UUID().uuidString,isDirectory:true)
        do {
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
            let url=root.appendingPathComponent("Invalid.momentspage")
            try Data([1,2,3,4]).write(to:url,options:.atomic)
            fixtureDirectory=root;open(url)
        } catch {try? FileManager.default.removeItem(at:root);self.error=error.localizedDescription}
    }
    private func loadFixture() {
        guard !busy else{return}
        if let fixtureURL {open(fixtureURL);return}
        let root=fixtureDirectory ?? FileManager.default.temporaryDirectory.appendingPathComponent("MomentsReceiveFixture-"+UUID().uuidString,isDirectory:true)
        do {
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
            let sender=PersonalStore(root:root.appendingPathComponent("Sender",isDirectory:true))
            let day=PersonalDay.today
            let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
            let image=UIGraphicsImageRenderer(size:CGSize(width:96,height:96),format:format).image {context in
                UIColor.systemPink.setFill();context.cgContext.fillEllipse(in:CGRect(x:8,y:8,width:80,height:80))
            }
            guard let bytes=image.pngData() else {throw PersonalStorageError.invalid}
            let placed=try sender.place(bytes,original:nil,day:day,at:.center).layer
            let selection=try sender.workSelection(stickerIDs:[placed.sticker],pageKeys:[day])
            let url=try WorkPackageBuilder.build(selection,in:root)
            fixtureDirectory=root;fixtureURL=url;open(url)
        } catch {try? FileManager.default.removeItem(at:root);self.error=error.localizedDescription}
    }
    #endif

    private func clearStage() {previewTask?.cancel();previewTask=nil;previews=[:];staged?.discard();staged=nil}

    private func loadPreviews(_ value:WorkPackageCodec.Staged) {
        previewTask?.cancel();previews=[:]
        let manifestID=value.manifest.id
        let entries=Array(value.manifest.stickers.prefix(4)).map{($0.id,$0.asset)}
        let directory=value.directory
        previewTask=Task { @MainActor in
            let worker=Task.detached(priority:.userInitiated) {
                var output:[String:Data]=[:]
                for (id,asset) in entries {
                    try Task.checkCancellation()
                    output[id]=try WorkPackageCodec.previewPNG(at:directory.appendingPathComponent(asset))
                }
                return output
            }
            do {
                let output=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
                guard !Task.isCancelled,staged?.manifest.id==manifestID else{return}
                previews=output
            } catch {if !Task.isCancelled {self.error=error.localizedDescription}}
        }
    }

    private func open(_ url:URL) {
        guard !busy else {return}
        error=nil;receipt=nil
        task=Task { @MainActor in
            defer {task=nil}
            let worker=Task.detached(priority:.userInitiated) {
                let scoped=url.startAccessingSecurityScopedResource()
                defer {if scoped {url.stopAccessingSecurityScopedResource()}}
                return try WorkPackageCodec.read(url,stagingRoot:FileManager.default.temporaryDirectory)
            }
            do {
                let value=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
                if Task.isCancelled {value.discard();return}
                clearStage();staged=value;loadPreviews(value)
            } catch {if !Task.isCancelled {self.error=error.localizedDescription}}
        }
    }

    private func receive(_ staged:WorkPackageCodec.Staged) {
        guard !busy else{return}
        task=Task { @MainActor in
            defer {task=nil}
            do {
                let value=try await store.receiveWorkAsync(staged,destination:WorkDestination(collectionID:collectionID,
                    bookID:bookID,newBookName:newBookName))
                guard !Task.isCancelled else{return}
                receipt=value;clearStage();error=nil
            } catch {if !Task.isCancelled {self.error=error.localizedDescription}}
        }
    }
}