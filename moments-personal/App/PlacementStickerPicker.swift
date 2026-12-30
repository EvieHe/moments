import SwiftUI

/// A placement has its own identity. The collection is only the source.
@MainActor
struct PlacementStickerPicker:View {
    let store:PersonalStore
    let select:(String)throws->Void
    @Environment(\.dismiss) private var dismiss
    @State private var failure:String?

    var body:some View {
        NavigationStack {
            let records=store.notebook.stickers.values.sorted{$0.created>$1.created}
            ScrollView {
                if let failure {Text(failure).font(.caption)}
                if records.isEmpty {
                    ContentUnavailableView(MomentL10n.text("No stickers yet"),systemImage:"square.stack")
                }
                LazyVGrid(columns:[GridItem(.adaptive(minimum:78))],spacing:14) {
                    ForEach(records) {record in
                        Button {
                            do {try select(record.id)} catch {failure=error.localizedDescription}
                        } label:{
                            JournalThumbnail(store:store,key:record.displayAsset,tier:.small,showProgress:true) {image in
                                Image(uiImage:image).resizable().scaledToFit()
                            }.frame(height:78)
                            .overlay(alignment:.topTrailing) {
                                if record.dynamicSticker != nil {Image(systemName:"livephoto").font(.caption)}
                            }
                        }.buttonStyle(.plain).accessibilityLabel(record.name ?? MomentL10n.text("Sticker"))
                    }
                }
            }.padding(.horizontal).navigationTitle(MomentL10n.text("Stickers"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}}}
        }.presentationDetents([.medium,.large])
    }
}
