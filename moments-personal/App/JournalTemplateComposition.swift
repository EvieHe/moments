import SwiftUI
import UIKit

struct JournalTemplateRequest: Identifiable {
    let id = UUID()
    let day: String
    let source: PersonalPage
    let keys: [String]
    let initialTemplate: String
    // One identity per selected instance for this preview session, independent
    // of the chosen template or Atlas variation. Existing pages are untouched.
    private let placementIDs:[String:UUID]
    init(day:String,source:PersonalPage,keys:[String],initialTemplate:String) {
        self.day=day;self.source=source;self.keys=keys;self.initialTemplate=initialTemplate
        var ids:[String:UUID]=[:]
        for key in keys where ids[key]==nil { ids[key]=UUID() }
        placementIDs=ids
    }
    func stablePage(_ page:PersonalPage) throws -> PersonalPage {
        guard Array(page.items.prefix(source.items.count))==source.items else {throw PersonalStorageError.invalid}
        var result=page
        let indices=result.items.indices.dropFirst(source.items.count).filter{result.items[$0].isSticker}
        guard indices.map({result.items[$0].collectionStickerID ?? result.items[$0].sticker})==keys,Set(keys).count==keys.count else {throw PersonalStorageError.invalid}
        for i in indices {
            guard let id=placementIDs[result.items[i].collectionStickerID ?? result.items[i].sticker] else {throw PersonalStorageError.invalid}
            result.items[i].id=id
        }
        guard Set(result.items.map(\.id)).count==result.items.count else {throw PersonalStorageError.invalid}
        return result
    }
}

struct JournalTemplateProposal {
    let request: JournalTemplateRequest
    let templateID: String
    let records: [PersonalSticker]
    let page: PersonalPage
}

/// Map the original normalized template layout into independent, normal paper
/// layers. Existing artwork stays intact; continuation sections extend the
/// same logical paper (Diary retains one record per date).
enum JournalTemplateComposition {
    static let choices = [("compression","COMPRESSION"),("objects","OBJECTS"),("food-notes","Food Notes"),(ObjectAtlasPlanner.id,"Object Atlas")]
    static func make(source:PersonalPage,records:[PersonalSticker],aspects:[Double],trims:[TemplateStickerTrim?],
                     template:VectorKitTemplate?,day:String,atlas:Bool=false,atlasShapes:[ObjectAtlasShape?]=[],atlasVariant:Int=0) throws -> PersonalPage {
        guard !records.isEmpty, records.count == aspects.count,records.count==trims.count,
              trims.allSatisfy({ $0?.valid ?? true }),
              aspects.allSatisfy({ $0.isFinite && (0.01...100).contains($0) }) else { throw PersonalStorageError.invalid }
        let input = zip(records,aspects).map { record,ratio in
            VectorKitPlanner.Sticker(mediaID:record.id,visibleSize:CGSize(width:ratio,height:1))
        }
        let planned:[VectorKitPlanner.Page]
        if atlas { planned=try ObjectAtlasPlanner.plan(input,shapes:atlasShapes,variant:atlasVariant) }
        else if let template { planned=try VectorKitPlanner.plan(input,template:template) }
        else { throw VectorKitError.invalidTemplate }
        let occupied=PaperBoardGeometry.occupied(source.items)
        let firstTop:CGFloat = occupied.isNull ? 0 : max(0,occupied.maxY+24)
        let actualDay = PersonalDay.date(day) != nil ? day : PersonalDay.today
        var result=source
        for section in planned {
            let top=firstTop+CGFloat(section.number-1)*(section.canvasSize.height+16)
            let sectionRecords=section.stickers.map { records[$0.selectionIndex] }
            let dates=sectionRecords.map { PersonalDay.date($0.day) != nil ? $0.day : PersonalDay.key($0.created) }.sorted()
            let variables=["date":actualDay,"pageNumber":String(section.number),
                           "startDate":dates.first ?? actualDay,"endDate":dates.last ?? actualDay,
                           "count":String(section.stickers.count)]
            for element in section.elements {
                let rect=element.rect.frame(in:section.canvasSize).offsetBy(dx:0,dy:top)
                var layer:PersonalLayer
                if let id=element.assetId {
                    guard let asset=VectorKitBundle.asset(id), VectorKitBundle.isSupported(asset) else { throw VectorKitError.invalidCatalog }
                    var value=VectorKitBundle.decoration(asset)
                    value.width=Double(rect.width); value.height=Double(rect.height)
                    if id == "c-42", element.rect.fit == "stretch-rule-only" { value.kitStretchRule=true }
                    guard VectorKitBundle.valid(value) else { throw VectorKitError.invalidTemplate }
                    layer=PersonalLayer(sticker:"",at:.center,kind:.decoration)
                    layer.decoration=value;layer.scale=1
                    layer.at=LayerPoint(x:rect.midX/340,y:rect.midY/340)
                } else if let text=element.text {
                    var content=text
                    for (key,value) in variables { content=content.replacingOccurrences(of:"{{"+key+"}}",with:value) }
                    guard !content.contains("{{"), !content.isEmpty else { throw VectorKitError.invalidTemplate }
                    layer=PersonalLayer(sticker:"",at:.center,kind:.text)
                    layer.content=content; layer.primaryNote=false; layer.fontSize=20; layer.templateCompactText=true
                    layer.typeface=element.style=="mono" ? .mono : element.style=="serif" ? .serif : .system
                    layer.bold=element.style=="bold"; layer.italic=element.style=="italic"
                    layer.customInk=JournalRGB(r:25.0/255,g:25.0/255,b:25.0/255)
                    layer.alignment = .leading; layer.autoTextWidth=false
                    let font=JournalTextMetrics.font(size:20,typeface:layer.typeface ?? .system,bold:layer.bold==true,italic:layer.italic==true)
                    let longest=content.components(separatedBy:"\n").map { ($0 as NSString).size(withAttributes:[.font:font]).width }.max() ?? 36
                    layer.textWidth=Double(min(320,max(36,ceil(longest)+12)))
                    let base=layer.logicalSize()
                    let scale=min(rect.width/max(1,base.width),rect.height/max(1,base.height),2.5)
                    guard scale>=0.25 else { throw VectorKitError.invalidTemplate }
                    layer.scale=Double(scale)
                    layer.at=LayerPoint(x:(rect.minX+base.width*scale/2)/340,y:rect.midY/340)
                    // Planned layout and actual render geometry must agree.
                    let fitted=layer.logicalSize()
                    guard fitted.width<=rect.width+0.0001,fitted.height<=rect.height+0.0001 else {
                        throw VectorKitError.invalidTemplate
                    }
                } else { throw VectorKitError.invalidTemplate }
                layer.angle=element.rect.rotation
                result.items.append(layer)
            }
            for placement in section.stickers {
                let record=records[placement.selectionIndex]
                let ratio=aspects[placement.selectionIndex]
                var layer=record.snapshotLayer(source:record.sourcePhoto,at:.center)
                layer.stickerAspect=ratio
                layer.templateStickerTrim=trims[placement.selectionIndex]
                layer.whiteEdge=atlas;layer.edge=atlas ? .white:.original;layer.shadow=false
                if atlas { layer.edgeWidth=1 }
                record.receivedAppearance?.apply(to:&layer)
                let sizing=try placement.editorSizing()
                layer.templateStickerBaseEdge=sizing.baseEdge; layer.scale=sizing.scale
                layer.angle=placement.rotation
                layer.at=LayerPoint(x:placement.center.x/340,y:(placement.center.y+top)/340)
                result.items.append(layer)
            }
        }
        // On a fixed page, fit the newly generated Atlas section into the
        // remaining paper without moving or resizing authored objects.
        if atlas, let board=source.fixedBounds, !result.fitsPaper {
            let indices=result.items.indices.dropFirst(source.items.count)
            let bounds=PaperBoardGeometry.occupied(Array(result.items.dropFirst(source.items.count)))
            let top=max(board.minY+8,firstTop)
            let target=CGRect(x:board.minX+8,y:top,width:board.width-16,height:board.maxY-top-8)
            guard !bounds.isNull,bounds.width>0,bounds.height>0,target.width>0,target.height>0 else {
                throw PersonalStorageError.paperOverflow
            }
            let factor=min(1,target.width/bounds.width,target.height/bounds.height)
            for i in indices {
                let item=result.items[i]
                let scale=item.displayScale*Double(factor)
                guard scale>=0.25,scale<=2.5 else {throw PersonalStorageError.paperOverflow}
                result.items[i].scale=scale
                let x=target.midX+(CGFloat(item.at.x)*340-bounds.midX)*factor
                let y=target.midY+(CGFloat(item.at.y)*340-bounds.midY)*factor
                result.items[i].at=LayerPoint(x:Double(x/340),y:Double(y/340))
            }
            guard result.fitsPaper else {throw PersonalStorageError.paperOverflow}
        }
        guard result.items.allSatisfy({ PaperBoardGeometry.limit.contains($0.at.x) && PaperBoardGeometry.limit.contains($0.at.y) }) else { throw VectorKitError.invalidTemplate }
        return result
    }
}

@MainActor
struct JournalTemplateReview: View {
    let request: JournalTemplateRequest
    @ObservedObject var store:PersonalStore
    let theme:PaperTheme
    let apply:(JournalTemplateProposal,Set<UUID>,StickerArtRecipe?,[String:URL]) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var atlasVariant=0
    @State private var chosen:String
    @State private var proposal:JournalTemplateProposal?
    @State private var error:String?
    @State private var artRequest:CanvasStickerArtRequest?
    @State private var artDraft:CanvasStickerArtDraft?
    @State private var saving=false
    @State private var saveTask:Task<Void,Never>?
    @State private var progress=0
    init(request:JournalTemplateRequest,store:PersonalStore,theme:PaperTheme,
         apply:@escaping(JournalTemplateProposal,Set<UUID>,StickerArtRecipe?,[String:URL])throws->Void) {
        self.request=request;self.store=store;self.theme=theme;self.apply=apply
        _chosen=State(initialValue:request.initialTemplate)
    }
    var body:some View {
        VStack(spacing:10) {
            HStack {
                Button("Cancel") { if saving {saveTask?.cancel()} else {dismiss()} }.frame(minHeight:44)
                Spacer()
                Text("Template preview").font(.headline)
                Spacer()
                Button("Apply") {
                    guard let proposal,proposal.templateID==chosen else { return }
                    if let artDraft {
                        saving=true;progress=0;error=nil
                        saveTask=Task {
                            do {
                                try await commitCanvasStickerArt(store:store,source:proposal.page,selected:artDraft.selected,
                                    recipe:artDraft.recipe,apply:{try apply(proposal,artDraft.selected,artDraft.recipe,$0)},
                                    progress:{progress=$0})
                                saving=false;dismiss()
                            } catch {
                                saving=false
                                if !Task.isCancelled {self.error=error.localizedDescription}
                            }
                        }
                    } else {
                        do { try apply(proposal,[],nil,[:]);dismiss() } catch { self.error=error.localizedDescription }
                    }
                }.frame(minHeight:44).disabled(proposal?.templateID != chosen || saving)
                    .accessibilityIdentifier("apply-vector-template")
            }.padding(.horizontal,20)
            HStack(spacing:6) {
                ForEach(JournalTemplateComposition.choices.indices,id:\.self) { index in
                    let choice=JournalTemplateComposition.choices[index]
                    Button {
                        guard chosen != choice.0 else { return }
                        proposal=nil;error=nil;atlasVariant=0;chosen=choice.0
                    } label: {
                        Text(choice.1).font(.system(size:11,weight:.semibold))
                            .frame(maxWidth:.infinity,minHeight:44)
                            .background(theme.tint.opacity(chosen==choice.0 ? 0.8 : 0.12),in:RoundedRectangle(cornerRadius:10))
                    }.buttonStyle(.plain).accessibilityIdentifier("vector-template-"+choice.0)
                        .accessibilityAddTraits(chosen==choice.0 ? .isSelected : [])
                }
            }.padding(.horizontal,20).disabled(saving)
            if let proposal {
                let ids=Set(proposal.page.items.dropFirst(request.source.items.count).filter{$0.isSticker && $0.locked != true}.map(\.id))
                if !ids.isEmpty {
                    Button {
                        artRequest=CanvasStickerArtRequest(day:request.day,source:proposal.page,
                            initial:artDraft?.selected ?? ids,allowed:ids,
                            initialRecipe:artDraft == nil ? .init():artDraft?.recipe)
                    } label:{
                        Label(MomentL10n.text("Art"),systemImage:"paintbrush.pointed").frame(minHeight:44)
                    }.buttonStyle(.plain).disabled(saving).accessibilityIdentifier("vector-template-art")
                }
                ScrollView {
                    let extent=PaperBoardGeometry.extent(proposal.page.items)
                    let board=PaperBoardGeometry(extent:extent,unit:290/max(1,extent.width))
                    JournalStaticCanvas(page:artDraft?.preview(on:proposal.page) ?? proposal.page,board:board,
                        visibleHeight:board.size.height,images:artDraft?.images ?? [:],store:store)
                        .padding(12).background { PersonalPaper(theme:theme,finish:proposal.page.finish) }
                        .frame(maxWidth:.infinity)
                }.scrollIndicators(.hidden).accessibilityIdentifier("vector-template-preview")
            } else if error == nil {
                Spacer(); ProgressView("Preparing stickers…"); Spacer()
            } else { Spacer() }
            if chosen == ObjectAtlasPlanner.id && request.keys.count>1 {
                Button {
                    proposal=nil;error=nil
                    atlasVariant=(atlasVariant+1)%ObjectAtlasPlanner.variantCount
                } label: {
                    Label(MomentL10n.text("Try another layout"),systemImage:"shuffle")
                        .font(.system(size:14,weight:.medium)).frame(minHeight:44)
                }.buttonStyle(.plain).disabled(proposal==nil || saving)
                    .accessibilityIdentifier("atlas-next-layout").accessibilityValue(String(atlasVariant+1))
            }
            if saving {HStack {ProgressView();Text("\(progress)")}.font(.caption)}
            if let error { Text(error).font(.caption).padding(.horizontal,20) }
            Text("\(request.keys.count) stickers · Editable layers").font(.caption).foregroundStyle(.secondary)
        }.foregroundStyle(theme.ink).padding(.vertical,12)
        .background(Color(red:0.997,green:0.991,blue:0.979).ignoresSafeArea())
        .sheet(item:$artRequest) { art in
            CanvasStickerArtReview(request:art,store:store,theme:theme,configure:{artDraft=$0}) {_,_,_ in
                throw PersonalStorageError.invalid
            }
        }
        .interactiveDismissDisabled(saving)
        .onDisappear {saveTask?.cancel()}
        .task(id:"\(chosen)-\(atlasVariant)") {
            let choice=chosen,variant=atlasVariant
            error=nil
            do {
                let next=try await store.prepareVectorTemplate(request,templateID:choice,atlasVariant:variant)
                guard !Task.isCancelled,chosen==choice,atlasVariant==variant else { return }
                proposal=next
            } catch is CancellationError {} catch {
                guard !Task.isCancelled,chosen==choice,atlasVariant==variant else { return }
                proposal=nil;self.error=error.localizedDescription
            }
        }
    }
}
