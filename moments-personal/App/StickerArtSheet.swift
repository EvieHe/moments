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
    private var ready:Bool { !busy && !saving && (originalSelected ? source != nil && failure == nil : previewRecipe == recipe && preview != nil) }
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
                            Text(MomentL10n.text("Art style")).font(.caption.weight(.medium))
                            Button(MomentL10n.text("Original")) {originalSelected=true}
                                .frame(minHeight:44).accessibilityIdentifier("sticker-art-Original")
                                .accessibilityAddTraits(originalSelected ? .isSelected : []).disabled(saving)
                            choices(StickerArtStyle.allCases,selected:recipe.style) {recipe.style=$0;originalSelected=false}
                            Text(MomentL10n.text("Color tone")).font(.caption.weight(.medium))
                            choices(StickerArtTone.allCases,selected:recipe.tone) {recipe.tone=$0;originalSelected=false}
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
                if !initialized { recipe=initialRecipe ?? StickerArtRecipe();originalSelected=initialRecipe == nil;initialized=true }
            }
            .task(id:"\(recipe.style.rawValue)-\(recipe.tone.rawValue)-\(attempt)-\(originalSelected)") { await refresh() }
            .onDisappear { saveTask?.cancel() }
    }
    private func choices<T:RawRepresentable & Hashable>(_ values:[T],selected:T,choose:@escaping(T)->Void)->some View where T.RawValue==String {
        HStack(spacing:6) {
            ForEach(values,id:\.self) { value in
                Button { choose(value) } label: {
                    Text(MomentL10n.text(value.rawValue)).font(.system(size:11,weight:.medium))
                        .multilineTextAlignment(.center).frame(maxWidth:.infinity,minHeight:46)
                        .background(ink.opacity(!originalSelected && value==selected ? 0.14:0.035),in:RoundedRectangle(cornerRadius:9))
                }.buttonStyle(.plain).accessibilityAddTraits(!originalSelected && value==selected ? .isSelected:[])
                    .accessibilityIdentifier("sticker-art-"+value.rawValue)
            }
        }.disabled(saving)
    }
    private func refresh() async {
        let current=recipe,revision=attempt
        busy=true;failure=nil;previewRecipe=nil
        if originalSelected {
            if let source,let image=UIImage(data:source) {preview=image}
            else {failure=MomentL10n.text("Unable to render this sticker. Try again.")}
            busy=false;return
        }
        do {
            guard source != nil else { throw StickerArtError.invalid }
            let bytes=try await render(current,StickerArtRenderer.previewEdge)
            try Task.checkCancellation()
            guard recipe==current,attempt==revision,!originalSelected else {return}
            guard let image=UIImage(data:bytes) else {throw StickerArtError.encoding}
            preview=image;previewRecipe=current;busy=false
        } catch {
            guard !Task.isCancelled,recipe==current,attempt==revision,!originalSelected else {return}
            busy=false;failure=MomentL10n.text("Unable to render this sticker. Try again.")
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
