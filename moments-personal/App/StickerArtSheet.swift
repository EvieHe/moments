import SwiftUI
import UIKit

/// A normal sheet of the existing sticker detail tool, not an independent
/// creation mode. Preview never writes library state.
@MainActor
struct StickerArtSheet: View {
    let source: Data?
    let currentImage: UIImage?
    let initialRecipe: StickerArtRecipe?
    let ink: Color
    let paper: Color
    let render: (StickerArtRecipe,Int) async throws -> Data
    let save: (Data, StickerArtRecipe) async throws -> Void
    let restore: () throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var recipe=StickerArtRecipe()
    @State private var preview:UIImage?
    @State private var previewRecipe:StickerArtRecipe?
    @State private var failure:String?
    @State private var busy=false
    @State private var saving=false
    @State private var saveTask:Task<Void,Never>?
    @State private var attempt=0
    @State private var originalSelected=false
    @State private var initialized=false
    @State private var activePreview:UUID?
    @State private var previewTask:Task<Void,Never>?
    private var ready:Bool { !busy && !saving && failure==nil && (originalSelected ? source != nil : previewRecipe == recipe && preview != nil) }
    var body: some View {
        NavigationStack {
            GeometryReader {geometry in
                VStack(alignment:.leading,spacing:12) {
                    ZStack {
                        RoundedRectangle(cornerRadius:16).fill(paper)
                        if let preview {
                            // A previous valid result remains visible while a
                            // newer recipe renders; readiness is checked separately.
                            Image(uiImage:preview).resizable().scaledToFit().padding(20)
                        } else if let currentImage {
                            Image(uiImage:currentImage).resizable().scaledToFit().padding(20)
                        } else if let source,let original=UIImage(data:source) {
                            Image(uiImage:original).resizable().scaledToFit().padding(20)
                        }
                        if busy || saving {
                            VStack { HStack { Spacer(); ProgressView().tint(ink) }; Spacer() }
                                .padding(10).allowsHitTesting(false)
                        }
                    }
                    .frame(height:min(250,max(76,geometry.size.height*0.42)))
                    .accessibilityElement(children:.ignore)
                    .accessibilityLabel(MomentL10n.text("Art"))
                    .accessibilityIdentifier("sticker-art-preview")
                    // Only parameters scroll, not the preview. On a compact
                    // device the status and save action keep the same budget.
                    ScrollView {
                        VStack(alignment:.leading,spacing:12) {
                            StickerArtRecipeControls(recipe:originalSelected ? nil:recipe,ink:ink,prefix:"sticker-art-",allowsRestore:true,disabled:saving,previewPaused:busy || saving,previewIdentity:"detail",renderPreview:render) { next in
                                guard next != (originalSelected ? nil:recipe) else {return}
                                previewRecipe=nil;failure=nil;attempt+=1
                                if let next {recipe=next;originalSelected=false} else {originalSelected=true}
                            }
                        }.frame(maxWidth:.infinity,alignment:.leading)
                    }.scrollIndicators(.hidden).frame(maxHeight:.infinity)
                    .accessibilityIdentifier("sticker-art-controls")
                    HStack(spacing: 8) {
                        if let failure {
                            Text(failure).font(.caption).lineLimit(2)
                            Button(MomentL10n.text("Try again")) { attempt+=1 }
                                .font(.caption)
                        }
                    }.frame(height: 36)
                    Button {
                        saveCurrent()
                    } label: {
                        Text(MomentL10n.text("Save art sticker")).font(.system(size:15,weight:.semibold))
                            .frame(maxWidth:.infinity,minHeight:48)
                            .foregroundStyle(paper).background(ink,in:RoundedRectangle(cornerRadius:12))
                    }.buttonStyle(.plain).disabled(!ready)
                        .opacity(ready ? 1:0.45).accessibilityIdentifier("sticker-art-save")
                }.padding(.horizontal,20).padding(.vertical,12)
            }
            .foregroundStyle(ink).background(paper)
            .navigationTitle(MomentL10n.text("Art"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button(MomentL10n.text("Cancel")) { if saving {saveTask?.cancel()} else {dismiss()} } } }
        }.interactiveDismissDisabled(saving)
            .onAppear {
                if !initialized { recipe=initialRecipe ?? StickerArtRecipe();originalSelected=initialRecipe == nil;initialized=true;attempt+=1 }
            }
            .task(id:"\(recipe.cacheKey)|\(attempt)|\(originalSelected)") {
                previewTask?.cancel()
                let task=Task {await refresh()};previewTask=task
                await withTaskCancellationHandler(operation:{await task.value},onCancel:{task.cancel()})
            }
            .task(id:busy ? "\(attempt)|\(recipe.cacheKey)|\(originalSelected)":"idle") {
                guard busy,let token=activePreview else{return}
                do {try await Task.sleep(for:.seconds(25))} catch {return}
                guard !Task.isCancelled,busy,activePreview==token else{return}
                activePreview=nil;previewTask?.cancel();previewTask=nil;busy=false;previewRecipe=nil
                failure=MomentL10n.text("Unable to render this sticker. Try again.")
            }
            .task(id:saving) {
                guard saving else{return}
                do {try await Task.sleep(for:.seconds(60))} catch {return}
                guard !Task.isCancelled,saving else{return}
                failure=MomentL10n.text("Unable to save art sticker. Try again.");saveTask?.cancel()
            }
            .onDisappear {activePreview=nil;previewTask?.cancel();previewTask=nil;saveTask?.cancel() }
    }
    private func refresh() async {
        let current=recipe,revision=attempt,token=UUID()
        activePreview=token
        busy=true;failure=nil;previewRecipe=nil
        if originalSelected {
            if let source,let image=UIImage(data:source) {preview=image}
            else {failure=MomentL10n.text("Unable to render this sticker. Try again.")}
            busy=false;return
        }
        do {
            // Coalesce rapid slider changes; old work is cancelled before render.
            try await Task.sleep(for:.milliseconds(100))
            guard activePreview==token,attempt==revision,source != nil else { throw StickerArtError.invalid }
            let bytes=try await render(current,StickerArtRenderer.previewEdge)
            try Task.checkCancellation()
            guard activePreview==token,recipe==current,attempt==revision,!originalSelected else {return}
            guard let image=UIImage(data:bytes) else {throw StickerArtError.encoding}
            preview=image;previewRecipe=current;busy=false
        } catch {
            // If the current task is canceled while the sheet remains visible,
            // do not leave the preview in a permanent busy state. A recipe
            // change owns a newer task and is intentionally ignored here.
            guard activePreview==token,recipe==current,attempt==revision,!originalSelected else {return}
            busy=false
            failure=MomentL10n.text("Unable to render this sticker. Try again.")
        }
    }
    private func saveCurrent() {
        guard ready,source != nil else {return}
        if originalSelected {
            do {try restore();dismiss()}
            catch {failure=MomentL10n.text("Unable to save art sticker. Try again.")}
            return
        }
        let current=recipe
        saving=true;failure=nil
        saveTask=Task {
            do {
                let bytes=try await render(current,StickerArtRenderer.saveEdge)
                try Task.checkCancellation()
                try await save(bytes,current)
                saving=false;dismiss()
            } catch {
                saving=false
                if !Task.isCancelled {failure=MomentL10n.text("Unable to save art sticker. Try again.")}
            }
        }
    }
}
