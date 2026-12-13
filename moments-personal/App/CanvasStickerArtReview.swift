import SwiftUI
import UIKit

struct CanvasStickerArtRequest:Identifiable {
    let id=UUID()
    let day:String
    let source:PersonalPage
    let initial:Set<UUID>
    let allowed:Set<UUID>?
    let initialRecipe:StickerArtRecipe?
    init(day:String,source:PersonalPage,initial:Set<UUID>,allowed:Set<UUID>?=nil,
         initialRecipe:StickerArtRecipe? = .init()) {
        self.day=day;self.source=source;self.initial=initial
        self.allowed=allowed;self.initialRecipe=initialRecipe
    }
    var eligible:[PersonalLayer] {
        source.items.filter { $0.isSticker && $0.locked != true && (allowed?.contains($0.id) ?? true) }
    }
}

/// Transient preview settings. Reapply only artwork to matching instances, never
/// their positions, scale, z-order, or other properties on a new layout.
struct CanvasStickerArtDraft {
    let selected:Set<UUID>
    let recipe:StickerArtRecipe?
    let variants:[UUID:String]
    let images:[String:UIImage]
    func preview(on page:PersonalPage)->PersonalPage {
        var result=page
        for i in result.items.indices {
            let item=result.items[i]
            if selected.contains(item.id),item.isSticker,item.locked != true,let key=variants[item.id] {
                result.items[i].sticker=key
            }
        }
        return result
    }
}

@MainActor
func commitCanvasStickerArt(store:PersonalStore,source:PersonalPage,selected:Set<UUID>,
                            recipe:StickerArtRecipe?,apply:([String:URL])throws->Void,
                            progress:(Int)->Void) async throws {
    let targets=source.items.filter { selected.contains($0.id) && $0.isSticker && $0.locked != true }
    guard !selected.isEmpty,targets.count==selected.count else {throw PersonalStorageError.invalid}
    let origins=Set(targets.map{$0.artInput(for:recipe)}).sorted()
    let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
    defer {try? FileManager.default.removeItem(at:folder)}
    var files:[String:URL]=[:]
    if let recipe {
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        for key in origins {
            try Task.checkCancellation()
            let out=try await store.renderStickerArt(origin:key,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge)
            try Task.checkCancellation()
            let url=folder.appendingPathComponent(key)
            try out.write(to:url,options:.atomic);files[key]=url;progress(files.count)
        }
    }
    try Task.checkCancellation()
    try apply(files)
}

/// Uses the real current paper and the same renderer as journal reading.
/// Selection is per placement ID, not per media digest. Preview is ephemeral.
@MainActor
struct CanvasStickerArtReview:View {
    let request:CanvasStickerArtRequest
    @ObservedObject var store:PersonalStore
    let theme:PaperTheme
    let applyTitle:String
    let apply:(Set<UUID>,StickerArtRecipe?,[String:URL]) throws -> Void
    let configure:((CanvasStickerArtDraft)->Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var selected:Set<UUID>
    @State private var recipe:StickerArtRecipe?
    @State private var images:[String:UIImage]=[:]
    @State private var preview:PersonalPage?
    @State private var readyRevision:String?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var busy=false
    @State private var saving=false
    @State private var done=0
    @State private var total=0
    @State private var failure:String?
    @State private var attempt=0
    @State private var saveTask:Task<Void,Never>?
    @State private var previewEpoch:UUID?
    @State private var previewTask:Task<Void,Never>?
    @State private var zoom:CGFloat=1
    init(request:CanvasStickerArtRequest,store:PersonalStore,theme:PaperTheme,applyTitle:String="Apply",
         configure:((CanvasStickerArtDraft)->Void)?=nil,
         apply:@escaping(Set<UUID>,StickerArtRecipe?,[String:URL])throws->Void) {
        self.request=request;self.store=store;self.theme=theme;self.apply=apply;self.applyTitle=applyTitle
        self.configure=configure
        _selected=State(initialValue:request.initial.intersection(Set(request.eligible.map(\.id))))
        _recipe=State(initialValue:request.initialRecipe)
    }
    private var eligible:[PersonalLayer] {request.eligible}
    private var all:Set<UUID> {Set(eligible.map(\.id))}
    private var revision:String {
        selected.map(\.uuidString).sorted().joined(separator:",")+"|"+(recipe?.cacheKey ?? "Original")+"|\(attempt)"
    }
    private var canApply:Bool {!selected.isEmpty && readyRevision==revision && preview != nil && !busy && !saving && failure==nil}
    var body:some View {
        VStack(spacing:10) {
            HStack {
                Button(MomentL10n.text("Cancel")) {if saving {saveTask?.cancel()} else {dismiss()}}
                    .accessibilityIdentifier("canvas-art-cancel")
                Spacer()
                Text(MomentL10n.text("Art")).font(.headline)
                Spacer()
                Button(MomentL10n.text(applyTitle)) {save()}.disabled(!canApply)
                    .accessibilityIdentifier("canvas-art-apply")
            }.frame(minHeight:44).padding(.horizontal,20)
            HStack {
                Button(MomentL10n.text(selected==all ? "Deselect all":"Select all")) {
                    invalidate();selected=selected==all ? []:all
                }.accessibilityIdentifier("canvas-art-select-all")
                Spacer()
                Text("\(selected.count) / \(eligible.count)").monospacedDigit()
                    .accessibilityIdentifier("canvas-art-count")
                Button {zoom=zoom==1 ? 2:1} label:{Image(systemName:zoom==1 ? "plus.magnifyingglass":"minus.magnifyingglass")}
                    .accessibilityLabel(MomentL10n.text("Zoom in canvas"))
            }.font(.caption.weight(.medium)).padding(.horizontal,20).disabled(saving)
            ScrollView([.vertical,.horizontal]) {
                let page=preview ?? request.source
                let extent=request.source.boardExtent()
                let board=PaperBoardGeometry(extent:extent,unit:290*zoom/max(1,extent.width))
                ZStack(alignment:.topLeading) {
                    JournalStaticCanvas(page:page,board:board,visibleHeight:board.size.height,images:images,store:store)
                        .allowsHitTesting(false)
                    ForEach(eligible) {layer in
                        let size=layer.logicalSize()
                        Button {
                            invalidate()
                            if selected.contains(layer.id) {selected.remove(layer.id)} else {selected.insert(layer.id)}
                        } label:{
                            RoundedRectangle(cornerRadius:3)
                                .strokeBorder(theme.ink.opacity(selected.contains(layer.id) ? 0.75:0.25),
                                    style:StrokeStyle(lineWidth:1,dash:[3,3]))
                                .overlay(alignment:.topTrailing) {
                                    Image(systemName:selected.contains(layer.id) ? "checkmark.circle.fill":"circle")
                                        .font(.system(size:16)).foregroundStyle(theme.ink)
                                        .background(.white,in:Circle())
                                }
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        .frame(width:max(24,size.width*board.unit),height:max(24,size.height*board.unit))
                        .rotationEffect(.degrees(layer.angle)).position(board.local(layer.at))
                        .accessibilityLabel(MomentL10n.text("Sticker layer"))
                        .accessibilityAddTraits(selected.contains(layer.id) ? .isSelected:[])
                        .accessibilityIdentifier("canvas-art-layer-"+layer.id.uuidString)
                    }
                }.frame(width:board.size.width,height:board.size.height)
                    .padding(12).background{if let color=page.paperColor {color.color} else {PersonalPaper(theme:theme,finish:page.finish)}}
            }.scrollIndicators(.hidden)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .disabled(saving)
                .accessibilityIdentifier("canvas-art-preview")
            // Also allow direct selection of occluded/overlapping placements.
            ScrollView(.horizontal) {
                HStack(spacing:8) {
                    ForEach(eligible) {layer in
                        Button {
                            invalidate()
                            if selected.contains(layer.id) {selected.remove(layer.id)} else {selected.insert(layer.id)}
                        } label: {
                            JournalThumbnail(store:store,key:layer.sticker,tier:.small,showProgress:false) {image in
                                Image(uiImage:image).resizable().scaledToFit()
                            }.frame(width:46,height:46)
                                .padding(3)
                                .overlay(alignment:.topTrailing) {
                                    Image(systemName:selected.contains(layer.id) ? "checkmark.circle.fill":"circle").font(.caption)
                                }
                                .background(theme.ink.opacity(selected.contains(layer.id) ? 0.12:0.03),in:RoundedRectangle(cornerRadius:8))
                        }.buttonStyle(.plain)
                            .accessibilityIdentifier("canvas-art-thumb-"+layer.id.uuidString)
                            .accessibilityAddTraits(selected.contains(layer.id) ? .isSelected:[])
                    }
                }.padding(.horizontal,20)
            }.scrollIndicators(.hidden).disabled(saving)
            if recipe != nil && eligible.contains(where:{selected.contains($0.id) && $0.dynamicSticker != nil}) {
                Text("Art uses the still frame. Original restores motion.").font(.caption2).foregroundStyle(.secondary).padding(.horizontal,20)
            }
            StickerArtRecipeControls(recipe:recipe,ink:theme.ink,prefix:"canvas-art-",allowsRestore:true,disabled:saving,previewPaused:busy || saving || readyRevision != revision,previewIdentity:eligible.first(where:{selected.contains($0.id)})?.id.uuidString ?? "",renderPreview:{candidate,edge in
                guard let layer=eligible.first(where:{selected.contains($0.id)}) else{throw PersonalStorageError.invalid}
                return try await store.renderStickerArt(origin:layer.artInput(for:candidate),recipe:candidate,maxEdge:edge)
            }) {next in
                guard next != recipe else {return}
                invalidate();recipe=next;attempt+=1
            }.padding(.horizontal,20)
            HStack {
                if busy || saving {
                    // A determinate counter keeps the accessibility tree stable during rendering.
                    Text("\(done) / \(total)").monospacedDigit()
                        .accessibilityIdentifier("canvas-art-render-progress")
                    ProgressView(value:Double(done),total:Double(max(1,total)))
                }
                else if let failure {
                    Text(failure).lineLimit(2)
                    Button(MomentL10n.text("Try again")) {invalidate();attempt+=1}
                } else {Color.clear}
            }.font(.caption).frame(height:44).padding(.horizontal,20)
            let locked=request.source.items.filter{$0.isSticker && $0.locked == true}.count
            if locked>0 {Text(MomentL10n.text("Locked objects stay in place.")).font(.caption)}
        }
        .foregroundStyle(theme.ink).padding(.vertical,12)
        .background(Color(red:0.997,green:0.991,blue:0.979).ignoresSafeArea())
        .interactiveDismissDisabled(saving)
        .task(id:revision) {
            previewTask?.cancel()
            let task=Task {await refresh()};previewTask=task
            await withTaskCancellationHandler(operation:{await task.value},onCancel:{task.cancel()})
        }
        .task(id:busy ? revision+"|"+String(done):"idle") {
            guard busy,let epoch=previewEpoch else{return}
            do {try await Task.sleep(for:.seconds(25))} catch {return}
            guard !Task.isCancelled,busy,previewEpoch==epoch else{return}
            previewEpoch=nil;previewTask?.cancel();previewTask=nil;busy=false;readyRevision=nil
            failure=MomentL10n.text("Unable to render this sticker. Try again.")
        }
        .task(id:saving ? "save|"+String(done):"idle-save") {
            guard saving else{return}
            do {try await Task.sleep(for:.seconds(60))} catch {return}
            guard !Task.isCancelled,saving else{return}
            failure=MomentL10n.text("Unable to save art sticker. Try again.");saveTask?.cancel()
        }
        .onDisappear {previewEpoch=nil;previewTask?.cancel();previewTask=nil;saveTask?.cancel()}
    }
    private func invalidate() {readyRevision=nil;failure=nil}
    private func refresh() async {
        guard !Task.isCancelled else {return}
        let token=revision,ids=selected,current=recipe,epoch=UUID()
        previewEpoch=epoch;readyRevision=nil;failure=nil;busy=true;done=0
        let sources=Set(eligible.filter{ids.contains($0.id)}.map{$0.artInput(for:current)}).sorted()
        total=sources.count
        do {
            try await Task.sleep(for:.milliseconds(100))
            var variants:[String:String]=[:],bitmaps:[String:UIImage]=[:]
            var page=request.source
            for key in sources {
                try Task.checkCancellation()
                guard previewEpoch==epoch,token==revision else{return}
                if let current {
                    let out=try await store.renderStickerArt(origin:key,recipe:current,maxEdge:StickerArtRenderer.previewEdge)
                    try Task.checkCancellation()
                    guard previewEpoch==epoch,token==revision,let image=UIImage(data:out) else {throw PersonalStorageError.invalid}
                    let digest=PersonalStore.digest(out)
                    variants[key]=digest;bitmaps[digest]=image
                } else {
                    guard let original=store.bytes(key),PersonalStore.digest(original)==key else {throw PersonalStorageError.invalid}
                    variants[key]=key
                }
                try Task.checkCancellation()
                guard previewEpoch==epoch,token==revision,let replacement=variants[key] else {return}
                for i in request.source.items.indices where ids.contains(request.source.items[i].id) &&
                    request.source.items[i].artInput(for:current)==key {
                    page.items[i].sticker=replacement
                }
                done+=1
            }
            try Task.checkCancellation()
            guard previewEpoch==epoch,token==revision else {return}
            // Publish the matching preview and readiness together, without animating
            // the complete canvas/accessibility hierarchy during rapid recipe changes.
            var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
            withTransaction(transaction) {
                images=bitmaps;preview=page;readyRevision=token;busy=false
            }
        } catch {
            // A cancelled appearance task must never overwrite a newer preview's state.
            guard previewEpoch==epoch,token==revision else {return}
            busy=false;failure=MomentL10n.text("Unable to render this sticker. Try again.")
        }
    }
    private func save() {
        guard canApply,let preview else {return}
        let ids=selected,current=recipe
        if let configure {
            let variants=Dictionary(uniqueKeysWithValues:preview.items.filter{ids.contains($0.id)}.map{($0.id,$0.sticker)})
            configure(CanvasStickerArtDraft(selected:ids,recipe:current,variants:variants,images:images))
            dismiss();return
        }
        let sources=Set(eligible.filter{ids.contains($0.id)}.map{$0.artInput(for:current)})
        saving=true;failure=nil;done=0;total=sources.count
        saveTask=Task {
            do {
                try await commitCanvasStickerArt(store:store,source:request.source,selected:ids,recipe:current,
                    apply:{try apply(ids,current,$0)},progress:{done=$0})
                saving=false;dismiss()
            } catch {
                saving=false
                if !Task.isCancelled {failure=MomentL10n.text("Unable to save art sticker. Try again.")}
            }
        }
    }
}
