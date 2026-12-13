import SwiftUI
import UIKit

struct LibraryStickerArtRequest: Identifiable {
    let id=UUID()
    let records:[PersonalSticker]
}

/// Real selected library assets, not a new mode. No durable mutation
/// until every full-size result has been successfully staged.
@MainActor
struct LibraryStickerArtSheet:View {
    let request:LibraryStickerArtRequest
    @ObservedObject var store:PersonalStore
    let theme:PaperTheme
    let completed:()->Void
    @Environment(\.dismiss) private var dismiss
    @State private var recipe=StickerArtRecipe()
    @State private var originalSelected=false
    @State private var images:[String:UIImage]=[:]
    @State private var readyRecipe:StickerArtRecipe?
    @State private var busy=false
    @State private var saving=false
    @State private var count=0
    @State private var attempt=0
    @State private var failure:String?
    @State private var job:Task<Void,Never>?
    @State private var activePreview:UUID?
    @State private var previewTask:Task<Void,Never>?
    private var origins:[String] {Set(request.records.map{$0.artInput(for:originalSelected ? nil:recipe)}).sorted()}
    private var ready:Bool {(originalSelected || readyRecipe==recipe) && !busy && !saving && failure==nil}
    var body:some View {
        NavigationStack {
            VStack(spacing:12) {
                Text(MomentL10n.format("%lld selected",request.records.count)).font(.caption)
                ScrollView {
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:3),spacing:10) {
                        ForEach(request.records) {record in
                            ZStack {
                                RoundedRectangle(cornerRadius:12).fill(theme.ink.opacity(0.035))
                                if let image=images[record.artInput(for:originalSelected ? nil:recipe)] {
                                    Image(uiImage:image).resizable().scaledToFit().padding(8)
                                } else {
                                    JournalThumbnail(store:store,key:record.displayAsset,tier:.small,showProgress:false) {image in
                                        Image(uiImage:image).resizable().scaledToFit().padding(8)
                                    }
                                }
                            }.aspectRatio(1,contentMode:.fit)
                        }
                    }.padding(.horizontal,16)
                }
                StickerArtRecipeControls(recipe:originalSelected ? nil:recipe,ink:theme.ink,prefix:"library-art-",allowsRestore:true,disabled:saving,previewPaused:busy || saving,previewIdentity:request.records.first?.id ?? "",renderPreview:{candidate,edge in
                    guard let record=request.records.first else{throw PersonalStorageError.invalid}
                    return try await store.renderStickerArt(origin:record.artInput(for:candidate),recipe:candidate,maxEdge:edge)
                }) {next in
                    guard next != (originalSelected ? nil:recipe) else {return}
                    readyRecipe=nil;failure=nil;attempt+=1
                    if let next {recipe=next;originalSelected=false} else {originalSelected=true}
                }.padding(.horizontal,16)
                HStack(spacing: 8) {
                    if busy || saving {
                        ProgressView()
                        Text("\(count) / \(origins.count)").monospacedDigit().font(.caption)
                    }
                    if let failure {
                        Text(failure).font(.caption).lineLimit(2)
                        Button(MomentL10n.text("Try again")) {attempt+=1;self.failure=nil}.font(.caption)
                    }
                }.frame(height: 36)
                Button {save()} label:{
                    Text(MomentL10n.text("Save art stickers"))
                        .font(.system(size:15,weight:.semibold)).frame(maxWidth:.infinity,minHeight:48)
                        .foregroundStyle(.white).background(theme.ink,in:RoundedRectangle(cornerRadius:12))
                }.buttonStyle(.plain).disabled(!ready).opacity(ready ? 1:0.45)
                    .padding(.horizontal,16).accessibilityIdentifier("library-art-save")
            }.padding(.vertical,12).foregroundStyle(theme.ink)
                .navigationTitle(MomentL10n.text("Art")).navigationBarTitleDisplayMode(.inline)
                .toolbar {ToolbarItem(placement:.cancellationAction) {
                    Button(MomentL10n.text("Cancel")) {if saving {job?.cancel()} else {dismiss()}}
                }}
        }.interactiveDismissDisabled(saving)
            .task(id:"\(recipe.cacheKey)|\(attempt)|\(originalSelected)") {
                previewTask?.cancel()
                let task=Task {await refresh()};previewTask=task
                await withTaskCancellationHandler(operation:{await task.value},onCancel:{task.cancel()})
            }
            .task(id:busy ? "\(attempt)|\(recipe.cacheKey)|\(count)|\(originalSelected)":"idle") {
                guard busy,let token=activePreview else{return}
                do {try await Task.sleep(for:.seconds(25))} catch {return}
                guard !Task.isCancelled,busy,activePreview==token else{return}
                activePreview=nil;previewTask?.cancel();previewTask=nil;busy=false;readyRecipe=nil
                failure=MomentL10n.text("Unable to render this sticker. Try again.")
            }
            .task(id:saving ? "save|\(count)":"idle-save") {
                guard saving else{return}
                do {try await Task.sleep(for:.seconds(60))} catch {return}
                guard !Task.isCancelled,saving else{return}
                failure=MomentL10n.text("Unable to save art sticker. Try again.");job?.cancel()
            }
            .onDisappear {activePreview=nil;previewTask?.cancel();previewTask=nil;job?.cancel()}
    }
    private func refresh() async {
        let current=recipe, revision=attempt,token=UUID()
        activePreview=token
        busy=true;failure=nil;readyRecipe=nil;count=0
        if originalSelected {
            var next:[String:UIImage]=[:]
            for key in origins {
                guard !Task.isCancelled,activePreview==token else{return}
                guard let image=await store.paperImage(key,tier:.medium) else {if activePreview==token {busy=false;failure=MomentL10n.text("Unable to render this sticker. Try again.")};return}
                guard !Task.isCancelled,activePreview==token else{return}
                next[key]=image;count+=1
            }
            images=next;busy=false;return
        }
        do {
            try await Task.sleep(for:.milliseconds(100))
            var next:[String:UIImage]=[:]
            for key in origins {
                guard !Task.isCancelled,activePreview==token else{return}
                let data=try await store.renderStickerArt(origin:key,recipe:current,maxEdge:StickerArtRenderer.previewEdge)
                try Task.checkCancellation()
                guard activePreview==token,!originalSelected,recipe==current,attempt==revision,let image=UIImage(data:data) else {throw StickerArtError.invalid}
                next[key]=image;count+=1
            }
            guard !Task.isCancelled,activePreview==token,!originalSelected,recipe==current,attempt==revision else {return}
            images=next;readyRecipe=current;busy=false
        } catch {
            guard activePreview==token,!originalSelected,recipe==current,attempt==revision else {return}
            busy=false
            failure=MomentL10n.text("Unable to render this sticker. Try again.")
        }
    }
    private func save() {
        guard ready else {return}
        if originalSelected {
            do {try store.setCollectionArt(request.records,recipe:nil);completed();dismiss()}
            catch {failure=MomentL10n.text("Unable to save art sticker. Try again.")}
            return
        }
        let current=recipe
        saving=true;count=0
        job=Task {
            let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
            defer {try? FileManager.default.removeItem(at:folder)}
            do {
                try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
                var files:[String:URL]=[:]
                for key in origins {
                    let data=try await store.renderStickerArt(origin:key,recipe:current,maxEdge:StickerArtRenderer.saveEdge)
                    try Task.checkCancellation()
                    let url=folder.appendingPathComponent(key)
                    try data.write(to:url,options:.atomic);files[key]=url;count+=1
                }
                try Task.checkCancellation()
                try store.setCollectionArt(request.records,recipe:current,rendered:files)
                saving=false;completed();dismiss()
            } catch {
                saving=false
                if !Task.isCancelled {failure=MomentL10n.text("Unable to save art sticker. Try again.")}
            }
        }
    }
}
