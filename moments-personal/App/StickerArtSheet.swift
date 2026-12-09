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
                        if let preview {
                            // A previous valid result remains visible while a
                            // newer recipe renders; readiness is checked separately.
                            Image(uiImage:preview).resizable().scaledToFit().padding(20)
                        } else if let source,let original=UIImage(data:source) {
                            Image(uiImage:original).resizable().scaledToFit().padding(20)
                        }
                        if busy || saving {
                            VStack { HStack { Spacer(); ProgressView().tint(ink) }; Spacer() }
                                .padding(10).allowsHitTesting(false)
                        }
                    }.frame(height:250).accessibilityIdentifier("sticker-art-preview")
                    Text(MomentL10n.text("Art style")).font(.caption.weight(.medium))
                    choices(StickerArtStyle.allCases,selected:recipe.style) { recipe.style=$0 }
                    Text(MomentL10n.text("Color tone")).font(.caption.weight(.medium))
                    choices(StickerArtTone.allCases,selected:recipe.tone) { recipe.tone=$0 }
                    Text(MomentL10n.text("The original sticker stays in your collection.")).font(.footnote).foregroundStyle(ink.opacity(0.65))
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
                }.padding(20)
            }
            .foregroundStyle(ink).background(paper)
            .navigationTitle(MomentL10n.text("Art"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button(MomentL10n.text("Cancel")) { if saving {saveTask?.cancel()} else {dismiss()} } } }
        }.interactiveDismissDisabled(saving)
            .task(id:"\(recipe.style.rawValue)-\(recipe.tone.rawValue)-\(attempt)") { await refresh() }
            .onDisappear { saveTask?.cancel() }
    }
    private func choices<T:RawRepresentable & Hashable>(_ values:[T],selected:T,choose:@escaping(T)->Void)->some View where T.RawValue==String {
        HStack(spacing:6) {
            ForEach(values,id:\.self) { value in
                Button { choose(value) } label: {
                    Text(MomentL10n.text(value.rawValue)).font(.system(size:11,weight:.medium))
                        .multilineTextAlignment(.center).frame(maxWidth:.infinity,minHeight:46)
                        .background(ink.opacity(value==selected ? 0.14:0.035),in:RoundedRectangle(cornerRadius:9))
                }.buttonStyle(.plain).accessibilityAddTraits(value==selected ? .isSelected:[])
                    .accessibilityIdentifier("sticker-art-"+value.rawValue)
            }
        }.disabled(saving)
    }
    private func refresh() async {
        let current=recipe,revision=attempt
        busy=true;failure=nil;previewRecipe=nil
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
