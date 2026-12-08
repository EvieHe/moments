import SwiftUI
import UIKit

struct CanvasStickerArtRequest:Identifiable {
    let id=UUID()
    let day:String
    let source:PersonalPage
    let initial:Set<UUID>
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
    @Environment(\.dismiss) private var dismiss
    @State private var selected:Set<UUID>
    @State private var style:StickerArtStyle? = .pastel
    @State private var tone:StickerArtTone = .quiet
    @State private var images:[String:UIImage]=[:]
    @State private var preview:PersonalPage?
    @State private var busy=false
    @State private var saving=false
    @State private var done=0
    @State private var total=0
    @State private var failure:String?
    @State private var attempt=0
    @State private var saveTask:Task<Void,Never>?
    @State private var zoom:CGFloat=1
    init(request:CanvasStickerArtRequest,store:PersonalStore,theme:PaperTheme,applyTitle:String="Apply",
         apply:@escaping(Set<UUID>,StickerArtRecipe?,[String:URL])throws->Void) {
        self.request=request;self.store=store;self.theme=theme;self.apply=apply;self.applyTitle=applyTitle
        _selected=State(initialValue:request.initial)
    }
    private var eligible:[PersonalLayer] {request.source.items.filter{$0.isSticker && $0.locked != true}}
    private var all:Set<UUID> {Set(eligible.map(\.id))}
    private var recipe:StickerArtRecipe? { style.map{StickerArtRecipe(style:$0,tone:tone)} }
    private var revision:String {
        selected.map(\.uuidString).sorted().joined(separator:",")+"|"+(style?.rawValue ?? "Original")+"|"+tone.rawValue+"|\(attempt)"
    }
    private var canApply:Bool {!selected.isEmpty && preview != nil && !busy && !saving && failure==nil}
    var body:some View {
        VStack(spacing:10) {
            HStack {
                Button(MomentL10n.text("Cancel")) {dismiss()}.disabled(saving)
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
                let extent=PaperBoardGeometry.extent(request.source.items)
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
                    .padding(12).background{PersonalPaper(theme:theme,finish:page.finish)}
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
            HStack(spacing:4) {
                choice("Original",active:style==nil) {invalidate();style=nil}
                ForEach(StickerArtStyle.allCases,id:\.self) {value in
                    choice(value.rawValue,active:style==value) {invalidate();style=value}
                }
            }.padding(.horizontal,20).disabled(saving)
            if style != nil {
                HStack(spacing:5) {
                    ForEach(StickerArtTone.allCases,id:\.self) {value in
                        choice(value.rawValue,active:tone==value) {invalidate();tone=value}
                    }
                }.padding(.horizontal,20).disabled(saving)
            }
            if busy || saving {
                HStack {ProgressView();Text("\(done) / \(total)").monospacedDigit()}
                    .font(.caption)
            }
            if let failure {
                Text(failure).font(.caption).padding(.horizontal)
                Button(MomentL10n.text("Try again")) {invalidate();attempt+=1}
            }
            let locked=request.source.items.filter{$0.isSticker && $0.locked == true}.count
            if locked>0 {Text(MomentL10n.text("Locked objects stay in place.")).font(.caption)}
        }
        .foregroundStyle(theme.ink).padding(.vertical,12)
        .background(Color(red:0.997,green:0.991,blue:0.979).ignoresSafeArea())
        .interactiveDismissDisabled(saving)
        .task(id:revision) {await refresh()}
        .onDisappear {saveTask?.cancel()}
    }
    private func choice(_ title:String,active:Bool,action:@escaping()->Void)->some View {
        Button(action:action) {
            Text(MomentL10n.text(title)).font(.system(size:11,weight:.medium))
                .multilineTextAlignment(.center).frame(maxWidth:.infinity,minHeight:44)
                .background(theme.ink.opacity(active ? 0.13:0.04),in:RoundedRectangle(cornerRadius:8))
        }.buttonStyle(.plain)
            .accessibilityIdentifier("canvas-art-"+title)
            .accessibilityAddTraits(active ? .isSelected:[])
    }
    private func invalidate() {preview=nil;images=[:];failure=nil}
    private func refresh() async {
        let token=revision,ids=selected,current=recipe
        preview=nil;images=[:];failure=nil;busy=true;done=0
        let sources=Set(eligible.filter{ids.contains($0.id)}.map{$0.artOriginal ?? $0.sticker}).sorted()
        total=sources.count
        do {
            var variants:[String:String]=[:],bitmaps:[String:UIImage]=[:]
            for key in sources {
                try Task.checkCancellation()
                guard store.bytes(key) != nil else {throw PersonalStorageError.invalid}
                if let current {
                    let out=try await store.renderStickerArt(origin:key,recipe:current,maxEdge:StickerArtRenderer.previewEdge)
                    try Task.checkCancellation()
                    guard token==revision,let image=UIImage(data:out) else {throw PersonalStorageError.invalid}
                    let digest=PersonalStore.digest(out)
                    variants[key]=digest;bitmaps[digest]=image
                } else {variants[key]=key}
                done+=1
            }
            try Task.checkCancellation()
            guard token==revision else {return}
            var page=request.source
            for i in page.items.indices where ids.contains(page.items[i].id) {
                let origin=page.items[i].artOriginal ?? page.items[i].sticker
                if let key=variants[origin] {page.items[i].sticker=key}
            }
            images=bitmaps;preview=page;busy=false
        } catch {
            guard !Task.isCancelled,token==revision else {return}
            busy=false;failure=MomentL10n.text("Unable to render this sticker. Try again.")
        }
    }
    private func save() {
        guard canApply else {return}
        let ids=selected,current=recipe
        let sources=Set(eligible.filter{ids.contains($0.id)}.map{$0.artOriginal ?? $0.sticker}).sorted()
        saving=true;failure=nil;done=0;total=sources.count
        saveTask=Task {
            let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
            defer {try? FileManager.default.removeItem(at:directory)}
            do {
                try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
                var files:[String:URL]=[:]
                if let current {
                    for key in sources {
                        try Task.checkCancellation()
                        let out=try await store.renderStickerArt(origin:key,recipe:current,maxEdge:StickerArtRenderer.saveEdge)
                        try Task.checkCancellation()
                        let url=directory.appendingPathComponent(key)
                        try out.write(to:url,options:.atomic);files[key]=url;done+=1
                    }
                }
                try Task.checkCancellation()
                try apply(ids,current,files)
                saving=false;dismiss()
            } catch {
                saving=false
                if !Task.isCancelled {failure=MomentL10n.text("Unable to save art sticker. Try again.")}
            }
        }
    }
}
