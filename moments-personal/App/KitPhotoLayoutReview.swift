import SwiftUI
import PhotosUI
import UIKit

struct KitPhotoLayoutRequest:Identifiable {
    let id=UUID()
    let day:String
    let source:PersonalPage
}
struct KitPhotoLayoutMedia {
    let key:String
    let bytes:Data
    let aspect:Double
}
struct KitPhotoLayoutProposal {
    let request:KitPhotoLayoutRequest
    let layoutID:String
    let records:[KitPhotoLayoutMedia]
    let page:PersonalPage
    let images:[String:UIImage]
}

/// Optional photo-only tool. Never mixes rectangular media with cutout templates.
@MainActor
struct KitPhotoLayoutReview:View {
    let request:KitPhotoLayoutRequest
    @ObservedObject var store:PersonalStore
    let theme:PaperTheme
    let apply:(KitPhotoLayoutProposal)throws->Void
    @Environment(\.dismiss) private var dismiss
    @State private var chosen="d-01"
    @State private var items:[PhotosPickerItem]=[]
    @State private var proposal:KitPhotoLayoutProposal?
    @State private var error:String?
    @State private var loading=false
    private var assets:[VectorKitCatalog.Asset] {
        (VectorKitBundle.bundledCatalog?.assets ?? []).filter { $0.layout?.valid==true }
    }
    private var slotCount:Int { assets.first { $0.id==chosen }?.layout?.slots.count ?? 1 }
    var body:some View {
        VStack(spacing:12) {
            HStack {
                Button("Cancel") { dismiss() }.frame(minHeight:44)
                Spacer()
                Text("Photo layouts").font(.headline)
                Spacer()
                Button("Apply") {
                    guard let proposal,proposal.layoutID==chosen,!loading else { return }
                    do { try apply(proposal);dismiss() } catch { self.error=error.localizedDescription }
                }.frame(minHeight:44).disabled(proposal?.layoutID != chosen || loading)
                    .accessibilityIdentifier("apply-kit-photo-layout")
            }.padding(.horizontal,20)
            ScrollView(.horizontal) {
                HStack(spacing:10) {
                    ForEach(assets,id:\.id) { asset in
                        Button {
                            guard chosen != asset.id else { return }
                            chosen=asset.id;items=[];proposal=nil;error=nil;loading=false
                        } label: {
                            Image(asset.xcodeAssetName).renderingMode(.original).resizable().scaledToFit()
                                .frame(width:60,height:54).padding(6)
                                .background(theme.tint.opacity(chosen==asset.id ? 0.8:0.12),in:RoundedRectangle(cornerRadius:10))
                        }.buttonStyle(.plain)
                            .accessibilityIdentifier("photo-layout-"+asset.id)
                            .accessibilityLabel(asset.name)
                            .accessibilityAddTraits(chosen==asset.id ? .isSelected:[])
                    }
                }.padding(.horizontal,20)
            }.scrollIndicators(.hidden).accessibilityIdentifier("kit-photo-layout-row")
            PhotosPicker(selection:$items,maxSelectionCount:slotCount,selectionBehavior:.ordered,matching:.images) {
                Label(slotCount==1 ? "Choose one photo":"Choose \(slotCount) photos",systemImage:"photo.on.rectangle")
                    .font(.subheadline.weight(.medium)).frame(minHeight:44)
            }.accessibilityIdentifier("kit-layout-pick-photos").disabled(loading)
            if loading { ProgressView("Preparing photos…") }
            if let proposal,proposal.layoutID==chosen {
                ScrollView {
                    let extent=PaperBoardGeometry.extent(proposal.page.items)
                    let board=PaperBoardGeometry(extent:extent,unit:290/max(1,extent.width))
                    JournalStaticCanvas(page:proposal.page,board:board,visibleHeight:board.size.height,
                                        images:proposal.images,store:store)
                        .padding(12).background { PersonalPaper(theme:theme,finish:proposal.page.finish) }
                        .frame(maxWidth:.infinity)
                }.scrollIndicators(.hidden).accessibilityIdentifier("kit-photo-layout-preview")
            } else { Spacer() }
            if let error { Text(error).font(.caption).padding(.horizontal,20) }
            Text("Each photo stays editable. Original files are kept.").font(.caption).foregroundStyle(.secondary)
        }.foregroundStyle(theme.ink).padding(.vertical,12)
        .background(Color(red:0.997,green:0.991,blue:0.979).ignoresSafeArea())
        .task(id:items) {
            let selected=items,layout=chosen,count=slotCount
            proposal=nil;error=nil;loading=false
            guard !selected.isEmpty else { return }
            guard selected.count==count else {
                error=MomentL10n.text("Select the required number of photos.");return
            }
            loading=true
            do {
                var data:[Data]=[]
                for item in selected {
                    try Task.checkCancellation()
                    guard let bytes=try await item.loadTransferable(type:Data.self),bytes.count<=40_000_000 else { throw PersonalStorageError.invalid }
                    data.append(bytes)
                }
                try Task.checkCancellation()
                guard chosen==layout,items==selected else { return }
                proposal=try store.prepareKitPhotoLayout(request,layoutID:layout,data:data)
                loading=false
            } catch is CancellationError {} catch {
                guard !Task.isCancelled,chosen==layout,items==selected else { return }
                self.error=error.localizedDescription;loading=false
            }
        }
    }
}
