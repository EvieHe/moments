import SwiftUI
import UIKit

/// A normal sheet of the existing sticker detail tool, not an independent
/// creation mode. Preview never writes library state.
@MainActor
struct StickerArtSheet: View {
    let source: Data?
    let ink: Color
    let paper: Color
    let render: (StickerArtRecipe,Int) async throws -> Data
    let save: (Data, StickerArtRecipe) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var recipe=StickerArtRecipe()
    @State private var preview:UIImage?
    @State private var previewRecipe:StickerArtRecipe?
    @State private var failure:String?
    @State private var busy=false
    @State private var saving=false
    @State private var saveTask:Task<Void,Never>?
    @State private var attempt=0
    private var ready:Bool { previewRecipe == recipe && preview != nil && !busy && !saving }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    ZStack {
                        RoundedRectangle(cornerRadius:16).fill(paper)
                        if let preview,previewRecipe==recipe {
                            Image(uiImage:preview).resizable().scaledToFit().padding(20)
                        } else if let source,let original=UIImage(data:source) {
                            Image(uiImage:original).resizable().scaledToFit().padding(20).opacity(0.22)
                        }
                        if busy || saving { ProgressView().tint(ink) }
                    }.frame(height:250).accessibilityIdentifier("sticker-art-preview")
                    StickerArtRecipeControls(recipe:recipe,ink:ink,prefix:"sticker-art-",allowsRestore:false,disabled:saving) { next in
                        if let next {recipe=next;previewRecipe=nil}
                    }
                    Text(MomentL10n.text("The original sticker stays in your collection.")).font(.footnote).foregroundStyle(ink.opacity(0.65))
                    if let failure {
                        Text(failure).font(.footnote)
                        Button(MomentL10n.text("Try again")) { attempt+=1 }
                    }
                    Button {
                        saveCurrent()
                    } label: {
                        Text(MomentL10n.text("Save art sticker")).font(.system(size:15,weight:.semibold))
                            .frame(maxWidth:.infinity,minHeight:48)
                            .foregroundStyle(paper).background(ink,in:RoundedRectangle(cornerRadius:12))
                    }.buttonStyle(.plain).disabled(!ready)
                        .opacity(ready ? 1:0.45).accessibilityIdentifier("sticker-art-save")
                }.padding(20)
            }
            .foregroundStyle(ink).background(paper)
            .navigationTitle(MomentL10n.text("Art"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button(MomentL10n.text("Cancel")) { if saving {saveTask?.cancel()} else {dismiss()} } } }
        }.interactiveDismissDisabled(saving)
            .task(id:"\(recipe.cacheKey)|\(attempt)") { await refresh() }
            .onDisappear { saveTask?.cancel() }
    }
    private func refresh() async {
        let current=recipe,revision=attempt
        busy=true;failure=nil;preview=nil;previewRecipe=nil
        do {
            guard source != nil else { throw StickerArtError.invalid }
            let bytes=try await render(current,StickerArtRenderer.previewEdge)
            try Task.checkCancellation()
            guard recipe==current,attempt==revision else {return}
            guard let image=UIImage(data:bytes) else {throw StickerArtError.encoding}
            preview=image;previewRecipe=current;busy=false
        } catch {
            guard !Task.isCancelled,recipe==current,attempt==revision else {return}
            busy=false;failure=MomentL10n.text("Unable to render this sticker. Try again.")
        }
    }
    private func saveCurrent() {
        guard ready,source != nil else {return}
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
