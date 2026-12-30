import SwiftUI
import PhotosUI
import Photos
import AVFoundation
import ImageIO

enum JournalLayoutImportMode {case photo,sticker}

struct JournalImportSelection {
    let provider:NSItemProvider
    let assetID:String?
    var sweepAsset=false
}

struct JournalImportCapacity {
    let limit:Int
    let library:Int
    let captured:Int
    var remaining:Int {max(0,limit-library-captured)}
    var pickerLimit:Int {max(1,limit-captured)}
    var valid:Bool {library>=0 && captured>=0 && library+captured<=limit}
    var canContinue:Bool {valid && library+captured>0}
}

/// A system picker child, not a second photo library. The coordinator retains
/// providers for the selected IDs when an incremental callback omits them.
private struct JournalSystemInlinePhotoPicker: UIViewControllerRepresentable {
    let limit:Int
    let mixed:Bool
    var photosOnly=false
    var preselected:[JournalImportSelection]=[]
    let changed:([JournalImportSelection])->Void
    final class Host:UIViewController {
        var picker:PHPickerViewController?
    }
    final class Coordinator:NSObject,PHPickerViewControllerDelegate {
        var changed:([JournalImportSelection])->Void
        var cache:[String:JournalImportSelection]=[:]
        var limit:Int
        init(limit:Int,changed:@escaping([JournalImportSelection])->Void) {self.limit=limit;self.changed=changed}
        func picker(_ picker:PHPickerViewController,didFinishPicking results:[PHPickerResult]) {
            var next:[String:JournalImportSelection]=[:]
            let providers=results.map { result -> JournalImportSelection in
                guard let id=result.assetIdentifier else{return JournalImportSelection(provider:result.itemProvider,assetID:nil)}
                let selection=result.itemProvider.registeredTypeIdentifiers.isEmpty ? (cache[id] ?? JournalImportSelection(provider:result.itemProvider,assetID:id)):JournalImportSelection(provider:result.itemProvider,assetID:id)
                next[id]=selection
                return selection
            }
            cache=next;changed(providers)
        }
    }
    func makeCoordinator()->Coordinator {
        let coordinator=Coordinator(limit:limit,changed:changed)
        for item in preselected {if let id=item.assetID {coordinator.cache[id]=item}}
        return coordinator
    }
    func makeUIViewController(context:Context)->Host {
        let host=Host()
        var config=PHPickerConfiguration(photoLibrary:.shared())
        config.selectionLimit=max(1,limit)
        config.selection = .continuous
        config.preselectedAssetIdentifiers=preselected.compactMap(\.assetID)
        config.filter=photosOnly ? .images : (mixed ? .any(of:[.images,.livePhotos,.videos]):.livePhotos)
        config.preferredAssetRepresentationMode = .current
        config.disabledCapabilities = .selectionActions
        let picker=PHPickerViewController(configuration:config)
        picker.delegate=context.coordinator
        host.addChild(picker)
        host.view.addSubview(picker.view)
        picker.view.translatesAutoresizingMaskIntoConstraints=false
        NSLayoutConstraint.activate([
            picker.view.topAnchor.constraint(equalTo:host.view.topAnchor),
            picker.view.bottomAnchor.constraint(equalTo:host.view.bottomAnchor),
            picker.view.leadingAnchor.constraint(equalTo:host.view.leadingAnchor),
            picker.view.trailingAnchor.constraint(equalTo:host.view.trailingAnchor)
        ])
        picker.didMove(toParent:host)
        host.picker=picker
        return host
    }
    func updateUIViewController(_ host:Host,context:Context) {
        context.coordinator.changed=changed
        guard context.coordinator.limit != limit else{return}
        context.coordinator.limit=limit
        var update=PHPickerConfiguration.Update()
        update.selectionLimit=max(1,limit)
        host.picker?.updatePicker(using:update)
    }
}

/// The system picker is always available, without requesting extra photo
/// access. Full-library users can sweep the visible grid directly; the native
/// picker still owns search, albums, selected/featured and privacy selection.
@MainActor
struct JournalInlinePhotoPicker:View {
    let limit:Int
    let mixed:Bool
    var photosOnly=false
    var preselected:[JournalImportSelection]=[]
    let changed:([JournalImportSelection])->Void
    @Environment(\.scenePhase) private var phase
    @State private var system=false
    @State private var systemEpoch=UUID()
    @State private var authorized=false
    @State private var current:[JournalImportSelection]=[]
    @State private var initialized=false
    init(limit:Int,mixed:Bool,photosOnly:Bool=false,preselected:[JournalImportSelection]=[],changed:@escaping([JournalImportSelection])->Void) {
        self.limit=limit;self.mixed=mixed;self.photosOnly=photosOnly;self.preselected=preselected;self.changed=changed
        _current=State(initialValue:preselected)
        _authorized=State(initialValue:PHPhotoLibrary.authorizationStatus(for:.readWrite) == .authorized)
    }
    private var canSweep:Bool {authorized && limit>1 && current.allSatisfy{$0.assetID != nil}}

    var body:some View {
        VStack(spacing:0) {
            if canSweep {
                HStack {
                    Spacer()
                    Button {
                        system.toggle();systemEpoch=UUID()
                    } label:{
                        Label(system ? studioText("连续选择","Sweep select"):studioText("相册与搜索","Albums & search"),
                              systemImage:system ? "square.grid.3x3":"photo.on.rectangle")
                            .font(.caption.weight(.medium))
                            .frame(minHeight:36)
                    }.buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityIdentifier("import-switch-photo-picker")
                }.padding(.horizontal,16)
            }
            if canSweep && !system {
                JournalSweepPhotoGrid(limit:limit,mixed:mixed,photosOnly:photosOnly,selection:current) {next in
                    current=next;changed(next)
                }
            } else {
                JournalSystemInlinePhotoPicker(limit:limit,mixed:mixed,photosOnly:photosOnly,preselected:current) {next in
                    current=next;changed(next)
                }.id(systemEpoch)
            }
        }
        .onAppear {
            if !initialized {initialized=true}
            refreshAuthorization()
        }
        .onChange(of:phase) {_,next in if next == .active {refreshAuthorization()}}
    }

    private func refreshAuthorization() {
        let allowed=PHPhotoLibrary.authorizationStatus(for:.readWrite) == .authorized
        if authorized != allowed {authorized=allowed;systemEpoch=UUID()}
        if !allowed {system=true}
        else if current.isEmpty {system=false}
    }
}

@MainActor
private struct JournalSweepPhotoGrid:View {
    let limit:Int
    let mixed:Bool
    let photosOnly:Bool
    let selection:[JournalImportSelection]
    let changed:([JournalImportSelection])->Void
    @State private var assets:PHFetchResult<PHAsset>?
    @State private var controller=StickerSweepController()
    @Environment(\.scenePhase) private var phase
    private var selected:Set<String>{Set(selection.compactMap(\.assetID))}
    private var selectionBinding:Binding<Set<String>> {
        Binding(get:{selected},set:{apply($0)})
    }
    private func apply(_ proposed:Set<String>) {
        var next=selection.filter{item in item.assetID.map(proposed.contains) ?? true}
        var seen=Set(next.compactMap(\.assetID))
        // The physical sweep order wins even when UIKit jumps several cells.
        let order=controller.visitOrder+proposed.sorted()
        for key in order where proposed.contains(key) && !seen.contains(key) && next.count<limit {
            seen.insert(key)
            next.append(.init(provider:NSItemProvider(),assetID:key,sweepAsset:true))
        }
        changed(next)
    }
    private func toggle(_ key:String) {
        guard !controller.suppressTap else{return}
        var next=selected
        if next.contains(key) {next.remove(key)}
        else if selection.count<limit {next.insert(key)}
        else{return}
        apply(next)
        UISelectionFeedbackGenerator().selectionChanged()
    }
    private func fetch() {
        guard PHPhotoLibrary.authorizationStatus(for:.readWrite) == .authorized else{assets=nil;return}
        let options=PHFetchOptions()
        options.sortDescriptors=[NSSortDescriptor(key:"creationDate",ascending:false)]
        if photosOnly {options.predicate=NSPredicate(format:"mediaType == %d",PHAssetMediaType.image.rawValue)}
        else if !mixed {
            options.predicate=NSPredicate(format:"mediaType == %d AND (mediaSubtype & %d) != 0",PHAssetMediaType.image.rawValue,PHAssetMediaSubtype.photoLive.rawValue)
        } else {
            options.predicate=NSPredicate(format:"mediaType == %d OR mediaType == %d",PHAssetMediaType.image.rawValue,PHAssetMediaType.video.rawValue)
        }
        assets=PHAsset.fetchAssets(with:options)
    }
    var body:some View {
        GeometryReader {geometry in
            ScrollView {
                if let assets,assets.count>0 {
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:3),spacing:2) {
                        ForEach(0..<assets.count,id:\.self) {index in
                            let asset=assets.object(at:index),key=asset.localIdentifier
                            let number=selection.firstIndex(where:{$0.assetID==key}).map{$0+1}
                            Button {toggle(key)} label:{
                                JournalSweepPhotoCell(asset:asset,number:number)
                            }.buttonStyle(.plain)
                                .background(StickerSweepFrame(id:key))
                                .accessibilityLabel(studioText("照片","Photo")+" \(index+1)")
                                .accessibilityAddTraits(number != nil ? .isSelected:[])
                                .accessibilityIdentifier("import-sweep-photo-\(index)")
                        }
                    }.background(StickerSweepProbe(controller:controller,selection:selectionBinding,enabled:phase == .active))
                } else {
                    Text(studioText("没有可选的照片","No available photos")).foregroundStyle(.secondary)
                        .font(.subheadline).frame(maxWidth:.infinity,minHeight:96)
                }
            }
            .coordinateSpace(name:StickerSweepFrame.space)
            .onPreferenceChange(StickerSweepFrames.self) {frames in
                controller.viewport=CGRect(origin:.zero,size:geometry.size)
                if let next=controller.updateFrames(frames) {apply(next)}
            }
        }.onAppear(perform:fetch)
            .onChange(of:phase) {_,next in
                if next != .active {if let baseline=controller.cancel() {apply(baseline)}}
                else {fetch()}
            }
            .onDisappear {controller.abandon()}
    }
}

@MainActor
private struct JournalSweepPhotoCell:View {
    let asset:PHAsset
    let number:Int?
    @State private var image:UIImage?
    @State private var request:PHImageRequestID?
    @State private var thumbnailEpoch=UUID()
    var body:some View {
        Color.secondary.opacity(0.08)
            .aspectRatio(1,contentMode:.fit)
            .overlay {
                GeometryReader {geometry in
                    if let image {Image(uiImage:image).resizable().scaledToFill()
                        .frame(width:geometry.size.width,height:geometry.size.height).clipped()}
                }
            }
            .overlay(alignment:.topTrailing) {
                ZStack {
                    Circle().fill(number==nil ? Color.black.opacity(0.20):Color.accentColor)
                    Circle().strokeBorder(.white,lineWidth:1.5)
                    if let number {Text("\(number)").font(.caption2.weight(.semibold)).foregroundStyle(.white)}
                }.frame(width:23,height:23).padding(5)
            }
            .overlay(alignment:.bottomLeading) {
                if asset.mediaType == .video || asset.mediaSubtypes.contains(.photoLive) {
                    Image(systemName:asset.mediaType == .video ? "video.fill":"livephoto")
                        .font(.caption2.weight(.semibold)).foregroundStyle(.white)
                        .shadow(radius:2).padding(5)
                }
            }
            .onAppear {
                let options=PHImageRequestOptions()
                options.deliveryMode = .opportunistic;options.resizeMode = .fast;options.isNetworkAccessAllowed=true
                let epoch=UUID();thumbnailEpoch=epoch
                request=PHImageManager.default().requestImage(for:asset,targetSize:CGSize(width:320,height:320),contentMode:.aspectFill,options:options) {value,_ in
                    Task { @MainActor in if thumbnailEpoch==epoch,let value {image=value} }
                }
            }
            .onDisappear {
                if let request {PHImageManager.default().cancelImageRequest(request)}
                thumbnailEpoch=UUID();request=nil;image=nil
            }
    }
}

struct JournalImportRequest:Identifiable {
    let id=UUID()
    let day:String
    let preferred:NotebookRef?
    var collectsStickers=false
    var recordsDaily=false
    var collectionScope:UUID?=nil
    var creation:JournalCreationEntry?=nil
    var reuseIDs:[String]=[]
    var dailyRecords:[DailyStickerRecord]=[]
    var month:JournalCreationMonth?=nil
    var initialPet:PetLifeTemplate?=nil
    var immersiveGlass=false
}

struct JournalImportedPage {
    let key:String
    let layers:[PersonalLayer]
    var pendingTemplate:MomentTemplate?=nil
    var expectedPage:PersonalPage?=nil
    var previewedTrayCount:Int?=nil
}

/// Keep previews small and separate from original import bytes. The system
/// picker owns library previews; only in-app camera captures need our decode.
enum JournalImportPreview {
    static func thumbnail(_ data:Data,maxPixel:Int=160)->CGImage? {
        guard let source=CGImageSourceCreateWithData(data as CFData,[kCGImageSourceShouldCache:false] as CFDictionary) else{return nil}
        return CGImageSourceCreateThumbnailAtIndex(source,0,[
            kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceCreateThumbnailWithTransform:true,
            kCGImageSourceThumbnailMaxPixelSize:max(1,min(512,maxPixel)),
            kCGImageSourceShouldCacheImmediately:true
        ] as CFDictionary)
    }
}

struct JournalImportProgress:Equatable {
    let total:Int
    let completed:Int
    var fraction:Double {Double(min(max(0,completed),max(0,total)))/Double(max(1,total))}
}

@MainActor
private struct JournalImportCapture:Identifiable {
    let id=UUID()
    let media:PickedPaperBackground
    let thumbnail:UIImage?
}

private struct JournalImportBookRow:Identifiable {
    let ref:NotebookRef
    let name:String
    let coverKey:String?
    let ratio:JournalPaperRatio
    let preferred:Bool
    var id:String {ref.id}
}

struct JournalSubjectReviewID:Hashable,Comparable {
    let source:Int
    let ordinal:Int
    static func <(lhs:Self,rhs:Self)->Bool {
        lhs.source == rhs.source ? lhs.ordinal < rhs.ordinal : lhs.source < rhs.source
    }
}

struct JournalSubjectReviewSelection {
    private(set) var available:Set<JournalSubjectReviewID>=[]
    private(set) var selected:Set<JournalSubjectReviewID>=[]
    private(set) var explicitSingleChoice=false
    private(set) var autoSelectNew=true
    mutating func replace(source:Int,count:Int,limit:Int=Int.max) {
        let next=Set((0..<max(0,count)).map{JournalSubjectReviewID(source:source,ordinal:$0)})
        let old=available.filter{$0.source==source}
        selected.subtract(old.subtracting(next))
        available.subtract(old);available.formUnion(next)
        if limit==1 {
            if !explicitSingleChoice {selected=available.count==1 ? available:[]}
            else {selected.formIntersection(available)}
        } else if !autoSelectNew {return}
        else if limit == JournalFreeStickerImport.limit {
            let room=max(0,limit-selected.count)
            selected.formUnion(next.subtracting(old).sorted().prefix(room))
        } else {selected.formUnion(next.subtracting(old))}
    }
    mutating func restore(_ ids:Set<JournalSubjectReviewID>,explicitSingleChoice:Bool,autoSelectNew:Bool=true) {
        selected=available.intersection(ids)
        self.explicitSingleChoice=explicitSingleChoice
        self.autoSelectNew=autoSelectNew
    }
    mutating func toggle(_ id:JournalSubjectReviewID,limit:Int) {
        guard available.contains(id) else{return}
        if limit==1 {
            explicitSingleChoice=true
            selected=selected == [id] ? []:[id]
        } else if selected.contains(id) {selected.remove(id)}
        else if limit != JournalFreeStickerImport.limit || selected.count < limit {selected.insert(id)}
    }
    mutating func toggleAll(limit:Int=Int.max) {
        let maximum=min(limit,available.count)
        let deselect=selected.count == maximum
        autoSelectNew = !deselect
        selected = deselect ? []:Set(available.sorted().prefix(maximum))
    }
    var ordered:[JournalSubjectReviewID] {selected.sorted()}

    /// Multiple separated subjects can belong to one selected photo.
    /// Preserve the user's source order without collapsing distinct cutouts.
    static func groupedPermutation<Key:Hashable>(preferred:[Key],canonical:[Key])->[Int] {
        let groups=Dictionary(grouping:canonical.indices,by:{canonical[$0]})
        var seen=Set<Key>(),order:[Int]=[]
        for key in preferred+canonical where seen.insert(key).inserted {
            order.append(contentsOf:groups[key] ?? [])
        }
        return order
    }
}

/// Batch preference and individual intent are separate from generated media.
/// Switching type never makes an earlier result eligible for the new intent.
struct JournalSubjectMotionChoice: Equatable {
    var batch: Bool? = nil
    var overrides: [JournalSubjectReviewID:Bool] = [:]
    func motion(_ id: JournalSubjectReviewID, defaultMotion: Bool) -> Bool {
        overrides[id] ?? batch ?? defaultMotion
    }
    mutating func setBatch(_ value: Bool) {
        batch=value;overrides.removeAll()
    }
    mutating func toggle(_ id: JournalSubjectReviewID, defaultMotion: Bool) {
        overrides[id] = !motion(id,defaultMotion:defaultMotion)
    }
    func matches(_ media: JournalLayoutPreparedMedia, id: JournalSubjectReviewID, defaultMotion: Bool) -> Bool {
        switch media {
        case .sticker(.motion): return motion(id,defaultMotion:defaultMotion)
        case .sticker(.still): return !motion(id,defaultMotion:defaultMotion)
        case .photo: return false
        }
    }
}

struct JournalSubjectReviewModePicker: View {
    let motion: Bool
    let change: (Bool)->Void
    var body: some View {
        Picker(studioText("生成方式","Sticker type"),selection:Binding(get:{motion},set:change)) {
            Text(studioText("静态贴纸","Still stickers")).tag(false)
            Text(studioText("动态贴纸","Dynamic stickers")).tag(true)
        }.pickerStyle(.segmented)
            .accessibilityIdentifier("subject-review-motion-mode")
    }
}

struct JournalSubjectReviewTile:Identifiable {
    let id:JournalSubjectReviewID
    let preview:CGImage?
    let motion:Bool
    let original:Bool
    var failed=false
    var relativeEdge:Double?=nil
    var motionSelectable=false
}

struct JournalSubjectReviewGrid:View {
    let tiles:[JournalSubjectReviewTile]
    let selected:Set<JournalSubjectReviewID>
    let toggle:(JournalSubjectReviewID)->Void
    var toggleMotion:((JournalSubjectReviewID)->Void)?=nil
    private let columns=Array(repeating:GridItem(.flexible(minimum:44),spacing:8),count:4)
    var body:some View {
        LazyVGrid(columns:columns,spacing:8) {
            ForEach(tiles) {tile in
                JournalSubjectReviewCell(tile:tile,chosen:selected.contains(tile.id),toggle:{toggle(tile.id)})
                    .overlay(alignment:.bottomLeading) {
                        if tile.motionSelectable,let toggleMotion {
                            Button {toggleMotion(tile.id)} label:{
                                Image(systemName:tile.motion ? "livephoto":"photo")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Color.primary)
                                    .frame(width:40,height:40)
                                    .background(.regularMaterial,in:Circle())
                                    .padding(2)
                            }.buttonStyle(.plain)
                                .accessibilityLabel(tile.motion ? studioText("改为静态贴纸","Switch to still sticker"):studioText("改为动态贴纸","Switch to dynamic sticker"))
                                .accessibilityIdentifier("subject-review-motion-\(tile.id.source)-\(tile.id.ordinal)")
                        }
                    }
            }
        }
    }
}

private struct JournalSubjectReviewCell:View {
    let tile:JournalSubjectReviewTile
    let chosen:Bool
    let toggle:()->Void
    private var label:String {
        let name=studioText("主体","Subject")
        let number="\(tile.id.source+1)-\(tile.id.ordinal+1)"
        let status=tile.failed ? studioText("跟踪失败","Tracking failed"):""
        return [name,number,status].filter{!$0.isEmpty}.joined(separator:" ")
    }
    private var mediaSymbol:String {
        if tile.failed {return "exclamationmark.circle"}
        return tile.motion ? "livephoto":"photo"
    }
    var body:some View {
        Button(action:toggle) {
            Color.clear.aspectRatio(1,contentMode:.fit)
                .overlay { artwork }
                .background(Color.secondary.opacity(0.06),in:RoundedRectangle(cornerRadius:10))
                .overlay(alignment:.topTrailing) { checkmark }
                .overlay(alignment:.bottomLeading) { mediaBadge }
                .opacity(chosen ? 1:0.58)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(label)
            .accessibilityAddTraits(chosen ? .isSelected:[])
            .accessibilityIdentifier("subject-review-\(tile.id.source)-\(tile.id.ordinal)")
    }
    @ViewBuilder private var artwork:some View {
        if let preview=tile.preview {
            GeometryReader { proxy in
                let ratio=min(1,max(0.08,(tile.relativeEdge ?? 108.8)/108.8))
                Image(decorative:preview,scale:1).resizable().scaledToFit()
                    .frame(width:max(1,(proxy.size.width-14)*ratio),height:max(1,(proxy.size.height-14)*ratio))
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        } else {Image(systemName:"photo").foregroundStyle(.secondary)}
    }
    private var checkmark:some View {
        Image(systemName:chosen ? "checkmark.circle.fill":"circle")
            .font(.system(size:18,weight:.medium))
            .foregroundStyle(chosen ? Color.accentColor:Color.secondary)
            .background(Color(uiColor:.systemBackground),in:Circle()).padding(4)
    }
    @ViewBuilder private var mediaBadge:some View {
        if !tile.motionSelectable && (tile.failed || tile.motion || tile.original) {
            Image(systemName:mediaSymbol)
                .foregroundStyle(tile.failed ? Color.orange:Color.primary)
                .font(.caption2).padding(4).background(.regularMaterial,in:Circle()).padding(3)
        }
    }
}

struct JournalSubjectReviewHeader:View {
    let found:Int
    let selected:Int
    let allSelected:Bool
    let showToggle:Bool
    let disabled:Bool
    let toggle:()->Void
    private var summary:String {
        let foundText=studioText("已识别","Found")
        let selectedText=studioText("已选","Selected")
        return "\(foundText) \(found) · \(selectedText) \(selected)"
    }
    var body:some View {
        HStack {
            Text(summary).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            Spacer(minLength:8)
            if showToggle {
                Button(allSelected ? studioText("取消全选","Deselect all"):studioText("全选","Select all"),action:toggle)
                    .font(.subheadline.weight(.medium)).frame(minHeight:44).disabled(disabled)
            }
        }.padding(.horizontal,16)
    }
}

struct JournalSubjectTrackRecovery:View {
    let id:JournalSubjectReviewID
    let disabled:Bool
    let still:()->Void
    let retry:()->Void
    let manual:()->Void
    private var title:String {
        let subject=studioText("主体","Subject")
        let failure=studioText("跟踪失败","Tracking failed")
        return "\(subject) \(id.source+1)-\(id.ordinal+1) · \(failure)"
    }
    var body:some View {
        VStack(alignment:.leading,spacing:4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            ViewThatFits(in:.horizontal) {
                HStack(spacing:12) {actions}
                VStack(alignment:.leading,spacing:0) {actions}
            }
        }.disabled(disabled)
    }
    @ViewBuilder private var actions:some View {
        Button(studioText("转为静态贴纸","Use still sticker"),action:still).frame(minHeight:44)
        Button(studioText("重试","Retry"),action:retry).frame(minHeight:44)
        Button(studioText("调整主体","Adjust subject"),action:manual).frame(minHeight:44)
    }
}

/// A disk-backed batch adapter uses the same selection contract and artwork
/// grid as the native picker flow. It never writes into the store.
struct JournalLegacySubjectReview {
    let title:String
    var tiles:[JournalSubjectReviewTile]=[]
    var selection=JournalSubjectReviewSelection()
    var completed=0
    let total:Int
    var unavailable=0
    var ready=false
    var saving=false
    var saveMessage:String?
}

struct JournalLegacySubjectReviewDrawer:View {
    let review:JournalLegacySubjectReview
    let toggle:(JournalSubjectReviewID)->Void
    let toggleAll:()->Void
    let confirm:()->Void
    let retry:()->Void
    let cancel:()->Void

    var body:some View {
        GeometryReader {geometry in
            ZStack(alignment:.bottom) {
                Color.black.opacity(0.14).ignoresSafeArea()
                content
                    .frame(height:min(max(280,geometry.size.height*0.58),geometry.size.height))
                    .background(Color(uiColor:.systemBackground),in:RoundedRectangle(cornerRadius:22))
                    .accessibilityElement(children:.contain)
            }
        }
    }
    private var content:some View {
        VStack(spacing:0) {
            Capsule().fill(Color.secondary.opacity(0.35)).frame(width:32,height:4).padding(.top,9)
            titleBar
            JournalSubjectReviewHeader(found:review.tiles.count,selected:review.selection.selected.count,
                allSelected:review.selection.selected==review.selection.available,showToggle:!review.tiles.isEmpty,
                disabled:review.saving,toggle:toggleAll)
            ScrollView {
                VStack(spacing:12) {
                    JournalSubjectReviewGrid(tiles:review.tiles,selected:review.selection.selected,toggle:toggle)
                    status
                }.padding(.horizontal,16).padding(.vertical,8)
            }.scrollIndicators(.hidden)
            footer
        }
    }
    private var titleBar:some View {
        HStack {
            Button(action:cancel) {Image(systemName:"xmark").frame(width:44,height:44)}
                .accessibilityLabel(MomentL10n.text("Cancel"))
            Spacer()
            Text(studioText("贴纸预览","Preview stickers")).font(.headline)
            Spacer()
            Color.clear.frame(width:44,height:44)
        }.padding(.horizontal,12)
    }
    @ViewBuilder private var status:some View {
        if review.saving {
            ProgressView()
            Text(studioText("正在保存","Saving")).font(.caption).foregroundStyle(.secondary)
        } else if !review.ready {
            ProgressView(value:Double(review.completed),total:Double(max(1,review.total)))
            Text(studioText("正在提取主体","Extracting subjects")+" \(review.completed)/\(review.total)")
                .font(.caption).foregroundStyle(.secondary)
        }
        if let message=review.saveMessage {Text(message).font(.caption).foregroundStyle(.secondary)}
        if review.unavailable>0 {
            Text(studioText("未能提取的素材","Items without subjects")+" \(review.unavailable)")
                .font(.caption).foregroundStyle(.secondary)
            if review.ready && review.saveMessage==nil {
                Button(studioText("重试失败项","Retry unavailable items"),action:retry).frame(minHeight:44)
            }
        }
    }
    private var footer:some View {
        Button(action:confirm) {
            Text("\(review.title) (\(review.selection.selected.count))")
                .font(.body.weight(.semibold)).frame(maxWidth:.infinity,minHeight:44)
        }.buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius:12))
            .disabled(!review.ready || review.selection.selected.isEmpty)
            .accessibilityIdentifier("subject-review-confirm")
            .padding(.horizontal,16).padding(.vertical,12)
    }
}

@MainActor
struct JournalNewPageImportFlow:View {
    @ObservedObject var store:PersonalStore
    let request:JournalImportRequest
    let commit:(NotebookRef,JournalBook?,[PickedPaperBackground])throws->Void
    let close:()->Void
    var requiresNotebook=true
    var mixed=true
    var limit=12
    var photosOnly=false
    // Only paper imports opt in. Global creation and replacement retain their existing flow.
    var onCreation:((JournalCreationSubmission)throws->[String])?=nil
    var onLayoutSelection:(([JournalImportSelection],[PickedPaperBackground],JournalLayoutImportMode)->Bool)?=nil
    var onSubjectSelection:(([JournalLayoutPreparedMedia])throws->Void)?=nil
    var extractOnly=false
    var subjectSelectionLimit=12
    var onOpenDailyJournal: (() -> Void)? = nil
    var templateFillRemaining:Int? = nil
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var sheetSurface:Color {
        inCreation && !reduceTransparency ? .clear:Color(uiColor:.systemBackground)
    }
    @ViewBuilder private var creationSurface:some View {
        if inCreation && !reduceTransparency {
            let tone=store.notebook.spacePalette?.control.color ?? store.notebook.theme.tint
            Rectangle().fill(.ultraThinMaterial)
                .overlay(tone.opacity(request.immersiveGlass ? 0.035 : 0.07))
                .overlay(alignment:.top) {
                    LinearGradient(colors:[Color.white.opacity(0.32),.clear],startPoint:.top,endPoint:.bottom)
                        .frame(height:1).allowsHitTesting(false)
                }.ignoresSafeArea()
        } else {Color(uiColor:.systemBackground).ignoresSafeArea()}
    }
    @State private var reviewingExistingSubjects=false
    @State private var providers:[JournalImportSelection]=[]
    @State private var shots:[JournalImportCapture]=[]
    @State private var bookRows:[JournalImportBookRow]=[]
    @State private var preparingShot=false
    @State private var committing=false
    @State private var saveError=false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var step=0
    @State private var camera=false
    @State private var permission=false
    @State private var task:Task<Void,Never>?
    @State private var ordered=PersonalStore.OrderedLayoutImport()
    @State private var missing:[Int]=[]
    @State private var overBudget:Set<Int>=[]
    @State private var frozenProviders:[JournalImportSelection]=[]
    @State private var frozenShots:[PickedPaperBackground]=[]
    private enum CreationSourceKey:Hashable {
        case photo(String),provider(ObjectIdentifier),camera(UUID)
    }
    private enum CreationSource {
        case provider(JournalImportSelection),camera(PickedPaperBackground)
    }
    @State private var sourceOrder:[CreationSourceKey]=[]
    @State private var acceptedPartialSources:[CreationSourceKey]?
    private enum TemplatePick:Hashable {case original(CreationSourceKey),sticker(String)}
    @State private var templatePickOrder:[TemplatePick]=[]
    @State private var frozenSources:[CreationSource]=[]
    @State private var destination:NotebookRef?
    @State private var newBook:JournalBook?
    @State private var name=""
    @State private var ratio:JournalPaperRatio = .newNotebook
    @State private var finish:PaperFinish = .fine
    @State private var progress=0
    @State private var errorMessage:String?
    @State private var loadError=false
    @State private var token=UUID()
    @State private var finished=false
    private var count:Int {providers.count+shots.count}
    private var itemLimit:Int {
        if inCreation && purpose.extracts {return JournalFreeStickerImport.limit}
        if v4Work && fillSelection {
            // A smaller recipe/period does not retroactively invalidate
            // already chosen media. It only prevents additional selection.
            return max(count,JournalCreationCapacity.photoLimit(stickers:stickerIDs.count,templateCapacity:recipe?.capacity ?? limit))
        }
        if v4Work {return JournalCreationCapacity.photoLimit(stickers:stickerIDs.count)}
        guard inCreation,purpose == .template,let recipe,creationScreens.contains(.templatePreview) else{return limit}
        return max(count,min(100,max(0,recipe.capacity-stickerIDs.count)))
    }
    private var capacity:JournalImportCapacity {JournalImportCapacity(limit:itemLimit,library:providers.count,captured:shots.count)}
    @State private var targetUnavailable=false
    @State private var reselectLoaded=false
    private var busy:Bool {task != nil || committing}
    private var inputSettled:Bool {!busy && !permission && !preparingShot && !camera && scenePhase == .active}
    private var total:Int {inCreation || reviewingExistingSubjects ? frozenSources.count:frozenProviders.count+frozenShots.count}
    private var importProgress:JournalImportProgress {JournalImportProgress(total:total,completed:progress)}
    private var refs:[NotebookRef] {
        let recent=store.books
        let diaryUpdated=store.notebook.books?.first(where:{$0.id==JournalBook.diaryID})?.updated
        var all:[NotebookRef]=recent.map{.custom($0.id)}
        let diaryIndex=diaryUpdated.map{date in recent.firstIndex(where:{$0.updated<date}) ?? recent.count} ?? 0
        all.insert(.diary,at:diaryIndex)
        guard let preferred=request.preferred,all.contains(preferred) else{return all}
        return [preferred]+all.filter{$0 != preferred}
    }
    private enum CreationScreen {case entry,journal,album,stickers,templates,templatePreview,subjects,collected,reuse,styles}
    private enum CreationTab:String {case templates,stickers}
    @State private var centerTab:CreationTab = .templates
    @State private var styleTab:CreationTab = .stickers
    @State private var styleFromSubjects=false
    @State private var loadingStyles=false
    @State private var templateCommit:Task<Void,Never>?
    @State private var layoutPreparation:Task<Void,Never>?
    @State private var layoutGeneration=UUID()
    private func stopLayoutPreparation() {
        layoutGeneration=UUID()
        layoutPreparation?.cancel()
        layoutPreparation=nil
    }
    @EditorHeapState private var stylePreview:PersonalPage? = nil
    @State private var frozenReferences:JournalCreationReferenceSnapshot?
    @State private var frozenTargetRatio:JournalPaperRatio?
    @State private var styleAllowed:Set<String>=[]
    @State private var stylePlacementBounds:[String:CGRect]=[:]
    @State private var layoutRatio="all"
    @State private var layoutScrollID:String?
    @State private var pickerEpoch=UUID()
    @State private var pickerMounted=false
    private struct SuspendedMakerSelection {
        let pickerMounted:Bool
        let stickerIDs:[String]
        let references:JournalCreationReferenceSnapshot?
        let destination:NotebookRef?
        let newBook:JournalBook?
        let page:String?
        let baseline:PersonalPage?
        let destinationName:String?
        let ratio:JournalPaperRatio?
        let styleFromSubjects:Bool
        let failed:JournalCreationSubmission?
        let missing:[Int]
        let overBudget:Set<Int>
        let providers:[JournalImportSelection]
        let shots:[JournalImportCapture]
        let sourceOrder:[CreationSourceKey]
        let pickOrder:[TemplatePick]
        let loaded:PersonalStore.OrderedLayoutImport
        let thumbnails:[Int:CGImage]
        let prepared:[Int:[JournalLayoutPreparedMedia]]
        let subjects:JournalSubjectReviewSelection
        let sessions:[Int:DynamicStickerSession]
        let motion:[JournalSubjectReviewID:JournalLayoutPreparedMedia]
        let failedMotion:Set<JournalSubjectReviewID>
        let motionChoice:JournalSubjectMotionChoice
        let subjectFailures:[Int]
        let subjectPreviews:[JournalSubjectReviewID:CGImage]
        let originals:[Int:PickedPaperBackground]
        let alsoCollect:Bool
        let directlyIngest:Bool
        let purpose:JournalCreationPurpose
        let recipe:MomentTemplate?
        let depth:Int
    }
    @EditorHeapState private var suspendedMaker:SuspendedMakerSelection? = nil
    @State private var creationScreens:[CreationScreen]=[]
    @State private var purpose:JournalCreationPurpose = .free
    @EditorHeapState private var recipe:MomentTemplate? = nil
    @State private var templateCategory:StudioCatalogCategory = .all
    @AppStorage(MomentTemplate.savedKey) private var savedTemplate=Data()
    @AppStorage(MomentTemplate.libraryKey) private var templateLibrary=Data()
    @AppStorage(MomentTemplate.defaultKey) private var preferredTemplate=Data()
    @State private var stickerIDs:[String]=[]
    @State private var collectedIDs:[String]=[]
    @State private var proposedExistingBook:NotebookRef?
    @State private var existingPage:String?
    @EditorHeapState private var existingBaseline:PersonalPage? = nil
    @State private var alsoCollect=false
    @State private var directlyIngest=false
    @State private var preparedSubjects:[Int:[JournalLayoutPreparedMedia]]=[:]
    @State private var subjectSelection=JournalSubjectReviewSelection()
    @State private var dynamicSubjects:[Int:DynamicStickerSession]=[:]
    @State private var motionResults:[JournalSubjectReviewID:JournalLayoutPreparedMedia]=[:]
    @State private var failedMotion:Set<JournalSubjectReviewID>=[]
    @State private var motionChoice=JournalSubjectMotionChoice()
    @AppStorage("moments.import.preferDynamicSticker") private var preferDynamicSticker=false
    @State private var showSubjectRecovery=false
    @State private var trackingSubjects=false
    @State private var trackingHasMotion=false
    @State private var preparingSubjects=false
    @State private var subjectPreparationTotal=0
    @State private var subjectPreparationCompleted=0
    @State private var trackedCount=0
    @State private var trackingTotal=0
    @State private var subjectFailures:[Int]=[]
    @State private var subjectPreviews:[JournalSubjectReviewID:CGImage]=[:]
    @State private var originalSubjectSet:[Int:PickedPaperBackground]=[:]
    @State private var destinationName:String?
    @EditorHeapState private var draftRetry:JournalCreationSubmission? = nil
    private struct SubjectEdit:Identifiable {
        let index:Int
        let source:PickedPaperBackground
        let epoch:UUID
        var candidate:JournalSubjectReviewID?=nil
        var id:String {"\(index)-\(candidate?.ordinal ?? -1)"}
    }
    @State private var subjectEdit:SubjectEdit?
    @State private var loadingTemplatePreview=false
    @State private var templateThumbnails:[Int:CGImage]=[:]
    private var creationScreen:CreationScreen {creationScreens.last ?? .entry}
    private var inCreation:Bool {request.creation != nil && onCreation != nil}
    private var templateFillAlbum:Bool {
        inCreation && creationScreen == .album && creationScreens.dropLast().last == .templatePreview
    }
    private var v4Center:Bool {request.creation == .global || request.creation == .journal}
    private var v4Work:Bool {v4Center || request.creation == .reuse || request.creation == .dailyWork || request.creation == .monthExport}
    private var isMonth:Bool {request.creation == .monthExport}
    private var calendarDays:[String] {request.dailyRecords.map(\.day)+(request.month?.journalDays ?? [])}
    private var calendarLayers:[PersonalLayer] {
        let daily=Array((frozenReferences?.layers ?? []).dropFirst(stickerIDs.count))
        return daily+(request.month?.journalDays.compactMap{request.month?.journalMarks[$0]} ?? [])
    }
    private var fillSelection:Bool {creationScreens.dropLast().last == .templatePreview}
    private var choosingWork:Bool {request.creation == .journal || creationScreens.contains(.journal)}
    private var collectionMode:Bool {request.creation == .collection || purpose == .collect || purpose == .readySticker}
    private var creationRef:NotebookRef {destination ?? request.preferred ?? .diary}
    private var reviewingSubjects:Bool {step==0 && (reviewingExistingSubjects || (inCreation && creationScreen == .subjects))}
    private var subjectLimit:Int {
        if !inCreation {return subjectSelectionLimit}
        return purpose.extracts ? JournalFreeStickerImport.limit : 12
    }
    private var selectedSubjectIDs:[JournalSubjectReviewID] {subjectSelection.ordered}
    private func wantsMotion(_ id:JournalSubjectReviewID)->Bool {
        motionChoice.motion(id,defaultMotion:preferDynamicSticker)
    }
    private func readySubject(_ id:JournalSubjectReviewID)->JournalLayoutPreparedMedia? {
        if dynamicSubjects[id.source] != nil {
            guard let result=motionResults[id],motionChoice.matches(result,id:id,defaultMotion:preferDynamicSticker) else{return nil}
            return result
        }
        guard let items=preparedSubjects[id.source],items.indices.contains(id.ordinal) else{return nil}
        return items[id.ordinal]
    }
    private var selectedSubjectMedia:[JournalLayoutPreparedMedia] {selectedSubjectIDs.compactMap(readySubject)}
    private var readySubjectIDs:[JournalSubjectReviewID] {selectedSubjectIDs.filter{readySubject($0) != nil}}
    private var hasSelectedMotionSource:Bool {selectedSubjectIDs.contains{dynamicSubjects[$0.source] != nil}}
    private var canUseReadySubjects:Bool {
        !busy && !failedMotion.isDisjoint(with:subjectSelection.selected) && !readySubjectIDs.isEmpty
    }
    private func changeSubjectMode(_ id:JournalSubjectReviewID?=nil,batch:Bool?=nil) {
        guard (!busy || preparingSubjects),!committing,!trackingSubjects else{return}
        if let id {
            motionChoice.toggle(id,defaultMotion:preferDynamicSticker)
            failedMotion.remove(id)
        } else if let batch {
            motionChoice.setBatch(batch)
            failedMotion.removeAll()
        }
        // Remove incompatible previous results rather than allowing a stale
        // motion or still to be committed under another intent.
        motionResults=motionResults.filter { id,media in
            dynamicSubjects[id.source]==nil || motionChoice.matches(media,id:id,defaultMotion:preferDynamicSticker)
        }
    }
    private var preparedMediaForReview:[JournalLayoutPreparedMedia] {
        preparedSubjects.values.flatMap{$0}+Array(motionResults.values)
    }
    private var retainedReviewMedia:[JournalLayoutPreparedMedia] {
        preparedMediaForReview+ordered.entries.values.map{.photo($0)}
    }
    private func reviewBudgetMedia(_ adding:[JournalLayoutPreparedMedia],replacingSource:Int?=nil)->[JournalLayoutPreparedMedia] {
        let retained:[JournalLayoutPreparedMedia]
        if let replacingSource {
            var items:[JournalLayoutPreparedMedia]=preparedSubjects.filter{$0.key != replacingSource}.values.flatMap{$0}
            items.append(contentsOf:motionResults.filter{$0.key.source != replacingSource}.values)
            items.append(contentsOf:ordered.entries.values.map{JournalLayoutPreparedMedia.photo($0)})
            retained=items
        } else {retained=retainedReviewMedia}
        return retained+adding
    }
    private func reviewFits(_ adding:[JournalLayoutPreparedMedia],replacingSource:Int?=nil)->Bool {
        JournalImportBudget.fits(adding:0,occupied:JournalLayoutPreparedMedia.uniqueByteCounts(reviewBudgetMedia(adding,replacingSource:replacingSource)))
    }
    private func reviewFitsAsync(_ adding:[JournalLayoutPreparedMedia],replacingSource:Int?=nil) async throws -> Bool {
        let occupied=try await JournalLayoutPreparedMedia.uniqueByteCountsAsync(reviewBudgetMedia(adding,replacingSource:replacingSource))
        return JournalImportBudget.fits(adding:0,occupied:occupied)
    }
    private var subjectTiles:[JournalSubjectReviewTile] {
        let tiles:[JournalSubjectReviewTile]=subjectSelection.available.sorted().compactMap {id in
            if dynamicSubjects[id.source] != nil {
                return JournalSubjectReviewTile(id:id,preview:subjectPreviews[id],motion:wantsMotion(id),original:false,failed:failedMotion.contains(id),motionSelectable:(!busy || preparingSubjects) && !committing && !trackingSubjects)
            }
            guard let items=preparedSubjects[id.source],items.indices.contains(id.ordinal) else{return nil}
            let item=items[id.ordinal]
            let motion:Bool,original:Bool
            switch item {
            case .photo:motion=false;original=true
            case .sticker(.motion):motion=true;original=false
            case .sticker(.still):motion=false;original=false
            }
            let edge:Double?
            switch item {
            case .photo:edge=nil
            case .sticker(.still(let source,let cutout)):edge=PersonalStore.freeStickerBaseEdge(cutout:cutout,source:source)
            case .sticker(.motion(let result)):edge=result.frames.first.flatMap{PersonalStore.freeStickerBaseEdge(cutout:$0,source:result.still)}
            }
            return JournalSubjectReviewTile(id:id,preview:subjectPreviews[id],motion:motion,original:original,relativeEdge:edge)
        }
        var largest:[Int:Double]=[:]
        for tile in tiles where !tile.original && subjectSelection.selected.contains(tile.id) {if let edge=tile.relativeEdge {largest[tile.id.source]=max(largest[tile.id.source] ?? 0,edge)}}
        return tiles.map {tile in
            var next=tile
            if let edge=tile.relativeEdge,let maxEdge=largest[tile.id.source],maxEdge>0 {next.relativeEdge=min(108.8,108.8*edge/maxEdge)}
            return next
        }
    }

    var body:some View {
        VStack(spacing:0) {
            header.fixedSize(horizontal:false,vertical:true).layoutPriority(1)
            ZStack {
                let showPicker=step==0 && !reviewingSubjects && (!inCreation || creationScreen == .album)
                // Do not create a system Photos controller for a monthly
                // export, daily records or the template-first center.
                if !inCreation || pickerMounted || creationScreen == .album {
                    GeometryReader { bounds in
                        pickerPage.frame(width:bounds.size.width,height:bounds.size.height)
                    }.clipped().opacity(showPicker ? 1:0).allowsHitTesting(showPicker && !busy).accessibilityHidden(!showPicker || busy)
                }
                if reviewingSubjects {subjectPreview}
                else if inCreation && step==0 && creationScreen != .album {
                    creationPage.transition(.identity).allowsHitTesting(inputSettled).accessibilityHidden(busy)
                }
                if step==1 {notebookPage.accessibilityHidden(busy)}
                if step==2 {newNotebookPage.accessibilityHidden(busy)}
                if step==3 {existingPages.accessibilityHidden(busy)}
                if busy && !reviewingSubjects {progressOverlay.transition(.opacity).zIndex(1)}
            }
        }
        .background(sheetSurface)
        .animation(JournalMotion.local(reduced:reduceMotion),value:busy)
        .presentationDetents(creationDetents)
        .presentationBackground {creationSurface}
        .interactiveDismissDisabled(true)
        .fullScreenCover(isPresented:$camera) {
            JournalCaptureCamera(allowLive:!photosOnly,onGallery:{camera=false},onCancel:{camera=false},onPhoto:acceptShot)
        }
        .sheet(item:$subjectEdit) { editor in
            if editor.source.movie != nil {
                DynamicStickerEditor(initialSource:editor.source,allowSourceChange:false) { result in
                    try saveSubject(.motion(result),edit:editor)
                }
            } else {
                JournalLayoutStaticSubjectPicker(source:editor.source) { cutout in
                    try saveSubject(.still(original:editor.source.still,cutout:cutout),edit:editor)
                }
            }
        }
        .alert(MomentL10n.text(saveError ? "Could not save page":"Could not import media"),isPresented:Binding(get:{errorMessage != nil},set:{if !$0 {errorMessage=nil}})) {
            if saveError,let submission=draftRetry {
                Button(MomentL10n.text("Retry")) {submitCreation(submission)}
                if submission.page != nil || (submission.purpose != .collect && submission.purpose != .readySticker && submission.purpose != .daily) {
                    Button(MomentL10n.text("Choose another notebook")) {errorMessage=nil;navigate(1)}
                }
            } else if targetUnavailable {
                Button(MomentL10n.text("Choose another notebook")) {
                    errorMessage=nil;targetUnavailable=false;saveError=false;destination=nil;newBook=nil
                    reselectLoaded=true;navigate(1)
                }
            } else if saveError {
                Button(MomentL10n.text("Retry")) {if reviewingSubjects {confirmSubjects()} else {commitLoaded()}}
            } else if loadError {
                if !retryableIndices.isEmpty {
                    Button(MomentL10n.text("Retry")) {startLoad(indices:retryableIndices)}
                }
                if !ordered.entries.isEmpty {
                    Button(MomentL10n.text("Use loaded items")) {
                        if creationScreen == .templatePreview {acceptedPartialSources=sourceOrder}
                        loadError=false
                        commitLoaded()
                    }
                }
            }
            Button(MomentL10n.text("Cancel"),role:.cancel) {
                if inCreation || reviewingExistingSubjects {clearImportFailure();resumeLayoutIfNeeded()} else {cancelLoad()}
            }
        } message:{Text(errorMessage ?? "")}
        .onAppear {
            if inCreation && creationScreens.isEmpty {
                freezeTargetRatio()
                if request.creation == .reuse {stickerIDs=request.reuseIDs}
                freezeReferencesIfNeeded()
                if let pet=request.initialPet, let preset=MomentTemplate.gallery().first(where:{$0.petLife == pet}) {
                    recipe=preset;purpose = .template
                    creationScreens=[.entry,.journal,.templatePreview]
                    return
                }
                switch request.creation {
                case .journal:creationScreens=[.entry]
                case .reuse:creationScreens=[.styles];stickerIDs=request.reuseIDs;syncTemplatePickOrder();refreshStylePreview()
                case .dailyWork:creationScreens=[.styles];refreshStylePreview()
                case .monthExport:creationScreens=[.templates]
                case .dailyRecord:creationScreens=[.album];purpose = .daily
                default:creationScreens=[.entry]
                }
            }
        }
        .onDisappear {
            if !camera && !preparingShot && subjectEdit==nil {
                stopLayoutPreparation()
                templateCommit?.cancel()
                token=UUID();task?.cancel();task=nil
                for session in dynamicSubjects.values {session.cancel()}
                if let suspendedMaker {for session in suspendedMaker.sessions.values {session.cancel()}}
                suspendedMaker=nil
                dynamicSubjects=[:];motionResults=[:];trackingSubjects=false
                // Only after a terminal dismissal. Keep review and retry
                // inputs alive while a camera or subject editor is on top.
                if finished {
                    resetPreparedSelection()
                    providers=[];shots=[];draftRetry=nil;stylePreview=nil
                    frozenReferences=nil;existingBaseline=nil
                }
            }
        }
        .onChange(of:stickerIDs) {_,_ in
            syncTemplatePickOrder()
            freezeReferencesIfNeeded()
        }
        .onChange(of:scenePhase) {_,phase in
            if phase == .background {
                stopLayoutPreparation()
                if task != nil {stopPreparing()}
                // A yielded commit has not begun its synchronous transaction.
                // Invalidate it rather than allowing it to resume after unlock.
                if committing {token=UUID();templateCommit?.cancel()}
                if permission || preparingShot {token=UUID();permission=false;preparingShot=false}
                pickerEpoch=UUID()
            } else if phase == .active {resumeLayoutIfNeeded()}
        }
    }
    private var header:some View {
        let back=reviewingSubjects || step>0 || (inCreation && creationScreens.count>1)
        return HStack(spacing:8) {
            Button {
                if reviewingSubjects {
                    guard !committing else{return}
                    if busy {stopPreparing()}
                    if reviewingExistingSubjects {reviewingExistingSubjects=false}
                    else if creationScreens.last == .subjects {_=creationScreens.popLast();restoreCreationRoute()}
                    return
                }
                if busy {cancelPreparationFromUser();return}
                if permission || preparingShot {
                    token=UUID();permission=false;preparingShot=false
                }
                if step>0 {
                    if !inCreation {cancelLoad()}
                    navigate(step==3 ? 1:step-1)
                } else if back {
                    withAnimation(JournalMotion.local(reduced:reduceMotion)) { _=creationScreens.popLast() }
                    restoreCreationRoute()
                } else {dismissFlow()}
            } label:{Image(systemName:back ? "chevron.left":"xmark").font(.system(size:18,weight:.medium)).frame(width:44,height:44).contentShape(Rectangle())}
            .accessibilityLabel(MomentL10n.text(back ? "Back":"Cancel"))
            .accessibilityIdentifier(back ? "import-back":"import-cancel")
            .disabled(committing)
            Spacer(minLength:0)
            Text(reviewingSubjects ? studioText("贴纸预览","Preview stickers"):(step==0 && inCreation ? creationTitle:MomentL10n.text(step==0 ? "Select photos":step==1 ? "Choose notebook":"New notebook")))
                .font(.headline).lineLimit(2).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            Spacer(minLength:0)
            if step==0 && !reviewingSubjects && (!inCreation || creationScreen == .album) {
                Button(action:openCamera) {
                    Image(systemName:"camera").font(.system(size:20,weight:.medium))
                        .frame(width:44,height:44).contentShape(Rectangle())
                }
                .disabled(capacity.remaining==0 || permission || preparingShot || busy)
                .accessibilityLabel(MomentL10n.text("Camera"))
                .accessibilityIdentifier("import-camera")
            } else if back {
                Button(action:dismissFlow) {Image(systemName:"xmark").frame(width:44,height:44).contentShape(Rectangle())}
                    .disabled(committing)
                    .accessibilityLabel(MomentL10n.text("Cancel")).accessibilityIdentifier("import-close")
            } else {
                Color.clear.frame(width:44,height:44).accessibilityHidden(true)
            }
        }.buttonStyle(.plain).padding(.horizontal,12).padding(.vertical,4)
    }
    private var pickerPage:some View {
        let session=pickerEpoch
        return VStack(spacing:0) {
            if v4Work && creationScreen == .album && fillSelection && !purpose.extracts {sourceTabs}
            JournalInlinePhotoPicker(limit:capacity.pickerLimit,mixed:mixed,photosOnly:photosOnly,preselected:providers,changed:{if pickerEpoch==session && step==0 && !reviewingSubjects && !busy && !finished && (!inCreation || creationScreen == .album) {acceptProviders($0)}})
                .id(pickerEpoch)
                .allowsHitTesting(shots.count<itemLimit && !preparingShot)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
            if !shots.isEmpty || preparingShot {captureStrip}
            selectionBar
        }
    }
    private var captureStrip:some View {
        VStack(alignment:.leading,spacing:6) {
            Text(MomentL10n.text("Captured photos")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                .padding(.horizontal,16)
            ScrollView(.horizontal,showsIndicators:false) {
                HStack(spacing:10) {
                    ForEach(shots) {shot in
                        Button {
                            shots.removeAll{$0.id==shot.id}
                            if inCreation || onSubjectSelection != nil {updateSourceOrder()}
                        } label:{
                            ZStack(alignment:.topTrailing) {
                                Group {
                                    if let image=shot.thumbnail {Image(uiImage:image).resizable().scaledToFill()}
                                    else {Image(systemName:"photo").frame(maxWidth:.infinity,maxHeight:.infinity).background(.quaternary)}
                                }.frame(width:56,height:56).clipped().clipShape(RoundedRectangle(cornerRadius:8))
                                if shot.media.movie != nil {
                                    Image(systemName:"livephoto").font(.caption2).padding(4).foregroundStyle(.white)
                                        .background(.black.opacity(0.5),in:Circle()).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottomLeading)
                                }
                                Image(systemName:"xmark.circle.fill").font(.system(size:19)).symbolRenderingMode(.palette)
                                    .foregroundStyle(.white,.black.opacity(0.7)).padding(3)
                            }.frame(width:56,height:56).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel(MomentL10n.text("Remove captured photo"))
                    }
                    if preparingShot {ProgressView().frame(width:56,height:56)}
                }.padding(.horizontal,16).padding(.vertical,3)
            }
        }.padding(.top,8)
    }
    private var selectionBar:some View {
        Group {
        if inCreation {
            creationSelectionBar
        } else if onLayoutSelection != nil {
            VStack(spacing:8) {
                selectionSummary.frame(maxWidth:.infinity,alignment:.leading)
                ViewThatFits(in:.horizontal) {
                    HStack(spacing:8) {layoutImportButton(.sticker);layoutImportButton(.photo)}
                    VStack(spacing:8) {layoutImportButton(.sticker);layoutImportButton(.photo)}
                }
            }
        } else {
        ViewThatFits(in:.horizontal) {
            HStack(spacing:12) {
                selectionSummary
                Spacer(minLength:8)
                nextButton
            }
            VStack(alignment:.leading,spacing:8) {
                selectionSummary
                nextButton.frame(maxWidth:.infinity)
            }
        }
        }
        }.padding(.horizontal,16).padding(.vertical,12)
            .background(.regularMaterial)
    }
    private func layoutImportButton(_ mode:JournalLayoutImportMode)->some View {
        Button {
            guard capacity.canContinue,!permission,!preparingShot,!busy,!finished else{return}
            if mode == .sticker,onSubjectSelection != nil {beginExistingSubjectReview();return}
            guard let onLayoutSelection,onLayoutSelection(providers,shots.map(\.media),mode) else{return}
            finished=true;close()
        } label:{
            VStack(spacing:3) {
                Label(mode == .sticker ? studioText("作为贴纸导入","As stickers"):studioText("作为照片导入","As photos"),systemImage:mode == .sticker ? "scissors":"photo")
                    .font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(mode == .sticker ? studioText("自动提取主体","Extract subjects"):studioText("保留完整画面","Keep full media"))
                    .font(.caption2).lineLimit(1)
            }.frame(maxWidth:.infinity,minHeight:48).padding(.horizontal,4)
        }.buttonStyle(.bordered).buttonBorderShape(.roundedRectangle(radius:12))
            .disabled(!capacity.canContinue || permission || preparingShot || busy || finished)
            .accessibilityIdentifier(mode == .sticker ? "layout-import-stickers":"layout-import-photos")
    }
    private func visibleCapacity(_ template:MomentTemplate)->Int {
        if template.hasTypedSlots {
            let page=creationTemplateSource
            let input=styleSubmission(.template,template:template)
            let types=input.orderedStudioTypes
            if let plan=try? store.creationTemplateSlotPlan(template,source:page,incomingCount:types.count,
                types:types,liftable:input.liftableStudioInputs) {
                if plan.incoming.count<types.count {return plan.incoming.count}
                return max(0,store.studioAvailableSlots(template,source:page).count-plan.previous.count)
            }
        }
        guard let page=existingBaseline else{return template.capacity}
        let plan=try? store.creationTemplateSlotPlan(template,source:page,incomingCount:template.capacity)
        return plan?.incoming.count ?? 0
    }

    private var selectionSummary:some View {
        VStack(alignment:.leading,spacing:3) {
            let selected=count+(v4Work && !purpose.extracts ? stickerIDs.count:0)
            let slots=templateFillRemaining ?? (templateFillAlbum ? recipe.map{visibleCapacity($0)}:nil)
            let summary=slots.map{JournalTemplateSelection.fillProgress(selected:selected,capacity:$0)}
            Text(summary ?? MomentL10n.format("%lld selected",Int64(selected)))
                .font(.subheadline.weight(.semibold)).monospacedDigit()
                .accessibilityIdentifier("import-selected-count")
            if slots==nil {
                Text(count>=itemLimit ? MomentL10n.text("Selection is full."):MomentL10n.format("Up to %lld items",Int64(itemLimit)))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.fixedSize(horizontal:!inCreation || !dynamicTypeSize.isAccessibilitySize,vertical:true)
    }
    private var nextButton:some View {
        Button {
            if extractOnly,onSubjectSelection != nil {beginExistingSubjectReview()}
            else if requiresNotebook {
                navigate(1)
            } else {select(.diary,new:nil)}
        } label:{
            Text(extractOnly ? studioText("提取贴纸","Extract stickers"):MomentL10n.text(requiresNotebook ? "Next":"Add")).font(.body.weight(.semibold))
                .lineLimit(1).padding(.horizontal,18).frame(minHeight:44)
        }.buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius:13))
            .controlSize(.regular)
            .disabled(!capacity.canContinue || permission || preparingShot || busy)
            .accessibilityIdentifier("import-next")
    }
    private var creationDetents:Set<PresentationDetent> {
        // Reuse the same sheet; review is a compact, scrollable drawer.
        if reviewingSubjects {return [.fraction(0.64)]}
        guard inCreation,step==0,!dynamicTypeSize.isAccessibilitySize else{return [.large]}
        switch creationScreen {
        case .entry:
            if v4Center {return [.large]}
            let rows = request.creation == .collection ? 3 : request.creation == .date ? (onOpenDailyJournal == nil ? 2 : 3) : 4
            return [.height(76 + CGFloat(rows)*62)]
        case .journal:return [.height(376)]
        case .reuse,.collected:return [.medium]
        default:return [.large]
        }
    }

    private var creationTitle:String {
        switch creationScreen {
        case .entry: return studioText("创作","Create")
        case .journal:return studioText("新建手帐","New journal page")
        case .album:return MomentL10n.text("Select photos")
        case .stickers:return MomentL10n.text("Stickers")
        case .templates:return studioText("选择模板","Choose a template")
        case .styles:return studioText("选择款式","Choose a style")
        case .templatePreview:return recipe?.displayTitle ?? studioText("模板","Template")
        case .subjects:return studioText("贴纸预览","Preview stickers")
        case .collected:return studioText("已收藏","Collected")
        case .reuse:return studioText("贴到手帐","Add to journal")
        }
    }

    private func pushCreation(_ screen:CreationScreen) {
        // A sheet detent change already supplies the movement. Do not blend
        // two independent control trees during the collected → styles handoff.
        if creationScreen == .collected {
            var tx=Transaction(animation:nil);tx.disablesAnimations=true
            withTransaction(tx) {creationScreens.append(screen)}
        } else {
            withAnimation(JournalMotion.local(reduced:reduceMotion)) {creationScreens.append(screen)}
        }
    }

    private func openAlbum(for next:JournalCreationPurpose = .free,camera takePhoto:Bool=false) {
        guard inputSettled else{return}
        pickerEpoch=UUID()
        if v4Work && next == .collect && suspendedMaker==nil {
            suspendedMaker=SuspendedMakerSelection(pickerMounted:pickerMounted,stickerIDs:stickerIDs,
                references:frozenReferences,destination:destination,newBook:newBook,page:existingPage,baseline:existingBaseline,
                destinationName:destinationName,ratio:frozenTargetRatio,styleFromSubjects:styleFromSubjects,
                failed:draftRetry,missing:missing,overBudget:overBudget,providers:providers,shots:shots,sourceOrder:sourceOrder,
                pickOrder:templatePickOrder,loaded:ordered,thumbnails:templateThumbnails,prepared:preparedSubjects,
                subjects:subjectSelection,sessions:dynamicSubjects,motion:motionResults,failedMotion:failedMotion,motionChoice:motionChoice,
                subjectFailures:subjectFailures,subjectPreviews:subjectPreviews,originals:originalSubjectSet,
                alsoCollect:alsoCollect,directlyIngest:directlyIngest,purpose:purpose,recipe:recipe,depth:creationScreens.count)
            token=UUID();providers=[];shots=[];sourceOrder=[];templatePickOrder=[]
            stickerIDs=[];frozenReferences=nil;styleFromSubjects=false;draftRetry=nil
            resetPreparedSelection(preservingMotion:true);pickerEpoch=UUID()
        }
        purpose=next;pickerMounted=true
        pushCreation(.album)
        if takePhoto {openCamera()}
    }

    @ViewBuilder private var creationPage:some View {
        switch creationScreen {
        case .entry:
            if v4Center {creationCenter} else {creationMenu}
        case .styles:
            stylePage
        case .album:
            EmptyView()
        case .journal:
            ScrollView {
                VStack(spacing:8) {
                    targetChip
                    creationRow("album",studioText("从相册","From photos"),"photo.on.rectangle") {openAlbum()}
                    creationRow("stickers",studioText("从贴纸列表","From stickers"),"square.stack") {pushCreation(.stickers)}
                    creationRow("blank",studioText("空白","Blank"),"doc") {
                        submitCreation(creationSubmission(using:.free,includeSelection:false))
                    }
                    creationRow("template",studioText("从模板","From a template"),"book.closed") {
                        purpose = .template;recipe=nil;pushCreation(.templates)
                    }
                }.padding(16)
            }.background(sheetSurface)
        case .stickers:
            if v4Work {VStack(spacing:0) {sourceTabs;v4StickerSelection}}
            else {JournalCreationStickerSelection(store:store,ids:$stickerIDs,
                limit:creationScreens.contains(.collected) ? JournalFreeStickerImport.limit:max(stickerIDs.count,max(0,(creationScreens.dropLast().last == .templatePreview ? (recipe?.capacity ?? 12):JournalFreeStickerImport.limit)-count)),
                allowedIDs:creationScreens.contains(.collected) ? Set(collectedIDs):nil,confirm:{
                if creationScreens.dropLast().last == .templatePreview {
                    withAnimation(JournalMotion.local(reduced:reduceMotion)) {_=creationScreens.popLast()}
                } else {submitCreation(creationSubmission(using:.free))}
            },makeSticker:{openAlbum(for:.collect)},useTemplate:creationScreens.dropLast().last == .templatePreview ? nil:{
                purpose = .template;recipe=nil;pushCreation(.templates)
            })
                .background(sheetSurface)}
        case .templates:
            if isMonth {VStack(spacing:0){targetChip;templateList}} else {templateList}
        case .templatePreview:
            templatePreview
        case .subjects:
            subjectPreview
        case .reuse:
            VStack(spacing:12) {
                Text(MomentL10n.format("%lld selected",Int64(stickerIDs.count)))
                targetChip
                Button(studioText("贴到手帐","Add to journal")) {
                    submitCreation(creationSubmission(using:.free))
                }.buttonStyle(.borderedProminent).frame(minHeight:44)
                    .disabled(stickerIDs.isEmpty || stickerIDs.count > JournalFreeStickerImport.limit).accessibilityIdentifier("creation-confirm-reuse")
                Button(studioText("使用模板","Use template")) {
                    purpose = .template;recipe=nil;pushCreation(.templates)
                }.buttonStyle(.bordered).frame(minHeight:44)
                    .disabled(stickerIDs.isEmpty).accessibilityIdentifier("creation-reuse-template")
            }.frame(maxWidth:.infinity,maxHeight:.infinity).background(sheetSurface)
        case .collected:
            VStack(spacing:14) {
                Image(systemName:"checkmark.circle").font(.system(size:32)).accessibilityHidden(true)
                targetChip
                Button(studioText("贴到手帐","Add to journal")) {
                    if v4Work, suspendedMaker != nil {
                        let added=collectedIDs
                        resumeMaker(keepCurrentTarget:true)
                        let extra=added.filter{!stickerIDs.contains($0)}
                        let maximum=JournalCreationCapacity.stickerLimit(photos:count,templateCapacity:fillSelection ? recipe?.capacity:nil)
                        if extra.count+stickerIDs.count<=maximum {
                            stickerIDs += extra
                            syncTemplatePickOrder();freezeReferencesIfNeeded()
                            if !fillSelection {prepareStyles()}
                        } else {
                            // The independent collection is already saved.
                            // Let the existing picker select a legal subset.
                            if creationScreen == .album {switchSource(.stickers)}
                            else if creationScreen != .stickers {pushCreation(.stickers)}
                        }
                    } else if collectedIDs.count<=JournalFreeStickerImport.limit {
                        stickerIDs=collectedIDs
                        if v4Work {presentStyles()} else {submitCreation(creationSubmission(using:.free))}
                    } else {
                        stickerIDs=[];pushCreation(.stickers)
                    }
                }.buttonStyle(.borderedProminent).frame(minHeight:44)
                Button(MomentL10n.text("Done")) {
                    if v4Work,suspendedMaker != nil {resumeMaker()}
                    else if creationScreens.contains(.stickers) {
                        while creationScreens.last != .stickers {_=creationScreens.popLast()}
                    } else {finished=true;close()}
                }.frame(minHeight:44)
            }.frame(maxWidth:.infinity,maxHeight:.infinity).background(sheetSurface)
        }
    }

    private var creationCenter:some View {
        VStack(spacing:8) {
            targetChip
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6),count:dynamicTypeSize.isAccessibilitySize ? 2:4),spacing:6) {
                centerShortcut("album",MomentL10n.text("Photos"),"photo.on.rectangle"){openAlbum()}
                centerShortcut("camera",MomentL10n.text("Camera"),"camera"){openAlbum(camera:true)}
                centerShortcut("make-sticker",studioText("制作贴纸","Make stickers"),"scissors"){openAlbum(for:.collect)}
                centerShortcut("blank",studioText("空白","Blank"),"doc"){submitCreation(creationSubmission(using:.free,includeSelection:false))}
            }.padding(.horizontal,12)
            Picker("",selection:$centerTab) {
                Text(studioText("模板","Templates")).tag(CreationTab.templates)
                Text(MomentL10n.text("Stickers")).tag(CreationTab.stickers)
            }.pickerStyle(.segmented).padding(.horizontal,16).accessibilityIdentifier("creation-center-tabs")
            if centerTab == .templates {templateList}
            else {v4StickerSelection}
        }.background(sheetSurface)
    }

    private func centerShortcut(_ id:String,_ title:String,_ symbol:String,action:@escaping()->Void)->some View {
        Button(action:action) {
            VStack(spacing:5) {
                Image(systemName:symbol).font(.title3).accessibilityHidden(true)
                Text(title).font(.caption).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            }.frame(maxWidth:.infinity,minHeight:58)
                .background(.thinMaterial,in:RoundedRectangle(cornerRadius:12,style:.continuous))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("creation-"+id)
    }

    private var sourceTabs:some View {
        HStack(spacing:12) {
            Button(MomentL10n.text("Photos")) {switchSource(.album)}
                .fontWeight(creationScreen == .album ? .semibold:.regular)
                .tint(creationScreen == .album ? Color.accentColor:Color.secondary)
                .accessibilityIdentifier("creation-source-photos")
                .accessibilityAddTraits(creationScreen == .album ? .isSelected:[])
            Button(MomentL10n.text("Stickers")) {switchSource(.stickers)}
                .fontWeight(creationScreen == .stickers ? .semibold:.regular)
                .tint(creationScreen == .stickers ? Color.accentColor:Color.secondary)
                .accessibilityIdentifier("creation-source-stickers")
                .accessibilityAddTraits(creationScreen == .stickers ? .isSelected:[])
        }.buttonStyle(.bordered).frame(minHeight:44).disabled(!inputSettled)
    }

    private func switchSource(_ screen:CreationScreen) {
        guard inputSettled,creationScreen != screen else{return}
        syncTemplatePickOrder()
        token=UUID();pickerEpoch=UUID()
        if screen == .album {pickerMounted=true}
        if creationScreen == .album || creationScreen == .stickers {
            creationScreens[creationScreens.count-1]=screen
        } else {pushCreation(screen)}
        purpose=fillSelection ? .template:.free
    }

    private var v4StickerSelection:some View {
        let maximum=JournalCreationCapacity.stickerLimit(photos:count,templateCapacity:fillSelection ? (recipe?.capacity ?? limit):nil)
        let retainedLimit=fillSelection ? max(stickerIDs.count,maximum):maximum
        return JournalCreationStickerSelection(store:store,ids:Binding(get:{stickerIDs},set:{next in
                stickerIDs=next
                syncTemplatePickOrder()
                freezeReferencesIfNeeded()
            }),
            limit:retainedLimit,
            allowedIDs:nil,confirm:{
                syncTemplatePickOrder();freezeReferencesIfNeeded()
                if fillSelection {finishTemplateFill()}
                else {prepareStyles()}
            },makeSticker:{openAlbum(for:.collect)},confirmTitle:fillSelection ? studioText("填充并使用","Fill and use"):studioText("选择款式","Choose style"),
            canConfirmWithOtherMedia:count>0,
            confirmEnabled:inputSettled && (fillSelection ? count+stickerIDs.count<=100:
                JournalCreationCapacity.canSelectStyle(photos:count,stickers:stickerIDs.count)),
            selectionSummary:fillSelection ? recipe.map{JournalTemplateSelection.fillProgress(
                selected:count+stickerIDs.count,capacity:visibleCapacity($0))}:nil)
    }

    private func resumeMaker(keepCurrentTarget:Bool=false) {
        guard let saved=suspendedMaker else{return}
        token=UUID();task?.cancel();task=nil
        resetPreparedSelection()
        providers=saved.providers;shots=saved.shots;sourceOrder=saved.sourceOrder;templatePickOrder=saved.pickOrder
        ordered=saved.loaded;templateThumbnails=saved.thumbnails;missing=saved.missing;overBudget=saved.overBudget
        stickerIDs=saved.stickerIDs;frozenReferences=saved.references;styleFromSubjects=saved.styleFromSubjects
        if !keepCurrentTarget {
            destination=saved.destination;newBook=saved.newBook;existingPage=saved.page;existingBaseline=saved.baseline
            destinationName=saved.destinationName;frozenTargetRatio=saved.ratio
        }
        preparedSubjects=saved.prepared;subjectSelection=saved.subjects;dynamicSubjects=saved.sessions
        motionResults=saved.motion;failedMotion=saved.failedMotion;motionChoice=saved.motionChoice;subjectFailures=saved.subjectFailures
        subjectPreviews=saved.subjectPreviews;originalSubjectSet=saved.originals
        alsoCollect=saved.alsoCollect;directlyIngest=saved.directlyIngest;purpose=saved.purpose;recipe=saved.recipe
        creationScreens=Array(creationScreens.prefix(saved.depth))
        suspendedMaker=nil;pickerMounted=saved.pickerMounted;pickerEpoch=UUID();draftRetry=saved.failed
        if keepCurrentTarget {retargetFailedSubmission()}
        freezeCreationSources();syncTemplatePickOrder()
    }

    private func restoreCreationRoute() {
        guard v4Work else{return}
        stopLayoutPreparation()
        loadingStyles=false;loadingTemplatePreview=false;draftRetry=nil
        pickerEpoch=UUID()
        if let saved=suspendedMaker {
            if creationScreens.count<=saved.depth {resumeMaker()}
            else {purpose = .collect}
            return
        }
        if creationScreen == .subjects {purpose = .extract;styleFromSubjects=false}
        else if creationScreen == .templatePreview || fillSelection {purpose = .template}
        else if creationScreen == .styles {purpose = .free}
        else {purpose = .free;styleFromSubjects=false;recipe=nil}
    }

    private func prepareStyles() {
        guard inputSettled,!finished,
              JournalCreationCapacity.canSelectStyle(photos:count,stickers:stickerIDs.count) else{return}
        styleFromSubjects=false
        syncTemplatePickOrder()
        freezeReferencesIfNeeded()
        if count>0 {
            loadingStyles=true;loadCreation(.free,previewOnly:true)
        } else {presentStyles()}
    }

    private func presentStyles() {
        styleTab = .stickers;layoutRatio="all";layoutScrollID=nil
        if creationScreen != .styles {pushCreation(.styles)}
        refreshStylePreview()
    }

    private func styleSubmission(_ action:JournalCreationPurpose,choice:JournalDirectLayout.Choice?=nil,template:MomentTemplate?=nil)->JournalCreationSubmission {
        var result=creationSubmission(using:action,originals:styleFromSubjects ? []:ordered.ordered)
        result.template=template;result.layoutChoice=choice
        if styleFromSubjects {
            result.extracted=selectedSubjectMedia;result.alsoCollect=alsoCollect
            result.mediaOrder=subjectPermutation(stickers:stickerIDs)
        }
        if !calendarDays.isEmpty {result.mediaOrder=nil}
        return result
    }

    private func resumeLayoutIfNeeded() {
        guard creationScreen == .styles,scenePhase == .active,!finished,!busy,
              !saveError,stylePreview==nil,layoutPreparation==nil else{return}
        refreshStylePreview()
    }

    private func refreshStylePreview(reuseLayers:Bool=false) {
        guard !committing,!finished,creationScreen == .styles else{return}
        saveError=false;loadError=false
        let previous=reuseLayers ? stylePreview:nil
        freezeReferencesIfNeeded()
        let plan=styleSubmission(.free),epoch=UUID()
        // The template cards already have their input. A slow layout solve
        // must not intercept a tap on a completely different style.
        stopLayoutPreparation();layoutGeneration=epoch
        stylePreview=nil;styleAllowed=[];stylePlacementBounds=[:]
        layoutPreparation=Task { @MainActor in
            let span=JournalTrace.begin("CreationStylePrepare")
            defer {
                JournalTrace.end(span)
                if layoutGeneration==epoch {layoutPreparation=nil}
            }
            do {
                let result=try await store.prepareCreationStylePreview(plan,reusing:previous)
                guard !Task.isCancelled,layoutGeneration==epoch,creationScreen == .styles else{return}
                if result.allowed.isEmpty && result.page.items.count>12 && result.page.items.contains(where:{!$0.isSticker}) && existingPage==nil {styleTab = .templates}
                stylePreview=result.page;styleAllowed=result.allowed;stylePlacementBounds=result.placementBounds
            } catch {
                guard !Task.isCancelled,layoutGeneration==epoch else{return}
                if styleTab != .templates {errorMessage=error.localizedDescription}
            }
        }
    }

    private var stylePage:some View {
        VStack(spacing:8) {
            targetChip
            Picker("",selection:$styleTab) {
                Text(studioText("布局","Layouts")).tag(CreationTab.stickers)
                Text(studioText("模板","Templates")).tag(CreationTab.templates)
            }.pickerStyle(.segmented).padding(.horizontal,16).accessibilityIdentifier("creation-style-tabs")
            if styleTab == .templates {templateList}
            else {
                ScrollView {
                    VStack(spacing:12) {
                        creationRow("style-free",JournalCreationPurpose.free.title,"rectangle.on.rectangle") {
                            submitCreation(styleSubmission(.free))
                        }.disabled(!styleFreeAvailable)
                        if layoutPreparation != nil {ProgressView().frame(maxWidth:.infinity)}
                        if let preview=stylePreview,!styleAllowed.isEmpty {
                            JournalDirectLayoutLibrary(page:preview,ids:Set(preview.items.map(\.id)),choose:{choice in
                                submitCreation(styleSubmission(.collage,choice:choice))
                            },ratioFilter:$layoutRatio,scrollID:$layoutScrollID,allowedChoiceIDs:styleAllowed,
                                placementBounds:stylePlacementBounds)
                        }
                    }.padding(16)
                }
            }
        }
    }

    private var styleFreeAvailable:Bool {
        guard let preview=stylePreview,!preview.items.isEmpty else{return false}
        let limit=existingPage != nil || preview.items.allSatisfy(\.isSticker) ? JournalFreeStickerImport.limit:12
        return preview.items.count<=limit
    }

    private func finishTemplateFill() {
        guard recipe != nil,inputSettled,count+stickerIDs.count>0,
              count+stickerIDs.count<=100 else{return}
        if count>0 {loadCreation(.template)}
        else {submitCreation(creationSubmission(using:.template))}
    }

    private var creationMenu:some View {
        ScrollView {
            VStack(spacing:8) {
                switch request.creation {
                case .collection:
                    creationRow("album",studioText("从相册提取","Extract from photos"),"photo.on.rectangle") {openAlbum(for:.collect)}
                    creationRow("camera",studioText("相机取物","Capture a subject"),"camera") {openAlbum(for:.collect,camera:true)}
                    creationRow("transparent",JournalCreationPurpose.readySticker.title,"sparkles.rectangle.stack") {openAlbum(for:.readySticker)}
                case .date:
                    if let onOpenDailyJournal {
                        creationRow("open-journal",store.hasVisibleContent(request.day) ? studioText("打开日记","Open journal") : studioText("新建空白日记","New blank journal"),"book") {finished=true;onOpenDailyJournal()}
                    }
                    creationRow("daily",JournalCreationPurpose.daily.title,"calendar") {openAlbum(for:.daily)}
                    creationRow("journal",studioText("新建当日手帐","Create a page for this day"),"book.closed") {pushCreation(.journal)}
                default:
                    creationRow("album",MomentL10n.text("Photos"),"photo.on.rectangle") {openAlbum()}
                    creationRow("camera",MomentL10n.text("Camera"),"camera") {openAlbum(camera:true)}
                    creationRow("journal",studioText("新建手帐","New journal page"),"book.closed") {pushCreation(.journal)}
                    creationRow("make-sticker",studioText("制作贴纸","Make stickers"),"scissors") {openAlbum(for:.collect)}
                }
            }.padding(16)
        }.background(sheetSurface)
    }

    private func creationRow(_ id:String,_ title:String,_ icon:String,action:@escaping()->Void)->some View {
        Button(action:action) {
            HStack(spacing:12) {
                Image(systemName:icon).frame(width:32).accessibilityHidden(true)
                Text(title).font(.body.weight(.medium)).multilineTextAlignment(.leading)
                Spacer(minLength:4)
                Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
            }.padding(.horizontal,14).padding(.vertical,8).frame(minHeight:54)
            .background {
                RoundedRectangle(cornerRadius:14).fill(reduceTransparency ? Color(uiColor:.secondarySystemBackground):Color.white.opacity(0.12))
                    .overlay { RoundedRectangle(cornerRadius:14).strokeBorder(.white.opacity(reduceTransparency ? 0:0.32),lineWidth:0.7) }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("creation-"+id)
    }

    private var targetChip:some View {
        Button {navigate(1)} label:{
            HStack(spacing:6) {
                Image(systemName:"book.closed").accessibilityHidden(true)
                Text(studioText("存入手帐本","Save to")).foregroundStyle(.secondary)
                Text(destinationName ?? newBook?.name ?? store.bookName(creationRef)).lineLimit(1).truncationMode(.middle)
                Image(systemName:"chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true)
            }
                .font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                .padding(.horizontal,10).frame(minHeight:44)
        }.buttonStyle(.plain).accessibilityIdentifier("creation-target")
            .accessibilityHint(studioText("更改作品归属","Change destination"))
    }

    private var creationActions:[JournalCreationPurpose] {
        if collectionMode || purpose == .daily {return [purpose]}
        if templateFillAlbum {return [.template]}
        if v4Work {return [.free,.extract]}
        let work:[JournalCreationPurpose]=[.free,.collage,.template]
        return choosingWork ? work+[.extract]:work+[.collect,.extract]
    }

    private var creationSelectionBar:some View {
        VStack(spacing:6) {
            let stacked=dynamicTypeSize.isAccessibilitySize
            let summaryLayout=stacked ? AnyLayout(VStackLayout(alignment:.leading,spacing:4)) : AnyLayout(HStackLayout(alignment:.center,spacing:4))
            summaryLayout {
                selectionSummary
                if !stacked {Spacer(minLength:4)}
                // Keep the system grid stationary through the first swipe.
                // Mixed creation remains available after selecting a photo.
                if v4Work && !fillSelection && !purpose.extracts && count+stickerIDs.count>0 {
                    Button {switchSource(.stickers)} label:{
                        Text(MomentL10n.text("Stickers")).font(.subheadline.weight(.medium))
                            .frame(minWidth:44,minHeight:44).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityIdentifier("creation-source-stickers")
                }
                if collectionMode {
                    Label(request.collectionScope.flatMap{id in store.collections.first{$0.id==id}?.name} ??
                          studioText("贴纸列表","Sticker library"),systemImage:"square.stack")
                        .font(.caption).multilineTextAlignment(stacked ? .leading:.trailing)
                } else if purpose != .daily {targetChip}
            }.frame(maxWidth:.infinity,alignment:.leading)
            if creationActions.count == 1,let action=creationActions.first {
                creationAction(action)
            } else if dynamicTypeSize.isAccessibilitySize {
                ScrollView {
                    VStack(spacing:8) {ForEach(creationActions) {creationAction($0)}}
                }.scrollBounceBehavior(.basedOnSize).frame(maxHeight:280)
            } else {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(minimum:0),spacing:8),count:2),spacing:8) {
                    ForEach(creationActions) { choice in creationAction(choice) }
                }.fixedSize(horizontal:false,vertical:true)
            }
        }
    }

    private func creationAction(_ action:JournalCreationPurpose)->some View {
        Button {
            if v4Work && action == .free {prepareStyles()}
            else if v4Work && action == .template && templateFillAlbum {finishTemplateFill()}
            else if action == .template && templateFillAlbum {
                withAnimation(JournalMotion.local(reduced:reduceMotion)) {_=creationScreens.popLast()}
                loadCreation(.template,previewOnly:true)
            } else if action == .template {
                purpose = .template;recipe=nil;pushCreation(.templates)
            } else {loadCreation(action)}
        } label:{
            Text(v4Work && action == .free ? studioText("选择款式","Choose style"):
                 action == .template && templateFillAlbum ? (v4Work ? studioText("填充并使用","Fill and use"):studioText("使用已选素材","Use selected media")):action.title)
                .font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
                .fixedSize(horizontal:false,vertical:true)
                .padding(.horizontal,10).padding(.vertical,6)
                .frame(maxWidth:.infinity,minHeight:44)
        }.buttonStyle(.bordered).buttonBorderShape(.capsule)
            .disabled(!creationActionEnabled(action))
            .accessibilityIdentifier("creation-use-"+action.id)
    }

    private func creationActionEnabled(_ action:JournalCreationPurpose)->Bool {
        guard inputSettled,!finished else{return false}
        if v4Work && action == .free {
            return JournalCreationCapacity.canSelectStyle(photos:count,stickers:stickerIDs.count)
        }
        if v4Work && action == .template && templateFillAlbum {
            return (1...100).contains(count+stickerIDs.count)
        }
        return capacity.canContinue
    }

    private var templateList:some View {
        VStack(spacing:0) {
            if !isMonth {StudioCatalogTabs(category:$templateCategory).padding(.horizontal,16)}
            ScrollView {
                if templateCategory == .mine && StudioSavedPreset.library(templateLibrary,legacy:savedTemplate).isEmpty {
                    Text(studioText("暂无已存模板","No saved templates")).font(.subheadline)
                        .foregroundStyle(.secondary).padding(.top,40)
                }
                LazyVGrid(columns:[GridItem(.flexible(),spacing:14),GridItem(.flexible())],alignment:.center,spacing:16) {
                    if templateCategory == .all,let preferred=try? JSONDecoder().decode(MomentTemplate.self,from:preferredTemplate),preferred.valid,(!isMonth || request.month?.recipe(preferred) != nil) {
                        creationTemplateCard(preferred,title:studioText("默认模板","Default template"),id:"default")
                    }
                    ForEach(templateCandidates.filter{templateCategory.includes($0)},id:\.catalogID) { candidate in
                        creationTemplateCard(candidate,title:candidate.displayTitle,id:candidate.catalogID)
                    }
                    if templateCategory == .all || templateCategory == .mine {
                        ForEach(StudioSavedPreset.library(templateLibrary,legacy:savedTemplate).filter{!isMonth || request.month?.recipe($0.recipe) != nil}) {preset in
                            creationTemplateCard(preset.recipe,title:preset.name,id:"saved-"+preset.id.uuidString)
                        }
                    }
                }.padding(16)
            }.id(templateCategory)
        }.background(sheetSurface)
    }

    private var creationTemplateSource:PersonalPage {
        if let existingBaseline {return existingBaseline}
        var page=PersonalPage()
        page.paperRatio=frozenTargetRatio ?? newBook?.fixedPaperRatio ?? store.bookPaperRatio(creationRef)
        return page
    }

    // Loaded items, not all checked PHPicker placeholders, make up the
    // submission after the user explicitly chooses "Use loaded items".
    private var preparedTemplateCount:Int {
        if !calendarDays.isEmpty {return calendarDays.count}
        return (styleFromSubjects ? selectedSubjectMedia.count:ordered.entries.count)+stickerIDs.count
    }

    private func creationTemplateCard(_ candidate:MomentTemplate,title:String,id:String)->some View {
        let actual=request.month?.recipe(candidate) ?? candidate
        let direct=creationScreen == .styles || (isMonth && !calendarDays.isEmpty)
        let mediaCount=preparedTemplateCount
        let input=actual.hasTypedSlots ? styleSubmission(.template,template:actual):nil
        let slotPlan=try? store.creationTemplateSlotPlan(actual,source:creationTemplateSource,incomingCount:mediaCount,
            month:calendarDays.isEmpty ? nil:request.month,dateKeys:calendarDays,types:input?.orderedStudioTypes,liftable:input?.liftableStudioInputs ?? [])
        return Button {
            guard inputSettled,!finished else{return}
            guard let slotPlan else {
                // A locked date or unsupported paper cannot silently swallow
                // a tap. Keep the selection, and use the existing retry UI.
                if direct {
                    draftRetry=styleSubmission(.template,template:actual)
                    saveError=true
                }
                errorMessage=studioText("当前纸页没有合适的空位，请更换纸页。","Choose a page with room for this template.")
                return
            }
            recipe=actual;purpose = .template
            if direct {
                var submission=styleSubmission(.template,template:actual)
                submission.expectedSlots=slotPlan
                if mediaCount>slotPlan.incoming.count {submission.previewedTrayCount=mediaCount-slotPlan.incoming.count}
                submitCreation(submission)
            } else {
                pushCreation(.templatePreview)
                if count>0 {loadCreation(.template,previewOnly:true)}
            }
        } label:{
            VStack(spacing:8) {
                creationTemplateArt(actual,withSelection:direct,catalogSample:!direct && !isMonth && id==candidate.catalogID,
                    sharedPlan:slotPlan,planWasComputed:true)
                    .frame(maxWidth:.infinity)
                Text(title).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                if direct,let slotPlan,slotPlan.incoming.count<mediaCount {
                    let extra=mediaCount-slotPlan.incoming.count
                    Text(studioText("入页 \(slotPlan.incoming.count) · 素材区 \(extra)",
                                    "\(slotPlan.incoming.count) on page · \(extra) in tray"))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }.frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(busy || finished).accessibilityIdentifier("creation-template-"+id)
    }

    private var templateCandidates:[MomentTemplate] {
        let amount=preparedTemplateCount
        let raw=MomentTemplate.gallery()
        let catalog=isMonth ? raw.compactMap{request.month?.recipe($0)}:raw
        guard amount>0,!isMonth else{return catalog}
        let originals=ordered.entries.keys.sorted()
        let types:[Bool]=styleFromSubjects ? selectedSubjectMedia.map { media in
            if case .sticker=media {return true};return false
        }:Array(repeating:false,count:originals.count)
        let sources=types+Array(repeating:true,count:stickerIDs.count)
        let order=styleFromSubjects ? subjectPermutation(stickers:stickerIDs):
            templatePermutation(originalIndices:originals,stickers:stickerIDs)
        let subjects=calendarDays.isEmpty ? order.compactMap{sources.indices.contains($0) ? sources[$0]:nil}:
            Array(repeating:true,count:amount)
        guard let source=existingBaseline else {
            return catalog.map{($0,JournalTemplateSelection.priority($0,subjects:subjects))}
                .sorted{$0.1<$1.1}.map{$0.0}
        }
        let prior=source.studio == nil ? []:source.studioMediaCandidates.filter{
            $0.studioSlotIndex != nil || $0.studioInstanceMember == true
        }
        return catalog.map { candidate in
            let free=store.studioAvailableSlots(candidate,source:source)
            let positions=JournalTemplateSelection.positions(free,for:candidate,existing:prior,
                sameTemplate:source.studio==candidate,additional:subjects.count)
            let used=Array(positions.dropFirst(prior.count))
            let visible=max(0,free.count-prior.count)
            return (candidate,JournalTemplateSelection.priority(candidate,subjects:subjects,availableCount:visible,positions:used))
        }.sorted{$0.1<$1.1}.map{$0.0}
    }

    private var templatePreview:some View {
        ScrollView {
            if let recipe {
                VStack(spacing:10) {
                    if isMonth {targetChip}
                    creationTemplateArt(recipe,withSelection:true).frame(maxWidth:300)
                    if recipe.periodDriven && !isMonth {StudioTemplatePeriodBar(recipe:recipe){self.recipe=$0}}
                    Text(JournalTemplateSelection.fillProgress(selected:preparedTemplateCount,capacity:visibleCapacity(recipe)))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    if count+stickerIDs.count>0 {
                        creationRow("apply-template",studioText("使用模板和已选素材","Use template with selection"),"checkmark") {
                            if !ordered.entries.isEmpty,acceptedPartialSources==sourceOrder {
                                // Exactly the subset visible in the accepted preview.
                                // Do not re-fetch an item the user explicitly skipped.
                                submitCreation(creationSubmission(using:.template,originals:ordered.ordered))
                            } else if count>0 {loadCreation(.template)}
                            else {submitCreation(creationSubmission(using:.template))}
                        }
                    } else {
                        creationRow("empty-template",studioText("直接使用","Use template"),"checkmark") {
                            submitCreation(creationSubmission(using:.template,includeSelection:false))
                        }
                    }
                    creationRow("fill-photos",studioText("从相册或相机填充","Fill from photos or camera"),"photo.on.rectangle") {openAlbum(for:.template)}
                    creationRow("fill-stickers",studioText("从贴纸列表填充","Fill from stickers"),"square.stack") {pushCreation(.stickers)}
                }.padding(16)
            }
        }.frame(maxWidth:.infinity).background(sheetSurface)
    }

    private func selectionCrop(_ media:PickedPaperBackground?,fallback:PhotoCrop?)->PhotoCrop? {
        guard let media,let aspect=media.importGeometry?.aspect,
              let rect=media.cameraAspect?.window(source:aspect) else{return fallback}
        return PhotoCrop(x:rect.minX,y:rect.minY,width:rect.width,height:rect.height)
    }

    private func creationTemplateArt(_ recipe:MomentTemplate,withSelection:Bool=false,catalogSample:Bool=false,
                                     sharedPlan:JournalCreationTemplateSlotPlan?=nil,planWasComputed:Bool=false)->some View {
        let source=creationTemplateSource
        let paper=source.fixedBounds ?? JournalPaperRatio.portrait.extent
        let indices=ordered.entries.keys.sorted()
        let previews=styleFromSubjects ? selectedSubjectIDs.map{subjectPreviews[$0]}:indices.map{templateThumbnails[$0]}
        let order=styleFromSubjects ? subjectPermutation(stickers:stickerIDs):templatePermutation(originalIndices:indices,stickers:stickerIDs)
        let input=recipe.hasTypedSlots && (withSelection || isMonth) && !planWasComputed ? styleSubmission(.template,template:recipe):nil
        let planned=withSelection || isMonth
        let count=calendarDays.isEmpty ? order.count:calendarDays.count
        let monthMedia=calendarLayers
        let plan:JournalCreationTemplateSlotPlan?
        if !planned {plan=nil}
        else if planWasComputed {plan=sharedPlan}
        else {plan=try? store.creationTemplateSlotPlan(recipe,source:source,incomingCount:count,
            month:calendarDays.isEmpty ? nil:request.month,dateKeys:calendarDays,types:input?.orderedStudioTypes,liftable:input?.liftableStudioInputs ?? [])}
        let incoming=Dictionary(uniqueKeysWithValues:(plan?.incoming ?? [:]).map{($0.value,$0.key)})
        let previousByID=Dictionary(uniqueKeysWithValues:source.studioMediaCandidates.map{($0.id,$0)})
        let previous=Dictionary(uniqueKeysWithValues:(plan?.previous ?? [:]).compactMap{entry in
            previousByID[entry.key].map{(entry.value,$0)}
        })
        let filled=planned ? (Array(incoming.keys)+Array(previous.keys)).sorted():
            Array(0..<min(recipe.capacity,31)).filter{recipe.timePrint == nil && recipe.noelID == nil && recipe.winterLife == nil && recipe.cafeLife == nil && recipe.living == nil && (recipe.kind != .lamp || $0%3 == 1)}
        // Resolve media type after applying the same permutation as commit.
        // "Use original" can appear next to true cutouts in the same batch.
        let subjects=styleFromSubjects ? selectedSubjectMedia:[]
        var stickerSlots=Set(previous.compactMap { entry in entry.value.isSticker ? entry.key : nil })
        for (slot,offset) in incoming {
            if monthMedia.indices.contains(offset) {stickerSlots.insert(slot);continue}
            guard order.indices.contains(offset) else{continue}
            let i=order[offset]
            if i>=previews.count {stickerSlots.insert(slot)}
            else if subjects.indices.contains(i),case .sticker = subjects[i] {stickerSlots.insert(slot)}
        }
        let cutouts=stickerSlots
        let staticSubjects=Set(subjects.indices.filter{index in
            if case .sticker(.still)=subjects[index] {return true}
            return false
        })
        var clips:[Int:LivingPreviewClip]=[:]
        if creationScreen == .templatePreview, !styleFromSubjects, !catalogSample,
           recipe.living != nil || recipe.cafeLife == .afternoonStill || recipe.winterLife == .goodnight {
            for (slot,offset) in incoming where order.indices.contains(offset) && !cutouts.contains(slot) {
                let index=order[offset]
                guard indices.indices.contains(index),previews.indices.contains(index),let image=previews[index],
                      let picked=ordered.entries[indices[index]],let bytes=picked.movie,
                      let geometry=picked.importGeometry,let key=geometry.movieKey else{continue}
                let crop=selectionCrop(picked,fallback:recipe.slot(slot,in:paper).crop)
                clips[slot]=LivingPreviewClip(key:key,bytes:bytes,poster:UIImage(cgImage:image),aspect:geometry.aspect,crop:crop)
            }
        }
        return StudioTemplateArt(recipe:recipe,store:store,paper:paper,filledSlots:filled,catalogPoster:catalogSample,
                                 stickerSlots:cutouts,animatePreview:creationScreen == .templatePreview,clips:clips) { index in
            if let offset=incoming[index] {
                if monthMedia.indices.contains(offset) {
                    Group {
                        let layer=monthMedia[offset]
                        JournalThumbnail(store:store,key:layer.sticker,tier:.small,showProgress:false) {image in
                            StudioSlotPreview(image:image,layer:layer,fallbackCrop:layer.isPhoto ? recipe.slot(index,in:paper).crop:nil)
                        }
                    }
                } else if order.indices.contains(offset) {
                    let mediaIndex=order[offset]
                    if previews.indices.contains(mediaIndex),let preview=previews[mediaIndex] {
                        let original = !styleFromSubjects && indices.indices.contains(mediaIndex) ? ordered.entries[indices[mediaIndex]]:nil
                        let crop=cutouts.contains(index) ? nil:selectionCrop(original,fallback:recipe.slot(index,in:paper).crop)
                        if recipe.slots.indices.contains(index),recipe.slots[index].role == .sticker,!cutouts.contains(index) {
                            StudioIsolatedPreview(source:preview)
                        } else {
                            StudioSlotPreview(image:UIImage(cgImage:preview),sticker:cutouts.contains(index),trimAlpha:staticSubjects.contains(mediaIndex),photoCrop:crop)
                        }
                    } else if stickerIDs.indices.contains(mediaIndex-previews.count) {
                        let stickerIndex=mediaIndex-previews.count
                        if let snapshot=frozenReferences,snapshot.layers.indices.contains(stickerIndex) {
                            JournalThumbnail(store:store,key:snapshot.layers[stickerIndex].sticker,tier:.small,showProgress:false) {image in
                                StudioSlotPreview(image:image,layer:snapshot.layers[stickerIndex])
                            }
                        }
                    }
                }
            } else if let layer=previous[index] {
                JournalThumbnail(store:store,key:layer.sticker,tier:.small,showProgress:false) { image in
                    StudioSlotPreview(image:image,layer:layer,fallbackCrop:layer.isPhoto ? recipe.slot(index,in:paper).crop:nil)
                }
            } else if !planned {
                Image(index%2==0 ? "moments-voyage-ocean":"moments-voyage-forest").resizable().scaledToFill()
            }
        }.clipShape(RoundedRectangle(cornerRadius:catalogSample ? 14:10,style:.continuous))
    }

    private var existingPages:some View {
        ScrollView {
            LazyVStack(spacing:8) {
                let book=proposedExistingBook ?? creationRef
                ForEach(store.pageKeys(book),id:\.self) { key in
                    let title=store.notebook.pageNames?[key] ?? store.pageLabel(key)
                    creationRow("page-"+key,title,"doc") {
                        destination=book;newBook=nil;existingPage=key;existingBaseline=store.displayPage(key);destinationName=title
                        freezeTargetRatio();retargetFailedSubmission();navigate(0)
                        if creationScreen == .styles {refreshStylePreview(reuseLayers:true)}
                    }
                }
            }.padding(16)
        }.background(sheetSurface)
    }

    private func selectCreationTarget(_ ref:NotebookRef,new:JournalBook?=nil) {
        destination=ref;newBook=new;existingPage=nil;existingBaseline=nil;destinationName=nil
        freezeTargetRatio();retargetFailedSubmission();navigate(0)
        if creationScreen == .styles {refreshStylePreview(reuseLayers:true)}
    }

    private func freezeTargetRatio() {
        frozenTargetRatio=existingBaseline.map{$0.paperRatio ?? .portrait} ?? newBook?.fixedPaperRatio ?? store.bookPaperRatio(creationRef)
    }

    private func freezeReferencesIfNeeded() {
        guard v4Work else{return}
        if frozenReferences?.matches(stickers:stickerIDs,records:request.dailyRecords)==true {return}
        do {frozenReferences=try store.creationReferenceSnapshot(stickers:stickerIDs,records:request.dailyRecords)}
        catch {frozenReferences=nil;errorMessage=error.localizedDescription}
    }

    private func retargetFailedSubmission() {
        guard var failed=draftRetry else{return}
        // Keep the selected purpose/recipe and ordered inputs, not the old
        // target's baseline or slot solution. No automatic commit on reselect.
        failed=JournalCreationSubmission(purpose:failed.purpose,notebook:creationRef,newBook:newBook,page:existingPage,
            baseline:existingBaseline,originals:failed.originals,stickers:failed.stickers,extracted:failed.extracted,
            template:failed.template,layoutChoice:failed.layoutChoice,dailyRecords:failed.dailyRecords,month:failed.month,
            referenceSnapshot:failed.referenceSnapshot,expectedPaperRatio:frozenTargetRatio,alsoCollect:failed.alsoCollect,
            dailyMetadata:failed.dailyMetadata,mediaOrder:failed.mediaOrder)
        draftRetry=failed
        // Keep retargeted input, but never offer it as the retry for an
        // unrelated camera, picker or preview error.
        saveError=false;loadError=false
    }

    private func acceptProviders(_ items:[JournalImportSelection]) {
        guard scenePhase == .active,!finished else{return}
        if v4Work && !purpose.extracts && items.count+shots.count>itemLimit && items.count>=providers.count {
            // PHPicker requires a positive selectionLimit. Restore existing
            // selection rather than accepting a disallowed extra asset.
            pickerEpoch=UUID()
            return
        }
        providers=items
        if inCreation || onSubjectSelection != nil {updateSourceOrder()}
    }

    private func sourceKey(_ selection:JournalImportSelection)->CreationSourceKey {
        if let id=selection.assetID {return .photo(id)}
        return .provider(ObjectIdentifier(selection.provider))
    }

    private func updateSourceOrder() {
        let keys=providers.map(sourceKey)+shots.map{CreationSourceKey.camera($0.id)}
        let live=Set(keys),previous=sourceOrder
        let old=previous.filter{live.contains($0)}
        let seen=Set(old)
        let next=old+keys.filter{!seen.contains($0)}
        if previous != next {
            acceptedPartialSources=nil
            let loaded=ordered.entries,thumbnails=templateThumbnails
            let prepared=preparedSubjects,previews=subjectPreviews,selection=subjectSelection
            let sessions=dynamicSubjects,results=motionResults,choice=motionChoice
            var retainedSelected=Set<JournalSubjectReviewID>()
            resetPreparedSelection(preservingMotion:true)
            motionChoice.batch=choice.batch
            for (index,session) in sessions {
                if !previous.indices.contains(index) || !next.contains(previous[index]) {session.cancel()}
            }
            // Retain immutable prepared inputs when a user returns to the
            // picker to add or remove another item; only new inputs load.
            for (index,key) in next.enumerated() {
                guard let oldIndex=previous.firstIndex(of:key),let item=loaded[oldIndex],
                      ordered.insert(item,at:index) else{continue}
                templateThumbnails[index]=thumbnails[oldIndex]
                let candidateCount:Int
                if let items=prepared[oldIndex] {
                    preparedSubjects[index]=items;candidateCount=items.count
                } else if let session=sessions[oldIndex] {
                    dynamicSubjects[index]=session;candidateCount=session.reviewCandidates.count
                } else {candidateCount=0}
                if candidateCount>0 {
                    subjectSelection.replace(source:index,count:candidateCount,limit:subjectLimit)
                    for ordinal in 0..<candidateCount {
                        let oldID=JournalSubjectReviewID(source:oldIndex,ordinal:ordinal)
                        let newID=JournalSubjectReviewID(source:index,ordinal:ordinal)
                        subjectPreviews[newID]=previews[oldID]
                        motionResults[newID]=results[oldID]
                        motionChoice.overrides[newID]=choice.overrides[oldID]
                        if selection.selected.contains(oldID) {retainedSelected.insert(newID)}
                    }
                }
            }
            subjectSelection.restore(retainedSelected,explicitSingleChoice:selection.explicitSingleChoice,autoSelectNew:selection.autoSelectNew)
            draftRetry=nil
        }
        sourceOrder=next
        syncTemplatePickOrder()
    }

    private var liveTemplatePicks:[TemplatePick] {
        sourceOrder.map{.original($0)}+stickerIDs.map{.sticker($0)}
    }
    private func syncTemplatePickOrder() {
        let live=liveTemplatePicks,available=Set(live)
        let kept=templatePickOrder.filter{available.contains($0)}
        templatePickOrder=kept+live.filter{!kept.contains($0)}
    }
    private func templatePermutation(originalIndices:[Int],stickers:[String])->[Int] {
        let keys=originalIndices.compactMap{sourceOrder.indices.contains($0) ? TemplatePick.original(sourceOrder[$0]):nil}+stickers.map{.sticker($0)}
        let count=originalIndices.count+stickers.count
        guard keys.count==count,Set(keys).count==count else{return []}
        return JournalCreationSelectionOrder.permutation(preferred:templatePickOrder,canonical:keys)
    }

    private func subjectPermutation(stickers:[String])->[Int] {
        let keys=selectedSubjectIDs.compactMap { id in
            sourceOrder.indices.contains(id.source) ? TemplatePick.original(sourceOrder[id.source]):nil
        }+stickers.map{TemplatePick.sticker($0)}
        // A missing source cannot be silently reinterpreted by the store.
        guard keys.count==selectedSubjectIDs.count+stickers.count else{return []}
        return JournalSubjectReviewSelection.groupedPermutation(preferred:templatePickOrder,canonical:keys)
    }

    private func freezeCreationSources() {
        var source:[CreationSourceKey:CreationSource]=[:]
        for provider in providers {source[sourceKey(provider)] = .provider(provider)}
        for shot in shots {source[.camera(shot.id)] = .camera(shot.media)}
        let inputs=sourceOrder.compactMap{source[$0]}
        // Never compress a missing offset into a different photo's slot.
        frozenSources=inputs.count==sourceOrder.count ? inputs:[]
    }

    private func clearSubjectResults(preservingMotion:Bool=false) {
        preparingSubjects=false
        if !preservingMotion {for session in dynamicSubjects.values {session.cancel()}}
        dynamicSubjects=[:];motionResults=[:];failedMotion=[];trackingSubjects=false
        motionChoice = .init();showSubjectRecovery=false
        preparedSubjects=[:];subjectSelection = .init();subjectFailures=[];subjectPreviews=[:];originalSubjectSet=[:]
    }
    private func resetPreparedSelection(preservingMotion:Bool=false) {
        ordered = .init();missing=[];overBudget=[];frozenProviders=[];frozenShots=[];frozenSources=[]
        clearSubjectResults(preservingMotion:preservingMotion)
        templateThumbnails=[:]
    }

    private func cancelPreparationFromUser() {
        guard !committing else{return}
        let preparingStyle=creationScreen == .styles
        stopPreparing()
        guard preparingStyle else{return}
        if creationScreens.count>1 {_=creationScreens.popLast();restoreCreationRoute()}
        else {dismissFlow()}
    }

    private func clearImportFailure() {
        errorMessage=nil;loadError=false;saveError=false
        targetUnavailable=false;draftRetry=nil
    }

    private func stopPreparing() {
        if inCreation || reviewingExistingSubjects {
            token=UUID();task?.cancel();task=nil;preparingSubjects=false
            loadingStyles=false;loadingTemplatePreview=false
            if trackingSubjects {
                for session in dynamicSubjects.values where session.working {session.stopTracking()}
                trackingSubjects=false
            }
            if reviewingSubjects {
                missing=Array(0..<total).filter{ordered.entries[$0]==nil}
                originalSubjectSet=ordered.entries
                subjectFailures=originalSubjectSet.keys.sorted().filter{preparedSubjects[$0]==nil && dynamicSubjects[$0]==nil}
            }
            errorMessage=nil;loadError=false;saveError=false
        } else {cancelLoad()}
    }

    private func refreshInputProviders()->Bool {
        // Same ID can carry a fresh provider. Keep prepared successes at
        // their exact offsets. Never navigate into an empty review on failure.
        freezeCreationSources()
        guard frozenSources.count==count else {
            clearImportFailure();loadingStyles=false;loadingTemplatePreview=false
            errorMessage=studioText("所选照片已变化，请重新选择。","The photo selection changed. Select again.")
            return false
        }
        return true
    }

    private func loadCreation(_ action:JournalCreationPurpose,previewOnly:Bool=false) {
        let retainedTemplateInput=v4Work && action == .template && count>0 && count+stickerIDs.count<=100
        guard inputSettled,!finished,capacity.canContinue || retainedTemplateInput else{return}
        guard refreshInputProviders() else{return}
        if directlyIngest != (action == .readySticker) {
            clearSubjectResults()
        }
        purpose=action;directlyIngest=action == .readySticker
        if action.extracts && creationScreen != .subjects {pushCreation(.subjects)}
        loadingTemplatePreview=previewOnly
        destination=creationRef
        let waiting=Array(0..<total).filter{ordered.entries[$0]==nil}
        if waiting.isEmpty {commitLoaded()}
        else {startLoad(indices:waiting)}
    }

    private func creationSubmission(using choice:JournalCreationPurpose?=nil,originals:[PickedPaperBackground]=[],
                                    includeSelection:Bool=true)->JournalCreationSubmission {
        let action=choice ?? purpose
        let work=action == .free || action == .collage || action == .template || action == .extract
        return JournalCreationSubmission(purpose:action,notebook:creationRef,newBook:newBook,page:existingPage,
            baseline:existingBaseline,originals:originals,stickers:includeSelection ? stickerIDs:[],
            extracted:action.extracts && includeSelection ? selectedSubjectMedia:[],
            template:action == .template ? recipe:nil,dailyRecords:includeSelection ? request.dailyRecords:[],
            month:includeSelection && !calendarDays.isEmpty ? request.month:nil,
            referenceSnapshot:v4Work && includeSelection && work ? frozenReferences:nil,
            expectedPaperRatio:v4Work && work ? frozenTargetRatio:nil,alsoCollect:action == .extract && alsoCollect,
            dailyMetadata:action == .daily ? selectedSubjectIDs.map{originalSubjectSet[$0.source]?.importMetadata}:[],
            mediaOrder:includeSelection ? (action == .extract
                ? subjectPermutation(stickers:stickerIDs)
                : (!action.extracts ? templatePermutation(originalIndices:originals.isEmpty ? []:ordered.entries.keys.sorted(),stickers:stickerIDs):nil)):nil)
    }

    private func submitCreation(_ input:JournalCreationSubmission) {
        guard let onCreation,!finished,!busy,!permission,!camera,!preparingShot else{return}
        guard scenePhase == .active else {
            draftRetry=input;saveError=true;errorMessage=PersonalStorageError.unavailable.localizedDescription
            return
        }
        clearImportFailure()
        var submission=input
        let work=submission.purpose == .free || submission.purpose == .collage || submission.purpose == .template || submission.purpose == .extract
        if v4Work && work {
            do {
                if !submission.stickers.isEmpty || !submission.dailyRecords.isEmpty {
                    guard let snapshot=submission.referenceSnapshot,
                          snapshot.matches(stickers:submission.stickers,records:submission.dailyRecords) else{throw PersonalStorageError.invalid}
                }
                if let recipe=submission.template,submission.expectedSlots==nil {
                    let amount=submission.originals.count+submission.extracted.count+submission.stickers.count+submission.dailyRecords.count
                    submission.expectedSlots=try store.creationTemplateSlotPlan(recipe,source:creationTemplateSource,incomingCount:amount+(submission.month?.journalMarks.count ?? 0),
                        month:submission.month,dateKeys:submission.dailyRecords.map(\.day)+(submission.month?.journalDays ?? []),types:submission.orderedStudioTypes,liftable:submission.liftableStudioInputs)
                }
                if creationScreen == .templatePreview,let slots=submission.expectedSlots,
                   preparedTemplateCount>slots.incoming.count {
                    submission.previewedTrayCount=preparedTemplateCount-slots.incoming.count
                }
                try store.validateCreationIntent(submission)
            } catch {
                draftRetry=submission;saveError=true;errorMessage=error.localizedDescription;return
            }
        }
        stopLayoutPreparation()
        committing=true;errorMessage=nil;saveError=false
        let epoch=token
        templateCommit=Task { @MainActor in
            await Task.yield()
            defer {
                committing=false;templateCommit=nil
                if epoch != token {resumeLayoutIfNeeded()}
            }
            guard epoch==token,!finished else{return}
            guard scenePhase == .active else {
                draftRetry=submission;saveError=true;errorMessage=PersonalStorageError.unavailable.localizedDescription
                return
            }
            do {
                if submission.template != nil {
                    if let recipe=submission.template,recipe.hasTypedSlots,!submission.originals.isEmpty {
                        let count=submission.orderedStudioTypes.count
                        let plan=try store.creationTemplateSlotPlan(recipe,source:creationTemplateSource,incomingCount:count,
                            types:submission.orderedStudioTypes,liftable:submission.liftableStudioInputs)
                        let order=submission.mediaOrder ?? Array(0..<count)
                        var prepared=submission.originals.map{JournalLayoutPreparedMedia.photo($0)}
                        var changed=false
                        for offset in plan.incoming.keys.sorted() {
                            guard let slot=plan.incoming[offset],recipe.slots.indices.contains(slot),recipe.slots[slot].role == .sticker,
                                  order.indices.contains(offset),submission.originals.indices.contains(order[offset]) else{continue}
                            let i=order[offset],asset=submission.originals[i]
                            let alpha=await Task.detached(priority:.userInitiated){Self.nativeTransparentSticker(asset.still)}.value
                            let cut=try await Self.prepareSubject(asset,importTransparentSticker:alpha && asset.movie==nil)
                            guard epoch==token,!finished,!Task.isCancelled else{return}
                            prepared[i] = .sticker(cut);changed=true
                        }
                        if changed {
                            submission.extracted=prepared+submission.extracted
                            submission.originals=[]
                            submission.expectedSlots=try store.creationTemplateSlotPlan(recipe,source:creationTemplateSource,
                                incomingCount:count,types:submission.orderedStudioTypes)
                            try store.validateCreationIntent(submission)
                        }
                    }
                    await store.prepareTemplateSubjects(submission)
                    guard epoch==token,!finished else{return}
                    guard scenePhase == .active else{throw PersonalStorageError.unavailable}
                }
                let ids=try onCreation(submission)
                // The selected originals already have validated content keys.
                // Never populate the cache from a failed/cancelled transaction.
                let committed=Set(submission.originals.compactMap{$0.importGeometry?.stillKey})
                for (index,image) in templateThumbnails {
                    if let key=ordered.entries[index]?.importGeometry?.stillKey,committed.contains(key) {
                        store.primeCommittedImportPreview(image,key:key)
                    }
                }
                draftRetry=nil
                if submission.purpose == .collect || submission.purpose == .readySticker {
                    if request.creation == .collection && suspendedMaker==nil {
                        finished=true;close()
                    } else {
                        collectedIDs=ids;pushCreation(.collected)
                    }
                } else {finished=true;close()}
            } catch {
                draftRetry=submission;saveError=true;errorMessage=error.localizedDescription
            }
        }
    }

    private func beginExistingSubjectReview() {
        guard !busy,!finished,capacity.canContinue,onSubjectSelection != nil else{return}
        updateSourceOrder()
        guard refreshInputProviders() else{return}
        directlyIngest=false;destination = .diary
        reviewingExistingSubjects=true
        let waiting=Array(0..<total).filter{ordered.entries[$0]==nil}
        if waiting.isEmpty {commitLoaded()} else {startLoad(indices:waiting)}
    }

    private func showSubjects() {
        if inCreation && creationScreen != .subjects {pushCreation(.subjects)}
        originalSubjectSet=ordered.entries
        let pending=originalSubjectSet.keys.sorted().filter{preparedSubjects[$0]==nil && dynamicSubjects[$0]==nil}
        prepareSubjects(pending)
    }

    private func prepareSubjects(_ indices:[Int]) {
        guard !indices.isEmpty,!busy else{return}
        let source=originalSubjectSet,asIs=directlyIngest,epoch=UUID()
        token=epoch;preparingSubjects=true;subjectPreparationTotal=indices.count;subjectPreparationCompleted=0
        task=Task { @MainActor in
            defer {if token==epoch {task=nil;preparingSubjects=false}}
            for index in indices {
                guard !Task.isCancelled,token==epoch,let item=source[index] else{return}
                do {
                    if !asIs,item.movie != nil {
                        let session=try await DynamicStickerSession.reviewSource(item)
                        guard !Task.isCancelled,token==epoch else{session.cancel();return}
                        let thumbnails:[CGImage?]
                        do {thumbnails=try await session.reviewThumbnails()}
                        catch {session.cancel();throw error}
                        guard !Task.isCancelled,token==epoch else{session.cancel();return}
                        dynamicSubjects[index]?.cancel()
                        dynamicSubjects[index]=session
                        subjectSelection.replace(source:index,count:thumbnails.count,limit:subjectLimit)
                        for (ordinal,preview) in thumbnails.enumerated() {
                            subjectPreviews[JournalSubjectReviewID(source:index,ordinal:ordinal)]=preview
                        }
                        subjectFailures.removeAll{$0==index}
                        subjectPreparationCompleted+=1
                        continue
                    }
                    let media:[JournalLayoutPreparedMedia]
                    if asIs {
                        media=[.sticker(try await Self.prepareSubject(item,importTransparentSticker:true))]
                    } else {
                        let other=preparedMediaForReview+ordered.entries.filter{$0.key != index}.values.map{JournalLayoutPreparedMedia.photo($0)}
                        let occupied=try await JournalLayoutPreparedMedia.uniqueByteCountsAsync(other)
                        guard !Task.isCancelled,token==epoch else{return}
                        let budget=max(0,128_000_000-occupied.reduce(0,+))
                        media=try await JournalLayoutPreparedSticker.extractForReview(item,budget:budget).map{.sticker($0)}
                    }
                    guard !Task.isCancelled,token==epoch else{return}
                    guard try await reviewFitsAsync(media,replacingSource:index) else {
                        throw PersonalStorageError.invalid
                    }
                    let previews=try await JournalLayoutPreparedMedia.reviewThumbnails(media)
                    guard !Task.isCancelled,token==epoch else{return}
                    installSubjects(media,source:index,previews:previews)
                    subjectFailures.removeAll{$0==index}
                } catch {
                    guard !Task.isCancelled,token==epoch else{return}
                    if !subjectFailures.contains(index) {subjectFailures.append(index)}
                }
                subjectPreparationCompleted+=1
            }
        }
    }

    static func prepareSubject(_ item:PickedPaperBackground,importTransparentSticker:Bool) async throws -> JournalLayoutPreparedSticker {
        guard importTransparentSticker else{return try await JournalLayoutPreparedSticker.extract(item)}
        guard item.movie==nil else{throw JournalLiftError.invalidPhoto}
        let bytes=item.still
        let transparent=await Task.detached(priority:.userInitiated) {
            Self.nativeTransparentSticker(bytes)
        }.value
        guard transparent else{throw JournalLiftError.invalidPhoto}
        return .still(original:bytes,cutout:bytes)
    }

    nonisolated private static func nativeTransparentSticker(_ bytes:Data)->Bool {
        guard let source=CGImageSourceCreateWithData(bytes as CFData,nil),CGImageSourceGetCount(source)==1,
              let image=JournalImportPreview.thumbnail(bytes,maxPixel:256) else{return false}
        switch image.alphaInfo {
        case .first,.last,.premultipliedFirst,.premultipliedLast,.alphaOnly:break
        default:return false
        }
        var rgba=[UInt8](repeating:0,count:image.width*image.height*4)
        let rendered=rgba.withUnsafeMutableBytes { pixels -> Bool in
            let flags=CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            guard let context=CGContext(data:pixels.baseAddress,width:image.width,height:image.height,
                bitsPerComponent:8,bytesPerRow:image.width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:flags) else{return false}
            context.setBlendMode(.copy)
            context.draw(image,in:CGRect(x:0,y:0,width:CGFloat(image.width),height:CGFloat(image.height)))
            context.flush()
            return true
        }
        guard rendered else{return false}
        let alpha=stride(from:3,to:rgba.count,by:4)
        return alpha.contains(where:{rgba[$0]<250}) && alpha.contains(where:{rgba[$0]>5})
    }

    private func saveSubject(_ subject:JournalLayoutPreparedSticker,edit:SubjectEdit)throws {
        guard scenePhase == .active,edit.epoch==token,reviewingSubjects,
              originalSubjectSet[edit.index] != nil else{throw PersonalStorageError.invalid}
        let media=JournalLayoutPreparedMedia.sticker(subject)
        if let id=edit.candidate {
            guard failedMotion.contains(id),reviewFits([media]) else{throw PersonalStorageError.invalid}
            motionResults[id]=media
            switch subject {
            case .motion: motionChoice.overrides[id]=true
            case .still: motionChoice.overrides[id]=false
            }
            if case .motion(let result)=subject,let bytes=result.frames.first {
                subjectPreviews[id]=JournalImportPreview.thumbnail(bytes,maxPixel:256)
            }
            failedMotion.remove(id)
            return
        }
        guard reviewFits([media],replacingSource:edit.index) else{throw PersonalStorageError.invalid}
        installSubjects([media],source:edit.index)
        subjectFailures.removeAll{$0==edit.index}
    }

    private func installSubjects(_ items:[JournalLayoutPreparedMedia],source:Int,previews:[CGImage?]?=nil) {
        dynamicSubjects[source]?.cancel();dynamicSubjects[source]=nil
        motionResults=motionResults.filter{$0.key.source != source}
        motionChoice.overrides=motionChoice.overrides.filter{$0.key.source != source}
        failedMotion=failedMotion.filter{$0.source != source}
        preparedSubjects[source]=items
        subjectSelection.replace(source:source,count:items.count,limit:subjectLimit)
        subjectPreviews=subjectPreviews.filter{$0.key.source != source}
        for (ordinal,media) in items.enumerated() {
            if let previews,previews.indices.contains(ordinal) {
                subjectPreviews[JournalSubjectReviewID(source:source,ordinal:ordinal)]=previews[ordinal]
                continue
            }
            let bytes:Data?
            switch media {
            case .photo(let item):bytes=item.still
            case .sticker(.still(_,let cutout)):bytes=cutout
            case .sticker(.motion(let motion)):bytes=motion.frames.first
            }
            if let bytes {subjectPreviews[JournalSubjectReviewID(source:source,ordinal:ordinal)]=JournalImportPreview.thumbnail(bytes,maxPixel:256)}
        }
    }

    private func confirmSubjects() {
        let ids=selectedSubjectIDs
        guard (!busy || (preparingSubjects && task != nil)),!committing,!trackingSubjects,!finished,scenePhase == .active,!ids.isEmpty,ids.count<=subjectLimit else{return}
        if preparingSubjects {
            // The explicitly selected, already visible subjects are the full
            // submission. Never silently append an unfinished source later.
            token=UUID();task?.cancel();task=nil;preparingSubjects=false
            let unfinished=originalSubjectSet.keys.filter{preparedSubjects[$0]==nil && dynamicSubjects[$0]==nil}
            subjectFailures=Array(Set(subjectFailures).union(unfinished)).sorted()
            subjectSelection.restore(Set(ids),explicitSingleChoice:subjectSelection.explicitSingleChoice,autoSelectNew:false)
        }
        let unresolved=ids.filter{dynamicSubjects[$0.source] != nil && readySubject($0)==nil}
        if !unresolved.isEmpty {trackSelectedSubjects(unresolved);return}
        if hasSelectedMotionSource {preferDynamicSticker=motionChoice.batch ?? preferDynamicSticker}
        let selected=selectedSubjectMedia
        guard selected.count==ids.count else{return}
        if inCreation {
            if v4Work && purpose == .extract {styleFromSubjects=true;presentStyles()}
            else {submitCreation(creationSubmission())}
            return
        }
        guard let onSubjectSelection else{return}
        clearImportFailure()
        committing=true
        let epoch=token
        Task { @MainActor in
            await Task.yield()
            defer {committing=false}
            guard token==epoch,!finished,scenePhase == .active else{return}
            do {try onSubjectSelection(selected);finished=true;close()}
            catch {saveError=true;errorMessage=error.localizedDescription}
        }
    }

    private func useStaticSubject(_ id:JournalSubjectReviewID) {
        guard !busy,scenePhase == .active,failedMotion.contains(id),let session=dynamicSubjects[id.source] else{return}
        do {
            let item=JournalLayoutPreparedMedia.sticker(try session.staticReviewCandidate(id.ordinal))
            guard reviewFits([item]) else{throw PersonalStorageError.invalid}
            motionChoice.overrides[id]=false
            motionResults[id]=item;failedMotion.remove(id)
        } catch {errorMessage=error.localizedDescription}
    }

    private func trackSelectedSubjects(_ ids:[JournalSubjectReviewID],submitWhenReady:Bool=true) {
        let epoch=UUID()
        token=epoch;trackingSubjects=true;trackingHasMotion=false;trackedCount=0;trackingTotal=ids.count
        failedMotion.subtract(ids)
        task=Task { @MainActor in
            defer {if token==epoch {task=nil;trackingSubjects=false}}
            for id in ids {
                guard !Task.isCancelled,token==epoch,let session=dynamicSubjects[id.source] else{return}
                do {
                    let media:JournalLayoutPreparedMedia
                    if wantsMotion(id) {
                        media = .sticker(.motion(try await session.prepareDeferredReviewCandidate(id.ordinal)))
                    } else {
                        media = .sticker(try await session.prepareStaticReviewCandidate(id.ordinal))
                    }
                    guard !Task.isCancelled,token==epoch else{return}
                    guard try await reviewFitsAsync([media]) else{throw PersonalStorageError.invalid}
                    guard !Task.isCancelled,token==epoch else{return}
                    motionResults[id]=media
                } catch {
                    guard !Task.isCancelled,token==epoch else{return}
                    failedMotion.insert(id)
                }
                trackedCount+=1
            }
            guard !Task.isCancelled,token==epoch else{return}
            task=nil;trackingSubjects=false
            if submitWhenReady,failedMotion.isDisjoint(with:subjectSelection.selected) {confirmSubjects()}
        }
    }

    private var subjectActionTitle:String {
        if !inCreation {return studioText("确认使用","Use stickers")}
        if purpose == .daily {return studioText("记录","Record")}
        if purpose == .extract {
            return v4Work ? studioText("选择款式","Choose style"):studioText("贴到手帐","Add to journal")
        }
        return studioText("收藏","Collect")
    }

    private var subjectPreview:some View {
        VStack(spacing:0) {
            JournalSubjectReviewHeader(found:subjectSelection.available.count,selected:selectedSubjectIDs.count,
                allSelected:subjectSelection.selected.count==min(subjectLimit,subjectSelection.available.count),showToggle:subjectLimit>1 && !subjectSelection.available.isEmpty,
                disabled:committing || trackingSubjects,toggle:{subjectSelection.toggleAll(limit:subjectLimit)})
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    JournalSubjectReviewGrid(tiles:subjectTiles,selected:subjectSelection.selected,toggle:{id in
                        guard !committing,!trackingSubjects else{return}
                        subjectSelection.toggle(id,limit:subjectLimit)
                        UISelectionFeedbackGenerator().selectionChanged()
                    },toggleMotion:{id in changeSubjectMode(id)})
                    if !busy && subjectTiles.isEmpty {
                        Text(studioText("未找到可用贴纸","No usable stickers found")).font(.subheadline).foregroundStyle(.secondary)
                            .frame(maxWidth:.infinity,minHeight:80)
                        if !subjectFailures.isEmpty {
                            Button(studioText("重新提取","Try again")) {prepareSubjects(subjectFailures.sorted())}
                                .frame(minHeight:44)
                        } else if !retryableIndices.isEmpty {
                            Button(studioText("重试加载","Retry loading")) {startLoad(indices:retryableIndices)}
                                .frame(minHeight:44)
                        }
                    }
                    if !busy && (!failedMotion.isDisjoint(with:subjectSelection.selected) || !subjectFailures.isEmpty || !missing.isEmpty) {
                        DisclosureGroup(isExpanded:$showSubjectRecovery) {
                            subjectRecovery
                        } label:{
                            Text(studioText("查看未完成的素材","View unfinished items")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.padding(.horizontal,16).padding(.vertical,8)
            }.scrollIndicators(.hidden)
            subjectReviewFooter
        }
    }

    @ViewBuilder private var subjectReviewStatus:some View {
        if busy && !committing {
            HStack(spacing:8) {
                ProgressView().controlSize(.small)
                Text(subjectProgressText).font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth:.infinity,minHeight:44)
        }
    }
    private var subjectProgressText:String {
        guard trackingSubjects else {
            return studioText("正在提取主体","Extracting subjects")+" \(subjectPreparationCompleted)/\(subjectPreparationTotal)"
        }
        let title=trackingHasMotion ? studioText("正在生成动态贴纸","Creating dynamic stickers"):studioText("正在准备贴纸","Preparing stickers")
        return title+" \(trackedCount)/\(trackingTotal)"
    }
    private var retryableIndices:[Int] {missing.filter{!overBudget.contains($0)}}
    private var capacityMessage:String {
        return studioText("\(overBudget.count) 项超过处理容量，可减少素材后重试。",
                          "\(overBudget.count) items exceed the processing capacity. Try fewer items.")
    }
    @ViewBuilder private var subjectRecovery:some View {
        ForEach(failedMotion.intersection(subjectSelection.selected).sorted(),id:\.self) {id in
            JournalSubjectTrackRecovery(id:id,disabled:busy,still:{useStaticSubject(id)},
                retry:{trackSelectedSubjects([id],submitWhenReady:false)},manual:{
                    if let source=originalSubjectSet[id.source] {
                        subjectEdit=SubjectEdit(index:id.source,source:source,epoch:token,candidate:id)
                    }
                })
        }
        ForEach(subjectFailures.sorted(),id:\.self) {index in
            sourceRecovery(index)
        }
        if !subjectFailures.isEmpty {
            Button(MomentL10n.text("Retry")) {prepareSubjects(subjectFailures.sorted())}.frame(minHeight:44).disabled(busy)
            if directlyIngest {
                Button(studioText("提取失败项的主体","Extract subjects from failed items")) {
                    directlyIngest=false;prepareSubjects(subjectFailures.sorted())
                }.frame(minHeight:44).disabled(busy)
            }
        }
        if !overBudget.isEmpty {Text(capacityMessage).font(.caption).foregroundStyle(.secondary)}
        if !retryableIndices.isEmpty {
            let positions=retryableIndices.sorted().map{String($0+1)}.joined(separator:", ")
            Button(studioText("重试未加载的第 \(positions) 项","Retry unavailable items \(positions)")) {startLoad(indices:retryableIndices)}
                .frame(minHeight:44).disabled(busy)
        }
    }
    private func sourceRecovery(_ index:Int)->some View {
        VStack(alignment:.leading,spacing:4) {
            Text(studioText("素材","Item")+" \(index+1) · "+studioText("未能提取主体","Extraction failed"))
                .font(.caption).foregroundStyle(.secondary)
            if !directlyIngest,let original=originalSubjectSet[index] {
                Button(studioText("手动选择","Choose subject")) {
                    subjectEdit=SubjectEdit(index:index,source:original,epoch:token)
                }.frame(minHeight:44).disabled(busy)
            }
            if inCreation,purpose == .extract,let original=originalSubjectSet[index] {
                Button(studioText("使用原图","Use original")) {
                    let media=JournalLayoutPreparedMedia.photo(original)
                    guard reviewFits([media]) else{
                        errorMessage=studioText("素材超出处理容量","Import capacity exceeded");return
                    }
                    installSubjects([media],source:index);subjectFailures.removeAll{$0==index}
                }.frame(minHeight:44).disabled(busy)
            }
        }
    }
    private var subjectReviewFooter:some View {
        VStack(spacing:8) {
            subjectReviewStatus
            if hasSelectedMotionSource {
                JournalSubjectReviewModePicker(motion:motionChoice.batch ?? preferDynamicSticker,change:{changeSubjectMode(batch:$0)})
                    .disabled((busy && !preparingSubjects) || committing || trackingSubjects)
                let dynamicCount=selectedSubjectIDs.filter{dynamicSubjects[$0.source] != nil && wantsMotion($0)}.count
                if dynamicCount>0 && dynamicCount<selectedSubjectIDs.count {
                    Text(studioText("静态 \(selectedSubjectIDs.count-dynamicCount) · 动态 \(dynamicCount)","Still \(selectedSubjectIDs.count-dynamicCount) · Dynamic \(dynamicCount)"))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            if inCreation && purpose == .extract {
                targetChip.disabled(busy)
                Toggle(studioText("同时收藏贴纸","Also collect stickers"),isOn:$alsoCollect).frame(minHeight:44).disabled(committing)
            }
            if subjectLimit == JournalFreeStickerImport.limit {
                Text("\(selectedSubjectIDs.count) / \(subjectLimit)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            } else if selectedSubjectIDs.count>subjectLimit {
                Text(studioText("最多选择","Select up to")+" \(subjectLimit)").font(.caption).foregroundStyle(.secondary)
            }
            Button {
                if canUseReadySubjects {
                    subjectSelection.restore(Set(readySubjectIDs),explicitSingleChoice:subjectSelection.explicitSingleChoice,autoSelectNew:subjectSelection.autoSelectNew)
                }
                confirmSubjects()
            } label: {
                HStack {
                    if committing {ProgressView().tint(.white)}
                    Text(canUseReadySubjects
                         ? studioText("仅\(subjectActionTitle)已就绪的 \(readySubjectIDs.count) 张","\(subjectActionTitle) \(readySubjectIDs.count) ready")
                         : preparingSubjects ? studioText("\(subjectActionTitle)已选的 \(selectedSubjectIDs.count) 张","\(subjectActionTitle) \(selectedSubjectIDs.count) selected")
                         : "\(subjectActionTitle) (\(selectedSubjectIDs.count))").font(.body.weight(.semibold))
                }.frame(maxWidth:.infinity,minHeight:44)
            }.buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius:12))
                .disabled((busy && !preparingSubjects) || committing || trackingSubjects || selectedSubjectIDs.isEmpty || selectedSubjectIDs.count>subjectLimit)
                .accessibilityIdentifier("subject-review-confirm")
        }.padding(.horizontal,16).padding(.vertical,12).background(.regularMaterial)
    }

    private func navigate(_ next:Int) {
        if next==1 {refreshBookRows()}
        withAnimation(JournalMotion.local(reduced:reduceMotion)) {step=next}
    }
    private func refreshBookRows() {
        // Snapshot once per entry, instead of scanning each book's page order
        // every time picker selection or progress changes.
        bookRows=refs.map {ref in
            let coverKey=store.lastPage(ref).flatMap{key in store.displayPage(key).items.first(where:{$0.hasMedia})?.sticker}
            return JournalImportBookRow(ref:ref,name:store.bookName(ref),coverKey:coverKey,
                                        ratio:store.bookPaperRatio(ref),preferred:ref==request.preferred)
        }
    }
    private var destinationMediaCount:Int {
        if creationScreen == .styles || creationScreen == .templatePreview || !calendarDays.isEmpty {
            return preparedTemplateCount
        }
        return (styleFromSubjects ? selectedSubjectIDs.count:(reselectLoaded ? ordered.entries.count:count))+stickerIDs.count
    }
    private var notebookPage:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:0) {
                VStack(alignment:.leading,spacing:5) {
                    Text(MomentL10n.format("%lld selected",Int64(destinationMediaCount))).font(.title2.weight(.semibold))
                        .accessibilityIdentifier("creation-target-count")
                    Text(MomentL10n.text("Choose where to create your new page.")).font(.subheadline).foregroundStyle(.secondary)
                }.padding(.bottom,18)
                ForEach(bookRows) {row in
                    if inCreation {
                        HStack(spacing:8) {
                            Button {selectCreationTarget(row.ref)} label:{notebookRow(row)}
                                .buttonStyle(.plain).accessibilityIdentifier("import-book-"+row.id)
                            if !store.pageKeys(row.ref).isEmpty {
                                Button {
                                    proposedExistingBook=row.ref;navigate(3)
                                } label:{Image(systemName:"book.pages").frame(width:44,height:44)}
                                    .accessibilityLabel(studioText("浏览已有页","Browse existing pages"))
                            }
                        }
                    } else {
                        Button {select(row.ref,new:nil)} label:{notebookRow(row)}
                            .buttonStyle(.plain).accessibilityIdentifier("import-book-"+row.id)
                    }
                    Divider().padding(.leading,68)
                }
                Button {name="";ratio = .newNotebook;finish=store.notebook.defaultFinish ?? .fine;navigate(2)} label:{
                    HStack(spacing:12) {
                        Image(systemName:"plus").font(.title3.weight(.medium)).frame(width:48,height:58)
                            .background(.quaternary,in:RoundedRectangle(cornerRadius:8))
                        Text(MomentL10n.text("New notebook")).font(.body.weight(.medium))
                        Spacer()
                        Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.padding(.vertical,12).frame(minHeight:58).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("import-new-book")
            }.padding(.horizontal,20).padding(.vertical,16)
        }.background(sheetSurface)
            .transition(.opacity)
    }
    private func notebookRow(_ row:JournalImportBookRow)->some View {
        HStack(spacing:12) {
            ZStack(alignment:.leading) {
                RoundedRectangle(cornerRadius:7).fill(Color(uiColor:.secondarySystemBackground))
                if let key=row.coverKey {
                    JournalThumbnail(store:store,key:key,tier:.small,showProgress:false) {image in
                        Image(uiImage:image).resizable().scaledToFill()
                    }.frame(width:48,height:58).clipped().clipShape(RoundedRectangle(cornerRadius:7))
                } else {Image(systemName:"book.closed").frame(maxWidth:.infinity,maxHeight:.infinity).foregroundStyle(.secondary)}
                Rectangle().fill(.black.opacity(0.1)).frame(width:3).padding(.leading,5).padding(.vertical,2)
            }.frame(width:48,height:58).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:4) {
                Text(row.name).font(.body.weight(.medium)).foregroundStyle(.primary)
                HStack(spacing:6) {
                    Text(row.ratio.rawValue)
                    if row.preferred {Text("·");Text(MomentL10n.text("Current notebook"))}
                }.font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth:.infinity,alignment:.leading)
            Image(systemName:"chevron.right").font(.caption.weight(.medium)).foregroundStyle(.secondary)
        }.padding(.vertical,10).frame(minHeight:64).contentShape(Rectangle())
    }
    private var newNotebookPage:some View {
        Form {
            TextField(MomentL10n.text("Notebook name"),text:$name).accessibilityIdentifier("import-notebook-name")
            Picker(MomentL10n.text("Paper size"),selection:$ratio) {
                ForEach(JournalPaperRatio.allCases) {value in Text(value.rawValue).tag(value)}
            }
            Picker(MomentL10n.text("Paper"),selection:$finish) {
                ForEach(PaperFinish.allCases,id:\.self) {value in Text(MomentL10n.text(value.rawValue)).tag(value)}
            }
            Button(MomentL10n.text("Create")) {
                let title=name.trimmingCharacters(in:.whitespacesAndNewlines)
                guard !title.isEmpty else{return}
                let book=JournalBook(name:String(title.prefix(80)),finish:finish,paperRatio:ratio)
                if inCreation {selectCreationTarget(.custom(book.id),new:book)} else {select(.custom(book.id),new:book)}
            }.disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
        }.scrollContentBackground(.hidden).background(sheetSurface).transition(.opacity)
    }
    private var progressOverlay:some View {
        ZStack {
            Color.black.opacity(0.14).ignoresSafeArea()
            VStack(alignment:.leading,spacing:14) {
                if committing {ProgressView().frame(maxWidth:.infinity)}
                else {ProgressView(value:importProgress.fraction).accessibilityIdentifier("import-progress")}
                Text(committing ? MomentL10n.text("Saving your page…"):
                    (creationScreen == .subjects ? studioText("正在提取主体","Extracting subjects"):MomentL10n.text("Preparing your media…"))).font(.headline).accessibilityIdentifier(committing ? "import-saving-phase":"import-preparing-phase")
                Text(committing ? MomentL10n.text("Keeping your original media."):MomentL10n.format("Importing %lld / %lld",Int64(progress),Int64(total)))
                    .font(.subheadline).foregroundStyle(.secondary)
                if !committing {
                    Button(MomentL10n.text("Cancel"),role:.cancel,action:cancelPreparationFromUser)
                        .frame(minHeight:44).frame(maxWidth:.infinity)
                }
            }.padding(22).frame(maxWidth:300)
                .background(Color(uiColor:.systemBackground),in:RoundedRectangle(cornerRadius:20))
                .padding(20).accessibilityElement(children:.contain)
                .accessibilityIdentifier("import-loading")
        }
    }
    private func dismissFlow() {
        guard !committing else{return}
        stopLayoutPreparation()
        cancelLoad();clearSubjectResults()
        if let suspendedMaker {for session in suspendedMaker.sessions.values {session.cancel()}}
        suspendedMaker=nil;preparingShot=false;permission=false;close()
    }
    private func openCamera() {
        guard !permission,!camera,!preparingShot,!busy,capacity.remaining>0 else{return}
        clearImportFailure()
        guard AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.back) != nil else {
            loadError=false;errorMessage=MomentL10n.text("Camera unavailable. Choose a photo from your library.");return
        }
        permission=true;loadError=false;saveError=false
        let epoch=token
        Task { @MainActor in
            let allowed=await AVCaptureDevice.requestAccess(for:.video)
            guard token==epoch,!finished else{return}
            permission=false
            if allowed,count<itemLimit {camera=true}
            else if allowed {loadError=false;errorMessage=MomentL10n.text("Selection is full.")}
            else {loadError=false;errorMessage=MomentL10n.text("Camera access is off. Choose a photo instead.")}
        }
    }
    private func acceptShot(_ shot:JournalCameraResult) {
        camera=false
        guard count<itemLimit,!preparingShot else{loadError=false;saveError=false;errorMessage=MomentL10n.text("Selection is full.");return}
        guard photosOnly || mixed || shot.movie != nil else {loadError=false;saveError=false;errorMessage=MomentL10n.text("Turn on Live Photo to add a moving photo.");return}
        preparingShot=true
        let preservesCameraOriginal=inCreation || onSubjectSelection != nil
        let epoch=token
        Task { @MainActor in
            do {
                let (bytes,preview)=try await Task.detached(priority:.userInitiated) {
                    let bytes=try !preservesCameraOriginal && shot.movie == nil ? shot.aspect.staticData(shot.still):shot.still
                    return (bytes,JournalImportPreview.thumbnail(bytes))
                }.value
                guard token==epoch,!finished else{return}
                preparingShot=false
                guard count<itemLimit else{loadError=false;saveError=false;errorMessage=MomentL10n.text("Selection is full.");return}
                let media=PickedPaperBackground(still:bytes,movie:shot.movie,cameraAspect:preservesCameraOriginal || shot.movie != nil ? shot.aspect:nil,importMetadata:DailyPhotoMetadata.camera(at:shot.capturedAt,zone:.current))
                let retained=shots.reduce(0){$0+$1.media.still.count+($1.media.movie?.count ?? 0)}
                guard bytes.count+(shot.movie?.count ?? 0)<=128_000_000-retained else{
                    loadError=false;saveError=false;errorMessage=MomentL10n.text("Captured media exceeds the import limit. Remove an item and try again.");return
                }
                shots.append(JournalImportCapture(media:media,thumbnail:preview.map{UIImage(cgImage:$0)}))
                if inCreation || onSubjectSelection != nil {updateSourceOrder()}
            } catch {
                guard token==epoch,!finished else{return}
                preparingShot=false;loadError=false;saveError=false;errorMessage=error.localizedDescription
            }
        }
    }
    private func select(_ ref:NotebookRef,new:JournalBook?) {
        guard !busy,!finished,!preparingShot,capacity.canContinue else{return}
        destination=ref;newBook=new
        if reselectLoaded,!ordered.entries.isEmpty {
            reselectLoaded=false;commitLoaded();return
        }
        ordered = .init();missing=[];overBudget=[];frozenProviders=providers;frozenShots=shots.map(\.media)
        startLoad(indices:Array(0..<count))
    }
    private func startLoad(indices:[Int]) {
        guard !busy,!finished,destination != nil else{return}
        clearImportFailure()
        acceptedPartialSources=nil
        let frozen=frozenProviders,photos=frozenShots,creation=frozenSources,epoch=UUID()
        let loadingTotal=total
        token=epoch;progress=ordered.entries.count
        task=Task { @MainActor in
            let span=JournalTrace.begin("ImportPrepareMedia")
            defer {JournalTrace.end(span)}
            var loaded=ordered
            var exceeded=overBudget.subtracting(indices)
            var failures=missing.filter{!indices.contains($0)}
            for index in indices {
                guard !Task.isCancelled,token==epoch else{return}
                do {
                    let pickedSource:CreationSource
                    if inCreation || reviewingExistingSubjects {
                        guard creation.indices.contains(index) else{throw PersonalStorageError.invalid}
                        pickedSource=creation[index]
                    } else if frozen.indices.contains(index) {
                        pickedSource = .provider(frozen[index])
                    } else {
                        guard photos.indices.contains(index-frozen.count) else{throw PersonalStorageError.invalid}
                        pickedSource = .camera(photos[index-frozen.count])
                    }
                    var picked:PickedPaperBackground
                    switch pickedSource {
                    case .provider(let source):
                        if source.sweepAsset,let identifier=source.assetID {
                            picked=try await PaperBackgroundLoader.loadSweepAsset(identifier,photosOnly:photosOnly,mixed:mixed)
                        } else if photosOnly {
                            picked=try await PaperBackgroundLoader.load(source.provider,kind:.photo)
                        } else {picked=try await PaperBackgroundLoader.loadForeground(source.provider,mixed:mixed,creation:inCreation && purpose != .readySticker)}
                        if request.recordsDaily || (inCreation && purpose == .daily),let id=source.assetID,
                           PHPhotoLibrary.authorizationStatus(for:.readWrite) == .authorized || PHPhotoLibrary.authorizationStatus(for:.readWrite) == .limited,
                           let asset=PHAsset.fetchAssets(withLocalIdentifiers:[id],options:nil).firstObject {
                            picked.importMetadata=DailyPhotoMetadata(capturedAt:asset.creationDate,latitude:asset.location?.coordinate.latitude,longitude:asset.location?.coordinate.longitude)
                        }
                    case .camera(let camera):picked=camera
                    }
                    guard !Task.isCancelled,token==epoch else{return}
                    if !photosOnly {
                        let original=picked
                        picked=try await Task.detached(priority:.userInitiated) {try original.preparingImportGeometry()}.value
                    }
                    guard !Task.isCancelled,token==epoch else{return}
                    if loaded.insert(picked,at:index) {
                        if inCreation || reviewingExistingSubjects {ordered=loaded}
                    } else {
                        failures.append(index)
                        if loaded.entries[index]==nil {exceeded.insert(index)}
                    }
                } catch {if Task.isCancelled || token != epoch{return};failures.append(index)}
                progress+=1
            }
            guard token==epoch,!Task.isCancelled else{return}
            ordered=loaded;missing=failures.sorted();overBudget=exceeded;task=nil
            if reviewingSubjects {
                if !ordered.entries.isEmpty {showSubjects()}
            } else if failures.isEmpty {commitLoaded()}
            else {
                loadError=true
                let summary=MomentL10n.format("%lld of %lld items could not be loaded.",Int64(failures.count),Int64(loadingTotal))
                errorMessage=exceeded.isEmpty ? summary : summary+" "+capacityMessage
            }
        }
    }
    private func cancelLoad() {
        guard !committing else{return}
        token=UUID();task?.cancel();task=nil
        errorMessage=nil;loadError=false;saveError=false;targetUnavailable=false;reselectLoaded=false;progress=0
        ordered = .init();missing=[];overBudget=[];destination=nil;newBook=nil;frozenProviders=[];frozenShots=[]
    }
    private func commitLoaded() {
        guard !busy,!finished,let destination,!ordered.ordered.isEmpty else{return}
        let media=ordered.ordered,book=newBook,epoch=token
        if reviewingExistingSubjects {showSubjects();return}
        if inCreation {
            if loadingTemplatePreview {
                let entries=ordered.entries.sorted{$0.key<$1.key}
                task=Task { @MainActor in
                    defer {
                        if token==epoch {task=nil;loadingTemplatePreview=false}
                    }
                    var previews=templateThumbnails.filter{ordered.entries[$0.key] != nil}
                    for (index,entry) in entries where previews[index]==nil {
                        guard !Task.isCancelled,token==epoch else{return}
                        let bytes=entry.still
                        let image=await Task.detached(priority:.userInitiated) {
                            JournalImportPreview.thumbnail(bytes)
                        }.value
                        guard !Task.isCancelled,token==epoch else{return}
                        previews[index]=image
                    }
                    templateThumbnails=previews
                    if loadingStyles {
                        loadingStyles=false;loadingTemplatePreview=false;task=nil
                        presentStyles()
                    }
                }
            } else if purpose.extracts {
                showSubjects()
            } else {
                submitCreation(creationSubmission(originals:media))
            }
            return
        }
        if requiresNotebook,book==nil,case .custom(let id)=destination,!store.books.contains(where:{$0.id==id}) {
            refreshBookRows();targetUnavailable=true;saveError=true
            errorMessage=MomentL10n.text("This notebook is unavailable. Choose another notebook.");return
        }
        committing=true;errorMessage=nil;loadError=false;saveError=false
        // Yield the saving phase to SwiftUI before the single synchronous
        // manifest transaction. Never offer cancellation once it starts.
        Task { @MainActor in
            await Task.yield()
            guard token==epoch,!finished else{committing=false;return}
            do {
                guard scenePhase == .active else{throw PersonalStorageError.invalid}
                let span=JournalTrace.begin("ImportCommitPage")
                defer {JournalTrace.end(span)}
                try commit(destination,book,media)
                finished=true;committing=false;close()
            } catch {
                committing=false;saveError=true;errorMessage=error.localizedDescription
                if requiresNotebook && step==1 {
                    refreshBookRows()
                    if book==nil,case .custom(let id)=destination,!store.books.contains(where:{$0.id==id}) {
                        targetUnavailable=true;errorMessage=MomentL10n.text("This notebook is unavailable. Choose another notebook.")
                    }
                }
            }
        }
    }
}
