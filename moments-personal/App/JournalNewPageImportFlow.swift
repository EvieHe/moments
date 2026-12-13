import SwiftUI
import PhotosUI
import Photos
import AVFoundation
import ImageIO

enum JournalLayoutImportMode {case photo,sticker}

struct JournalImportSelection {
    let provider:NSItemProvider
    let assetID:String?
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
struct JournalInlinePhotoPicker: UIViewControllerRepresentable {
    let limit:Int
    let mixed:Bool
    var photosOnly=false
    let changed:([JournalImportSelection])->Void
    final class Host:UIViewController {
        var picker:PHPickerViewController?
    }
    final class Coordinator:NSObject,PHPickerViewControllerDelegate {
        var changed:([JournalImportSelection])->Void
        var cache:[String:NSItemProvider]=[:]
        var limit:Int
        init(limit:Int,changed:@escaping([JournalImportSelection])->Void) {self.limit=limit;self.changed=changed}
        func picker(_ picker:PHPickerViewController,didFinishPicking results:[PHPickerResult]) {
            var next:[String:NSItemProvider]=[:]
            let providers=results.map { result -> JournalImportSelection in
                guard let id=result.assetIdentifier else{return JournalImportSelection(provider:result.itemProvider,assetID:nil)}
                let provider=result.itemProvider.registeredTypeIdentifiers.isEmpty ? (cache[id] ?? result.itemProvider):result.itemProvider
                next[id]=provider
                return JournalImportSelection(provider:provider,assetID:id)
            }
            cache=next;changed(providers)
        }
    }
    func makeCoordinator()->Coordinator {Coordinator(limit:limit,changed:changed)}
    func makeUIViewController(context:Context)->Host {
        let host=Host()
        var config=PHPickerConfiguration(photoLibrary:.shared())
        config.selectionLimit=max(1,limit)
        config.selection = .continuous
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

struct JournalImportRequest:Identifiable {
    let id=UUID()
    let day:String
    let preferred:NotebookRef?
    var collectsStickers=false
    var recordsDaily=false
    var collectionScope:UUID?=nil
}

struct JournalImportedPage {
    let key:String
    let layers:[PersonalLayer]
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
    var onLayoutSelection:(([JournalImportSelection],[PickedPaperBackground],JournalLayoutImportMode)->Bool)?=nil
    @State private var providers:[JournalImportSelection]=[]
    @State private var shots:[JournalImportCapture]=[]
    @State private var bookRows:[JournalImportBookRow]=[]
    @State private var preparingShot=false
    @State private var committing=false
    @State private var saveError=false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var step=0
    @State private var camera=false
    @State private var permission=false
    @State private var task:Task<Void,Never>?
    @State private var ordered=PersonalStore.OrderedLayoutImport()
    @State private var missing:[Int]=[]
    @State private var frozenProviders:[JournalImportSelection]=[]
    @State private var frozenShots:[PickedPaperBackground]=[]
    @State private var destination:NotebookRef?
    @State private var newBook:JournalBook?
    @State private var name=""
    @State private var ratio:JournalPaperRatio = .portrait
    @State private var finish:PaperFinish = .fine
    @State private var progress=0
    @State private var errorMessage:String?
    @State private var loadError=false
    @State private var token=UUID()
    @State private var finished=false
    private var count:Int {providers.count+shots.count}
    private var capacity:JournalImportCapacity {JournalImportCapacity(limit:limit,library:providers.count,captured:shots.count)}
    @State private var targetUnavailable=false
    @State private var reselectLoaded=false
    private var busy:Bool {task != nil || committing}
    private var total:Int {frozenProviders.count+frozenShots.count}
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
    var body:some View {
        VStack(spacing:0) {
            header
            ZStack {
                pickerPage.opacity(step==0 ? 1:0).allowsHitTesting(step==0 && !busy).accessibilityHidden(step != 0 || busy)
                if step==1 {notebookPage.accessibilityHidden(busy)}
                if step==2 {newNotebookPage.accessibilityHidden(busy)}
                if busy {progressOverlay.transition(.opacity).zIndex(1)}
            }
        }
        .background(Color(uiColor:.systemBackground))
        .animation(JournalMotion.local(reduced:reduceMotion),value:busy)
        .interactiveDismissDisabled(true)
        .fullScreenCover(isPresented:$camera) {
            JournalCaptureCamera(allowLive:!photosOnly,onGallery:{camera=false},onCancel:{camera=false},onPhoto:acceptShot)
        }
        .alert(MomentL10n.text(saveError ? "Could not save page":"Could not import media"),isPresented:Binding(get:{errorMessage != nil},set:{if !$0 {errorMessage=nil}})) {
            if targetUnavailable {
                Button(MomentL10n.text("Choose another notebook")) {
                    errorMessage=nil;targetUnavailable=false;saveError=false;destination=nil;newBook=nil
                    reselectLoaded=true;navigate(1)
                }
            } else if saveError {
                Button(MomentL10n.text("Retry")) {commitLoaded()}
            } else if loadError {
                Button(MomentL10n.text("Retry")) {startLoad(indices:missing)}
                if !ordered.entries.isEmpty {Button(MomentL10n.text("Use loaded items")) {commitLoaded()}}
            }
            Button(MomentL10n.text("Cancel"),role:.cancel) {cancelLoad()}
        } message:{Text(errorMessage ?? "")}
        .onDisappear {if !camera && !preparingShot {token=UUID();task?.cancel();task=nil}}
        .onChange(of:scenePhase) {_,phase in
            if phase == .background && task != nil {cancelLoad()}
        }
    }
    private var header:some View {
        HStack(spacing:8) {
            Button {
                if busy {cancelLoad();return}
                if step>0 {cancelLoad();navigate(step-1)} else {dismissFlow()}
            } label:{Image(systemName:step>0 ? "chevron.left":"xmark").font(.system(size:18,weight:.medium)).frame(width:44,height:44).contentShape(Rectangle())}
            .accessibilityLabel(MomentL10n.text(step>0 ? "Back":"Cancel"))
            .accessibilityIdentifier(step>0 ? "import-back":"import-cancel")
            .disabled(committing)
            Spacer(minLength:0)
            Text(MomentL10n.text(step==0 ? "Select photos":step==1 ? "Choose notebook":"New notebook"))
                .font(.headline).lineLimit(2).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            Spacer(minLength:0)
            if step==0 {
                Button(action:openCamera) {
                    Image(systemName:"camera").font(.system(size:20,weight:.medium))
                        .frame(width:44,height:44).contentShape(Rectangle())
                }
                .disabled(capacity.remaining==0 || permission || preparingShot || busy)
                .accessibilityLabel(MomentL10n.text("Camera"))
                .accessibilityIdentifier("import-camera")
            } else {
                Button(action:dismissFlow) {Image(systemName:"xmark").frame(width:44,height:44).contentShape(Rectangle())}
                    .disabled(committing)
                    .accessibilityLabel(MomentL10n.text("Cancel")).accessibilityIdentifier("import-close")
            }
        }.buttonStyle(.plain).padding(.horizontal,12).padding(.vertical,4)
    }
    private var pickerPage:some View {
        VStack(spacing:0) {
            JournalInlinePhotoPicker(limit:capacity.pickerLimit,mixed:mixed,photosOnly:photosOnly,changed:{if step==0 && !busy && !finished {providers=$0}})
                .allowsHitTesting(shots.count<limit && !preparingShot)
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
        if onLayoutSelection != nil {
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
            guard capacity.canContinue,!permission,!preparingShot,!busy,!finished,
                  let onLayoutSelection,onLayoutSelection(providers,shots.map(\.media),mode) else{return}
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
    private var selectionSummary:some View {
        VStack(alignment:.leading,spacing:3) {
            Text(MomentL10n.format("%lld selected",Int64(count))).font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("import-selected-count")
            Text(count>=limit ? MomentL10n.text("Selection is full."):MomentL10n.format("Up to %lld items",Int64(limit)))
                .font(.caption).foregroundStyle(.secondary)
        }.fixedSize(horizontal:true,vertical:false)
    }
    private var nextButton:some View {
        Button {
            if requiresNotebook {
                navigate(1)
            } else {select(.diary,new:nil)}
        } label:{
            Text(MomentL10n.text(requiresNotebook ? "Next":"Add")).font(.body.weight(.semibold))
                .lineLimit(1).padding(.horizontal,18).frame(minHeight:44)
        }.buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius:13))
            .controlSize(.regular)
            .disabled(!capacity.canContinue || permission || preparingShot || busy)
            .accessibilityIdentifier("import-next")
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
    private var notebookPage:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:0) {
                VStack(alignment:.leading,spacing:5) {
                    Text(MomentL10n.format("%lld selected",Int64(reselectLoaded ? ordered.entries.count:count))).font(.title2.weight(.semibold))
                    Text(MomentL10n.text("Choose where to create your new page.")).font(.subheadline).foregroundStyle(.secondary)
                }.padding(.bottom,18)
                ForEach(bookRows) {row in
                    Button {select(row.ref,new:nil)} label:{notebookRow(row)}
                        .buttonStyle(.plain).accessibilityIdentifier("import-book-"+row.id)
                    Divider().padding(.leading,68)
                }
                Button {name="";ratio = .portrait;finish=store.notebook.defaultFinish ?? .fine;navigate(2)} label:{
                    HStack(spacing:12) {
                        Image(systemName:"plus").font(.title3.weight(.medium)).frame(width:48,height:58)
                            .background(.quaternary,in:RoundedRectangle(cornerRadius:8))
                        Text(MomentL10n.text("New notebook")).font(.body.weight(.medium))
                        Spacer()
                        Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.padding(.vertical,12).frame(minHeight:58).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("import-new-book")
            }.padding(.horizontal,20).padding(.vertical,16)
        }.background(Color(uiColor:.systemBackground))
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
                select(.custom(book.id),new:book)
            }.disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
        }.scrollContentBackground(.hidden).background(Color(uiColor:.systemBackground)).transition(.opacity)
    }
    private var progressOverlay:some View {
        ZStack {
            Color.black.opacity(0.14).ignoresSafeArea()
            VStack(alignment:.leading,spacing:14) {
                if committing {ProgressView().frame(maxWidth:.infinity)}
                else {ProgressView(value:importProgress.fraction).accessibilityIdentifier("import-progress")}
                Text(MomentL10n.text(committing ? "Saving your page…":"Preparing your media…")).font(.headline).accessibilityIdentifier(committing ? "import-saving-phase":"import-preparing-phase")
                Text(committing ? MomentL10n.text("Keeping your original media."):MomentL10n.format("Importing %lld / %lld",Int64(progress),Int64(total)))
                    .font(.subheadline).foregroundStyle(.secondary)
                if !committing {
                    Button(MomentL10n.text("Cancel"),role:.cancel,action:cancelLoad)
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
        cancelLoad();preparingShot=false;permission=false;close()
    }
    private func openCamera() {
        guard !permission,!camera,!preparingShot,!busy,capacity.remaining>0 else{return}
        guard AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.back) != nil else {
            loadError=false;errorMessage=MomentL10n.text("Camera unavailable. Choose a photo from your library.");return
        }
        permission=true;loadError=false;saveError=false
        let epoch=token
        Task { @MainActor in
            let allowed=await AVCaptureDevice.requestAccess(for:.video)
            guard token==epoch,!finished else{return}
            permission=false
            if allowed,count<limit {camera=true}
            else if allowed {loadError=false;errorMessage=MomentL10n.text("Selection is full.")}
            else {loadError=false;errorMessage=MomentL10n.text("Camera access is off. Choose a photo instead.")}
        }
    }
    private func acceptShot(_ shot:JournalCameraResult) {
        camera=false
        guard count<limit,!preparingShot else{loadError=false;saveError=false;errorMessage=MomentL10n.text("Selection is full.");return}
        guard photosOnly || mixed || shot.movie != nil else {loadError=false;saveError=false;errorMessage=MomentL10n.text("Turn on Live Photo to add a moving photo.");return}
        preparingShot=true
        let epoch=token
        Task { @MainActor in
            do {
                let (bytes,preview)=try await Task.detached(priority:.userInitiated) {
                    let bytes=try shot.movie == nil ? shot.aspect.staticData(shot.still):shot.still
                    return (bytes,JournalImportPreview.thumbnail(bytes))
                }.value
                guard token==epoch,!finished else{return}
                preparingShot=false
                guard count<limit else{loadError=false;saveError=false;errorMessage=MomentL10n.text("Selection is full.");return}
                let media=PickedPaperBackground(still:bytes,movie:shot.movie,cameraAspect:shot.movie == nil ? nil:shot.aspect,importMetadata:DailyPhotoMetadata.camera(at:shot.capturedAt,zone:.current))
                let retained=shots.reduce(0){$0+$1.media.still.count+($1.media.movie?.count ?? 0)}
                guard bytes.count+(shot.movie?.count ?? 0)<=128_000_000-retained else{
                    loadError=false;saveError=false;errorMessage=MomentL10n.text("Captured media exceeds the import limit. Remove an item and try again.");return
                }
                shots.append(JournalImportCapture(media:media,thumbnail:preview.map{UIImage(cgImage:$0)}))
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
        ordered = .init();missing=[];frozenProviders=providers;frozenShots=shots.map(\.media)
        startLoad(indices:Array(0..<count))
    }
    private func startLoad(indices:[Int]) {
        guard !busy,!finished,destination != nil else{return}
        errorMessage=nil;loadError=false;saveError=false;targetUnavailable=false
        let frozen=frozenProviders,photos=frozenShots,epoch=UUID()
        token=epoch;progress=ordered.entries.count
        task=Task { @MainActor in
            let span=JournalTrace.begin("ImportPrepareMedia")
            defer {JournalTrace.end(span)}
            var loaded=ordered
            var failures:[Int]=[]
            for index in indices {
                guard !Task.isCancelled,token==epoch else{return}
                do {
                    var picked:PickedPaperBackground
                    if frozen.indices.contains(index) {
                        let source=frozen[index]
                        if photosOnly {picked=try await PaperBackgroundLoader.load(source.provider,kind:.photo)}
                        else {picked=try await PaperBackgroundLoader.loadForeground(source.provider,mixed:mixed)}
                        if request.recordsDaily,let id=source.assetID,
                           PHPhotoLibrary.authorizationStatus(for:.readWrite) == .authorized || PHPhotoLibrary.authorizationStatus(for:.readWrite) == .limited,
                           let asset=PHAsset.fetchAssets(withLocalIdentifiers:[id],options:nil).firstObject {
                            picked.importMetadata=DailyPhotoMetadata(capturedAt:asset.creationDate,latitude:asset.location?.coordinate.latitude,longitude:asset.location?.coordinate.longitude)
                        }
                    }
                    else {guard photos.indices.contains(index-frozen.count) else{throw PersonalStorageError.invalid};picked=photos[index-frozen.count]}
                    guard !Task.isCancelled,token==epoch else{return}
                    if !photosOnly {
                        let original=picked
                        picked=try await Task.detached(priority:.userInitiated) {try original.preparingImportGeometry()}.value
                    }
                    guard !Task.isCancelled,token==epoch else{return}
                    if !loaded.insert(picked,at:index) {failures.append(index)}
                } catch {if Task.isCancelled || token != epoch{return};failures.append(index)}
                progress+=1
            }
            guard token==epoch,!Task.isCancelled else{return}
            ordered=loaded;missing=failures;task=nil
            if failures.isEmpty {commitLoaded()}
            else {loadError=true;errorMessage=MomentL10n.format("%lld of %lld items could not be loaded.",Int64(failures.count),Int64(frozen.count+photos.count))}
        }
    }
    private func cancelLoad() {
        guard !committing else{return}
        token=UUID();task?.cancel();task=nil
        errorMessage=nil;loadError=false;saveError=false;targetUnavailable=false;reselectLoaded=false;progress=0
        ordered = .init();missing=[];destination=nil;newBook=nil;frozenProviders=[];frozenShots=[]
    }
    private func commitLoaded() {
        guard !busy,!finished,let destination,!ordered.ordered.isEmpty else{return}
        let media=ordered.ordered,book=newBook,epoch=token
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
