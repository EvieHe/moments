import SwiftUI
import PhotosUI
import AVFoundation

/// A system picker child, not a second photo library. The coordinator retains
/// providers for the selected IDs when an incremental callback omits them.
struct JournalInlinePhotoPicker: UIViewControllerRepresentable {
    let limit:Int
    let mixed:Bool
    var photosOnly=false
    let changed:([NSItemProvider])->Void
    final class Host:UIViewController {
        var picker:PHPickerViewController?
    }
    final class Coordinator:NSObject,PHPickerViewControllerDelegate {
        var changed:([NSItemProvider])->Void
        var cache:[String:NSItemProvider]=[:]
        var limit:Int
        init(limit:Int,changed:@escaping([NSItemProvider])->Void) {self.limit=limit;self.changed=changed}
        func picker(_ picker:PHPickerViewController,didFinishPicking results:[PHPickerResult]) {
            var next:[String:NSItemProvider]=[:]
            let providers=results.map { result -> NSItemProvider in
                guard let id=result.assetIdentifier else{return result.itemProvider}
                let provider=result.itemProvider.registeredTypeIdentifiers.isEmpty ? (cache[id] ?? result.itemProvider):result.itemProvider
                next[id]=provider
                return provider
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
    @State private var providers:[NSItemProvider]=[]
    @State private var shots:[PickedPaperBackground]=[]
    @State private var step=0
    @State private var camera=false
    @State private var permission=false
    @State private var task:Task<Void,Never>?
    @State private var ordered=PersonalStore.OrderedLayoutImport()
    @State private var missing:[Int]=[]
    @State private var frozenProviders:[NSItemProvider]=[]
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
    private var busy:Bool {task != nil}
    private var refs:[NotebookRef] {
        let all:[NotebookRef]=[.diary]+store.books.map{.custom($0.id)}
        guard let preferred=request.preferred,all.contains(preferred) else{return all}
        return [preferred]+all.filter{$0 != preferred}
    }
    var body:some View {
        VStack(spacing:0) {
            header
            ZStack {
                pickerPage.opacity(step==0 ? 1:0).allowsHitTesting(step==0).accessibilityHidden(step != 0)
                if step==1 {notebookPage}
                if step==2 {newNotebookPage}
                if busy {progressOverlay}
            }
        }
        .interactiveDismissDisabled(true)
        .fullScreenCover(isPresented:$camera) {
            JournalCaptureCamera(allowLive:!photosOnly,onGallery:{camera=false},onCancel:{camera=false},onPhoto:acceptShot)
        }
        .alert("Could not import media",isPresented:Binding(get:{errorMessage != nil},set:{if !$0 {errorMessage=nil}})) {
            if loadError {
                Button("Retry") {startLoad(indices:missing)}
                if !ordered.entries.isEmpty {Button("Use loaded items") {commitLoaded()}}
            }
            Button("Cancel",role:.cancel) {errorMessage=nil}
        } message:{Text(errorMessage ?? "")}
        .onDisappear {if !camera {token=UUID();task?.cancel();task=nil}}
    }
    private var header:some View {
        HStack {
            Button {
                if busy {cancelLoad();return}
                if step>0 {step-=1} else {close()}
            } label:{Image(systemName:step>0 ? "chevron.left":"xmark").frame(width:44,height:44)}
            .accessibilityLabel(MomentL10n.text(step>0 ? "Back":"Cancel"))
            .accessibilityIdentifier(step>0 ? "import-back":"import-cancel")
            Spacer()
            Text(MomentL10n.text(step==0 ? "Select photos":step==1 ? "Choose notebook":"New notebook"))
                .font(.headline).lineLimit(1)
            Spacer()
            if step==0 {
                Button(action:openCamera) {Image(systemName:"camera").frame(width:44,height:44)}
                    .disabled(count>=limit || permission)
                    .accessibilityIdentifier("import-camera")
            } else {
                Button {if busy {cancelLoad()};close()} label:{Image(systemName:"xmark").frame(width:44,height:44)}
                    .accessibilityLabel("Cancel").accessibilityIdentifier("import-close")
            }
        }.padding(.horizontal,8)
    }
    private var pickerPage:some View {
        VStack(spacing:8) {
            JournalInlinePhotoPicker(limit:max(1,limit-shots.count),mixed:mixed,photosOnly:photosOnly,changed:{if step==0 && !busy && !finished {providers=$0}})
                .allowsHitTesting(shots.count<limit)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
            if !shots.isEmpty {
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        ForEach(shots.indices,id:\.self) {index in
                            Button {
                                guard shots.indices.contains(index) else{return}
                                shots.remove(at:index)
                            } label:{
                                Label("Photo \(index+1)",systemImage:"xmark.circle")
                                    .font(.caption).padding(10)
                            }.buttonStyle(.bordered)
                            .accessibilityLabel("Remove captured photo \(index+1)")
                        }
                    }.padding(.horizontal,12)
                }
            }
            HStack {
                Text("\(count) / \(limit)").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Button(MomentL10n.text(requiresNotebook ? "Next":"Add")) {
                    if requiresNotebook {step=1} else {select(.diary,new:nil)}
                }
                    .buttonStyle(.borderedProminent)
                    .disabled(count==0 || count>limit || permission)
                    .accessibilityIdentifier("import-next")
            }.padding(.horizontal,16).padding(.bottom,12)
        }
    }
    private var notebookPage:some View {
        List {
            Section {
                ForEach(refs) {ref in
                    Button {
                        select(ref,new:nil)
                    } label:{
                        HStack(spacing:12) {
                            notebookIcon(ref)
                            Text(store.bookName(ref)).foregroundStyle(.primary)
                            Spacer()
                            Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
                        }.frame(minHeight:44)
                    }.buttonStyle(.plain).accessibilityIdentifier("import-book-"+ref.id)
                }
                Button {name="";ratio = .portrait;finish=store.notebook.defaultFinish ?? .fine;step=2} label:{
                    Label("New notebook",systemImage:"plus").frame(minHeight:44)
                }.accessibilityIdentifier("import-new-book")
            } header:{Text(MomentL10n.format("%lld selected",Int64(count)))}
        }.listStyle(.insetGrouped)
    }
    @ViewBuilder private func notebookIcon(_ ref:NotebookRef)->some View {
        if let key=store.lastPage(ref),let first=store.displayPage(key).items.first(where:{$0.hasMedia}) {
            JournalThumbnail(store:store,key:first.sticker,tier:.small,showProgress:false) {image in
                Image(uiImage:image).resizable().scaledToFill()
            }.frame(width:32,height:42).clipShape(RoundedRectangle(cornerRadius:4))
        } else {
            Image(systemName:"book.closed").font(.title2).frame(width:32,height:42)
        }
    }
    private var newNotebookPage:some View {
        Form {
            TextField("Notebook name",text:$name)
            Picker("Paper size",selection:$ratio) {
                ForEach(JournalPaperRatio.allCases) {value in Text(value.rawValue).tag(value)}
            }
            Picker("Paper",selection:$finish) {
                ForEach(PaperFinish.allCases,id:\.self) {value in Text(MomentL10n.text(value.rawValue)).tag(value)}
            }
            Button("Create") {
                let title=name.trimmingCharacters(in:.whitespacesAndNewlines)
                guard !title.isEmpty else{return}
                let book=JournalBook(name:String(title.prefix(80)),finish:finish,paperRatio:ratio)
                select(.custom(book.id),new:book)
            }.disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
        }
    }
    private var progressOverlay:some View {
        ZStack {
            Color.black.opacity(0.12).ignoresSafeArea()
            VStack(spacing:12) {
                ProgressView(value:Double(progress),total:Double(max(1,count)))
                Text(MomentL10n.format("Importing %lld / %lld",Int64(progress),Int64(count))).font(.subheadline)
                Button("Cancel",role:.cancel,action:cancelLoad)
            }.padding(24).frame(maxWidth:280)
                .background(.regularMaterial,in:RoundedRectangle(cornerRadius:18))
        }
    }
    private func openCamera() {
        guard !permission,!camera,count<limit else{return}
        guard AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.back) != nil else {
            loadError=false;errorMessage=MomentL10n.text("Camera unavailable. Choose a photo from your library.");return
        }
        permission=true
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
        guard count<limit else{loadError=false;errorMessage=MomentL10n.text("Selection is full.");return}
        guard photosOnly || mixed || shot.movie != nil else {loadError=false;errorMessage=MomentL10n.text("Turn on Live Photo to add a moving photo.");return}
        do {
            let bytes:Data
            if shot.movie==nil {bytes=try shot.aspect.staticData(shot.still)} else {bytes=shot.still}
            shots.append(PickedPaperBackground(still:bytes,movie:shot.movie,cameraAspect:shot.movie == nil ? nil:shot.aspect))
        } catch {loadError=false;errorMessage=error.localizedDescription}
    }
    private func select(_ ref:NotebookRef,new:JournalBook?) {
        guard !busy,!finished,(1...limit).contains(count) else{return}
        destination=ref;newBook=new
        ordered = .init();missing=[];frozenProviders=providers;frozenShots=shots
        startLoad(indices:Array(0..<count))
    }
    private func startLoad(indices:[Int]) {
        guard !busy,!finished,destination != nil else{return}
        errorMessage=nil;loadError=false
        let frozen=frozenProviders,photos=frozenShots,epoch=UUID()
        token=epoch;progress=ordered.entries.count
        task=Task { @MainActor in
            var loaded=ordered
            var failures:[Int]=[]
            for index in indices {
                guard !Task.isCancelled,token==epoch else{return}
                do {
                    let picked:PickedPaperBackground
                    if frozen.indices.contains(index) {
                        if photosOnly {picked=try await PaperBackgroundLoader.load(frozen[index],kind:.photo)}
                        else {picked=try await PaperBackgroundLoader.loadForeground(frozen[index],mixed:mixed)}
                    }
                    else {guard photos.indices.contains(index-frozen.count) else{throw PersonalStorageError.invalid};picked=photos[index-frozen.count]}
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
        token=UUID();task?.cancel();task=nil
        ordered = .init();missing=[];destination=nil;newBook=nil;frozenProviders=[];frozenShots=[]
    }
    private func commitLoaded() {
        guard !finished,let destination,!ordered.ordered.isEmpty else{return}
        do {
            try commit(destination,newBook,ordered.ordered)
            finished=true;close()
        } catch {
            loadError=true;missing=[];errorMessage=error.localizedDescription
        }
    }
}
