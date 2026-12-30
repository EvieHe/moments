import AVFoundation
import CryptoKit
import Combine
import Darwin
import LocalAuthentication
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// Keep large editor snapshots out of the root View value. SwiftUI repeatedly
// copies View values into result-builder closures; on iPhone the main-thread
// stack is much smaller than on the simulator. State still owns the lifetime
// and invalidation; immutable boxes preserve snapshot/value semantics.
@propertyWrapper
struct EditorHeapState<Value>: DynamicProperty {
    private final class Box {
        let value: Value
        init(_ value: Value) { self.value = value }
    }
    @State private var storage: Box
    init(wrappedValue: Value) {
        _storage = State(initialValue: Box(wrappedValue))
    }
    var wrappedValue: Value {
        get { storage.value }
        nonmutating set { storage = Box(newValue) }
    }
    var projectedValue: Binding<Value> {
        Binding(get: { storage.value }, set: { value, transaction in
            $storage.transaction(transaction).wrappedValue = Box(value)
        })
    }
}

@MainActor
struct PersonalRoot: View {
    enum Tab: String, CaseIterable {
        case time = "Journal", library = "Stickers"
        var icon: String {
            switch self {
            case .time: "calendar"
            case .library: "square.grid.2x2"
            }
        }
    }

    @ObservedObject var store: PersonalStore
    @Environment(\.displayScale) private var paperDisplayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var capture = PersonalCapture()
    @GestureState private var edgeBackProgress: CGFloat = 0
    @State private var monthDrag = CalendarSwipeState()
    @State private var monthPanelWidth:CGFloat=340
    @State private var monthTransitionID=UUID()
    @State private var monthSettling=false
    @State private var monthPresentationRows: Int? = nil
    @State private var outgoingMonth:Date?
    @State private var outgoingDirection=0
    @State private var enteredHome=false
    @StateObject private var calendarScrollMemory = CalendarBrowseScrollMemory()
    @State private var libraryAnchor: String?
    @State private var libraryScopeAnchors:[String:String]=[:]
    @State private var libraryScopeSettling=false
    @State private var libraryScopeTransitionToken=UUID()
    @GestureState private var librarySwipeOffset:CGFloat=0
    @State private var legacyPaperPrompt:String?
    @AppStorage("momentsStickerColumns") private var libraryColumns = 4
    @AppStorage("moments.notebook.browse.presentation") private var preferredNotebookPresentation:NotebookBrowsePresentation = .cards
    @State private var libraryMorph=DensityMorphFeedback()
    @State private var libraryMorphing=false
    @State private var libraryMorphID=UUID()
    @State private var libraryDensityScroll=DensityScrollPosition()
    @State private var libraryTouches=InteractionTouchGate()
    @State private var trayTouches=InteractionTouchGate()
    @State private var librarySweep=StickerSweepController()
    @State private var traySweep=StickerSweepController()
    @State private var libraryTouchScope:String?
    @State private var libraryTouchSelectingSnapshot=false
    @State private var libraryTouchSelectionSnapshot:Set<String>=[]
    @State private var libraryOldestFirst=false
    @State private var trayOldestFirst=false
    // Non-persistent capture intent: never open/create a journal until media is chosen.
    @State private var globalCaptureDay: String?
    @State private var dailyDay = PersonalDay.today
    @State private var dailyRibbonTailDay: String?
    @State private var dailyRibbonAnchor: UUID?
    @State private var dailyRibbonFocusID: UUID?
    @State private var dailyRibbonHostViewport: CGRect = .zero
    @State private var dailyJournalAfterCreation: String?
    @State private var dailyRibbonTouches = InteractionTouchGate()
    @State private var dailyExpanded = false
    @EditorHeapState private var dailyDraft: DailyCaptureDraft? = nil
    @State private var dailyPhotoIndex=0
    @State private var dailySourceFrames:[Int:CGRect]=[:]
    @State private var dailyTargetFrames:[UUID:CGRect]=[:]
    @State private var dailyViewport:CGRect = .zero
    @State private var dailyFlightTargets:[UUID:CGRect]=[:]
    @State private var dailyFlightDay:String?
    @State private var dailyFlightEpoch=UUID()
    @State private var dailyFlights:[DailySubjectFlight]=[]
    @State private var dailyLandingIDs=Set<UUID>()
    @State private var dailyLandingProgress=false
    @State private var dailyLandingHandoff=false
    @State private var dailySelection = Set<UUID>()
    @State private var dailyAppendConfirm = false
    @State private var dailyOverflowConfirm=false
    @State private var dailyOverflowAppend=false
    @State private var dailyOverflowBook:UUID?
    @State private var dailyBookPicker=false
    @State private var dailyDestinationAfterDismiss:UUID?
    @State private var dailyRemoveConfirm = false
    @AppStorage("moments.daily.smart") private var dailySmart = false
    @AppStorage("moments.daily.collection.time") private var dailyCollectionTime = true
    @AppStorage("moments.daily.collection.place") private var dailyCollectionPlace = true
    @State private var libraryImportTarget:LibraryImportTarget?
    @State private var bookTouches=InteractionTouchGate()
    @State private var paperTouches=InteractionTouchGate()
    @State private var paperFeedback=PaperZoomFeedback()
    @State private var selectionBeforeTouch:UUID?
    @State private var libraryFrameCache = JournalGridFrames()
    @State private var libraryFocus: NotebookFocusRequest?
    @State private var trayAnchor: String?
    @State private var landingID: UUID?
    @State private var landingScale: CGFloat = 1
    @GestureState private var readerDragActive = false
    @State private var readerTurn: ReaderPageTurn?
    @State private var readerPageIntent: Bool?
    @State private var readerMotion = NotebookReaderMotion()
    @State private var readerDragBase:CGFloat=0
    @State private var readerTurnSettling = false
    @State private var readerTurnToken = UUID()
    @Namespace private var photoMotion
    @Namespace private var dailyMotion
    @FocusState private var typing: Bool
    @FocusState private var inlineFocused: Bool
    @EditorHeapState private var inlineText: PersonalLayer? = nil
    @State private var inlineDraft = ""
    @State private var inlineIndex = 0
    @State private var inlineWasNew = false
    @State private var inlineInputToken = UUID()
    @State private var lastTextSection:EditorV3Section = .style
    @State private var inlineReturnSection:EditorV3Section = .style
    @State private var revealPaperEnd = UUID()
    @EditorHeapState private var stylePreview: PersonalLayer? = nil
    @EditorHeapState private var editorSession = EditorV3Session()
    @EditorHeapState private var pageStyleDraft:PageStyleDraft? = nil
    private struct LayoutDraft {
        let day:String
        let source:PersonalPage
        let proposed:PersonalPage
        let options:JournalFixedLayout.Options
    }
    @EditorHeapState private var layoutDraft:LayoutDraft? = nil
    @State private var directLayoutGroupSelection:UUID?
    @State private var directLayoutTool:DirectGroupTool = .layout
    @State private var directLayoutFilter="all"
    @State private var directLayoutScrollID:String?
    @State private var directLayoutScrollByGroup:[UUID:String]=[:]
    @State private var directImportGroup:UUID?
    @State private var directGroupDeleteConfirm=false
    @State private var templateGroupSelected=false
    private enum DirectGroupTool:String,CaseIterable {
        case layout,gap,corner,margin,size,position,shape
        var title:String {
            switch self {
            case .layout:return studioText("布局","Layout")
            case .gap:return studioText("间距","Gap")
            case .corner:return studioText("圆角","Corners")
            case .margin:return studioText("留白","Margin")
            case .size:return studioText("大小","Size")
            case .position:return studioText("位置","Position")
            case .shape:return studioText("形状","Shape")
            }
        }
        var icon:String {
            switch self {
            case .layout:return "square.grid.2x2"
            case .gap:return "rectangle.split.2x1"
            case .corner:return "rectangle.roundedtop"
            case .margin:return "viewfinder"
            case .size:return "arrow.up.left.and.arrow.down.right"
            case .position:return "arrow.up.and.down.and.arrow.left.and.right"
            case .shape:return "square.on.circle"
            }
        }
    }
    private struct DirectGroupGesture {
        let token=UUID()
        let day:String
        let revision:UInt64
        let source:PersonalPage
        let ids:Set<UUID>
        let box:CGRect
        let unit:CGFloat
        let hit:UUID?
        let corner:Int?
        let slotBrowsing:Bool
        let wholeStudio:Bool
        var swapping=false
        var moving=false
        var swapTarget:UUID?
    }
    @EditorHeapState private var directGroupGesture:DirectGroupGesture? = nil
    @GestureState private var directGroupGestureActive=false
    private struct DirectParameterCommit {
        let day:String
        let ids:Set<UUID>
        let parameter:JournalDirectLayout.Parameter
        let revision:UInt64
    }
    private struct PendingDirectSave {
        let day:String
        let source:PersonalPage
        let revision:UInt64
        let preview:PersonalPage?
        let action:() throws -> Void
        let success:()->Void
        var message:String
    }
    @EditorHeapState private var pendingDirectSave:PendingDirectSave? = nil
    @State private var directParameterCommit:DirectParameterCommit?
    @EditorHeapState private var directParameterSource:PersonalPage? = nil
    @State private var directParameterValue:Double?
    @State private var directParameterLimited=false
    @EditorHeapState private var directParameterPreview:PersonalPage? = nil
    private var activeDirectGroup:UUID? {
        guard editing,editorSession.editorInspector == .pageLayout,paperMultiSelection==nil,
              selection==nil,calendarLayoutDay==nil,calendarDraft==nil,layoutDraft==nil,
              studioDraft==nil,stagedLayoutMedia==nil else{return nil}
        guard let group=directLayoutGroupSelection,case .paper(let day)=capture.route,
              !JournalDirectLayout.members(store.displayPage(day),group:group).isEmpty else{return nil}
        return group
    }
    private var browsingDirectSlots:Bool {
        activeDirectGroup != nil
    }
    private var activeTemplateGroup:Bool {
        guard templateGroupSelected,editing,selection==nil,paperMultiSelection==nil,
              (editorSession.editorInspector==nil || (editorSession.editorInspector == .studio && studioWorkspaceTab == .group)),case .paper(let day)=capture.route else{return false}
        let page=studioWorkspacePage(day)
        return page.studio != nil || !page.editableTemplateMemberIDs.isEmpty
    }
    private var activeTemplateIDs:Set<UUID> {
        guard activeTemplateGroup,case .paper(let day)=capture.route else{return []}
        return studioWorkspacePage(day).editableTemplateMemberIDs
    }
    private var directSelection:DirectLayoutSelection {
        if activeTemplateGroup{return .multi(activeTemplateIDs)}
        if let ids=paperMultiSelection{return .multi(ids)}
        if let id=selection{return .single(id)}
        if let id=activeDirectGroup{return .layout(id)}
        return .none
    }
    private func selectDirectObject(_ id:UUID,day:String) {
        guard commitEditorProposal(day),finishInline(day) else{return}
        if selection==id,textInspectorOpen,store.displayPage(day).items.contains(where:{$0.id==id && $0.isText}) {return}
        if activeDirectGroup != nil {
            if let group=store.displayPage(day).items.first(where:{$0.id==id && $0.locked != true})?.directLayoutGroup {
                selectLayoutGroup(group,day:day)
            }
            return
        }
        let next=directSelection.tapping(id)
        clearDirectGroupInteraction()
        paperMultiSelection=nil;paperMultiPrevious=nil;paperMultiOrder.removeAll()
        typing=false;templateGroupSelected=false;editorSession.editorInspector=nil
        if case .single(let id)=next {selection=id}else{selection=nil}
    }
    private func selectLayoutGroup(_ group:UUID,day:String) {
        guard let previous=activeDirectGroup,previous != group,
              capture.route == .paper(day),pendingDirectSave==nil,
              !JournalDirectLayout.members(store.displayPage(day),group:group).isEmpty,
              flushDirectParameter(day) else{return}
        directLayoutScrollByGroup[previous]=directLayoutScrollID
        clearDirectGroupInteraction()
        invalidateArrangementImports()
        directLayoutGroupSelection=group
        directLayoutScrollID=directLayoutScrollByGroup[group]
        // The library validates the current ratio against the new group.
    }
    private func clearPaperTapSelection() {
        if editorSession.editorInspector == .pageLayout {
            invalidateArrangementImports();leaveLayoutGroup()
        } else {
            clearDirectGroupInteraction();templateGroupSelected=false;paperMultiSelection=nil;paperMultiPrevious=nil
            paperMultiOrder.removeAll();selection=nil;editorSession.editorInspector=nil
        }
    }
    private func clearDirectGroupInteraction() {
        directGroupGesture=nil;directParameterCommit=nil;directParameterSource=nil;directParameterValue=nil;directParameterPreview=nil;directParameterLimited=false
        multiTransformPreview=nil;calendarSlotDragID=nil;calendarSlotDragOffset = .zero
    }
    // One durable command per completed interaction. Failed persistence never
    // becomes an untracked preview or silently overwrites a newer revision.
    @discardableResult
    private func commitDirectSave(_ day:String,source:PersonalPage,preview:PersonalPage?=nil,
                                  action:@escaping () throws -> Void,success:@escaping ()->Void={}) -> Bool {
        guard pendingDirectSave==nil,capture.route == .paper(day),editing else{return false}
        guard store.displayPage(day)==source else{show(studioText("作品已变化，请重新编辑","The page changed. Edit again."));return false}
        // Bookmark writes are independent of this page's edit transaction.
        let revision=store.contentRevision
        do {try action();success();return true}
        catch {
            pendingDirectSave=PendingDirectSave(day:day,source:source,revision:revision,preview:preview,
                action:action,success:success,message:error.localizedDescription)
            return false
        }
    }
    private func retryDirectSave() {
        guard var pending=pendingDirectSave else{return}
        guard capture.route == .paper(pending.day),editing,
              store.contentRevision==pending.revision,store.displayPage(pending.day)==pending.source else {
            pending.message=studioText("作品已变化，不能覆盖新版本。请放弃旧操作。","The page changed. Discard this edit to preserve the newer version.")
            pendingDirectSave=pending;return
        }
        do {
            try pending.action()
            pendingDirectSave=nil
            pending.success()
        } catch {pending.message=error.localizedDescription;pendingDirectSave=pending}
    }
    private func flushDirectParameter(_ day:String)->Bool {
        guard pendingDirectSave==nil else{return false}
        guard let source=directParameterSource,let command=directParameterCommit else{return true}
        let value=directParameterValue,preview=directParameterPreview
        directParameterSource=nil;directParameterCommit=nil;directParameterValue=nil;directParameterPreview=nil
        guard let value else{return true}
        guard command.day==day,command.revision==store.contentRevision,store.displayPage(day)==source else{
            show(studioText("作品已变化，请重新调整","The page changed. Adjust again."));return false
        }
        return commitDirectSave(day,source:source,preview:preview,action:{
            try store.applyDirectLayoutParameter(command.parameter,value:value,ids:command.ids,day:day,expected:source)
        })
    }
    @ViewBuilder private func directSaveRecovery(_ day:String)->some View {
        if let pending=pendingDirectSave {
            VStack(alignment:.leading,spacing:6) {
                Text(studioText("未能保存编辑","Edit could not be saved")).font(.caption.weight(.semibold))
                Text(pending.day != day || store.contentRevision != pending.revision ? studioText("作品已变化，请放弃旧操作以保留新版本。","The page changed. Discard this edit to preserve the newer version."):pending.message).font(.caption2).foregroundStyle(.secondary)
                HStack {
                    Button(studioText("重试","Retry")){retryDirectSave()}
                        .disabled(pending.day != day || store.contentRevision != pending.revision)
                        .accessibilityIdentifier("direct-save-retry")
                    Spacer()
                    Button(studioText("放弃本次编辑","Discard this edit"),role:.cancel){pendingDirectSave=nil}
                        .accessibilityIdentifier("direct-save-discard")
                }.font(.caption).frame(minHeight:44)
            }.padding(12).background(theme.tint,in:RoundedRectangle(cornerRadius:12))
        }
    }
    @EditorHeapState private var stagedLayoutMedia:PersonalStore.StagedLayoutMedia? = nil
    @State private var layoutExternalImportDay:String?
    @State private var arrangementEpoch=UUID()
    @State private var layoutImportEpoch:UUID?
    private struct PendingOrderedImport {
        let retry:()->Void
        let useLoaded:(()->Void)?
        let loaded:Int
        let total:Int
        var manual:(()->Void)?=nil
        var fallback:(()->Void)?=nil
        var newLayout:(()->Void)?=nil
        var retryAvailable=true
        var reason:String?=nil
    }
    private struct PaperLayoutManualRequest:Identifiable {
        let id=UUID()
        let source:PickedPaperBackground
        let save:(JournalLayoutPreparedSticker)throws->Void
    }
    @State private var paperLayoutManual:PaperLayoutManualRequest?
    @EditorHeapState private var paperLayoutManualResume:(()->Void)? = nil
    @State private var pendingOrderedImport:PendingOrderedImport?
    @State private var orderedImportChoice=false
    @State private var paperLayoutImportToken:UUID?
    private func invalidateArrangementImports() {
        arrangementEpoch=UUID()
        directImportGroup=nil
        pendingOrderedImport=nil;orderedImportChoice=false
        paperLayoutManual=nil;paperLayoutManualResume=nil
        if paperLayoutImportToken != nil {batchTask?.cancel()}
        if layoutImportEpoch != nil {photoReadTask?.cancel();livePhotoImportTask?.cancel()}
    }
    private func arrangementImportIsCurrent(_ epoch:UUID?,day:String)->Bool {
        epoch==arrangementEpoch && layoutImportEpoch==epoch && paperImportContextIsCurrent(day)
    }
    private func paperImportContextIsCurrent(_ day:String)->Bool {
        capture.route == .paper(day) && editing && scenePhase == .active && (!privacyEnabled || unlocked)
    }
    private struct StudioDraft {
        let day:String
        let source:PersonalPage
        let proposed:PersonalPage
        let recipe:MomentTemplate
        let keeping:Set<UUID>?
        let package:StudioPackage?
        let importedBackgroundPreview:UIImage?
        let preserveGrid:Bool
    }
    @EditorHeapState private var studioDraft:StudioDraft? = nil

    private func studioWorkspacePage(_ day:String)->PersonalPage {
        let saved=store.displayPage(day)
        if let draft=studioDraft,draft.day==day,draft.source==saved {return draft.proposed}
        return saved
    }

    @discardableResult private func replaceStudioDraft(_ day:String,source:PersonalPage,proposed:PersonalPage)->Bool {
        guard let draft=studioDraft,draft.day==day,draft.source==store.displayPage(day),
              draft.proposed==source,let recipe=proposed.studio else{return false}
        do {
            var package=draft.package
            if var imported=package,imported.template != recipe {
                imported.template=recipe
                try imported.validate()
                package=imported
            }
            studioDraft=StudioDraft(day:day,source:draft.source,proposed:proposed,recipe:recipe,
                keeping:draft.keeping,package:package,importedBackgroundPreview:draft.importedBackgroundPreview,
                preserveGrid:draft.preserveGrid)
            layoutFailure=nil
            return true
        } catch {show(error.localizedDescription);return false}
    }

    private func finishTemplateTransform(_ day:String,source:PersonalPage,proposed:PersonalPage,ids:Set<UUID>,wholeStudio:Bool) {
        if wholeStudio,studioDraft != nil {
            do {
                let next=try store.studioTransformedPreview(proposed,source:source,ids:ids)
                _=replaceStudioDraft(day,source:source,proposed:next)
            } catch {show(error.localizedDescription)}
        } else {
            commitDirectSave(day,source:source,preview:proposed,action:{
                try store.applySelectionTransform(proposed,source:source,ids:ids,day:day,wholeStudio:wholeStudio)
            })
        }
    }
    @State private var studioFillDay:String?
    @EditorHeapState private var studioFillSlot:Int? = nil
    private struct OffPaperDrag {
        let day:String
        let layer:PersonalLayer
        let baseline:PersonalPage
        var point:CGPoint
    }
    @EditorHeapState private var offPaperDrag:OffPaperDrag? = nil
    @State private var offPaperTrayBounds:CGRect = .null
    @GestureState private var offPaperGestureActive=false
    @EditorHeapState private var studioFillBaseline:PersonalPage? = nil
    @State private var studioFillChoice=false
    @State private var studioSlotEditing=false
    @State private var studioWorkspaceTab:StudioWorkspaceTab = .templates
    @State private var studioSlotDragTarget:Int?
    @EditorHeapState private var studioSlotDragSource:PersonalPage? = nil
    @GestureState private var studioSlotGestureActive=false
    private var studioFillRemaining:Int? {studioFillCount(sticker:nil)}
    private func studioFillCount(sticker:Bool?)->Int? {
        guard let day=studioFillDay,capture.route == .paper(day),let baseline=studioFillBaseline else{return nil}
        let sheet=studioDraft?.day==day ? studioDraft?.proposed ?? baseline:baseline
        return sheet.compatibleVacancies(target:studioFillSlot,sticker:sticker).count
    }
    @State private var pendingDraftExit:(() -> Void)?
    @State private var confirmingDraftExit=false
    private enum ArrangementHandle:Hashable {case move,scale,rotation}
    private struct ArrangementGesture {
        let day:String
        let handle:ArrangementHandle
        let box:CGRect
        let layout:LayoutDraft?
        let calendar:CalendarDraft?
        let multiSource:PersonalPage?
        let multiIDs:Set<UUID>
    }
    @EditorHeapState private var arrangementGesture:ArrangementGesture? = nil
    @EditorHeapState private var legacyMultiTransformPreview:PersonalPage? = nil
    @State private var realtimePreview=EditorRealtimePreview()
    private var multiTransformPreview:PersonalPage? {
        get {realtimePreview.group ?? legacyMultiTransformPreview}
        nonmutating set {
            if let page=newValue,page.fixedBounds != nil,case .paper(let day)=capture.route {
                if legacyMultiTransformPreview != nil {legacyMultiTransformPreview=nil}
                realtimePreview.setGroup(page,day:day)
            } else {
                realtimePreview.clearGroup()
                if legacyMultiTransformPreview != newValue {legacyMultiTransformPreview=newValue}
            }
        }
    }
    @GestureState private var arrangementHandleActive=false
    private struct CalendarDraft {let day:String;let source:PersonalPage;let recipe:JournalCalendarRecipe;let autoFill:Bool;let proposed:PersonalPage;let rebuilding:Bool;let draftID:UUID;let assignments:[String:UUID];var overflowIDs:Set<UUID>=[]}
    @EditorHeapState private var calendarDraft:CalendarDraft? = nil
    @State private var calendarLayoutDay:String?
    @State private var calendarSlotImportTarget:String?
    private var explicitFillRemaining:Int? {
        if let remaining=studioFillCount(sticker:layoutAfterPicker ? true:nil) {return remaining}
        if let group=directImportGroup,case .paper(let day)=capture.route {
            return max(0,12-store.displayPage(day).items.filter{$0.directLayoutGroup==group}.count)
        }
        if layoutAfterPicker && calendarDraft==nil && calendarLayoutDay==nil && studioFillDay==nil {return 12}
        guard let target=calendarSlotImportTarget,let draft=calendarDraft else{return nil}
        let vacant=draft.proposed.items.filter{$0.isEmptyPhotoFrame && $0.locked != true}.compactMap(\.calendarSlotDate)
        return vacant.contains(target) ? vacant.count:0
    }
    @State private var calendarSlotDragID:UUID?
    @State private var calendarSlotDragOffset:CGSize = .zero
    @State private var calendarRebuildConfirm=false
    @State private var layoutFailure:String?
    @State private var paperStyleOnly=false
    @State private var liveBackgroundFrame:PaperBackgroundFraming?
    private var framingPaper:Bool {
        editing && paperStyleOnly && editorSession.editorInspector == .pageStyle &&
            pageStyleDraft?.page.paperBackground != nil && paperBackgroundImport==nil &&
            pageStyleSaveTask==nil && pageStyleFailure==nil && capture.held==nil
    }
    @State private var studioDrawing=false
    @State private var revealReplay:UUID?=nil
    @State private var paperBackgroundImport:PaperBackgroundImportRequest?
    @State private var livePhotoImportOpen=false
    @State private var livePhotoImportSession:UUID?
    @State private var livePhotoImportPhotosOnly=false
    @State private var livePhotoImportExtract=false
    @EditorHeapState private var deferredExistingImport:(()->Void)? = nil
    @State private var livePhotoImportStartEpoch:UUID?
    @EditorHeapState private var livePhotoImportBaseline:PersonalPage? = nil
    @State private var mixedForegroundImport=false
    @State private var dynamicStickerDay:String?
    private enum DynamicStickerDestination {
        case paper(String)
        case daily(String)
        case library(collection:UUID?,assignDefault:Bool)
    }
    @State private var dynamicStickerDestination:DynamicStickerDestination?
    @State private var dynamicStickerSources:[PickedPaperBackground]=[]
    @State private var dynamicStickerOpen=false
    @EditorHeapState private var refineLayer:PersonalLayer? = nil
    @State private var refineDay:String?
    @State private var livePhotoImportDay:String?
    @EditorHeapState private var livePhotoReplacement:PersonalLayer? = nil
    @State private var livePhotoImportTask:Task<Void,Never>?
    @GestureState private var paperMotionPressed=false
    @GestureState private var motionPreviewLayerID:UUID?
    @EditorHeapState private var pageStyleArtRequest:CanvasStickerArtRequest? = nil
    @State private var pageStyleSaveTask:Task<Void,Never>?
    @State private var pageStyleProgress:String?
    @State private var pageStyleFailure:String?
    @EditorHeapState private var copiedStickerStyle: PersonalLayer? = nil
    @EditorHeapState private var canvasArtRequest: CanvasStickerArtRequest? = nil
    @State private var libraryArtRequest: LibraryStickerArtRequest?
    @State private var batchOutlineRequest:BatchStickerOutlineRequest?
    @GestureState private var cropGestureActive = false
    @State private var cropGestureGeneration=UUID()
    @GestureState private var trayTranslation: CGFloat = 0
    @State private var paperZoom: CGFloat = 1
    @State private var paperViewDay: String?
    @State private var boardReserve: CGRect?
    @State private var boardViewport: CGSize = .zero
    @State private var paperWorkspaceSize: CGSize = .zero
    @State private var comparingPageGrade=false
    @State private var comparingBatchPhotoGrade=false
    @State private var comparingPhotoID:UUID?
    @State private var fitRequest = UUID()
    @StateObject private var boardScroll = PaperBoardScroll()
    @StateObject private var targetListScroll = PaperBoardScroll()
    @State private var paperPinching = false
    private struct PaperPairSession {
        let day:String
        let revision:UInt64
        let source:PersonalPage
        let baseline:PersonalPage
        let owner:PaperPairGeometry.Owner
        let anchor:CGPoint
        let unit:CGFloat
        let slotCropID:UUID?
        let wholeStudio:Bool
        let draftGeometry:Bool
        var ids:Set<UUID> {
            switch owner {
            case .object(let id):return [id]
            case .group(let ids):return ids
            case .viewport:return []
            }
        }
    }
    @EditorHeapState private var paperPairSession:PaperPairSession? = nil
    @EditorHeapState private var legacyPaperPairPreview:PersonalPage? = nil
    private var paperPairPreview:PersonalPage? {
        get {realtimePreview.pair ?? legacyPaperPairPreview}
        nonmutating set {
            if let page=newValue,page.fixedBounds != nil,case .paper(let day)=capture.route {
                if legacyPaperPairPreview != nil {legacyPaperPairPreview=nil}
                realtimePreview.setPair(page,day:day)
            } else {
                realtimePreview.clearPair()
                if legacyPaperPairPreview != newValue {legacyPaperPairPreview=newValue}
            }
        }
    }
    @State private var selectionModeBeforeTouch:DirectLayoutSelection = .none
    @State private var studioGroupBeforeTouch=false
    private func cancelPaperPair() {
        paperPairSession=nil;paperPairPreview=nil;paperPinching=false
        paperPinchAnchor=nil;paperFeedback.reset()
    }
    @State private var paperPinchAnchor: LayerPoint?
    @State private var boardFitting = false
    @GestureState private var objectGestureActive = false
    @GestureState private var objectHandleActive = false
    @State private var textBrushDiameter:Double=32
    @State private var textBrushHardness:Double=0.85
    @State private var textBrushRestore=false
    @State private var textBrushSizing=false
    @State private var comparingEraserID:UUID?
    @EditorHeapState private var eraserCheckpoint:PersonalStore.TextSessionCheckpoint? = nil
    @EditorHeapState private var textEditCheckpoint:PersonalStore.TextSessionCheckpoint? = nil
    @State private var objectAnchor: CGPoint?
    @State private var objectDrag = CGSize.zero
    @EditorHeapState private var legacyWidthProposal:PersonalLayer? = nil
    private var widthProposal:PersonalLayer? {
        get {realtimePreview.width ?? legacyWidthProposal}
        nonmutating set {
            if let layer=newValue,case .paper(let day)=capture.route,store.displayPage(day).fixedBounds != nil {
                if legacyWidthProposal != nil {legacyWidthProposal=nil}
                realtimePreview.setWidth(layer,day:day)
            } else {
                realtimePreview.clearWidth()
                if legacyWidthProposal != newValue {legacyWidthProposal=newValue}
            }
        }
    }
    @EditorHeapState private var widthOriginal: PersonalLayer? = nil
    @EditorHeapState private var cornerAlignmentGuides:PaperAlignment.Guides? = nil
    @EditorHeapState private var activeCropResizeHandle:PhotoCrop.Handle? = nil
    @State private var tab: Tab = .time
    @State private var immersivePetDemo = true
    @State private var immersiveHomeSelection = "pet-adventure"
    @State private var immersiveShelfOpen = false
    @State private var immersiveShelfMemory = PetHomeShelfMemory()
    @State private var immersiveCalendarOpen = false
    @State private var immersiveCalendarPreviousWeek = false
    // Keep the originating home across the asynchronous route observer.
    @State private var immersivePaperOrigin: String?
    @State private var activeBook: NotebookRef?
    @State private var bookDensity = 1
    @State private var bookFocusRequest: NotebookFocusRequest?
    @State private var bookMorph=DensityMorphFeedback()
    @State private var bookMorphing=false
    @State private var bookMorphID=UUID()
    @State private var bookDensityScroll=DensityScrollPosition()
    @State private var bookJump = false
    @State private var pendingBookJump: String?
    @State private var bookCreation = false
    @State private var pendingCreatedBookPage: String?
    @EditorHeapState private var templateThemeRemovalDay:String? = nil
    @EditorHeapState private var newPageImport:JournalImportRequest? = nil
    private struct DraftReturn {
        let key:String
        let tab:Tab
        let book:NotebookRef?
        let cover:String?
        let density:Int
        let homeOrigin:HomeNotebookOrigin?
        let playback:NotebookPlaybackContinuity
        let daily:Bool
        let dailyIDs:Set<UUID>
    }
    @EditorHeapState private var draftReturn:DraftReturn? = nil
    @EditorHeapState private var importedPageReceipt:JournalImportedPage? = nil
    @EditorHeapState private var importedCollectionReceipt:ImportedCollectionReceipt? = nil
    @EditorHeapState private var importedDailyReceipt:DailyCaptureDraft? = nil
    private struct ImportedCollectionReceipt {
        let target:LibraryImportTarget
        let data:[Data]
    }
    @State private var newBookName = ""
    @State private var newBookFinish: PaperFinish = .fine
    @State private var newBookRatio: JournalPaperRatio = .newNotebook
    @State private var bookRename = false
    @State private var pageRename = false
    @State private var pageRenameKey: String?
    @State private var notebookRenameValue = ""
    @State private var archiveBookID: UUID?
    @State private var targetBrowseBook:NotebookRef?
    @State private var targetTab:Tab = .time
    @State private var targetCollectionID:UUID?
    @State private var transferBookPage: String?
    @State private var copyPageKey: String?
    @State private var movingWholePage = false
    @State private var notebookFrameCache = JournalGridFrames()
    private struct LibraryImportTarget {
        let scope:UUID?
        var collection:UUID? { scope == StickerLibraryScope.defaultID ? nil : scope }
        var assignDefault:Bool { scope == StickerLibraryScope.defaultID }
    }
    private func validCollectionScope(_ id:UUID?) -> UUID? {
        if id == StickerLibraryScope.defaultID { return id }
        return store.collections.contains { $0.id == id } ? id : nil
    }
    @State private var collectionID: UUID?
    @State private var trayCollectionID: UUID?
    @State private var collectionName = ""
    @State private var collectionEditID: UUID?
    @State private var collectionNameOpen = false
    @State private var collectionDeleteOpen = false
    @State private var collectionAddID: UUID?
    @AppStorage("momentsPrivacyLock") private var privacyEnabled = false
    @State private var unlocked = false
    @State private var authenticationBusy = false
    @State private var privacyMessage: String?
    @State private var sharedFile: JournalSharedFile?
    @State private var workSend: WorkSendRequest?
    @State private var batchStickerShare:BatchStickerShareRequest?
    @State private var workReceive = false
    @State private var pendingWorkOpen:WorkOpenRequest?
    @State private var workOpen:WorkOpenRequest?
    @EditorHeapState private var journalExportPreview: JournalExportPreview? = nil
    @EditorHeapState private var layoutReview: JournalLayoutRequest? = nil
    @EditorHeapState private var vectorTemplateReview: JournalTemplateRequest? = nil
    @EditorHeapState private var kitPhotoLayoutReview: KitPhotoLayoutRequest? = nil
    @State private var templateSelectionID: String?
    @State private var readingPhoto: JournalReadingPhoto?
    @State private var archiveTask: Task<Void, Never>?
    @State private var archiveBusy = false
    @State private var archiveProgress = 0.0
    @State private var archiveLabel = ""
    @State private var storageMessage: String?
    @State private var cleanupConfirm = false
    @State private var permanentlyDeleteDay: String?
    @State private var restoreDeletedDay: String?
    @State private var restoreDeletedDate = Date()
    @State private var recoveryMessage: String?
    @State private var currentCover: String?
    @State private var openedCoverIndex:Int?
    @State private var notebookPagerMotion = NotebookPagerMotion()
    @State private var notebookPlaybackContinuity = NotebookPlaybackContinuity()
    private func notebookPlaybackScope(_ day:String)->NotebookPlaybackScope {
        NotebookPlaybackScope(continuity:notebookPlaybackContinuity,page:day)
    }
    @State private var notebookReaderSession = false
    @State private var notebookReaderViewport: CGRect?
    @State private var notebookReaderCollapsing = false
    // Geometry is queried by tap/flight admission, never by the view body.
    // A scroll preference must not invalidate the entire root on every frame.
    private final class HomeNotebookFrameCache { var values: [String:CGRect] = [:] }
    @State private var homeNotebookFrames = HomeNotebookFrameCache()
    @State private var homeNotebookOrigin: HomeNotebookOrigin?
    @EditorHeapState private var homeNotebookFlight: HomeNotebookFlight? = nil
    @State private var shelfMotion=NotebookReaderMotion()
    @State private var shelfDragBase:CGFloat?=nil
    @State private var shelfDragIntent:Bool?=nil
    @GestureState private var shelfDragActive=false
    @State private var homeScrollMotion = HomeScrollMotion()
    @State private var coverAppearanceRef: NotebookRef?
    private struct HomeNotebookOrigin {
        let ref: NotebookRef
        let rect: CGRect
    }
    private struct HomeNotebookFlight {
        let id = UUID()
        let origin: HomeNotebookOrigin
        let page: String?
        var innerRect: CGRect?
        var opening: Bool
        let artwork:PersonalPage?
        let coverArt:AnyView
    }
    @State private var coverOrigin: CoverOrigin?
    @EditorHeapState private var coverFlight: CoverFlight? = nil
    @State private var coverMotion = NotebookReaderMotion()
    @State private var coverDragBase:CGFloat=1
    private struct CoverOrigin {
        let day: String
        let rect: CGRect
        let viewport: CGRect
    }
    private struct CoverFlightNeighbor {
        let key:String
        let distance:CGFloat
        let page:PersonalPage
        let size:CGSize
    }
    private struct CoverFlight {
        let id = UUID()
        let origin: CoverOrigin
        let page: PersonalPage
        let theme: PaperTheme
        var readerRect: CGRect
        var awaitingPaperFrame=false
        var upwardReturn = false
        var neighbors:[CoverFlightNeighbor]=[]
    }
    @State private var month = PersonalDay.calendar.startOfDay(for: .now)
    @State private var targetMonth = PersonalDay.calendar.startOfDay(for: .now)
    @State private var editing = false
    @State private var selection: UUID?
    @State private var decorInsertedSelection: UUID?
    @State private var paperMultiSelection: Set<UUID>?
    @State private var paperMultiOrder:[UUID]=[]
    @State private var paperMultiPrevious: UUID?
    // Presentation samples never invalidate PersonalRoot. Only the selected
    // object's artwork, detached chrome and guide overlay observe this clock.
    @State private var objectDragPresentation = EditorObjectDragPresentation()
    private var move: CGSize {objectDragPresentation.translation}
    private let liveScale: CGFloat = 1
    private let liveRotation: Angle = .zero
    private var activeAlignment: PaperAlignment.Result {objectDragPresentation.alignment}
    @State private var transformOwner: UUID?
    @EditorHeapState private var objectMoveSession: ObjectMoveSession? = nil

    // Freeze the starting geometry and instance for the entire physical drag.
    // SwiftUI may rebuild the canvas/selection while the finger is down.
    private struct ObjectMoveSession {
        let token = UUID()
        let day: String
        let revision:UInt64
        let original: PersonalLayer
        let board: PaperBoardGeometry
        let center: CGPoint
        let bounds: CGSize
        let paperSize: CGSize
        let guides: PaperAlignment.Guides
        let page: PersonalPage
    }
    // Keep the final media values off the SwiftUI recognizer stack. Drain
    // exactly once, including a Done/back or suspension in the same turn.
    private final class MediaGestureEdit {
        let day:String
        let previous:PersonalLayer
        let revised:PersonalLayer
        init(_ day:String,_ previous:PersonalLayer,_ revised:PersonalLayer) {
            self.day=day;self.previous=previous;self.revised=revised
        }
    }
    @State private var mediaGestureEdit:MediaGestureEdit?
    @State private var paperPreview: PaperFinish?
    @State private var stickerStyle = false
    @State private var objectStyle = false
    @State private var objectStyleDetent: PresentationDetent = .large
    @State private var replacementID: UUID?
    @State private var searchOpen = false
    @State private var searchText = ""
    @State private var searchAnchor: String?
    @State private var returnToSearch = false
    @State private var monthJump = false
    @State private var weekView = false
    @State private var jumpWeekView = false
    @State private var jumpDate = Date()
    @State private var libraryQuery = ""
    @State private var librarySearchVisible = false
    @FocusState private var librarySearchFocused: Bool
    @State private var recentOnly = false
    @State private var trayQuery = ""
    @State private var traySearchVisible = false
    @FocusState private var traySearchFocused: Bool
    @State private var trayRecentOnly = false
    @State private var selectingLibrary = false
    @State private var layoutAfterPicker = false
    @State private var librarySelection: Set<String> = []
    @State private var librarySelectionOrder:[String]=[]
    @State private var libraryTouchOrderSnapshot:[String]=[]
    @State private var renameValue = ""
    @State private var renameOpen = false
    @State private var batchRemove = false
    @State private var paperChooser = false
    @State private var deleteDay: String?
    @State private var transferDate = Date()
    @State private var transferOpen = false
    @State private var transferMoving = false
    @EditorHeapState private var detail: PersonalSticker? = nil
    @State private var libraryMenuOpen=false
    @State private var libraryMenuGrid=false
    @State private var settings = false
    @State private var receiveAfterSettings = false
    @AppStorage(MomentL10n.preference) private var language = "en"
    @State private var confirmingSource = false
    @State private var gallery = false
    @State private var picker: [PhotosPickerItem] = []
    @State private var pickerDay: String?
    @State private var editorPhotoImportIntent:EditorPhotoImportIntent = .choose
    private enum EditorPhotoImportIntent {case choose, originals, extract}
    @State private var photoBrowseDay: String?
    @State private var photoBrowseKey: String?
    @State private var camera = false
    @State private var cameraPermissionInFlight = false
    @State private var cameraChoice: CameraChoice?
    private enum CameraChoice { case gallery, photo(JournalCameraResult) }
    private enum CameraContext:Equatable {
        case daily(String),paper(String,UUID?),library(UUID?)
    }
    @State private var cameraContext:CameraContext?
    private var cameraAllowsLive:Bool {cameraContext != nil}
    private var activeCameraContext:CameraContext? {
        if let target=libraryImportTarget,capture.route == .home,tab == .library {return .library(target.scope)}
        if let day=pickerDay,globalCaptureDay==day,capture.route == .home {return .daily(day)}
        if let day=pickerDay,capture.route == .paper(day) {return .paper(day,replacementID)}
        return nil
    }
    @State private var loadingPhoto = false
    @State private var photoReadTask:Task<Void,Never>?
    @State private var importDone=0
    @State private var importTotal=0
    private struct StickerTarget:Identifiable {
        let day:String
        let item:PersonalLayer
        var id:UUID {item.id}
    }
    @EditorHeapState private var stickerTarget:StickerTarget? = nil
    @EditorHeapState private var emptyTarget:StickerTarget? = nil
    @EditorHeapState private var placementActions: StickerTarget? = nil
    @State private var batchSelection: JournalPhotoSelection?
    @State private var batchTask: Task<Void, Never>?
    @EditorHeapState private var batchSubjectReview:JournalLegacySubjectReview? = nil
    @EditorHeapState private var batchSubjectDecision:Set<JournalSubjectReviewID>? = nil
    @State private var batchSubjectRetry=false
    @State private var batchProgress = ""
    @State private var batchImportMessage: String?
    @State private var batchCompleted = 0
    @State private var batchTotal = 1
    @State private var palette = false
    @State private var showsEditorSources=false
    @State private var showsTrayStickers=false
    @State private var traySystemStickers=false
    @State private var paletteExpanded = false
    @State private var subjectMenu = false
    @State private var confirmRestore: URL?
    @State private var confirmRemoveSticker = false
    @State private var confirmPhoto: (String, String)?
    @State private var backupFile: NotebookFile?
    @State private var exporting = false
    @State private var importing = false
    @State private var notice: String?
    @State private var toastToken = UUID()
    @State private var undoAction: (() throws -> Void)?
    @State private var retry: (() -> Void)?
    @State private var pendingDrop: (() -> Void)?
    @State private var savingDrop = false
    @State private var savingFeedback = false
    @EditorHeapState private var pendingArt: PendingArt? = nil

    private struct PendingArt {
        let id: UUID
        let day: String
        let point: LayerPoint
        let image: UIImage
    }
    private let ivory = Color(red: 0.997, green: 0.991, blue: 0.979)
    private let browseInk = Color(red: 55.0/255, green: 53.0/255, blue: 49.0/255)
    private let browseTile = Color(red: 155.0/255, green: 149.0/255, blue: 138.0/255).opacity(0.10)
    // Opaque equivalent of browseTile over ivory. One backdrop extends under
    // the system bars; the paper texture and content are rendered separately.
    private var paperWorkspaceChrome:Color {EditorV3Surface.workspace}
    // Calendar A: deliberately independent of other browse controls.
    private let calendarTile = Color(red: 239.0/255, green: 238.0/255, blue: 234.0/255).opacity(0.55)
    private let calendarDateInk = Color(red: 114.0/255, green: 111.0/255, blue: 105.0/255)
    private var homeAppearance: HomeAppearance { store.notebook.homeAppearance ?? HomeAppearance() }
    private var libraryAppearance: HomeAppearance { store.notebook.libraryAppearance ?? HomeAppearance() }
    private var themedPaperWorkspace:Bool {
        guard case .paper=capture.route else{return false}
        return editing && capture.held==nil && !reduceTransparency
    }
    private var homeMotionEnabled: Bool { homeAppearance.motion && !reduceMotion }
    private var spacePalette:SpacePalette? {store.notebook.spacePalette}
    private var homeInk: Color { spacePalette?.foreground(for:homeAppearance) ?? (homeAppearance.source == .original ? MomentGlassChrome.ink : homeAppearance.ink) }
    private var homeShelfInk: Color { homeInk }
    private var libraryInk:Color {spacePalette?.foreground(for:libraryAppearance) ?? libraryAppearance.ink}
    private var dockDarkSurface:Bool {MomentGlassChrome.darkSurface(tab == .time ? homeAppearance:libraryAppearance)}
    private var spaceDockInk:Color {MomentGlassChrome.foreground(selected:false,darkSurface:dockDarkSurface)}
    private let calendarBanner = Color(red: 242.0/255, green: 240.0/255, blue: 236.0/255)

    var body: some View {
        Group {
            if privacyEnabled && !unlocked {
                VStack(spacing: 20) {
                    MomentIcon("brand", size: 72)
                        .foregroundStyle(Color(red: 65.0 / 255, green: 64.0 / 255, blue: 62.0 / 255))
                    Text("Moments").font(.system(.largeTitle, design: .serif))
                    Button("Unlock") { authenticate(enable: nil) }
                        .buttonStyle(.borderedProminent).disabled(authenticationBusy)
                    if authenticationBusy { ProgressView() }
                    if let privacyMessage { Text(privacyMessage).font(.caption).multilineTextAlignment(.center) }
                }
                .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ivory.ignoresSafeArea())
                .tint(theme.ink)
            } else { StartupDeferredView { AnyView(stickerModalHost) } }
        }
        // One photo picker on the persistent root: route changes and the
        // camera's cover must not replace its presentation coordinator.
        .photosPicker(isPresented: $gallery, selection: $picker, maxSelectionCount: replacementID == nil ? max(1,min((editorPhotoImportIntent == .originals || layoutImportEpoch != nil) ? 12:30,explicitFillRemaining ?? 30)) : 1, selectionBehavior:.default, matching: .images)
        .onChange(of: picker) { _, _ in consumePickerSelection() }
        .onChange(of: gallery) { _, shown in
            if !shown {consumePickerSelection()}
        }
        .disabled(archiveBusy)
        .momentsTypeBoundary()
        .overlay {
            if archiveBusy && (!privacyEnabled || unlocked) {
                ZStack {
                    Color.black.opacity(0.17).ignoresSafeArea()
                    VStack(spacing: 14) {
                        Text(archiveLabel).font(.headline)
                        ProgressView(value: archiveProgress)
                        Button("Cancel") { archiveTask?.cancel() }
                    }.padding(24).frame(maxWidth: 280)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
            }
        }
        .overlay {
            if privacyEnabled && scenePhase != .active {
                ivory.ignoresSafeArea()
            }
        }
        .momentsTypeBoundary()
        .onOpenURL { url in
            guard WorkOpenRequest.accepts(url) else { return }
            pendingWorkOpen=WorkOpenRequest(url:url)
            presentPendingWork()
        }
        .onChange(of:deferredMotionActivity,initial:true) { _,state in
            store.setDeferredMotionActivity(enabled:state.enabled,commitAllowed:state.commit)
        }
        .onChange(of:unlocked) { _,_ in presentPendingWork() }
        .onChange(of:capture.route) { _,_ in presentPendingWork() }
        .onChange(of:detail?.id) { _,_ in closeLibraryMenu();presentPendingWork() }
        .onChange(of:librarySelection) { _,next in if next.isEmpty {librarySelectionOrder=[]} }
        .momentsTypeBoundary()
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {flushMediaGesture()}
            if phase != .active,let restored=(capture.route == .home ? librarySweep:traySweep).cancel() { setLibrarySelection(restored) }
            if phase == .background && privacyEnabled {
                if capture.held != nil { capture.cancel() }
                unlocked = false
            }
        }
    }

    private struct DeferredMotionActivity:Equatable {
        let enabled:Bool
        let commit:Bool
    }
    private var deferredMotionActivity:DeferredMotionActivity {
        let enabled=scenePhase == .active && (!privacyEnabled || unlocked) && !archiveBusy
        return .init(enabled:enabled,commit:enabled && !editing && !store.historyActive &&
            newPageImport==nil && !dynamicStickerOpen && capture.held==nil &&
            !capture.isTracking && workSend==nil && workOpen==nil)
    }

    private func presentPendingWork() {
        // Preserve an active edit/lock; never auto-import an inbound URL.
        guard let request=pendingWorkOpen,(!privacyEnabled || unlocked),
              capture.route == .home,!store.historyActive,!archiveBusy,
              detail==nil,workOpen==nil,!workReceive,workSend==nil,sharedFile==nil,
              batchStickerShare==nil,!settings,!searchOpen
        else { return }
        pendingWorkOpen=nil;workOpen=request
    }

    /// Keep the library mounted under one root overlay; no system sheet
    /// or second popup shell owns the sticker detail.
    private var stickerModalHost: some View {
        let shown = detail != nil
        return ZStack {
            StartupDeferredView { AnyView(confirmations) }
                .blur(radius: shown && !reduceTransparency ? 18 : 0, opaque: false)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: shown)
                .accessibilityHidden(shown)
            if let sticker = detail {
                StartupDeferredView { AnyView(stickerDetail(sticker)) }
                    .id(sticker.id)
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
                    .zIndex(1)
            }
        }
        .startupBoundSheet(item:$newPageImport,onDismiss:finishNewPageImport) { request in
            newPageImportView(request)
        }
        .startupBoundSheet(isPresented: $bookCreation, onDismiss: {
            guard let key = pendingCreatedBookPage else { return }
            pendingCreatedBookPage = nil
            guard store.canOpen(key) else { show(MomentL10n.text("This page is unavailable.")); return }
            enterBook(store.bookRef(key))
            currentCover = key
            open(key)
        }) { createBookSheet }
    }

    private func authenticate(enable: Bool?) {
        guard !authenticationBusy else { return }
        authenticationBusy = true; privacyMessage = nil
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            authenticationBusy = false
            privacyMessage = MomentL10n.text("Device authentication is unavailable. Set up a device passcode in Settings.")
            return
        }
        Task { @MainActor in
            defer { authenticationBusy = false }
            do {
                let success = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Protect your private journal")
                guard success, scenePhase != .background else { return }
                unlocked = true
                if let enable { privacyEnabled = enable }
            } catch { privacyMessage = MomentL10n.text("Authentication was not completed. Try again.") }
        }
    }

    private var mountedPaperDay: String? {
        switch capture.route {
        case .paper(let day): return day
        case .photo: return capture.origin
        default: return nil
        }
    }

    // Bound the runtime generic type after the reported device stack overflow.
    private var captureSurface: some View {
        // Do not construct the entire capture/home tree synchronously from
        // the nested root presentation getters on the iPhone main stack.
        StartupDeferredView { AnyView(captureSurfaceContent) }
    }

    // 31.1 device frames locate Swift type instantiation in the home column's
    // VStack closure. Keep its two child types concrete at the builder boundary.
    private var notebookEnvironmentProgress: CGFloat {
        activeBook == nil ? 0 : 1
    }

    private var notebookReaderEnvironment: Bool {
        guard activeBook != nil, capture.held == nil, !editing else { return false }
        if case .paper = capture.route { return notebookReaderSession }
        return false
    }

    private var startupHomeColumn: AnyView {
        if immersivePetDemo && store.openingError == nil {
            return AnyView(PetImmersiveHome(store:store,
                calendar:{ immersiveCalendarPanel },stickers:{ home },
                selectCalendar:{
                    tab = .time
                    if !immersiveCalendarOpen {
                        immersiveCalendarPreviousWeek = weekView
                        weekView = false
                        immersiveCalendarOpen = true
                    }
                },selectStickers:{ tab = .library },
                // Creation also selects the time tab; clear the transient
                // calendar mode when it is not actually presented.

                create:{ pet in
                    tab = .time
                    beginCreation(.global,day:PersonalDay.today,initialPet:pet)
                },
                edit:{ key in
                    tab = .time
                    open(key,edit:true,fromImmersiveHome:true)
                },
                remake:{ key in remakeImmersiveWork(key) },
                finishDrawer:{
                    if immersiveCalendarOpen { weekView = immersiveCalendarPreviousWeek; immersiveCalendarOpen = false }
                    tab = .time
                },
                newNotebook:{ requestNewNotebook() },
                openNotebook:{ ref in enterBook(ref) },
                explicitCover:{ ref in
                    guard let appearance=store.notebook.notebookCoverAppearances?[ref.id],
                          appearance.source != .automatic else { return nil }
                    return AnyView(NotebookMaterialCover(appearance:appearance,name:store.bookName(ref),store:store))
                },
                changeCover:{ ref in coverAppearanceRef=ref },
                selection:$immersiveHomeSelection,shelfOpen:$immersiveShelfOpen,shelfMemory:immersiveShelfMemory,
                externalPresentation:activeBook != nil || newPageImport != nil || bookCreation || settings || coverAppearanceRef != nil,
                settings:{ settings = true },
                legacyHome:{ tab = .time; immersivePetDemo = false }))
        }
        return AnyView(ZStack(alignment:.bottom) {
            StartupDeferredView { home }.frame(maxWidth:.infinity,maxHeight:.infinity)
                // Both browse routes share the full-height background and
                // scroll behind the floating dock. Reserve space only for
                // the separate batch-action toolbar when it is present.
                .padding(.bottom,tab == .library && selectingLibrary ? 76:0)
            StartupDeferredView { navigation }
                .padding(.bottom,6)
                .modifier(HomeDirectionalDock(motion:homeScrollMotion,enabled:tab == .time && homeMotionEnabled && capture.held == nil))
                .modifier(NotebookShelfPresentation(motion:shelfMotion,active:homeNotebookFlight != nil,settled:notebookEnvironmentProgress,role:.dock))
        }.frame(maxWidth:.infinity,maxHeight:.infinity))
    }

    private func remakeImmersiveWork(_ key: String) {
        guard store.canOpen(key), capture.route == .home else { return }
        tab = .time
        let page = store.displayPage(key)
        if let pet = page.studio?.petLife {
            beginCreation(.global, day: PersonalDay.today, initialPet: pet)
        } else if let recipe = page.studio {
            perform {
                let draft = try store.beginCreationDraft(in: store.bookRef(key), day: PersonalDay.today, template: recipe)
                rememberDraftReturn(draft)
                open(draft, edit: true, fromImmersiveHome: true)
            }
        } else {
            perform {
                let draft = try store.beginCreationDraft(in: store.bookRef(key), day: PersonalDay.today, copying: key)
                rememberDraftReturn(draft)
                open(draft, edit: true, fromImmersiveHome: true)
            }
        }
    }

    private var immersiveCalendarPanel: AnyView {
        AnyView(ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 4) {
                    StartupDeferredView { calendarMonthPager }
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.40, dampingFraction: 0.90)) {
                            if weekView { weekView = false }
                            else if let date = PersonalDay.date(dailyDay), displayedCalendarDay(dailyDay) {
                                month = date
                                weekView = true
                            }
                        }
                    } label: {
                        Image(systemName: weekView ? "chevron.down" : "chevron.up")
                            .font(.system(size: 13, weight: .medium))
                            .frame(maxWidth: .infinity).frame(height: 32)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityLabel(weekView ? "展开月历" : "收起为周历")
                }.padding(12).modifier(PetHomeGlassSurface(radius: 25, dark: false))
                StartupDeferredView { AnyView(dailyBanner) }
                    .padding(12).modifier(PetHomeGlassSurface(radius: 25, dark: false))
            }.padding(.horizontal, 12).padding(.bottom, 20)
        }.scrollIndicators(.hidden))
    }

    private var startupHomeRoute: AnyView {
        if activeBook != nil { return AnyView(bookBrowser) }
        if dailyExpanded { return AnyView(dailyCollectionView) }
        // The navbar owns its own space, rather than underlapping the scroll.
        return startupHomeColumn
    }

    private var captureSurfaceContent: some View {
        AnyView(ZStack(alignment: .topLeading) {
            // The actual home stays behind the reader: no crossfade to an
            // unrelated ivory screen. Retain scroll position and cover identity.
            if capture.route == .home || notebookReaderEnvironment {
                StartupDeferredView {
                    activeBook == nil && dailyExpanded && homeNotebookFlight == nil
                        ? AnyView(dailyCollectionView) : startupHomeColumn
                }
                .modifier(NotebookShelfPresentation(motion:shelfMotion,active:homeNotebookFlight != nil,settled:notebookEnvironmentProgress,role:.home))
                .allowsHitTesting(capture.route == .home && homeNotebookFlight == nil && activeBook == nil)
                .accessibilityHidden(homeNotebookFlight != nil || activeBook != nil || capture.route != .home)
            }
            if capture.route == .home, activeBook != nil {
                StartupDeferredView { AnyView(bookBrowser) }
                    .allowsHitTesting(coverFlight == nil)
                    .accessibilityHidden(homeNotebookFlight != nil || coverFlight != nil)
            }
            if let day = mountedPaperDay {
                StartupDeferredView { AnyView(paper(day)) }.id(day)
                    .modifier(NotebookAuthoredArrival(recipe:store.displayPage(day).revealRecipe,
                        itemCount:store.displayPage(day).items.count,enabled:notebookReaderSession && !editing && capture.held == nil && coverFlight == nil))
                    .environment(\.notebookPlaybackScope,notebookReaderSession && !editing ? notebookPlaybackScope(day):nil)
                    .environment(\.notebookDefaultArrivalEnabled,homeMotionEnabled)
                    .blur(radius: capture.route == .photo && !reduceTransparency ? 16 : 0)
                    .opacity(capture.route == .photo && reduceTransparency ? 0 : 1)
                    .allowsHitTesting(capture.route != .photo && (coverFlight == nil || notebookReaderSession && !editing))
                    .accessibilityHidden(capture.route == .photo || coverFlight != nil)
            }
            if capture.route == .photo {
                StartupDeferredView { AnyView(photo) }.transition(.opacity)
            }
            if capture.route == .targets { StartupDeferredView { AnyView(heldDestination) }.transition(.opacity) }
            if palette {
                StartupDeferredView { capturePaletteContent }.transition(.move(edge: .bottom)).zIndex(5)
            }
            if let drag=offPaperDrag {
                JournalThumbnail(store:store,key:drag.layer.sticker,tier:.small,showProgress:false) {image in
                    Image(uiImage:image).resizable().scaledToFit()
                }.frame(width:76,height:76).position(drag.point)
                    .allowsHitTesting(false).accessibilityHidden(true).zIndex(11)
            }
            if let flight = coverFlight, !reduceMotion, capture.held == nil {
                NotebookCoverProgressView(motion:coverMotion) { progress in
                    GeometryReader { _ in
                        ZStack {
                            notebookFlightNeighbors(flight,progress:progress)
                            JournalCoverFlight(day: flight.origin.day, page: flight.page, theme: flight.theme, store: store,
                                               source: flight.origin.rect,
                                               destination: flight.readerRect, flightID:flight.id, progress: progress,
                                               sourcePresentation:notebookBrowsePresentation)
                                .environment(\.notebookPlaybackScope,notebookPlaybackScope(flight.origin.day))
                                .environment(\.notebookArrivalEligible,false)
                        }
                        .modifier(NotebookReaderReturnLift(progress:progress,enabled:flight.upwardReturn))
                    }
                }
                .allowsHitTesting(false).accessibilityHidden(true).zIndex(6)
            }
            if let flight = homeNotebookFlight, !reduceMotion {
                GeometryReader { geometry in
                    let viewport=CGRect(origin:.zero,size:geometry.size)
                    let immersiveViewport=NotebookBrowseGeometry.screenViewport(in:viewport,
                        top:geometry.safeAreaInsets.top,bottom:geometry.safeAreaInsets.bottom,
                        leading:geometry.safeAreaInsets.leading,trailing:geometry.safeAreaInsets.trailing)
                    let inner=flight.innerRect ?? notebookFlightInnerRect(flight.page,viewport:
                        immersiveNotebookBrowse ? immersiveViewport:viewport)
                    NotebookCoverProgressView(motion:shelfMotion) {progress in
                        NotebookCoverOpening(source:flight.origin.rect,inner:inner,progress:progress) {
                            flight.coverArt
                        } paper: {
                            if let key=flight.page,let artwork=flight.artwork {
                                NotebookFlightPaper(flightID:flight.id,day:key,page:artwork,theme:theme,store:store,
                                    mediaEpoch:store.previewCacheEpoch).equatable()
                                    .environment(\.notebookPlaybackScope,notebookPlaybackScope(key))
                                    .environment(\.notebookArrivalEligible,false)
                                    .modifier(NotebookBrowsePaperEdge(presentation:notebookBrowsePresentation,width:inner.width))
                            } else {Color.clear}
                        }
                    }
                }.allowsHitTesting(false).accessibilityHidden(true).zIndex(7)
            }
            if let held = capture.held, !capture.selectingPlacement {
                HeldStickerOverlay(image: held.image, presentation: capture.presentation)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .zIndex(10)
            }
        })
        .environment(\.interactiveStickerOutlines,true)
        .coordinateSpace(name: "personalCapture")
        .background {
            CaptureTouchHost(canBegin: { point in
                if case .paper=capture.route,selectingLibrary {return false}
                return detail == nil && !savingDrop && pendingDrop == nil && batchTask == nil && batchSelection == nil && !loadingPhoto && capture.canBegin(point)
            }, touch: capture.touch, mayLift: {
                capture.route != .home || (!dailyRibbonTouches.blocked && !dailyRibbonTouches.presentationBlocked)
            })
        }
        .environment(\.captureLayoutEpoch, capture.layoutEpoch)
        .onPreferenceChange(PersonalFrames.self) { frames in
            capture.acceptFrames(frames)
            startMeasuredOpeningIfReady()
        }
        .onPreferenceChange(HomeNotebookCoverFrames.self) { frames in
            if capture.route == .home { homeNotebookFrames.values = frames }
        }
        .momentsTypeBoundary()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if capture.route == .targets {targetNavigation}
        }
        .overlay(alignment: .bottom) { toast }
        .disabled(pendingDrop != nil || savingDrop)
        .overlay(alignment: .bottom) { pendingPlacementNotice }
        .background {
            if themedPaperWorkspace {
                // A single, static theme wash covers both system bars and
                // the workbench. Paper rendering and export stay independent.
                paperWorkspaceChrome.overlay(homeInk.opacity(0.025)).ignoresSafeArea()
            } else if capture.route == .home || notebookReaderEnvironment {
                ZStack {
                    ivory
                    HomeAppearanceSurface(appearance: notebookReaderEnvironment || tab == .time ? homeAppearance : libraryAppearance, store:store,
                        play:tab == .time && homeMotionEnabled && activeBook == nil && capture.route == .home && !settings,
                        nativeVideoAllowed:homeNotebookFlight==nil && activeBook==nil && capture.route == .home && !settings,
                        library:tab == .library && !notebookReaderEnvironment)
                        .modifier(NotebookShelfPresentation(motion:shelfMotion,active:homeNotebookFlight != nil,settled:notebookEnvironmentProgress,role:.backdrop,reduceTransparency:reduceTransparency,mist:homeAppearance.source == .original))
                    if notebookReaderEnvironment,immersiveNotebookBrowse,let day=mountedPaperDay {
                        immersiveReaderBackground(day)
                    }
                }.ignoresSafeArea()
            } else if case .paper=capture.route {
                paperWorkspaceChrome.ignoresSafeArea()
            } else {ivory.ignoresSafeArea()}
        }
        .tint(capture.route == .home && activeBook == nil ? (spacePalette?.accent.color ?? store.notebook.theme.ink):store.notebook.theme.ink)
        .momentsTypeBoundary()
        .onAppear {
            capture.reduceMotion = reduceMotion
            capture.requiresFreshFrames = true
            capture.onNotice = { show($0) }
            capture.onDrop = { image, original, key, day, point in
                let frame = capture.frames[.paper(day)]
                let logical = frame.map { PaperBoardGeometry.logicalDrop(point, canvas: $0, basisFrame: capture.frames[.paperBasis(day)]) } ?? point
                saveDrop(image, original, key, day, logical, selectAfter: true)
            }
            capture.onLeave = { selection = nil; editing = false; store.endHistory() }
            capture.materialImage = { store.collectionImage($0) }
            capture.onMaterialLift = { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { palette = false } }
            capture.onMaterialCancel = { palette = true }
            capture.canTargetPage = { store.canOpen($0) }
            capture.targetScrollVelocity = { point, viewport in
                targetListScroll.destinationListVelocity(point: point, viewport: viewport)
            }
            capture.onExpandTargetBook = { id in
                guard store.books.contains(where:{$0.id==id}) else { return }
                targetBrowseBook = .custom(id)
                capture.invalidateLayout()
            }
            capture.onNavigateTarget={ action in
                switch action {
                case .diary: targetBrowseBook = .diary;targetTab = .time
                case .back: targetBrowseBook=nil;targetTab = .time;capture.setExpandedTargetBook(nil)
                case .journal: targetTab = .time;targetBrowseBook=nil;capture.setExpandedTargetBook(nil)
                case .library: targetTab = .library;targetBrowseBook=nil;capture.setExpandedTargetBook(nil)
                case .source: break // handled inside the continuous capture controller
                case .month(let by): shiftMonth(by,target:true)
                case .collection(let id):
                    guard id==nil || id==StickerLibraryScope.defaultID || store.collections.contains(where:{$0.id==id}) else { return }
                    targetCollectionID=id
                }
            }
            capture.onCollect={ image,original,key,origin in
                let destination=targetCollectionID
                store.endHistory()
                activeBook=nil;currentCover=nil;tab = .library
                collectionID=destination;libraryQuery="";recentOnly=false;libraryAnchor=nil
                saveCollectedSticker(image,original:original,key:key,origin:origin,collection:destination)
            }
            capture.onHeldPointer = { point in
                if capture.route == .targets {
                    boardScroll.stopHeldPan()
                    guard let point, let viewport = capture.frames[.targetsViewport], capture.held != nil else {
                        targetListScroll.stopHeldPan(); return
                    }
                    let velocity = capture.targetScrollVelocity(point, viewport)
                    targetListScroll.updateHeldPointer(CGPoint(x: 0, y: velocity))
                } else {
                    targetListScroll.stopHeldPan()
                    guard let point, let viewport = capture.frames[.viewport], capture.held != nil else {
                        boardScroll.stopHeldPan(); return
                    }
                    let exclusions = [capture.frames[.top], capture.frames[.sourceThumbnail]].compactMap { $0 }
                    boardScroll.updateHeldPointer(PaperBoardGeometry.edgeVelocity(point: point, viewport: viewport, excluded: exclusions))
                }
            }
            recoverPendingDrop()
        }
        .onChange(of:coverFlight?.id) {_,next in
            if next==nil && coverFlight==nil {coverMotion.reset();coverDragBase=1}
        }
        .onChange(of: reduceMotion) { _, value in
            capture.reduceMotion = value
            if value { coverFlight = nil; coverOrigin = nil; notebookReaderCollapsing=false; cancelHomeNotebookFlight() }
        }
        .onChange(of: palette) { _, shown in
            capture.trayActive = shown && !selectingLibrary
            if !shown { traySearchFocused = false; templateSelectionID=nil }
            if !shown && capture.held == nil { paletteExpanded = false }
        }
        .onChange(of: selectingLibrary) { _, selecting in
            capture.trayActive = palette && !selecting
            if !selecting { templateSelectionID=nil }
        }
        .momentsTypeBoundary()
        .onChange(of: capture.route) { previous, next in
            if case .paper = previous,case .paper(let key)=next,notebookReaderSession,!editing,
               capture.held==nil,currentCover==key,store.notebook.drafts[key]==nil {
                // Read-only paging cannot own a crop, placement, or inspector.
                // Keep editor cleanup on actual route/ownership changes.
                boardFitting=false;boardScroll.clearTextViewport()
                return
            }
            if case .paper(let original)=previous,next != .paper(original) {
                pendingDraftExit=nil;confirmingDraftExit=false
            }
            paperMultiSelection=nil;paperMultiPrevious=nil
            if next == .photo || next == .targets {
                coverFlight = nil; notebookReaderCollapsing=false
                if next == .targets { notebookReaderSession=false; notebookReaderViewport=nil }
            }
            if case .paper(let day) = next, coverOrigin?.day != day { coverOrigin = nil }
            // A synchronous placement can commit before SwiftUI observes
            // the route transition. Keep selection only if it belongs to
            // the newly displayed paper; do not erase a just-added object.
            if case .paper(let day) = next, let id = selection,
               store.displayPage(day).items.contains(where: { $0.id == id }) {
                // Preserve the committed destination selection.
            } else {
                selection = nil
            }
            resetTransform()
            resetReaderTurn()
            paperBackgroundImport=nil
            if case .paper = previous {batchTask?.cancel()}
            if case .photo = previous {batchTask?.cancel()}
            photoReadTask?.cancel();livePhotoImportTask?.cancel();livePhotoImportDay=nil;livePhotoReplacement=nil;livePhotoImportSession=nil;livePhotoImportStartEpoch=nil;livePhotoImportBaseline=nil
            paperPreview = nil
            cancelPaperPair()
            boardFitting = false
            stylePreview = nil
            cancelPageStyle()
            comparingPhotoID=nil
            refineLayer=nil;refineDay=nil;dynamicStickerDay=nil;dynamicStickerDestination=nil;dynamicStickerSources=[];dynamicStickerOpen=false;livePhotoImportOpen=false
            realtimePreview.clearAll();editorSession.reset()
            directLayoutGroupSelection=nil;directLayoutScrollByGroup.removeAll();templateGroupSelected=false
            discardArrangementDraft()
            revealReplay=nil
            inlineText = nil
            inlineInputToken=UUID()
            boardScroll.clearTextViewport()
            inlineFocused = false
            if case .paper(let day) = next {
                if previous == .targets {
                    // Destination browsing is transient. A placement started
                    // from Stickers must return to Stickers, not the Diary.
                    if tab == .library {
                        activeBook=nil;currentCover=nil
                    } else {
                        activeBook=targetBrowseBook
                        currentCover=targetBrowseBook==nil ? nil : day
                    }
                }
                if immersivePaperOrigin != day && !returnToSearch && (activeBook != nil || (PageRef.isCustom(day) && tab == .time)) {
                    activeBook = store.bookRef(day); currentCover = day
                }
                if paperViewDay != day { paperZoom = 1; paperViewDay = day; boardReserve = nil }
                if capture.held != nil { editing = true; store.beginHistory() }
                if let receipt=importedPageReceipt,receipt.key==day {
                    importedPageReceipt=nil
                    finishOrdinaryImport(receipt.layers,day:day,previewedTrayCount:receipt.previewedTrayCount)
                    if let recipe=receipt.pendingTemplate {
                        if store.displayPage(day)==receipt.expectedPage,editing {
                            studioWorkspaceTab = .templates
                            editorSession.editorInspector = .studio
                            _=stageStudio(recipe,keeping:nil,day:day)
                        } else {
                            show(MomentL10n.text("Page changed. Start a new preview."))
                        }
                    }
                }
            } else if next == .home {
                immersivePaperOrigin = nil
                // A drag can finish directly at home without passing through
                // the editor Back button. Keep the draft during transient
                // photo/target routes; release only its owned empty seed here.
                if let abandoned=draftReturn,importedPageReceipt==nil {
                    let orphaned=store.isCreationDraft(abandoned.key)
                    store.cancelCreationDraft(abandoned.key)
                    if orphaned && currentCover==abandoned.key {
                        activeBook=nil;currentCover=nil;bookFocusRequest=nil;homeNotebookOrigin=nil
                    }
                    draftReturn=nil
                }
                notebookReaderSession=false; notebookReaderViewport=nil; notebookReaderCollapsing=false
                openedCoverIndex=nil
                paperViewDay = nil; paperZoom = 1; boardReserve = nil; paperWorkspaceSize = .zero
                photoBrowseDay = nil; photoBrowseKey = nil
                if returnToSearch {
                    returnToSearch = false
                    activeBook = nil
                    currentCover = nil
                    tab = .time
                    Task { @MainActor in
                        await Task.yield()
                        guard capture.route == .home else { return }
                        searchOpen = true
                    }
                }
            }
            typing = false
            if next == .targets {
                let sourcePage: String? = {
                    if case .paper(let day) = previous { return day }
                    return capture.origin
                }()
                targetBrowseBook=nil
                targetTab = .time
                targetCollectionID=nil
                capture.setExpandedTargetBook(nil)
                if case .paper(let day) = previous {
                    targetMonth = PersonalDay.date(day) ?? .now
                } else if let day = capture.origin {
                    targetMonth = PersonalDay.date(day) ?? .now
                } else {
                    targetMonth = .now
                }
                if let sourcePage,PageRef.isCustom(sourcePage) { targetMonth=month }
            }
        }
        .momentsTypeBoundary()
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)) {_ in
            JournalPreparedRasterResources.memoryPressure()
            store.releasePaperPreviewMemory()
            notebookPlaybackContinuity.releaseFrames()
            JournalSystemMotionFrames.shared.releaseDecodedFrames()
            StickerContourCache.shared.clear()
            Task {await PaperRasterMovie.releaseRenderCaches()}
        }
        .onChange(of: typing) { _, focused in
            if !focused { store.closeDraftGroup() }
            else if editorSession.editorInspector == .layers { editorSession.editorInspector = nil }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                // A provider can return after the editor has been suspended.
                photoReadTask?.cancel();livePhotoImportTask?.cancel()
                // Preserve the last anchor even if the idle-write task was
                // waiting for a native scroll to settle when suspended.
                if capture.route == .home,activeBook != nil,let key=currentCover {
                    perform {try store.rememberPage(key)}
                } else if case .paper(let day) = capture.route {
                    rememberActiveBookPage(day)
                }
            }
            if phase != .active {
                batchTask?.cancel()
                clearDailyFlights()
                coverFlight=nil; notebookReaderCollapsing=false; coverMotion.reset(); resetReaderTurn(); cancelHomeNotebookFlight()
                targetListScroll.stopHeldPan()
                boardScroll.stopHeldPan()
                if capture.held != nil || capture.isTracking { capture.cancel() }
                if case .paper(let day) = capture.route {
                    _ = flushDirectParameter(day)
                    if editorSession.inspectorDay==day,(editorSession.inspectorProposal?.isText == true || editorSession.editorInspector == .stickerErase),
                       !editorSession.inspectorFailed {
                        if editorSession.editorInspector?.isErase == true {editorSession.discardProposal()}
                        else {_ = commitEditorProposal(day)}
                    }
                    _ = finishInline(day)
                }
                clearDirectGroupInteraction()
                cancelArrangementGesture()
                cancelPaperPair()
                resetTransform()
            }
        }
    }

    // Do not embed the inactive editor tray's generic type in the launch tree.
    private var capturePaletteContent: AnyView {
        return AnyView(GeometryReader { geo in
                    let sourceOnly = showsEditorSources && !showsTrayStickers && templateSelectionID == nil && !layoutAfterPicker
                    let hasOffPaper:Bool = {
                        if case .paper(let day)=capture.route {return !store.displayPage(day).offPaperMedia.isEmpty}
                        return false
                    }()
                    let baseHeight = sourceOnly ? min(hasOffPaper ? 350:235,geo.size.height * 0.66) : geo.size.height * (paletteExpanded ? 0.93 : 0.58)
                    let currentHeight = min(geo.size.height * 0.96, max(110, baseHeight - trayTranslation))
                    ZStack(alignment: .bottom) {
                        Color.black.opacity(0.13 * min(1, currentHeight / max(1, baseHeight))).ignoresSafeArea()
                            .onTapGesture { closePalette() }
                        VStack(spacing: 0) {
                            Capsule().fill(Color.secondary.opacity(0.45)).frame(width: 34, height: 4)
                                .frame(height: 26).frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                                .onTapGesture { withAnimation(panelMotion) { paletteExpanded.toggle() } }
                                .gesture(DragGesture(minimumDistance: 6)
                                    .updating($trayTranslation) { value, state, _ in
                                        guard capture.held == nil else { return }
                                        state = value.translation.height
                                    }
                                    .onEnded { value in
                                        guard capture.held == nil else { return }
                                        let projected = value.predictedEndTranslation.height
                                        withAnimation(panelMotion) {
                                            if projected < -45 { paletteExpanded = true }
                                            else if projected > 65 {
                                                if paletteExpanded { paletteExpanded = false }
                                                else { palette = false }
                                            }
                                        }
                                    })
                                .accessibilityLabel("Expand or collapse stickers")
                                .accessibilityAddTraits(.isButton)
                                .accessibilityAction { withAnimation(panelMotion) { paletteExpanded.toggle() } }
                            if sourceOnly, case .paper(let day)=capture.route {
                                editorContentSources(day)
                                editorOffPaperShelf(day)
                            }
                            // The sticker library occupies its own drawer tier.
                            // Keep its grid and confirmation bar out of the
                            // vertical layout budget of the source buttons.
                            if !sourceOnly {
                                stickerPalette
                            } else {
                                Button(MomentL10n.text("Cancel")) { closePalette() }.frame(minHeight:44)
                                Spacer(minLength:0)
                            }
                        }
                        .frame(height: currentHeight)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 21))
                        .clipShape(RoundedRectangle(cornerRadius: 21))
                        .overlay {GeometryReader {g in Color.clear.preference(key:OffPaperTrayBounds.self,value:g.frame(in:.named("personalCapture")))}.allowsHitTesting(false)}
                    }.onPreferenceChange(OffPaperTrayBounds.self){offPaperTrayBounds=$0}
        })
    }

    private func editorContentSources(_ day:String)->some View {
        ScrollView {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(minimum:44),spacing:0),count:4),spacing:0) {
                editorDockButton("photo","Photos / videos","Add photos, Live Photos or videos") {beginTrayCapture(camera:false,intent:.originals)}
                    .accessibilityIdentifier("tray-add-photo")
                editorDockButton("livephoto","Live Photos","Add Live Photos") {beginLivePhotoImport()}
                    .accessibilityIdentifier("tray-motion")
                editorDockButton("scissors","Import stickers","Extract stickers") {beginTrayCapture(camera:false,intent:.extract)}
                    .accessibilityIdentifier("tray-import-stickers")
                editorDockButton("sparkles","Dynamic stickers","Extract dynamic stickers") {beginDynamicSticker()}
                    .accessibilityIdentifier("tray-import-dynamic-stickers")
                editorDockButton("square.grid.2x2","Stickers","Stickers") {
                    librarySelection.removeAll()
                    selectingLibrary=true;traySystemStickers=false
                    withAnimation(panelMotion) { showsTrayStickers=true }
                }.accessibilityAddTraits(showsTrayStickers ? .isSelected:[])
                    .accessibilityIdentifier("tray-stickers-tab")
                editorDockButton("camera","Camera","Take photo") {beginTrayCapture(camera:true)}
                    .accessibilityIdentifier("tray-take-photo")
                editorDockButton("plus.rectangle","Empty frame","Empty frame") {
                    guard commitEditorProposal(day) else{return}
                    closePalette()
                    perform{let layer=try store.addEmptyPhotoFrame(day:day);selection=layer.id;editorSession.editorInspector = .shape}
                }
                editorDockButton("text.cursor","Text","Write text") {
                    librarySelection.removeAll();selectingLibrary=false;closePalette();addTextOnPaper(day)
                }
                editorDockButton("square.on.circle","Decor","Decor") {
                    librarySelection.removeAll();selectingLibrary=false;closePalette();editorSession.editorInspector = .decorLibrary
                }
            }.padding(.horizontal,8)
        }.scrollIndicators(.hidden).frame(maxHeight:148).padding(.bottom,4)
    }

    private struct OffPaperTrayBounds:PreferenceKey {
        static let defaultValue:CGRect = .null
        static func reduce(value:inout CGRect,nextValue:()->CGRect){value=nextValue()}
    }

    private func offPaperDragGesture(_ item:PersonalLayer,day:String)->some Gesture {
        LongPressGesture(minimumDuration:0.35,maximumDistance:8)
            .sequenced(before:DragGesture(minimumDistance:0,coordinateSpace:.named("personalCapture")))
            .updating($offPaperGestureActive){value,state,_ in
                if case .second(true,_) = value {state=true}
            }
            .onChanged{value in
                guard case .second(true,let drag?)=value,capture.route == .paper(day),editing,
                      !paperPinching,!paperTouches.blocked,capture.held==nil,
                      layoutDraft==nil,calendarDraft==nil,studioDraft==nil,stagedLayoutMedia==nil else{return}
                if offPaperDrag==nil {
                    let baseline=store.displayPage(day)
                    guard baseline.offPaperMedia.contains(item) else{return}
                    offPaperDrag=OffPaperDrag(day:day,layer:item,baseline:baseline,point:drag.location)
                    UISelectionFeedbackGenerator().selectionChanged()
                } else if offPaperDrag?.layer.id==item.id {offPaperDrag?.point=drag.location}
            }.onEnded{value in
                defer {offPaperDrag=nil}
                guard case .second(true,let drag?)=value,let session=offPaperDrag,session.layer.id==item.id,
                      capture.route == .paper(day),!paperTouches.blocked,!paperPinching,
                      let paper=capture.frames[.paper(day)],let viewport=capture.frames[.viewport],
                      paper.width>0,paper.height>0,paper.intersection(viewport).contains(drag.location),
                      !offPaperTrayBounds.contains(drag.location),commitEditorProposal(day),finishInline(day) else{return}
                let point=PaperBoardGeometry.logicalDrop(LayerPoint(x:(drag.location.x-paper.minX)/paper.width,
                    y:(drag.location.y-paper.minY)/paper.height),canvas:paper,basisFrame:capture.frames[.paperBasis(day)])
                perform {
                    _=try store.restoreOffPaperMedia(item.id,day:day,at:point,expected:session.baseline)
                    selection=item.id;closePalette()
                    editorSession.inspectorReveal=UUID()
                }
            }
    }

    @ViewBuilder private func editorOffPaperShelf(_ day:String)->some View {
        let media=store.displayPage(day).offPaperMedia
        if !media.isEmpty {
            HStack {
                Text(MomentL10n.text("Off-paper media")).font(.caption)
                Text(String(media.count)).font(.caption2.monospacedDigit())
                Spacer()
            }.padding(.horizontal,12).accessibilityIdentifier("studio-off-paper-count")
            ScrollView(.horizontal) {
                HStack(spacing:8) {
                    ForEach(media) { item in
                        Button {
                            perform {
                                if studioFillDay==day,let expected=studioFillBaseline {
                                    try store.fillStudioFromOffPaper([item.id],day:day,slot:studioFillSlot,expected:expected)
                                    clearStudioFill()
                                } else {try store.restoreOffPaperMedia(item.id,day:day)}
                                selection=item.id
                                closePalette()
                            }
                        } label:{
                            JournalThumbnail(store:store,key:item.sticker,tier:.small,showProgress:false) { image in
                                Image(uiImage:image).resizable().scaledToFit()
                            }.frame(width:48,height:48).contentShape(Rectangle())
                        }.buttonStyle(.plain).disabled(item.locked == true)
                            .accessibilityLabel(studioFillDay==day ? studioText("填充模板空位","Fill template slot"):MomentL10n.text("Restore to paper"))
                            .accessibilityIdentifier("studio-restore-"+item.id.uuidString)
                            .opacity(offPaperDrag?.layer.id==item.id ? 0.35:1)
                            .highPriorityGesture(offPaperDragGesture(item,day:day))
                            .onChange(of:offPaperGestureActive){was,active in
                                if was && !active,offPaperDrag?.layer.id==item.id {
                                    Task { @MainActor in
                                        await Task.yield()
                                        if !offPaperGestureActive,offPaperDrag?.layer.id==item.id {offPaperDrag=nil}
                                    }
                                }
                            }
                    }
                }.padding(.horizontal,12)
            }.frame(height:52)
            let eligible=store.displayPage(day).compatibleTrayItems(media,target:studioFillDay==day ? studioFillSlot:nil)
            let fillCount=eligible.count
            if fillCount>0 {
                Button(MomentL10n.format("Fill %lld template slots",Int64(fillCount))) {
                    perform {
                        try store.fillStudioFromOffPaper(eligible.prefix(fillCount).map(\.id),day:day,
                            slot:studioFillDay==day ? studioFillSlot:nil,expected:studioFillDay==day ? studioFillBaseline:nil)
                        clearStudioFill();closePalette()
                    }
                }.font(.caption).frame(minHeight:44)
                    .accessibilityIdentifier("studio-fill-off-paper")
            }
        }
    }

    // Isolate dialog hosts at concrete boundaries. The combined expression
    // exceeded the native compiler's type-check budget after adding import recovery.
    private var photoDialogHost:AnyView {
        let gated=AnyView(captureSurface
            .allowsHitTesting(batchTask == nil && batchSelection == nil && dailyDraft == nil && !loadingPhoto)
            .accessibilityHidden(batchTask != nil || batchSelection != nil || dailyDraft != nil || loadingPhoto))
        let draft=AnyView(gated.confirmationDialog(MomentL10n.text("Keep this preview?"),isPresented:$confirmingDraftExit) {
            Button(MomentL10n.text("Apply and continue")) {
                let action=pendingDraftExit;pendingDraftExit=nil
                guard case .paper(let day)=capture.route,commitEditorProposal(day,applyArrangement:true) else{return}
                action?()
            }.disabled(stagedLayoutMedia != nil && layoutDraft==nil && calendarDraft==nil && studioDraft==nil)
            Button(MomentL10n.text("Discard and continue"),role:.destructive) {
                let action=pendingDraftExit;pendingDraftExit=nil
                discardArrangementDraft()
                action?()
            }
            Button(MomentL10n.text("Keep editing"),role:.cancel) {pendingDraftExit=nil}
        })
        let result=AnyView(draft.confirmationDialog(studioText("导入结果","Import results"),isPresented:$orderedImportChoice,titleVisibility:.visible) {
            orderedImportActions
        } message:{Text(orderedImportSummary)})
        let studio=AnyView(result.confirmationDialog(MomentL10n.text("Choose media"),isPresented:$studioFillChoice,titleVisibility:.visible) {
            if let day=studioFillDay {
                let sheet=studioDraft?.proposed ?? store.displayPage(day)
                let canUseSticker = !sheet.compatibleVacancies(target:studioFillSlot,sticker:true).isEmpty
                let wantsCutout = canUseSticker && sheet.compatibleVacancies(target:studioFillSlot,sticker:false).isEmpty
                if studioDraft==nil,!sheet.compatibleTrayItems(sheet.offPaperMedia,target:studioFillSlot).isEmpty {
                    Button(studioText("从本页素材区填充","Fill from this page")) {
                        layoutAfterPicker=false;librarySelection.removeAll();selectingLibrary=false
                        showsEditorSources=true;showsTrayStickers=false;palette=true
                    }
                }
                Button(MomentL10n.text("Photo library")) {beginPaperCapture(day,fromLibrary:true,intent:wantsCutout ? .extract:.originals,layoutDraftOnly:true)}
                if canUseSticker {
                    Button(studioText("从照片提取贴纸","Extract stickers from photos")) {beginPaperCapture(day,fromLibrary:true,intent:.extract,layoutDraftOnly:true)}
                }
                Button(MomentL10n.text("Live Photos")) {beginLivePhotoImport(layoutDraftOnly:true,extract:wantsCutout)}
                Button(MomentL10n.text("Take photo")) {beginPaperCapture(day,intent:wantsCutout ? .extract:.originals,layoutDraftOnly:true)}
                if canUseSticker {
                    Button(MomentL10n.text("Choose from stickers")) {
                        layoutAfterPicker=true;librarySelection.removeAll();selectingLibrary=true;palette=true
                    }
                }
            }
            Button(MomentL10n.text("Cancel"),role:.cancel) {clearStudioFill()}
        } message:{
            Text(MomentL10n.format("Fill %lld template slots",Int64(studioFillRemaining ?? 0)))
        })
        return AnyView(studio.confirmationDialog("Add a photo", isPresented: $confirmingSource, titleVisibility: .visible) {
            Button("Photo library") { gallery = true }
            Button("Take photo") { takePhoto() }
            Button("Keep writing") { confirmingSource = false }
        })
    }

    @ViewBuilder private var orderedImportActions:some View {
        if let pending=pendingOrderedImport {
            if pending.retryAvailable {
                Button(MomentL10n.text("Retry")) {pendingOrderedImport=nil;pending.retry()}
            }
            if let useLoaded=pending.useLoaded {
                Button(studioText("使用已加载素材","Use loaded items")) {pendingOrderedImport=nil;useLoaded()}
            }
            if let manual=pending.manual {
                Button(studioText("手动选择主体","Choose subject manually")) {pendingOrderedImport=nil;manual()}
            }
            if let fallback=pending.fallback {
                Button(studioText("失败项改为原图","Use originals for failed items")) {pendingOrderedImport=nil;fallback()}
            }
            if let newLayout=pending.newLayout {
                Button(studioText("改为新建排版","Create a new layout")) {pendingOrderedImport=nil;newLayout()}
            }
        }
        Button(MomentL10n.text("Cancel"),role:.cancel) {pendingOrderedImport=nil}
    }

    private var orderedImportSummary:String {
        guard let pending=pendingOrderedImport else{return ""}
        let loaded=studioText("成功","Loaded")+" "+String(pending.loaded)
        let failed=studioText("失败","Failed")+" "+String(max(0,pending.total-pending.loaded))
        let summary=loaded+" · "+failed
        return pending.reason.map{summary+"\n"+$0} ?? summary
    }

    private var photoPresentation: some View {
        photoDialogHost
        .overlay { StartupDeferredView { photoImportOverlay } }
        .momentsTypeBoundary()
        .onPreferenceChange(DailyPhotoFrames.self) {dailySourceFrames=$0}
        .onPreferenceChange(DailyTargetFrames.self) {dailyTargetFrames=$0}
        .onPreferenceChange(DailyCollectionViewport.self) {dailyViewport=$0}
        .onChange(of:dailyDay) {_,day in
            if let flightDay=dailyFlightDay,day != flightDay {clearDailyFlights()}
        }
        .onChange(of:dailyExpanded) {_,expanded in
            if !expanded {clearDailyFlights()}
        }
        .momentsTypeBoundary()
        .overlay {
            if !dailyFlights.isEmpty {
                GeometryReader {g in
                    let origin=g.frame(in:.global).origin
                    ForEach(Array(dailyFlights.enumerated()),id:\.element.id) {index,flight in
                        let target=dailyFlightTargets[flight.id].map{DailyFlightGeometry.fit(flight.image.size,in:DailyFlightGeometry.artworkFrame($0))}
                        let destination=target ?? flight.source
                        let rect=dailyLandingProgress ? destination:flight.source
                        Image(uiImage:flight.image).resizable().scaledToFit()
                            .frame(width:rect.width,height:rect.height)
                            .position(x:rect.midX-origin.x,y:rect.midY-origin.y)
                            .opacity(dailyLandingHandoff || (dailyLandingProgress && target==nil) ? 0:1)
                            .animation(.easeInOut(duration:0.56).delay(Double(index)*0.045),value:dailyLandingProgress)
                    }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .startupBoundCover(isPresented: $camera, onDismiss: finishCameraPresentation) {
            JournalCaptureCamera(allowLive:cameraAllowsLive,onGallery:{
                cameraChoice = .gallery;camera=false
            },onCancel:{
                cameraChoice=nil;camera=false
            },onPhoto:{shot in
                cameraChoice = .photo(shot);camera=false
            })
        }
    }

    private var photoImportOverlay: AnyView {
            if let review=batchSubjectReview {
                return AnyView(JournalLegacySubjectReviewDrawer(review:review,toggle:{id in
                    guard batchSubjectReview?.saving != true,batchSubjectDecision==nil else{return}
                    batchSubjectReview?.selection.toggle(id,limit:Int.max)
                    UISelectionFeedbackGenerator().selectionChanged()
                },toggleAll:{
                    if batchSubjectReview?.saving != true && batchSubjectDecision==nil {batchSubjectReview?.selection.toggleAll()}
                },confirm:{
                    guard let current=batchSubjectReview,current.ready,!current.selection.selected.isEmpty,
                          batchSubjectDecision==nil else{return}
                    batchSubjectDecision=current.selection.selected
                    batchSubjectReview?.ready=false
                },retry:{
                    if batchSubjectReview?.ready==true && batchSubjectDecision==nil {
                        batchSubjectRetry=true;batchSubjectReview?.ready=false
                    }
                },cancel:{batchTask?.cancel()})
                    .tint(theme.ink).transition(.move(edge:.bottom).combined(with:.opacity)))
            } else if let draft=dailyDraft {
                return AnyView(DailyCapturePreview(draft:draft,ink:theme.ink,paper:ivory,message:batchImportMessage,
                    selectedIndex:$dailyPhotoIndex,busy:batchTask != nil,progress:batchProgress,
                    cancel:{ if batchTask != nil {batchTask?.cancel()} else {dailyDraft=nil;globalCaptureDay=nil;batchImportMessage=nil}},
                    add:{prepared in recordDailyDraft(draft,prepared:prepared)})
                    .transition(.opacity))
            } else if batchTask != nil && dailyFlights.isEmpty && dailyLandingIDs.isEmpty {
                return AnyView(batchImportProgress)
            } else if let choice = batchSelection {
                return AnyView(JournalPhotoBatchChooser(selection: choice, ink: theme.ink, paper: ivory,
                    message: batchImportMessage,
                    onCancel: { batchSelection = nil; batchImportMessage = nil },
                    onStickers: { startBatch(day: choice.day, sourceID: nil, count: choice.items.count) { index in
                        guard let data = try await JournalImportDeadline.run({try await choice.items[index].loadTransferable(type: Data.self)}) else {
                            throw PersonalStorageError.invalid
                        }
                        return data
                    } },
                    onPhotos: {
                        batchSelection = nil; batchImportMessage = nil
                        importPhotos(choice.items, day: choice.day, keepRaw: true)
                    }))
            } else if loadingPhoto || livePhotoImportTask != nil {
                return AnyView(VStack(spacing:12) {
                    ProgressView()
                    Text(MomentL10n.text("Opening photos…"))
                    Text("\(importDone) / \(importTotal)").font(.caption.monospacedDigit())
                    Button("Cancel") {photoReadTask?.cancel();livePhotoImportTask?.cancel()}.frame(minHeight:44)
                }.padding(22)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)))
            }
            return AnyView(EmptyView())
    }

    private var notebookPresentation: some View {
        StartupDeferredView { AnyView(photoPresentation) }
        .startupBoundSheet(isPresented: $bookJump, onDismiss: {
            if let key = pendingBookJump {
                pendingBookJump = nil
                changeBookDensity(1, focus: key)
            }
        }) { bookJumpSheet }
        .startupBoundSheet(isPresented: Binding(get: { copyPageKey != nil }, set: { if !$0 { copyPageKey = nil } })) { copyPageSheet }
        .alert("Rename notebook", isPresented: $bookRename) {
            TextField("Notebook name", text: $notebookRenameValue)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                guard case .custom(let id)? = activeBook else { return }
                perform { try store.renameBook(id, name: notebookRenameValue) }
            }
        }
        .alert("Rename page", isPresented: $pageRename) {
            TextField("Page name", text: $notebookRenameValue)
            Button("Cancel", role: .cancel) { pageRenameKey = nil }
            Button("Save") {
                if let key = pageRenameKey { perform { try store.renamePage(key, name: notebookRenameValue) } }
                pageRenameKey = nil
            }
        }
        .confirmationDialog("Move notebook to recently deleted?", isPresented: Binding(
            get: { archiveBookID != nil }, set: { if !$0 { archiveBookID = nil } }
        ), presenting: archiveBookID) { id in
            Button("Delete notebook", role: .destructive) {
                perform { try store.archiveBook(id, archived: true); activeBook = nil; currentCover = nil; archiveBookID = nil }
            }
        } message: { _ in Text("Restore the notebook and all its pages from Settings. Shared stickers remain available.") }
    }

    // Explicit type-erasure boundaries keep each presentation stack shallow on device.
    private var settingsPresentation: AnyView {
        AnyView(StartupDeferredView { AnyView(notebookPresentation) }
        .startupBoundSheet(isPresented: $settings,onDismiss:{
            if receiveAfterSettings { receiveAfterSettings=false;workReceive=true }
        }) { settingsView }
        .startupBoundSheet(item: $coverAppearanceRef) { ref in
            NotebookCoverAppearanceEditor(store:store,ref:ref,automaticPreview:{AnyView(notebookCoverArt(ref,forceAutomatic:true))})
        }
        .startupBoundSheet(item:$stickerTarget) {target in
            PlacementStickerPicker(store:store) {key in
                guard capture.route == .paper(target.day),editing else{return}
                try store.replaceWithCollectedSticker(key,target:target.item,day:target.day)
                selection=target.id;stickerTarget=nil
            }
        }
        .confirmationDialog(MomentL10n.text("Choose media"),isPresented:Binding(get:{emptyTarget != nil},set:{if !$0 {emptyTarget=nil}}),presenting:emptyTarget) {target in
            Button("Photo"){beginPaperCapture(target.day,replacing:target.id,fromLibrary:true)}
            Button("Live Photo"){beginLivePhotoImport(replacing:target.id)}
            Button("Stickers"){stickerTarget=target}
            Button(studioText("提取贴纸","Extract sticker")) {beginLivePhotoImport(replacing:target.id,mixed:true,extract:true)}
        }
        .startupBoundSheet(item: $sharedFile) { file in JournalShareSheet(url: file.url) }
        .startupBoundSheet(item: $journalExportPreview) { preview in JournalExportPreviewSheet(preview: preview, workStore:store) }
        .startupBoundSheet(item:$workSend) { request in WorkSendSheet(store:store,request:request) }
        )
    }

    private var stickerPresentation: AnyView {
        AnyView(StartupDeferredView { AnyView(settingsPresentation) }
        .startupBoundSheet(item:$batchStickerShare) { request in BatchStickerShareSheet(store:store,request:request) }
        .startupBoundSheet(item:$batchOutlineRequest) {request in BatchStickerOutlineSheet(store:store,request:request)}
        .startupBoundSheet(item:$libraryArtRequest) { request in
            LibraryStickerArtSheet(request:request,store:store,theme:theme) {
                selectingLibrary=false;librarySelection.removeAll()
                show(MomentL10n.text("Saved to stickers."))
            }
        }
        .startupBoundSheet(isPresented:$workReceive,onDismiss:{presentPendingWork()}) { WorkReceiveSheet(store:store) }
        .startupBoundSheet(item:$workOpen,onDismiss:{presentPendingWork()}) { request in WorkReceiveSheet(store:store,initialURL:request.url) }
        )
    }

    private var layoutPresentation: AnyView {
        AnyView(StartupDeferredView { AnyView(stickerPresentation) }
        .startupBoundSheet(item: $layoutReview) { request in
            JournalLayoutReview(request:request,store:store,theme:theme,apply:{ proposed in
                try store.applyAutoLayout(proposed,source:request.source,day:request.day)
                selection=nil;boardReserve=nil;paperZoom=1;boardFitting=true;fitRequest=UUID()
            },applyArt:{ proposed,selected,recipe,files in
                try store.applyCanvasArt(source:request.source,day:request.day,selected:selected,recipe:recipe,rendered:files,layout:proposed)
                selection=nil;boardReserve=nil;paperZoom=1;boardFitting=true;fitRequest=UUID()
            },applyComposition:{proposed,selected,recipe,files in
                try store.applyComposition(proposed,source:request.source,day:request.day,selected:selected,recipe:recipe,rendered:files)
                selection=nil;boardReserve=nil;paperZoom=1;boardFitting=true;fitRequest=UUID()
            })
        }
        .startupBoundSheet(item:$pageStyleArtRequest) {request in
            CanvasStickerArtReview(request:request,store:store,theme:theme,
                configure:{art in
                    guard var draft=pageStyleDraft,capture.route == .paper(request.day),
                          draft.page==request.source else {return}
                    draft.setArt(art);pageStyleDraft=draft;applyPageStyle(request.day)
                }) {_,_,_ in throw PersonalStorageError.invalid}
        }
        .startupBoundSheet(item:$canvasArtRequest) { request in
            CanvasStickerArtReview(request:request,store:store,theme:theme) { selected,recipe,files in
                try store.applyCanvasArt(source:request.source,day:request.day,selected:selected,recipe:recipe,rendered:files)
                if paperMultiSelection != nil {exitPaperMulti(request.day)}
            }
        }
        .startupBoundSheet(item:$vectorTemplateReview) { request in
            JournalTemplateReview(request:request,store:store,theme:theme) { proposal,ids,recipe,files in
                try store.applyVectorTemplate(proposal,selected:ids,recipe:recipe,rendered:files)
                selection=nil;boardReserve=nil;paperZoom=1;boardFitting=true;fitRequest=UUID()
            }
        }
        .startupBoundSheet(item:$kitPhotoLayoutReview) { request in
            KitPhotoLayoutReview(request:request,store:store,theme:theme) { proposal in
                try store.applyKitPhotoLayout(proposal)
                selection=nil;boardReserve=nil;paperZoom=1;boardFitting=true;fitRequest=UUID()
            }
        }
        )
    }

    private var mediaPresentation: AnyView {
        AnyView(StartupDeferredView { AnyView(layoutPresentation) }
        .startupBoundSheet(item: $readingPhoto) { photo in JournalReadingPhotoView(photo: photo) }
        .startupBoundSheet(item:$refineLayer){layer in
            if let image=store.image(layer.sticker),let visible=JournalStickerAlpha.crop(image,trim:layer.templateStickerTrim) {
                JournalStickerRefineEditor(image:visible,initial:layer.refinement){recipe in
                    guard let day=refineDay,capture.route == .paper(day),store.displayPage(day).items.contains(layer) else{return false}
                    var next=layer;next.refinement=recipe
                    return changeSticker(next,previous:layer,day:day)
                }
            } else {Text("Sticker image unavailable")}
        }
        .startupBoundSheet(isPresented:$dynamicStickerOpen,onDismiss:{
            dynamicStickerDestination=nil;dynamicStickerSources=[];dynamicStickerDay=nil
        }){
            DynamicStickerBatchEditor(initialSources:dynamicStickerSources) {results in
                guard let destination=dynamicStickerDestination,scenePhase == .active,(!privacyEnabled || unlocked) else{throw PersonalStorageError.invalid}
                switch destination {
                case .paper(let day):
                    guard capture.route == .paper(day),editing else{throw PersonalStorageError.invalid}
                    let added=try store.keepReviewedStickers(results,day:day)
                    finishOrdinaryImport(added,day:day)
                case .daily(let day):
                    guard capture.route == .home,PersonalDay.date(day) != nil else{throw PersonalStorageError.invalid}
                    let camera=DailyPhotoMetadata.camera(at:.now,zone:.current)
                    let count=try store.recordCreationStickers(results,day:day,metadata:Array(repeating:camera,count:results.count))
                    if dailyDay==day,count>0,let latest=store.dailyRibbonRecords(day).first?.id {
                        dailyRibbonAnchor=latest;dailyRibbonTailDay=nil
                    }
                case .library(let collection,let assignDefault):
                    guard capture.route == .home,tab == .library else{throw PersonalStorageError.invalid}
                    _=try store.keepReviewedStickers(results,day:PersonalDay.today,collection:collection,
                        insertIntoPage:false,recordDaily:false,assignDefault:assignDefault)
                    let keys=Set(results.compactMap { item -> String? in
                        switch item {
                        case .sticker(.still(_,let cutout)):return PersonalStore.digest(cutout)
                        case .sticker(.motion(let result)):return result.frames.first.map(PersonalStore.digest)
                        case .photo:return nil
                        }
                    })
                    show(studioText("已收藏 \(keys.count) 张贴纸","Collected \(keys.count) stickers"))
                }
            }
        }
        .startupBoundSheet(item:$paperLayoutManual,onDismiss:{
            let resume=paperLayoutManualResume;paperLayoutManualResume=nil;resume?()
        }) { request in
            if request.source.movie != nil {
                DynamicStickerEditor(initialSource:request.source,allowSourceChange:false) {try request.save(.motion($0))}
            } else {
                JournalLayoutStaticSubjectPicker(source:request.source) {try request.save(.still(original:request.source.still,cutout:$0))}
            }
        }
        .startupBoundSheet(isPresented:$livePhotoImportOpen,onDismiss:finishExistingMediaImport) {
            existingMediaImportView
        }
        .startupBoundSheet(item:$paperBackgroundImport) { request in
            let extent = store.displayPage(request.day).boardExtent()
            PaperBackgroundImportFlow(kind:request.kind, aspect:extent.width / max(1, extent.height), save:{ picked,framing in
                guard paperBackgroundImport?.id == request.id, editing,
                      capture.route == .paper(request.day), pageStyleDraft?.selected.isEmpty == true else {
                    throw PersonalStorageError.invalid
                }
                _ = try store.importPaperBackground(picked,day:request.day,framing:framing)
                pageStyleDraft = PageStyleDraft(source:store.displayPage(request.day),selected:[])
                show(MomentL10n.text("Background saved."))
            },close:{
                if paperBackgroundImport?.id == request.id { paperBackgroundImport=nil }
            })
        }
        )
    }

    private var navigationPresentation: AnyView {
        AnyView(StartupDeferredView { AnyView(mediaPresentation) }
        .startupBoundSheet(isPresented: $searchOpen) { searchView }
        .startupBoundSheet(isPresented: $monthJump) {
            NavigationStack {
                VStack(spacing:12) {
                    JournalMonthPicker(date: $jumpDate)
                    Picker(studioText("日历视图","Calendar view"),selection:$jumpWeekView) {
                        Text(studioText("周","Week")).tag(true)
                        Text(studioText("月","Month")).tag(false)
                    }.pickerStyle(.segmented).accessibilityIdentifier("home-calendar-mode")
                }.padding()
                    .navigationTitle("Go to month")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { monthJump = false } }
                        ToolbarItem(placement: .confirmationAction) { Button("Go") { monthTransitionID=UUID();monthSettling=false;outgoingMonth=nil;monthPresentationRows=nil;monthDrag=CalendarSwipeState();month=jumpDate;weekView=jumpWeekView;monthJump=false } }
                    }
            }.presentationDetents([.medium, .large])
        }
        .startupBoundSheet(isPresented: $paperChooser, onDismiss: { paperPreview = nil }) { paperChooserView }
        .startupBoundSheet(isPresented: $transferOpen) { transferView }
        .startupBoundSheet(item: Binding<StickerCollection?>(
            get: { collectionAddID.flatMap { id in store.collections.first(where: { $0.id == id }) } },
            set: { collectionAddID = $0?.id }
        )) { group in
            CollectionAddSheet(store: store, group: group) {
                collectionAddID = nil
                libraryAnchor = nil
                libraryQuery = ""
                recentOnly = false
                librarySearchFocused = false
            }
        }
        )
    }

    private var auxiliaryPresentation: AnyView {
        AnyView(StartupDeferredView { AnyView(navigationPresentation) }
         .startupBoundSheet(isPresented: $subjectMenu) { subjects }
        .startupBoundSheet(isPresented: $objectStyle, onDismiss: { stylePreview = nil }) {
            if case .paper(let day) = capture.route {
                if let layer = store.displayPage(day).items.first(where: { $0.id == selection }), !layer.isText {
                    PaperObjectEditor(layer: layer, image: layer.isPhoto ? store.image(layer.sticker) : nil, creating: false) { revised in
                        guard changeSticker(revised, previous: layer, day: day) else { return false }
                        stylePreview = nil
                        objectStyle = false
                        return true
                    } cancel: { stylePreview = nil; objectStyle = false } preview: { stylePreview = $0 }
                    .presentationDetents([.large, .medium], selection: $objectStyleDetent)
                    .presentationDragIndicator(.visible)
                }
            }
        }
        .startupBoundSheet(isPresented: $stickerStyle, onDismiss: { stylePreview = nil }) {
            if case .paper(let day) = capture.route,
               let layer = store.page(day).layers.first(where: { $0.id == selection }),
               let image = store.image(layer.sticker) {
                StickerStyleEditor(layer: layer, paperBounds:store.displayPage(day).fixedBounds, image: image) { revised in
                    guard changeSticker(revised, previous: layer, day: day) else { return false }
                    stylePreview = nil
                    stickerStyle = false
                    return true
                } cancel: { stylePreview = nil; stickerStyle = false } preview: { stylePreview = $0 }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        )
    }

    private var backupPresentation: some View {
        StartupDeferredView { auxiliaryPresentation }
        .fileExporter(isPresented: $exporting, document: backupFile, contentType: .json,
                      defaultFilename: "Moments-backup") { result in
            if case .failure = result { show(MomentL10n.text("Could not export the backup.")) }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .data]) { result in
            if case .success(let url) = result { confirmRestore = url }
            if case .failure = result { show(MomentL10n.text("Could not open this file.")) }
        }
    }

    private var confirmingBackup: Binding<Bool> {
        Binding(get: { confirmRestore != nil }, set: { if !$0 { confirmRestore = nil } })
    }

    private var confirmingPhotoRemoval: Binding<Bool> {
        Binding(get: { confirmPhoto != nil }, set: { if !$0 { confirmPhoto = nil } })
    }

    private var confirmations: some View {
        StartupDeferredView { AnyView(backupPresentation) }
            .confirmationDialog("Move journal to recently deleted?", isPresented: Binding(
                get: { deleteDay != nil }, set: { if !$0 { deleteDay = nil } }
            ), presenting: deleteDay) { day in
                Button("Delete page", role: .destructive) {
                    perform {
                        let previousIndex = bookKeys.firstIndex(of: day) ?? 0
                        try store.deletePage(day)
                        store.endHistory()
                        if capture.route != .home { capture.reset(); editing=false; selection=nil; typing=false; inlineText=nil; editorSession.editorInspector=nil }
                        if currentCover == day {
                            let keys=bookKeys
                            let next=keys.isEmpty ? nil:keys[min(previousIndex,keys.count-1)]
                            restoreNotebookFocus(next,keys:keys)
                            if let next {perform {try store.rememberPage(next)}}
                        }
                        deleteDay = nil
                        show(MomentL10n.text("Journal deleted. Restore in Settings → Recently deleted."))
                    }
                }
            } message: { _ in
                Text("You can restore this journal from Settings → Recently deleted. Your collected stickers stay in the library.")
            }
            .confirmationDialog("Replace the notebook with this backup?", isPresented: confirmingBackup,
                titleVisibility: .visible, presenting: confirmRestore) { url in
                    Button("Restore backup", role: .destructive) { restore(url) }
                } message: { url in
                    Text("\(url.lastPathComponent)\n\nRestoring replaces your current journals, drafts, sticker collections and notebook settings. Export a backup first if you want to keep them. The file is checked before replacement.")
                }
            .confirmationDialog("Remove this photo from the page?", isPresented: confirmingPhotoRemoval,
                titleVisibility: .visible, presenting: confirmPhoto) { entry in
                    Button("Remove photo", role: .destructive) {
                        perform { try store.removePhoto(entry.0, day: entry.1) }
                    }
                }
    }

    private var theme: PaperTheme { store.notebook.theme }

    // 32.1 device stack: __swift_instantiateConcreteTypeFromMangledNameV2
    // -> home.getter -> startupHomeColumn. An outer AnyView alone still
    // instantiates the entire nested ModifiedContent type before erasure.
    // Keep builder children and modifier stages independently bounded;
    // defer expensive child construction until SwiftUI mounts their node.
    private var home: AnyView {
        let header = AnyView(StartupDeferredView { AnyView(browseHeader) }
            .opacity(enteredHome || reduceMotion ? 1:0.78)
            .offset(y:enteredHome || reduceMotion ? 0:8))
        let content = AnyView(StartupDeferredView { homeContent })
        let column = AnyView(VStack(spacing: 10) {
            if tab == .library || store.openingError != nil { header }
            content
        })
        let entering = AnyView(column.onAppear {
            if !enteredHome {
                withAnimation(reduceMotion ? nil:.easeOut(duration:0.28)) { enteredHome=true }
            }
        }.accessibilityHidden(tab == .library && libraryMenuOpen))
        let overlay = AnyView(entering.overlay {
            if tab == .library && libraryMenuOpen && detail==nil {
                StartupDeferredView { AnyView(libraryMenuOverlay) }
            }
        })
        return AnyView(overlay.onDisappear { closeLibraryMenu() })
    }

    private var homeContent: AnyView {
        if let error = store.openingError {
            return AnyView(ContentUnavailableView {
                Label(error, systemImage: "book.closed")
            } actions: {
                Button("Retry") { store.reload() }
            })
        }
        // Preserve tab identity and original transition/entrance animation.
        let tabContent = AnyView(Group {
            switch tab {
            case .time: StartupDeferredView { time }.transition(.opacity)
            case .library: StartupDeferredView { AnyView(libraryHome) }.transition(.opacity)
            }
        })
        return AnyView(tabContent
            .opacity(tab == .time || enteredHome || reduceMotion ? 1:0.72)
            .offset(y:tab == .time || enteredHome || reduceMotion ? 0:12)
            .onAppear {
                if store.consumeTextMaskRecoveryNotice() {
                    show(studioText("部分擦除笔迹已损坏，原始素材和其他内容已保留。", "Some eraser strokes were damaged. Your original artwork and other content were kept."))
                }
            })
    }

    private var browseHeader: AnyView {
        let stickerTab = tab == .library
        let ink = stickerTab ? libraryInk : homeInk
        return AnyView(HStack(spacing: 6) {
            Text(MomentL10n.text(tab.rawValue))
                .font(MomentSpaceTypography.title).foregroundStyle(ink)
            Spacer(minLength: 0)
            StartupDeferredView { stickerTab ? libraryBrowseActions : journalBrowseActions }
        }.foregroundStyle(ink).padding(.horizontal, 18).padding(.top, 4))
    }

    private var libraryBrowseActions: AnyView {
        let search = AnyView(tool("magnifyingglass", "Search stickers") {
            librarySearchVisible = true; librarySearchFocused = true
        }.accessibilityIdentifier("library-search-direct"))
        let options = AnyView(Button {
            librarySearchFocused = false
            libraryMenuGrid = false
            libraryMenuOpen.toggle()
        } label: {
            MomentIcon("ellipsis", size: 21).frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .overlay(alignment: .topTrailing) {
                    if recentOnly || !libraryQuery.isEmpty || selectingLibrary {
                        Circle().fill(theme.ink).frame(width: 5, height: 5).padding(8).allowsHitTesting(false)
                    }
                }
        }.buttonStyle(.plain)
            .accessibilityLabel("Sticker options")
            .accessibilityIdentifier("library-options")
            .accessibilityValue(recentOnly ? "Recently used" : "All stickers"))
        return AnyView(HStack(spacing: 6) { search; options })
    }

    private var journalBrowseActions: AnyView {
        let search = AnyView(tool("magnifyingglass", "Search journals") {
            searchText = ""; searchAnchor = nil; searchOpen = true
        }.accessibilityIdentifier("journal-search-direct"))
        let options = AnyView(Button { settings = true } label: {
            MomentIcon("ellipsis", size: 21).frame(width: 44, height: 44)
        }.buttonStyle(.plain).accessibilityLabel("Settings").accessibilityIdentifier("journal-settings"))
        return AnyView(HStack(spacing: 6) { search; options })
    }

    private struct LibraryMenuItem:Identifiable {
        let id:String
        let title:String
        let icon:String
        var destructive=false
        var action:()->Void
    }

    private func closeLibraryMenu() {
        libraryMenuOpen=false;libraryMenuGrid=false
    }

    private var homeLibraryMenuItems:[LibraryMenuItem] {
        if libraryMenuGrid {
            return [LibraryMenuItem(id:"library-grid-back",title:"Grid size",icon:"chevron.left") {
                libraryMenuGrid=false
            }] + Array(StickerCollectionDensity.range).map { count in
                LibraryMenuItem(id:"sticker-columns-\(count)",title:"\(count) columns",
                    icon:StickerCollectionDensity.clamp(libraryColumns)==count ? "checkmark" : "square.grid.2x2") {
                    closeLibraryMenu();changeLibraryColumns(count,focus:libraryAnchor)
                }
            }
        }
        let group=store.collections.first{$0.id==collectionID}
        var items:[LibraryMenuItem]=[
            .init(id:"library-receive-work",title:"Receive work",icon:"gift") { closeLibraryMenu();workReceive=true },
            .init(id:"library-menu-new-collection",title:"New collection",icon:"folder.badge.plus") {
                closeLibraryMenu();collectionEditID=nil;collectionName="";collectionNameOpen=true
            }
        ]
        let pendingJobs=store.deferredStickerJobs()
        if !pendingJobs.isEmpty {
            let failed=pendingJobs.filter(\.failed)
            if !failed.isEmpty {
                items.append(.init(id:"library-retry-dynamic",title:studioText("重试未完成动贴 · \(failed.count)","Retry dynamic stickers · \(failed.count)"),icon:"arrow.clockwise") {
                    closeLibraryMenu()
                    perform {for job in failed {try store.retryDeferredMotion(job)}}
                })
            }
            items.append(.init(id:"library-keep-dynamic-still",title:studioText("未完成动贴保留静态 · \(pendingJobs.count)","Keep unfinished stickers still · \(pendingJobs.count)"),icon:"photo") {
                closeLibraryMenu()
                perform {for job in pendingJobs {try store.keepDeferredMotionStill(job)}}
            })
        }
        if let group {
            items += [
                .init(id:"library-send-collection",title:"Send collection",icon:"gift") {
                    closeLibraryMenu()
                    let keys=store.notebook.stickers.values.filter{$0.collectionID==group.id}.map(\.id).sorted()
                    if !keys.isEmpty { workSend=WorkSendRequest(stickerIDs:keys) }
                },
                .init(id:"library-share-collection-images",title:"Share collection images",icon:"square.and.arrow.up") {
                    closeLibraryMenu()
                    let keys=store.notebook.stickers.values.filter{$0.collectionID==group.id}.map(\.id).sorted()
                    if !keys.isEmpty { batchStickerShare=BatchStickerShareRequest(keys:keys) }
                },
                .init(id:"library-add-collection-stickers",title:"Add stickers",icon:"plus") {
                    closeLibraryMenu();collectionAddID=group.id
                },
                .init(id:"library-rename-collection",title:"Rename collection",icon:"pencil") {
                    closeLibraryMenu();collectionEditID=group.id;collectionName=group.name;collectionNameOpen=true
                },
                .init(id:"library-delete-collection",title:"Delete collection",icon:"trash",destructive:true) {
                    closeLibraryMenu();collectionDeleteOpen=true
                }
            ]
        }
        items += [
            .init(id:"library-filter-all",title:collectionID==nil ? "All stickers" : "All in collection",
                icon:recentOnly ? "square.grid.2x2" : "checkmark") {
                closeLibraryMenu();recentOnly=false;libraryAnchor=nil
            },
            .init(id:"library-filter-recent",title:"Recently used",icon:recentOnly ? "checkmark" : "clock") {
                closeLibraryMenu();recentOnly=true;libraryAnchor=nil
            },
            .init(id:"library-sort-time",title:libraryOldestFirst ? "Newest first" : "Oldest first",
                icon:"arrow.up.arrow.down") {
                closeLibraryMenu();libraryOldestFirst.toggle();libraryAnchor=nil
            },
            .init(id:"library-select-stickers",title:selectingLibrary ? "Cancel selection" : "Select stickers",
                icon:selectingLibrary ? "xmark" : "checkmark.circle") {
                closeLibraryMenu();selectingLibrary.toggle();librarySelection.removeAll()
            },
            .init(id:"library-grid-size",title:"Grid size",icon:"square.grid.2x2") { libraryMenuGrid=true },
            .init(id:"library-settings",title:"Settings",icon:"gearshape") { closeLibraryMenu();settings=true }
        ]
        return items
    }

    /// The home menu is an app-owned transient presentation, not a native
    /// Menu coordinator left mounted behind a sticker's own UIKit menu/alert.
    /// The editor tray keeps its separate native toolbar menu.
    private var libraryMenuOverlay:some View {
        GeometryReader { geometry in
            let items=homeLibraryMenuItems
            ZStack(alignment:.topTrailing) {
                Color.black.opacity(0.001).contentShape(Rectangle())
                    .onTapGesture { closeLibraryMenu() }.accessibilityHidden(true)
                ScrollView {
                    VStack(spacing:0) {
                        ForEach(items) { item in
                            Button(action:item.action) {
                                HStack(spacing:12) {
                                    Text(MomentL10n.text(item.title)).font(.system(size:14))
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength:8)
                                    Image(systemName:item.icon).font(.system(size:15))
                                }.foregroundStyle(item.destructive ? Color.red : browseInk)
                                    .padding(.horizontal,14).frame(minHeight:44)
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .accessibilityLabel(MomentL10n.text(item.title))
                                .accessibilityIdentifier(item.id)
                            if item.id != items.last?.id { Divider().padding(.leading,14) }
                        }
                    }
                }.scrollIndicators(.hidden)
                    .frame(width:min(268,max(1,geometry.size.width-36)),
                        height:max(1,min(CGFloat(items.count)*45,geometry.size.height-68)))
                    .background(.regularMaterial,in:RoundedRectangle(cornerRadius:16))
                    .overlay { RoundedRectangle(cornerRadius:16).strokeBorder(browseInk.opacity(0.07),lineWidth:1).allowsHitTesting(false) }
                    .shadow(color:.black.opacity(0.12),radius:16,x:0,y:6)
                    .padding(.top,48).padding(.trailing,18)
                    .accessibilityAction(.escape) { closeLibraryMenu() }
            }
        }
    }

    private var libraryHome: some View {
        AnyView(collection { sticker in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.20)) { detail = sticker }
        })

    }

    private var navigation: AnyView {
        let bar = MomentGlassSelectionGroup(nativeGlass:false) { namespace in
            HStack(spacing: 8) {
            navigationItem(.time,namespace:namespace)
            Button { beginGlobalCapture() } label: {
                MomentIcon("plus", size: 24)
                    .foregroundStyle(spaceDockInk)
                    .frame(width: 54, height: 54)
                    .background {
                        Circle().fill(Color.white.opacity(reduceTransparency ? 0.85:0.24))
                    }
                    .overlay {Circle().strokeBorder(MomentGlassChrome.edge(darkSurface:dockDarkSurface),lineWidth:0.65)}
            }
            .buttonStyle(GlassDockPressStyle(reduced:reduceMotion))
            .accessibilityLabel(studioText("创作","Create"))
            .accessibilityIdentifier("write-today")
            navigationItem(.library,namespace:namespace)
            }
        }
        .padding(.horizontal,8)
        .padding(.vertical,6)
        .background {
            // One shared light material; the + and selection sit inside it.
            // Never stack dark/opaque button plates over the glass dock.
            if !reduceTransparency {Capsule().fill(.ultraThinMaterial).environment(\.colorScheme,.light)}
            Capsule().fill(MomentGlassChrome.surface(darkSurface:dockDarkSurface,reduced:reduceTransparency))
        }
        .overlay {Capsule().strokeBorder(MomentGlassChrome.edge(darkSurface:dockDarkSurface),lineWidth:0.7).allowsHitTesting(false)}
        .shadow(color:.black.opacity(reduceTransparency ? 0:0.045),radius:8,x:0,y:3)
        .padding(.horizontal,28)
        .environment(\.colorScheme,.light)
        .animation(reduceMotion ? nil:.spring(response:0.34,dampingFraction:0.86),value:tab)
        return AnyView(bar)
    }

    // A bottom-bar appearance alone can pass before the startup calendar
    // renders. Emit the simulator marker only from an actual active day cell.
    private func markStartupCalendarMounted() {
        #if targetEnvironment(simulator)
        guard ProcessInfo.processInfo.environment["MOMENTS_RELEASE_SMOKE"] == "1" else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Moments-release-ready")
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try Data("home-mounted".utf8).write(to: url, options: .atomic)
        } catch {
            print("Release launch readiness marker failed: \(error)")
        }
        #endif
    }

    private func navigationItem(_ item: Tab,namespace:Namespace.ID) -> AnyView {
        AnyView(Button {
            closeLibraryMenu()
            if tab == .time && item != .time { calendarScrollMemory.remember() }
            librarySearchFocused = false
            withAnimation(JournalMotion.local(reduced: reduceMotion)) { tab = item }
        } label: {
            MomentIcon(item.icon, selected: tab == item, size: 26)
                .foregroundStyle(MomentGlassChrome.foreground(selected:tab==item,darkSurface:dockDarkSurface))
                .animation(nil,value:tab==item)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background {
                    if tab == item {
                        MomentGlassSelectionIndicator(tint:spacePalette?.accent.color ?? spaceDockInk,
                            namespace:namespace,nativeGlass:false,darkSurface:dockDarkSurface)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(GlassDockPressStyle(reduced:reduceMotion))
        .accessibilityLabel(MomentL10n.text(item.rawValue))
        .accessibilityAddTraits(tab == item ? .isSelected : [])
        .accessibilityIdentifier("tab-\(item.rawValue)")
        )
    }

    private func heading<Accessory: View>(_ name: String, @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack {
            Text(name).font(.system(size: 29, weight: .semibold)).foregroundStyle(browseInk)
            Spacer()
            accessory()
        }
        .padding(.horizontal, 22).padding(.top, 6).padding(.bottom, 10)
    }

    private var time: AnyView {
        AnyView(GeometryReader { viewport in
            calendar(target: false, viewportHeight: viewport.size.height)
        })
    }

    private var orderedDays: [String] { store.visibleDays }

    private func browseDate(_ day: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(store.pageLabel(day))
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(browseInk)
            if let date = PersonalDay.date(day) {
                Text(date.formatted(.dateTime.weekday(.abbreviated).locale(MomentL10n.locale)))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(browseInk.opacity(0.6))
            } else if PageRef.isCustom(day) {
                Text(store.bookName(store.bookRef(day)))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(browseInk.opacity(0.6))
                    .lineLimit(1)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func calendar(target: Bool, viewportHeight: CGFloat = 0) -> AnyView {
        let displayedMonth = target ? targetMonth : month
        return AnyView(VStack(spacing: 0) {
            ScrollView {
                VStack(spacing:12) {
                    if target {
                        StartupDeferredView { AnyView(browseMonthHeader(displayedMonth,target:true)) }
                        StartupDeferredView { calendarGrid(displayedMonth,target:true) }
                    } else {
                        StartupDeferredView { homeFirstScreen(viewportHeight: viewportHeight) }
                    }
                    if target {
                        Button("Today") {
                            targetMonth = .now
                            capture.selectDate(PersonalDay.today)
                        }.buttonStyle(.plain)
                            .font(.callout.weight(.medium))
                            .frame(minHeight:44)
                            .frame(maxWidth:.infinity,alignment:.trailing)
                    }
                    StartupDeferredView { AnyView(notebookBanners(target:target)) }
                }
                .padding(.horizontal,14).padding(.vertical,10)
                .background {
                    if target {
                        CaptureScrollProbe(tracksLayout:true) { scroll in targetListScroll.connect(scroll) }
                    } else {
                        CaptureScrollProbe(tracksLayout: true) { scroll in
                            guard capture.route == .home, activeBook == nil, tab == .time else { return }
                            calendarScrollMemory.connect(scroll)
                            homeScrollMotion.connect(scroll,controlled:homeMotionEnabled)
                        }
                    }
                }
            }
            .contentMargins(.bottom,target ? 0:82,for:.scrollContent)
            .modifier(HomeScrollEdgeFade(enabled: !target && !reduceTransparency))
            .accessibilityIdentifier(target ? "capture-target-scroll" : "calendar-browse-scroll")
            .background {
                if target { Color.clear.personalRegion(.targetsViewport) }
                else {
                    GeometryReader { geometry in
                        Color.clear.preference(key:DailyRibbonHostViewport.self,value:geometry.frame(in:.global))
                            .personalRegion(.dailyRibbonHostViewport)
                    }.allowsHitTesting(false)
                }
            }
            .onPreferenceChange(DailyRibbonHostViewport.self) { frame in
                if !target {dailyRibbonHostViewport=frame}
            }
            .onDisappear {
                if target { targetListScroll.stopHeldPan() }
                else {
                    homeScrollMotion.stop()
                    monthTransitionID=UUID();monthSettling=false;outgoingMonth=nil;monthPresentationRows=nil;monthDrag=CalendarSwipeState()
                }
            }
            .onAppear {
                if !target {
                    calendarScrollMemory.resume()

                }
            }
            .onChange(of: month) { _, _ in
                if !target { calendarScrollMemory.forget() }
            }
        }
        .background { if target { ivory.ignoresSafeArea() } }
        )
    }

    /// Keep the native pan attached to the *unmoving* calendar-grid
    /// container, exactly as in the last passing implementation. The
    /// adjacent month is presentation only; it cannot own the recognizer.
    private var calendarMonthPager:AnyView {
        AnyView(VStack(spacing:4) {
            if !immersiveCalendarOpen { StartupDeferredView { AnyView(homeCalendarIdentity) } }
            StartupDeferredView { AnyView(browseMonthHeader(month)) }
                .contentTransition(.opacity)
            StartupDeferredView { calendarGrid(month,target:false,reveal:monthSettling ? .immediate:.reveal) }
                .offset(x:reduceMotion ? 0:monthDrag.offset)
                .overlay {
                    GeometryReader { geo in
                        if !reduceMotion {
                            if let outgoingMonth,monthSettling {
                                calendarGrid(outgoingMonth,target:false,reveal:.immediate)
                                    .frame(width:geo.size.width,height:geo.size.height,alignment:.top)
                                    .offset(x:monthDrag.offset-CGFloat(outgoingDirection)*geo.size.width)
                                    .allowsHitTesting(false).accessibilityHidden(true)
                            } else if monthDrag.isDragging && abs(monthDrag.offset)>0.5 {
                                let direction=monthDrag.offset<0 ? 1:-1
                                if let adjacent=adjacentCalendarPeriod(direction) {
                                    calendarGrid(adjacent,target:false,reveal:.immediate)
                                        .frame(width:geo.size.width,height:geo.size.height,alignment:.top)
                                        .offset(x:monthDrag.offset+CGFloat(direction)*geo.size.width)
                                        .allowsHitTesting(false).accessibilityHidden(true)
                                }
                            }
                        }
                    }.allowsHitTesting(false)
                }
                .frame(height: homeCalendarGridHeight(rows: monthPresentationRows ?? homeCalendarRows(month)), alignment: .top)
                .clipped()
                .background {
                    GeometryReader { geo in
                        Color.clear.onAppear { monthPanelWidth=geo.size.width }
                            .onChange(of:geo.size.width) { _,value in monthPanelWidth=value }
                    }
                }
                .background {
                    CalendarHorizontalPan(
                        enabled:capture.route == .home && activeBook==nil && tab == .time,
                        changed:{ delta in
                            var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
                            withTransaction(transaction) {
                                if monthSettling {
                                    monthTransitionID=UUID();monthSettling=false;outgoingMonth=nil;monthPresentationRows=nil
                                }
                                monthDrag=CalendarSwipeState(translation:delta,width:monthPanelWidth)
                            }
                        },
                        ended:{ delta,velocity in
                            settleMonth(JournalMotion.monthDirection(delta,velocity:velocity,width:monthPanelWidth))
                        })
                }
        }
        )
    }

    private var homeCalendarCellHeight: CGFloat {
        HomeVisualGeometry.calendarCellHeight(width:monthPanelWidth + 28)
    }

    private func homeFirstScreen(viewportHeight: CGFloat) -> AnyView {
        let gap = min(18,max(8,viewportHeight * 0.016))
        return AnyView(VStack(spacing: gap) {
            StartupDeferredView { calendarMonthPager }
                .modifier(HomeForegroundDepth(enabled:homeMotionEnabled && capture.held == nil,viewport:dailyRibbonHostViewport,isCalendar:true))
            StartupDeferredView { AnyView(dailyBanner) }
                .modifier(HomeForegroundDepth(enabled:homeMotionEnabled && capture.held == nil,viewport:dailyRibbonHostViewport,isCalendar:false))
        }.padding(.bottom,4)
            .frame(minHeight:HomeVisualGeometry.firstScreenMinimumHeight(viewportHeight),alignment:.top))
    }

    private func homeCalendarGridHeight(rows: Int) -> CGFloat {
        // Match the live grid's row height, including small-screen adaptation.
        HomeVisualGeometry.calendarGridHeight(rows:rows,width:monthPanelWidth+28,joined:homeAppearance.dayShape == .square)
    }

    private func adjacentCalendarPeriod(_ step:Int) -> Date? {
        PersonalDay.calendar.date(byAdding:weekView ? .day : .month,value:weekView ? 7*step : step,to:month)
    }

    private func homeCalendarRows(_ date:Date) -> Int {
        weekView ? 1 : calendarCells(for:date).count/7
    }

    private func displayedCalendarDay(_ day:String) -> Bool {
        guard let date=PersonalDay.date(day) else { return false }
        let calendar=PersonalDay.calendar
        if !weekView {return calendar.isDate(date,equalTo:month,toGranularity:.month)}
        return HomeVisualGeometry.week(containing:month,calendar:calendar).compactMap { $0 }
            .contains { calendar.isDate($0,inSameDayAs:date) }
    }

    private func settleMonth(_ direction:Int) {
        guard direction != 0,
              let next=adjacentCalendarPeriod(direction)
        else {
            withAnimation(JournalMotion.route(reduced:reduceMotion)) { monthDrag=CalendarSwipeState() }
            return
        }
        let token=UUID();monthTransitionID=token
        let previous=month
        let width=max(1,monthPanelWidth)
        var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
        withTransaction(transaction) {
            // The logical date commits synchronously with release, before
            // the cosmetic animation, so fast consecutive swipes and AX
            // reads cannot see a stale month.
            monthPresentationRows = reduceMotion ? nil : homeCalendarRows(previous)
            month=next
            outgoingMonth=reduceMotion ? nil:previous
            outgoingDirection=direction
            monthSettling = !reduceMotion
            monthDrag=reduceMotion ? CalendarSwipeState() :
                CalendarSwipeState(translation:CGSize(width:monthDrag.offset+CGFloat(direction)*width,height:0),width:width)
        }
        guard !reduceMotion else { return }
        Task { @MainActor in
            await Task.yield()
            guard monthTransitionID==token,monthSettling,capture.route == .home else { return }
            withAnimation(.timingCurve(0.2, 0.76, 0.22, 1, duration: 0.4),completionCriteria:.logicallyComplete) {
                monthPresentationRows=homeCalendarRows(next)
                monthDrag=CalendarSwipeState()
            } completion: {
                guard monthTransitionID==token else { return }
                monthSettling=false;outgoingMonth=nil;monthPresentationRows=nil
            }
        }
    }

    private var homeCalendarIdentity:some View {
        HStack(spacing:8) {
            MomentIcon("brand",size:29).accessibilityHidden(true)
            Text(verbatim:"Moments").font(.system(.title2,design:.serif).weight(.medium))
                .lineLimit(1).minimumScaleFactor(0.75).accessibilityAddTraits(.isHeader)
            Spacer(minLength:4)
            journalBrowseActions
        }.foregroundStyle(homeInk).padding(.horizontal,6)
    }

    private func browseMonthHeader(_ date: Date,target:Bool=false) -> some View {
        HStack(spacing: 2) {
            Button {
                guard !target else { return }
                jumpDate = date
                jumpWeekView=weekView
                monthJump = true
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    if target {
                        Text(date.formatted(.dateTime.month(.wide).locale(MomentL10n.locale)))
                            .font(.system(size: 30, weight: .semibold)).tracking(-0.8)
                    } else {
                        Text(String(format:"%02d",PersonalDay.calendar.component(.month, from:date)))
                            .font(.custom("CourierNewPSMT",fixedSize:min(50,max(39,monthPanelWidth * 0.12))))
                            .tracking(-2.4)
                    }
                    Text(date.formatted(.dateTime.year().locale(MomentL10n.locale)))
                        .font(target ? .system(size: 17, weight: .medium) : .system(size: 14, design: .monospaced))
                        .foregroundStyle((target ? browseInk : homeInk).opacity(0.82))
                    if !target {
                        Image(systemName:"chevron.down").font(.system(size:10,weight:.medium))
                            .accessibilityHidden(true)
                    }
                }
                .foregroundStyle(target ? browseInk : homeInk)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Go to month")
            .accessibilityValue(date.formatted(.dateTime.month(.wide).year().locale(MomentL10n.locale)))
            .accessibilityAction(named:Text("Previous month")) { shiftMonth(-1,target:target) }
            .accessibilityAction(named:Text("Next month")) { shiftMonth(1,target:target) }
            Spacer(minLength:0)
            if target {
                targetIcon(.month(-1),icon:"chevron.left",label:"Previous month")
                targetIcon(.month(1),icon:"chevron.right",label:"Next month")
            } else {
                Button {
                    monthTransitionID=UUID();monthSettling=false;outgoingMonth=nil;monthPresentationRows=nil
                    monthDrag=CalendarSwipeState();month = .now;dailyRibbonAnchor=store.dailyRibbonRecords(PersonalDay.today).first?.id;dailyRibbonTailDay=nil;dailyDay=PersonalDay.today
                } label:{
                    Text(MomentL10n.text("Today")).font(.caption.weight(.medium))
                        .frame(minWidth:44,minHeight:44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .foregroundStyle(homeInk.opacity(0.75))
                if !weekView {
                    Button {beginMonthCreation(date)} label:{
                        Image(systemName:"calendar.badge.plus").font(.system(size:18,weight:.medium))
                            .frame(width:44,height:44).contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(homeInk)
                        .accessibilityLabel(studioText("导出月历","Create monthly calendar"))
                        .accessibilityIdentifier("creation-month-export")
                }
            }
        }
        .padding(.horizontal, 6)
    }

    private func calendarGrid(_ date: Date, target: Bool,reveal:JournalRevealPhase = .immediate, preview: HomeAppearance? = nil, previewPalette:SpacePalette?=nil) -> AnyView {
        let appearance = preview ?? homeAppearance
        let palette=previewPalette ?? spacePalette
        let ink = target ? browseInk : (palette?.foreground(for:appearance) ?? appearance.ink)
        let joined = !target && appearance.dayShape == .square
        let columnGap: CGFloat = joined ? 0 : 3
        let rowGap: CGFloat = joined ? 0 : (target ? 5 : 3)
        let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: columnGap), count: 7)
        return AnyView(VStack(spacing: 5) {
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(Array(["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"].enumerated()), id: \.offset) { _, label in
                    Text(MomentL10n.text(label)).font(.caption2).foregroundStyle(target ? Color.secondary : ink.opacity(0.68)).frame(height: 22)
                }
            }
                // A month is at most 42 cells. Mount the complete calendar
                // rather than recycling positional lazy-grid accessibility nodes.
                let cells = !target && preview == nil && weekView ? HomeVisualGeometry.week(containing:date,calendar:PersonalDay.calendar) : calendarCells(for: date, target: target)
                VStack(spacing: rowGap) {
                    ForEach(0..<(cells.count / 7), id: \.self) { week in
                        HStack(spacing: columnGap) {
                            ForEach(0..<7, id: \.self) { column in
                                let index = week * 7 + column
                                if cells.indices.contains(index), let value = cells[index] {
                                    let key = PersonalDay.key(value)
                                    StartupDeferredView {
                                        AnyView(dayCell(key,target:target,reveal:target || preview != nil ? .immediate:reveal,order:week*2+column/3,preview:preview,previewPalette:previewPalette))
                                    }.id(key).frame(maxWidth: .infinity).onAppear {
                                        if preview == nil && !target && date == month && !monthSettling { markStartupCalendarMounted() }
                                    }
                                } else {
                                    Color.clear.frame(maxWidth:.infinity).frame(height:target ? 63:(preview != nil ? 36:homeCalendarCellHeight))
                                        .accessibilityHidden(true)
                                }
                            }
                        }
                    }
                }

        }
        .padding(8)
        .background((target ? Color.white:(palette?.control.color ?? .white))
            .opacity(target || reduceTransparency ? 1 : (immersiveCalendarOpen && preview == nil ? 0.14 : appearance.panelOpacity)),
            in: RoundedRectangle(cornerRadius:target ? 22:28,style:.continuous))
        .overlay {
            if !target && appearance.panelOpacity>0 && !reduceTransparency {
                RoundedRectangle(cornerRadius:28,style:.continuous)
                    .strokeBorder(Color.white.opacity(0.32),lineWidth:0.6).allowsHitTesting(false)
            }
        }
        )
    }

    private func stepHomeRibbon(_ amount: Int) {
        guard amount == -1 || amount == 1,
              !dailyExpanded, capture.route == .home, tab == .time, activeBook == nil,
              let key=store.nearestDailyDate(dailyDay,direction:amount),
              let next=PersonalDay.date(key)
        else { return }
        var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
        withTransaction(transaction) {
            dailyRibbonTailDay = nil
            dailyRibbonAnchor = store.dailyRibbonRecords(key).first?.id
            dailyDay = key
            dailySelection.removeAll()
            if !displayedCalendarDay(key) || weekView {
                month = next
            }
        }
    }

    private var dailyBanner: some View {
        let records = store.dailyRibbonRecords(dailyDay)
        return VStack(spacing:0) {
            DailyHomeRibbon(day: dailyDay, store: store, records: records, enterAtEnd: dailyRibbonTailDay == dailyDay,
            showTime: false, showPlace: false, ink: homeInk,
            openCollection: { dailyRibbonFocusID=nil;openDailyCollection() },
            add: { beginDailyCapture(dailyDay) }, stepDay: stepHomeRibbon,
            focusRecord: { id in
                dailyRibbonAnchor=id;dailyRibbonFocusID=id;openDailyCollection()
            },
            rememberedPosition: Binding(get:{dailyRibbonAnchor},set:{ id in
                // Ignore disappearing scroll-view reports and old-day IDs.
                guard !dailyExpanded,let id,store.dailyRecords(dailyDay).contains(where:{$0.id==id}) else{return}
                dailyRibbonAnchor=id
            }), openJournal: { open(dailyDay) },touchGate:dailyRibbonTouches,
            playbackAllowed:!settings && !dailyExpanded && capture.route == .home && tab == .time && activeBook == nil && detail == nil && newPageImport == nil && dailyDraft == nil && !workReceive,
            hostViewport:dailyRibbonHostViewport,
            environmentMotionEnabled: homeMotionEnabled)
            .transition(.identity)
            .padding(.horizontal,4)
            .matchedGeometryEffect(id:"daily-panel",in:dailyMotion,isSource:!dailyExpanded)
            if let date=PersonalDay.date(dailyDay) {
                Button {
                    guard !dailyRibbonTouches.blocked else { return }
                    if records.isEmpty { beginDailyCapture(dailyDay) }
                    else { dailyRibbonFocusID=dailyRibbonAnchor;openDailyCollection() }
                } label: {
                    HStack(spacing:7) {
                        Text(String(format:"%02d.%02d",PersonalDay.calendar.component(.month,from:date),
                                    PersonalDay.calendar.component(.day,from:date)))
                            .font(.system(.caption,design:.monospaced))
                        Text(date.formatted(.dateTime.weekday(.abbreviated).locale(MomentL10n.locale)))
                            .font(.caption.weight(.medium))
                        Image(systemName:"chevron.right").font(.system(size:9,weight:.medium))
                    }.foregroundStyle(homeInk).padding(.horizontal,12)
                        .frame(minHeight:44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("daily-ribbon-date")
            }
        }
    }

    private func openDailyCollection() {
        calendarScrollMemory.remember()
        dailySelection.removeAll()
        withAnimation(JournalMotion.route(reduced: reduceMotion)) { dailyExpanded = true }
    }

    private var dailyCollectionView: some View {
        DailyCollectionBrowser(store: store, day: $dailyDay, selected: $dailySelection,
            showTime: $dailyCollectionTime, showPlace: $dailyCollectionPlace, smart: $dailySmart, landingIDs:dailyLandingIDs, landingHandoff:dailyLandingHandoff, ink:dockDarkSurface ? .white:browseInk,
            paper:(dockDarkSurface ? MomentGlassChrome.deep:ivory).opacity(reduceTransparency ? 1:0.74),
            close: {
                dailySelection.removeAll()
                dailyRibbonFocusID=nil
                let visible=store.dailyRibbonRecords(dailyDay)
                if !visible.contains(where:{$0.id==dailyRibbonAnchor}) {
                    dailyRibbonAnchor=visible.first?.id;dailyRibbonTailDay=nil
                }
                if !displayedCalendarDay(dailyDay),let date=PersonalDay.date(dailyDay) {month=date}
                withAnimation(JournalMotion.route(reduced: reduceMotion)) { dailyExpanded = false }
            },
            add: { beginDailyStickerCapture(dailyDay) },
            generate: { beginDailyWork() },
            generateInBook:{beginDailyWork()},
            remove: { dailyRemoveConfirm = true },
            representative: { id in perform {try store.setDailyRepresentative(id,day:dailyDay)} },
            share:{ keys in if !keys.isEmpty {batchStickerShare=BatchStickerShareRequest(keys:keys)} },
            outline:{keys,ids in batchOutlineRequest=BatchStickerOutlineRequest(assets:Set(keys),dailyIDs:ids)},
            open: { record in
                if let sticker=store.dailySticker(record.asset) {detail=sticker}
            },focusID:dailyRibbonFocusID,openJournal:{open(dailyDay)})
            .matchedGeometryEffect(id:"daily-panel",in:dailyMotion,isSource:dailyExpanded)
            .confirmationDialog(MomentL10n.text("This journal already has content"), isPresented: $dailyAppendConfirm) {
                Button(MomentL10n.text("Append stickers")) { generateDailyJournal(append:true) }
                if !store.books.isEmpty {
                    Button(MomentL10n.text("New page in a notebook")) {dailyBookPicker=true}
                }
                Button(MomentL10n.text("Cancel"),role:.cancel){}
            }
            .sheet(isPresented:$dailyBookPicker,onDismiss:{
                if let bookID=dailyDestinationAfterDismiss {
                    dailyDestinationAfterDismiss=nil
                    generateDailyJournal(append:false,bookID:bookID)
                }
            }) {
                NavigationStack {
                    List {
                        Button {
                            dailyDestinationAfterDismiss=JournalBook.diaryID
                            dailyBookPicker=false
                        } label: {
                            HStack { Text(MomentL10n.text("Diary")); Spacer(); Image(systemName:"chevron.right").font(.caption) }
                                .foregroundStyle(browseInk)
                        }.accessibilityIdentifier("daily-destination-diary")
                        ForEach(store.books) {book in
                        Button {
                            dailyDestinationAfterDismiss=book.id
                            dailyBookPicker=false
                        } label:{
                            HStack {
                                Text(book.name)
                                Spacer()
                                Image(systemName:"chevron.right").font(.caption)
                            }.foregroundStyle(browseInk)
                        }.accessibilityIdentifier("daily-destination-"+book.id.uuidString)
                        }
                    }
                    .navigationTitle(MomentL10n.text("Choose notebook"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement:.cancellationAction) {
                            Button(MomentL10n.text("Cancel")) {dailyBookPicker=false}
                        }
                    }
                }.presentationDetents([.medium,.large])
            }
            .confirmationDialog(MomentL10n.text("The stickers need more space"),isPresented:$dailyOverflowConfirm) {
                Button(MomentL10n.text("OK"),role:.cancel) {}
            } message:{Text(MomentL10n.text("Select fewer stickers and create another page."))}
            .confirmationDialog(MomentL10n.text("Remove selected daily records?"), isPresented: $dailyRemoveConfirm) {
                Button(MomentL10n.text("Remove"), role: .destructive) {
                    perform { try store.removeDailyRecords(dailySelection); dailySelection.removeAll() }
                }
                Button(MomentL10n.text("Cancel"), role: .cancel) {}
            }
    }

    private func generateDailyJournal(append:Bool,freePage:Bool=false,bookID:UUID?=nil) {
        do {
            store.endHistory()
            let destination=try store.createDailyJournal(dailyDay,ids:dailySelection,
                appendExisting:append,freePage:freePage,bookID:bookID)
            dailySelection.removeAll()
            dailyOverflowBook=nil
            if bookID != nil {dailyExpanded=false}
            open(destination,edit:true)
        } catch DailyJournalGenerationError.overflow {
            dailyOverflowAppend=append;dailyOverflowBook=bookID;dailyOverflowConfirm=true
        } catch {show(error.localizedDescription)}
    }

    private func requestNewNotebook() {
        newBookName = ""
        newBookFinish = store.notebook.defaultFinish ?? .fine
        newBookRatio = .newNotebook
        bookCreation = true
    }

    private func notebookBanners(target:Bool=false) -> some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Notebooks").font(MomentSpaceTypography.section)
                    .foregroundStyle(target ? browseInk : homeShelfInk)
                Spacer()
                if !target {
                Button(action: requestNewNotebook) {
                    MomentIcon("plus", size: 20)
                        .foregroundStyle(homeShelfInk)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("New notebook")
                .accessibilityIdentifier("notebook-create")
                }
            }.padding(.horizontal, 6)
            if target {
                ForEach([NotebookRef.diary] + store.books.map { .custom($0.id) }) { ref in
                    StartupDeferredView { AnyView(notebookBanner(ref,target:true)) }
                }
            } else {
                // Keep drop-target regions and hover routing in the existing
                // banner; the browse surface uses the approved two-column cover.
                LazyVGrid(columns:[GridItem(.flexible(),spacing:20),GridItem(.flexible(),spacing:20)],spacing:24) {
                    ForEach([NotebookRef.diary] + store.books.map { .custom($0.id) }) {ref in
                        StartupDeferredView { AnyView(notebookCoverTile(ref)) }
                    }
                }.padding(.horizontal,6)
            }
            if !target {
            Button(action: requestNewNotebook) {
                VStack(spacing: 5) {
                    MomentIcon("plus", size: 23)
                    Text("New notebook").font(.system(size: 13, weight: .medium))
                }.foregroundStyle(browseInk.opacity(0.76))
                    .frame(maxWidth: .infinity, minHeight: 64).contentShape(Rectangle())
            }.buttonStyle(.plain).contentShape(Rectangle()).accessibilityIdentifier("notebook-create-footer")
                .padding(.bottom,32)
            }
        }
    }

    private func notebookCoverTile(_ ref:NotebookRef)->some View {
        let keys=store.pageKeys(ref)
        return Button {
            guard coverAppearanceRef == nil else { return }
            enterBook(ref,source:homeNotebookFrames.values[ref.id])
        } label:{
            VStack(alignment:.leading,spacing:12) {
                notebookCoverArt(ref,orderedKeys:keys)
                    .modifier(HomeShelfPerspective(enabled:homeMotionEnabled && capture.held == nil,viewport:dailyRibbonHostViewport))
                    .background {
                        GeometryReader { g in
                            Color.clear.preference(key:HomeNotebookCoverFrames.self,value:[ref.id:g.frame(in:.named("personalCapture"))])
                        }
                    }
                    .opacity(homeNotebookFlight?.origin.ref == ref ? 0 : 1)
                NotebookShelfCaption(name:store.bookName(ref),count:keys.count,ink:homeShelfInk)
            }.foregroundStyle(browseInk).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.49, maximumDistance: 8).onEnded { _ in
                guard activeBook == nil, capture.held == nil, homeNotebookFlight == nil, coverAppearanceRef == nil else { return }
                coverAppearanceRef = ref
            })
            .accessibilityAction(named: Text(studioText("更换封面", "Change cover"))) {
                guard activeBook == nil, capture.held == nil else { return }
                coverAppearanceRef = ref
            }
            .accessibilityIdentifier("notebook-"+ref.id)
            .accessibilityLabel(MomentL10n.format("%@, %lld pages",store.bookName(ref),Int64(keys.count)))
    }

    private func notebookCoverArt(_ ref:NotebookRef,forceAutomatic:Bool=false,orderedKeys:[String]?=nil)->some View {
        if !forceAutomatic,let appearance = store.notebook.notebookCoverAppearances?[ref.id], appearance.source != .automatic {
            return AnyView(NotebookMaterialCover(appearance: appearance, name: store.bookName(ref), store: store))
        }
        let keys=orderedKeys ?? store.pageKeys(ref)
        let art=notebookArt(ref == .diary ? keys:Array(keys.reversed()))
        let note=art.isEmpty ? keys.lazy.map{store.displayPage($0).allText}.first{!$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}:nil
        return AnyView(NotebookEditorialCover(identity:ref.id,items:art,note:note,store:store))
    }

    private func notebookBanner(_ ref: NotebookRef,target:Bool=false) -> some View {
        let keys = store.pageKeys(ref)
        let previewKeys = ref == .diary ? keys : Array(keys.reversed())
        let art = notebookArt(previewKeys)
        let note = art.isEmpty ? previewKeys.lazy.map { store.displayPage($0).allText }.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } : nil
        let region:PersonalRegion? = target ? (ref == .diary ? .targetAction(.diary) : {
            if case .custom(let id)=ref { return .notebookTarget(id) };return nil
        }()) : nil
        let hovered=target && (ref == .diary ? capture.hoveredAction == .diary : {
            if case .custom(let id)=ref { return capture.hoveredBook==id };return false
        }())
        return Button {
            if target {
                if case .custom(let id)=ref {
                    capture.setExpandedTargetBook(id);targetBrowseBook=ref;capture.invalidateLayout()
                } else { capture.activateTarget(.diary) }
            } else { enterBook(ref) }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.bookName(ref)).font(.system(size: 17, weight: .semibold)).lineLimit(2)
                    Text(MomentL10n.format(keys.count == 1 ? "%lld page" : "%lld pages", Int64(keys.count)))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(browseInk.opacity(0.58))
                }.foregroundStyle(browseInk).frame(maxWidth: .infinity, alignment: .leading)
                if !art.isEmpty {
                    JournalStickerStrip(items: art, store: store, contactShadow: true).frame(width: 150, height: 72)
                } else if let note {
                    Text(note).font(.system(size: 12)).foregroundStyle(browseInk.opacity(0.7))
                        .lineLimit(3).frame(width: 135, alignment: .leading)
                }
            }.padding(.horizontal, 14).padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
                .background(hovered ? theme.tint.opacity(0.65) : calendarBanner,in:RoundedRectangle(cornerRadius:20))
                .overlay(alignment:.bottom) { if hovered { HoverProgress(tint:theme.ink,duration:PersonalCapture.hoverDuration,reduceMotion:reduceMotion).id(ref.id) } }
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityIdentifier("notebook-" + ref.id)
            .accessibilityLabel(MomentL10n.format("%@, %lld pages", store.bookName(ref), Int64(keys.count)))
            .modifier(ConditionalRegion(region:region))
    }

    private final class NotebookArtPlanCache {
        var revision:UInt64?
        var values:[[String]:[PersonalLayer]]=[:]
    }
    @State private var notebookArtPlans=NotebookArtPlanCache()

    private func notebookArt(_ keys: [String]) -> [PersonalLayer] {
        let revision=store.contentRevision
        if notebookArtPlans.revision != revision {
            notebookArtPlans.values.removeAll();notebookArtPlans.revision=revision
        }
        if let cached=notebookArtPlans.values[keys] {return cached}
        let result=prepareNotebookArt(keys)
        if notebookArtPlans.values.count>=24 {notebookArtPlans.values.removeAll()}
        notebookArtPlans.values[keys]=result
        return result
    }

    private func prepareNotebookArt(_ keys: [String]) -> [PersonalLayer] {
        var result: [PersonalLayer] = [], seen = Set<String>()
        // Traverse until enough distinct actual sticker instances are found.
        for key in keys {
            for item in store.displayPage(key).layers where seen.insert(item.sticker).inserted {
                result.append(item)
                if result.count == 4 { return result }
            }
        }
        if result.isEmpty {
            for key in keys {
                if let photo = store.displayPage(key).items.first(where: \.isPhoto), seen.insert(photo.sticker).inserted {
                    result.append(photo)
                    if result.count == 3 { break }
                }
            }
        }
        return result
    }

    private func targetIcon(_ action:CaptureTargetAction,icon:String,label:String)->some View {
        Button { capture.activateTarget(action) } label: {
            MomentIcon(icon,size:20).frame(width:44,height:44)
                .background(capture.hoveredAction==action ? theme.tint.opacity(0.55):Color.clear,in:Circle())
                .overlay(alignment:.bottom) {
                    if capture.hoveredAction==action {
                        HoverProgress(tint:theme.ink,duration:PersonalCapture.hoverDuration,reduceMotion:reduceMotion).id(action)
                    }
                }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(MomentL10n.text(label))
            .personalRegion(.targetAction(action))
    }

    private var targetNavigation:some View {
        HStack(spacing:8) {
            targetIcon(.journal,icon:"calendar",label:"Journal").frame(maxWidth:.infinity)
                .personalRegion(.targetAction(.journal))
            Button { capture.cancel() } label: {
                MomentIcon("xmark",size:21).frame(width:54,height:54).background(browseTile,in:Circle())
            }.buttonStyle(.plain).accessibilityLabel("Cancel placement")
            targetIcon(.library,icon:"square.grid.2x2",label:"Stickers").frame(maxWidth:.infinity)
                .personalRegion(.targetAction(.library))
        }.foregroundStyle(browseInk).padding(.horizontal,24).padding(.vertical,6)
            .background(ivory.ignoresSafeArea(edges:.bottom))
    }

    private var heldDestination:some View {
        VStack(spacing:10) {
            HStack(spacing:6) {
                if targetBrowseBook != nil { targetIcon(.back,icon:"chevron.left",label:"Back to journal") }
                Text(targetBrowseBook.map{store.bookName($0)} ?? MomentL10n.text(targetTab.rawValue))
                    .font(.system(size:targetBrowseBook==nil ? 29:20,weight:.semibold)).lineLimit(1)
                Spacer()
                if let source=capture.source {
                    Button { capture.activateTarget(.source) } label: {
                        Image(uiImage:source.thumbnail).resizable().scaledToFill().frame(width:28,height:32)
                            .clipShape(RoundedRectangle(cornerRadius:3)).padding(3).background(.white)
                            .frame(width:44,height:44)
                            .overlay(alignment:.bottom) {
                                if capture.hoveredAction == .source {
                                    HoverProgress(tint:theme.ink,duration:PersonalCapture.hoverDuration,reduceMotion:reduceMotion)
                                }
                            }
                    }.buttonStyle(.plain).accessibilityLabel("Return to original photo")
                        .personalRegion(.targetAction(.source))
                }
            }.foregroundStyle(browseInk).padding(.horizontal,18).padding(.top,4)
            if targetTab == .library { AnyView(heldLibrary) }
            else if let book=targetBrowseBook { AnyView(heldBookPages(book)) }
            else { AnyView(calendar(target:true)) }
        }.background(ivory.ignoresSafeArea())
    }

    private func notebookOverviewArt(_ key:String,label:String,reveal:JournalRevealPhase = .immediate)->some View {
        VStack(alignment:.leading,spacing:5) {
            JournalCoverPreview(day:key,page:store.displayPage(key),theme:theme,store:store,overview:true,revealPhase:reveal)
                .aspectRatio(340/(store.displayPage(key).paperRatio ?? .portrait).height,contentMode:.fit)
                .clipShape(RoundedRectangle(cornerRadius:8))
                .shadow(color:.black.opacity(0.05),radius:3,y:1)
            Text(label).font(.caption2).lineLimit(1).foregroundStyle(browseInk)
        }
    }

    private func heldBookPages(_ book:NotebookRef)->some View {
        let keys=store.pageKeys(book)
        let labels=store.browserLabels(keys)
        return ScrollView {
            VStack(spacing:12) {
                if keys.isEmpty {
                    Text("No pages yet").font(.callout).foregroundStyle(.secondary).padding(24)
                }
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:2),spacing:12) {
                    ForEach(keys,id:\.self) { key in
                        Button { capture.selectDate(key) } label: {
                            notebookOverviewArt(key,label:labels[key] ?? MomentL10n.text("Page"))
                                .overlay {
                                    if capture.target==key {
                                        RoundedRectangle(cornerRadius:8).strokeBorder(theme.ink.opacity(0.7),lineWidth:1.5)
                                    }
                                }
                                .overlay(alignment:.bottom) {
                                    if capture.target==key {
                                        HoverProgress(tint:theme.ink,duration:PersonalCapture.hoverDuration,reduceMotion:reduceMotion).id(key)
                                    }
                                }
                        }.buttonStyle(CalendarTapOnlyStyle())
                            .personalRegion(.dates(key))
                            .accessibilityIdentifier("capture-book-page-"+key)
                    }
                }
            }.padding(.horizontal,15).padding(.vertical,10)
                .background { CaptureScrollProbe(tracksLayout:true) { targetListScroll.connect($0) } }
        }.scrollIndicators(.hidden).personalRegion(.targetsViewport)
            .onDisappear { targetListScroll.stopHeldPan() }
    }

    private var heldLibrary:some View {
        let items=store.notebook.stickers.values.filter {
            StickerLibraryScope.matches($0.collectionID, scope:targetCollectionID)
        }.sorted{$0.created>$1.created}
        return VStack(spacing:8) {
            AnyView(collectionTabs(inTray:false,target:true))
            Text(MomentL10n.text("Release to save in stickers"))
                .font(.caption).foregroundStyle(.secondary)
            if capture.selectingPlacement {
                Button("Save to stickers") { capture.collectByTap() }.buttonStyle(.bordered)
            }
            stickerGrid(items,columns:StickerCollectionDensity.clamp(libraryColumns),inTray:false,target:true,pick:{_ in})
                .overlay {
                    if items.isEmpty {
                        VStack(spacing:10) {
                            MomentIcon("square.grid.2x2",size:32)
                            Text("Drop here").font(.callout)
                        }.foregroundStyle(browseInk.opacity(0.5)).allowsHitTesting(false)
                    }
                }
                .personalRegion(.libraryDrop).personalRegion(.targetsViewport)
                .onDisappear { targetListScroll.stopHeldPan() }
        }
    }

    private func calendarCells(for month: Date, target: Bool = false) -> [Date?] {
        let calendar = PersonalDay.calendar
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let preceding = calendar.component(.weekday, from: interval.start) - 1
        let cells: [Date?] = Array(repeating: nil, count: preceding) +
            range.map { calendar.date(byAdding: .day, value: $0 - 1, to: interval.start) }
        let rows = target ? 6 : HomeVisualGeometry.rows(leading: preceding, days: range.count)
        return cells + Array(repeating: nil, count: max(0, rows * 7 - cells.count))
    }

    private func homeDateCellFill(_ day: String, target: Bool, hovering: Bool, appearance: HomeAppearance, palette:SpacePalette?) -> Color {
        if target { return hovering ? theme.tint.opacity(0.65) : calendarTile }
        if immersivePetDemo && activeBook == nil && capture.route == .home {
            if reduceTransparency { return dailyDay == day ? theme.tint.opacity(0.75) : .white }
            return .white.opacity(dailyDay == day ? 0.64 : 0.19)
        }
        if dailyDay == day {
            if appearance.source == .original && palette == nil { return .white.opacity(reduceTransparency ? 1:0.65) }
            return (palette?.tint.color ?? theme.tint).opacity(0.75)
        }
        let surface:Color = appearance.source == .original ? .white : Color(red:239/255,green:238/255,blue:234/255)
        return surface.opacity(reduceTransparency ? 1 : appearance.dayOpacity)
    }

    private func dayCell(_ day: String,target:Bool,reveal:JournalRevealPhase = .immediate,order:Int=0,preview: HomeAppearance? = nil,previewPalette:SpacePalette?=nil) -> some View {
        let appearance = preview ?? homeAppearance
        let palette=previewPalette ?? spacePalette
        let ink = target ? browseInk:(palette?.foreground(for:appearance) ?? appearance.ink)
        let page = store.displayPage(day)
        let hasContent = store.hasVisibleContent(day)
        let dailyMark = target ? nil : store.homeCalendarDailyMark(day)
        let dayNumber = String(Int(day.suffix(2)) ?? 0)
        let hovering = target && day == capture.target
        return Button {
            guard preview == nil else { return }
            if target { capture.selectDate(day) }
            else {
                guard !monthDrag.isDragging,
                      capture.route == .home, tab == .time, activeBook == nil,
                      displayedCalendarDay(day) else { return }
                var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
                withTransaction(transaction) {
                    dailyRibbonTailDay = nil
                    dailyRibbonAnchor = store.dailyRibbonRecords(day).first?.id
                    dailyDay = day
                    if weekView,let date=PersonalDay.date(day) {month=date}
                    dailySelection.removeAll()
                }
                if immersiveCalendarOpen {
                    if let date = PersonalDay.date(day) {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.40, dampingFraction: 0.90)) {
                            month = date
                            weekView = true
                        }
                    }
                } else if dailyMark != nil {
                    dailyRibbonFocusID=nil
                    openDailyCollection()
                }
            }
        } label: {
            Group {
                    ZStack(alignment: .topLeading) {
                        if let dailyMark, !target {
                            StartupDeferredView { AnyView(DailyStickerImage(store: store, record: dailyMark)) }
                                .id(dailyMark.id)
                                .padding(.horizontal, 3).padding(.top, 15).padding(.bottom, 2)
                                .journalReveal(reveal,style:.calendar,order:order)
                            HomeDayNumber(number:dayNumber,today:day == PersonalDay.today,ink:ink,marked:true)
                        } else if hasContent {
                            StartupDeferredView { AnyView(JournalDayMark(page: page, theme: theme, store: store,
                                           draft: store.notebook.drafts[day] != nil, enlarged: true)) }
                                .padding(.horizontal, 1)
                                .padding(.top, 15)
                                .padding(.bottom, 2)
                                .journalReveal(reveal,style:.calendar,order:order)
                            HomeDayNumber(number:dayNumber,today:!target && day == PersonalDay.today,
                                          ink:target ? calendarDateInk : ink,marked:true)
                        } else {
                            HomeDayNumber(number:dayNumber,today:!target && day == PersonalDay.today,
                                          ink:target ? calendarDateInk : ink,marked:false)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .frame(maxWidth:.infinity,minHeight:target ? 63:(preview != nil ? 36:homeCalendarCellHeight),maxHeight:target ? 63:(preview != nil ? 36:homeCalendarCellHeight))
                    .background(homeDateCellFill(day, target: target, hovering: hovering, appearance: appearance,palette:palette), in: target ? HomeDayShape.rounded.shape : appearance.dayShape.shape)
                    .overlay {
                        if !target && appearance.dayShape == .square {
                            Rectangle().strokeBorder(ink.opacity(0.12),lineWidth:0.5)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if !target && appearance.calendar == .lines {
                            Rectangle().fill(ink.opacity(0.18)).frame(height: 0.7)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if target && day == PersonalDay.today {
                            Circle().fill(theme.ink).frame(width: 5, height: 5).padding(5)
                        }
                    }

            }
            .overlay(alignment: .bottom) {
                if hovering {
                    HoverProgress(tint: theme.ink, duration: PersonalCapture.hoverDuration, reduceMotion: reduceMotion).id(day)
                }
            }
            .overlay {
                if immersiveCalendarOpen && !target && preview == nil && day == dailyDay {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(ink.opacity(0.50), lineWidth: 1.1)
                        .allowsHitTesting(false)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovering)
            .contentShape(Rectangle())
        }
        .modifier(CalendarDateActivation(target: target))
        .disabled(target && day > PersonalDay.today)
        .opacity(target && day > PersonalDay.today ? 0.45 : 1)
        .accessibilityLabel("\(PersonalDay.label(day))\(hasContent ? ", journal" : "")\(dailyMark != nil ? ", "+MomentL10n.text("Daily stickers") : "")")
        .accessibilityIdentifier("day-\(day)")
        .accessibilityHint(store.notebook.drafts[day] == nil ? "" : "Unfinished draft")
        .modifier(ConditionalRegion(region: target ? .dates(day) : nil))
    }

    private func shiftMonth(_ by: Int, target: Bool) {
        let current = target ? targetMonth : month
        if let next = PersonalDay.calendar.date(byAdding: .month, value: by, to: current) {
            if target {
                capture.invalidateLayout()
                targetMonth = next
            } else {
                settleMonth(by)
            }
        }
    }

    private func enterBook(_ ref: NotebookRef, source: CGRect? = nil, preferredPage:String? = nil) {
        guard homeNotebookFlight == nil else { return }
        let sameBook = activeBook == ref && source == nil
        if !sameBook {
            notebookPlaybackContinuity = NotebookPlaybackContinuity()
            if activeBook == nil {calendarScrollMemory.remember()}
        }
        tab = .time
        activeBook = ref
        let keys = store.pageKeys(ref)
        currentCover = preferredPage ?? store.lastPage(ref) ?? keys.first
        if let key=currentCover,let index=keys.firstIndex(of:key) { notebookPagerMotion.primeInitialPage(index:index) }
        bookDensity = 1
        bookFocusRequest = currentCover.flatMap { keys.contains($0) ? NotebookFocusRequest(key: $0, density: 1) : nil }
        // Creating inside the open book only changes the page. It must not
        // replay the shelf flight or forget the return frame.
        guard !sameBook else {return}
        homeNotebookOrigin = source.flatMap { $0.width > 1 && $0.height > 1 ? HomeNotebookOrigin(ref:ref,rect:$0) : nil }
        if let origin=homeNotebookOrigin, homeMotionEnabled, capture.held == nil {
            runHomeNotebookFlight(origin, page:currentCover, opening:true, inner:nil)
        }
    }

    private func closeNotebook() {
        if let flight=homeNotebookFlight {
            shelfMotion.interrupt()
            settleShelfFlight(flight.id,to:0);return
        }
        let key=currentCover
        let inner=key.flatMap { capture.frames[.cover($0)] }
        let origin=homeNotebookOrigin
        if let origin, let key, let inner, homeMotionEnabled, capture.held == nil {
            // Home is retained while browsing; do not discard its current
            // source rect and wait for a preference that may not change.
            runHomeNotebookFlight(origin,page:key,opening:false,inner:inner)
        } else if let origin,key==nil,homeMotionEnabled,capture.held==nil {
            runHomeNotebookFlight(origin,page:nil,opening:false,inner:nil)
        } else { completeHomeNotebookClose() }
    }

    private func completeHomeNotebookClose() {
        homeScrollMotion.revealDock()
        if let key=currentCover {perform {try store.rememberPage(key)}}
        homeNotebookFlight=nil;homeNotebookOrigin=nil;shelfDragBase=nil;shelfDragIntent=nil;shelfMotion.reset()
        activeBook=nil;currentCover=nil;bookFocusRequest=nil
        notebookPlaybackContinuity.reset()
    }

    private func cancelHomeNotebookFlight() {
        if homeNotebookFlight?.opening==false {completeHomeNotebookClose()}
        else {homeNotebookFlight=nil;shelfDragBase=nil;shelfDragIntent=nil;shelfMotion.reset()}
    }

    private func notebookFlightInnerRect(_ key:String?, viewport:CGRect)->CGRect {
        let area=immersiveNotebookBrowse ? viewport:NotebookBrowseGeometry.viewport(in:viewport,stripHeight:bookStripHeight(in:viewport.size))
        let extent=key.map { store.displayPage($0).compositionExtent() }
        return NotebookBrowseGeometry.paperRect(in:area,extent:CGSize(width:extent?.width ?? 340,height:extent?.height ?? 453),pageCount:bookKeys.count,presentation:notebookBrowsePresentation)
    }

    private func runHomeNotebookFlight(_ origin:HomeNotebookOrigin,page:String?,opening:Bool,inner:CGRect?,interactive:Bool=false) {
        // Preserve source identity and freeze document/geometry at admission.
        // Never wait for a closing tile to remount while the user is dragging.
        if !opening {
            guard let actual=homeNotebookFrames.values[origin.ref.id],
                  abs(actual.midX-origin.rect.midX)<8,abs(actual.midY-origin.rect.midY)<8 else {
                if !interactive {completeHomeNotebookClose()}
                return
            }
        }
        let flight=HomeNotebookFlight(origin:origin,page:page,innerRect:inner,opening:opening,artwork:page.map{store.displayPage($0)},coverArt:AnyView(notebookCoverArt(origin.ref)))
        shelfMotion.reset();shelfMotion.update(offset:opening ? 0:1,inertia:0)
        homeNotebookFlight=flight
        if interactive {return}
        Task { @MainActor in
            await Task.yield()
            // A queued initial settle must never override a newer reverse
            // command or a finger which has already taken ownership.
            guard homeNotebookFlight?.id==flight.id,homeNotebookFlight?.opening==opening,
                  shelfDragBase==nil,shelfDragIntent != true else{return}
            if opening,let page,currentCover==page,let rect=capture.frames[.cover(page)],let viewport=capture.frames[.coverViewport],
               JournalMotion.usableCover(rect,viewport:viewport),abs(rect.midX-viewport.midX)<6 {
                homeNotebookFlight?.innerRect=rect
            }
            settleShelfFlight(flight.id,to:opening ? 1:0)
        }
    }

    private func settleShelfFlight(_ id:UUID,to target:CGFloat) {
        guard homeNotebookFlight?.id==id else{return}
        shelfDragBase=nil
        homeNotebookFlight?.opening=target>0.5
        shelfMotion.settle(to:target,duration:HomeVisualGeometry.notebookFlightRemainingDuration(from:shelfMotion.sample.offset,to:target),motionEnabled:false,linear:true,traceName:"NotebookShelfSettle") {
            guard homeNotebookFlight?.id==id else{return}
            if target>0.5 {homeNotebookFlight=nil;shelfMotion.reset()}
            else {
                completeHomeNotebookClose()
            }
        }
    }

    private func updateShelfDrag(_ value:DragGesture.Value) {
        guard notebookPagerMotion.stripStart == nil, capture.route == .home,activeBook != nil,bookDensity==1,capture.held==nil,coverFlight==nil,
              !bookTouches.blocked,!bookMorphing,homeMotionEnabled,coverAppearanceRef==nil,!settings else{return}
        if shelfDragIntent==nil {
            shelfDragIntent=abs(value.translation.height)>abs(value.translation.width)*1.4
        }
        guard shelfDragIntent==true else{return}
        if shelfDragBase==nil {
            if homeNotebookFlight != nil {
                JournalTrace.event("NotebookShelfRegrab")
                shelfMotion.interrupt()
                shelfDragBase=NotebookBrowseGeometry.regrabBase(presentation:shelfMotion.sample.offset,translation:value.translation.height,travel:270)
            } else {
                guard value.translation.height<0,let origin=homeNotebookOrigin else{return}
                if let key=currentCover,let index=bookKeys.firstIndex(of:key) {
                    guard abs(notebookPagerMotion.sample.position-CGFloat(index))<=0.12 else{return}
                }
                let key=currentCover
                let inner=key.flatMap{capture.frames[.cover($0)]}
                guard key==nil || inner != nil else{return}
                runHomeNotebookFlight(origin,page:key,opening:false,inner:inner,interactive:true)
                guard homeNotebookFlight != nil else{return}
                JournalTrace.event("NotebookShelfDragBegin")
                shelfDragBase=1
            }
        }
        if let base=shelfDragBase {
            shelfMotion.update(offset:NotebookBrowseGeometry.returnProgress(base:base,translation:value.translation.height),inertia:0)
        }
    }

    private func finishShelfDrag(_ value:DragGesture.Value) {
        let vertical=shelfDragIntent != false
        shelfDragIntent=nil
        guard vertical else{return}
        if shelfDragBase != nil,let flight=homeNotebookFlight {
            let close=NotebookBrowseGeometry.shouldFinishReturn(progress:shelfMotion.sample.offset,translation:value.translation,projected:value.predictedEndTranslation)
            settleShelfFlight(flight.id,to:close ? 0:1)
        } else if bookDensity==1,canDismissNotebookBrowser,
                  NotebookBrowseGeometry.readerReturn(translation:value.translation,projected:value.predictedEndTranslation) {
            closeNotebook()
        }
    }

    private var bookKeys: [String] { activeBook.map { store.pageKeys($0) } ?? [] }

    private func bookStripHeight(in size: CGSize) -> CGFloat {
        notebookBrowsePresentation == .fullScreen ? 0:NotebookStripGeometry.height(viewport:size,count:bookKeys.count,density:bookDensity)
    }

    private var bookBrowser: AnyView {
        AnyView(GeometryReader { geo in
            bookBrowserContent(stripHeight:bookStripHeight(in:geo.size))
                .background {
                    if immersivePetDemo && !immersiveNotebookBrowse, let key = currentCover, store.canOpen(key) {
                        PetNotebookAmbient(page: store.displayPage(key), theme: theme, store: store, size: geo.size)
                            .id(key).ignoresSafeArea()
                    }
                }
        })
    }

    private var canUseFullScreenPaging:Bool {
        guard let activeBook else {return false}
        return store.supportsFullScreenPaging(activeBook)
    }

    private var notebookBrowsePresentation:NotebookBrowsePresentation {
        preferredNotebookPresentation == .fullScreen && canUseFullScreenPaging ? .fullScreen:.cards
    }

    private var immersiveNotebookBrowse:Bool {
        notebookBrowsePresentation == .fullScreen && bookDensity == 1 && !bookKeys.isEmpty
    }

    @ViewBuilder private var notebookLayoutChoices:some View {
        Button {
            selectNotebookPresentation(.cards)
        } label:{
            Label(studioText("卡片翻页","Card paging"),systemImage:bookDensity==1 && notebookBrowsePresentation == .cards ? "checkmark":"rectangle.on.rectangle")
        }.accessibilityIdentifier("notebook-presentation-cards")
        Button {
            selectNotebookPresentation(.fullScreen)
        } label:{
            Label(studioText("全屏翻页","Full-screen paging"),systemImage:bookDensity==1 && notebookBrowsePresentation == .fullScreen ? "checkmark":"rectangle")
        }.accessibilityIdentifier("notebook-presentation-fullscreen")
            .disabled(!canUseFullScreenPaging)
        ForEach(2...4, id: \.self) { count in
            Button(MomentL10n.format("%lld columns", Int64(count))) {
                changeBookDensity(count)
            }
        }
    }

    private var notebookOptions:some View {
        Menu {
            if immersiveNotebookBrowse {
                Button("Back to journal") {closeNotebook()}
                Menu("Page layout") {notebookLayoutChoices}
                Button("Pages") {bookJump=true}.accessibilityIdentifier("notebook-page-jump")
                Button("New page") {beginCreation(.journal,day:PersonalDay.today,preferred:activeBook)}
                    .accessibilityIdentifier("notebook-new-page")
                Divider()
            }
            Button(studioText("手帐封面", "Notebook cover")) { coverAppearanceRef = activeBook }
            Button("New blank page") {newPage()}
            if case .custom(let id)? = activeBook {
                Button("Rename notebook") {
                    notebookRenameValue = activeBook.map { store.bookName($0) } ?? ""; bookRename = true
                }
                Button("Delete notebook", role: .destructive) { archiveBookID = id }
            }
            if let key = currentCover, bookKeys.contains(key) {
                // The separate reader toolbar no longer sits between browse and edit.
                Button("Send work") {workSend=WorkSendRequest(pageKeys:[key])}
                    .accessibilityIdentifier("journal-send-work")
                pageActions(key)
            }
            Button("Settings") { settings = true }
        } label: {
            MomentIcon("ellipsis",size:22).frame(width:44,height:44).contentShape(Rectangle())
        }
        .accessibilityLabel("Notebook options")
    }

    private func bookBrowserContent(stripHeight: CGFloat) -> AnyView {
        let header=AnyView(
            HStack {
                tool("chevron.left", "Back to journal") {
                    closeNotebook()
                }
                Spacer(minLength: 0)
                Text(activeBook.map { store.bookName($0) } ?? MomentL10n.text("Notebook"))
                    .font(MomentSpaceTypography.section).lineLimit(1)
                Spacer(minLength: 0)
                StartupDeferredView {AnyView(notebookOptions)}
            }.padding(.horizontal, 12)
                .modifier(NotebookShelfPresentation(motion:shelfMotion,active:homeNotebookFlight != nil,settled:notebookEnvironmentProgress,role:.chrome))
                .modifier(NotebookCoverChrome(motion:coverMotion,active:coverFlight != nil,reader:false))
        )
        let pages=AnyView(Group {
            if bookKeys.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Text("No pages yet").font(.callout).foregroundStyle(Color.white.opacity(0.55))
                    Button("New page") {beginCreation(.journal,day:PersonalDay.today,preferred:activeBook)}.buttonStyle(.bordered)
                    Spacer()
                }.frame(maxWidth: .infinity)
                    .background {Color.clear.contentShape(Rectangle()).onTapGesture {
                        guard canDismissNotebookBrowser else{return}
                        closeNotebook()
                    }}
                    .modifier(NotebookShelfPresentation(motion:shelfMotion,active:homeNotebookFlight != nil,settled:notebookEnvironmentProgress,role:.chrome))
 
            } else {
                AnyView(bookPages)
                    .opacity(coverFlight == nil ? 1 : 0)
                    .simultaneousGesture(SpatialTapGesture(coordinateSpace:.named("personalCapture")).onEnded { value in
                        guard bookDensity==1,canDismissNotebookBrowser,!notebookPagerMotion.sample.moving,
                              let viewport=capture.frames[.coverViewport],
                              let key=currentCover,let center=capture.frames[.cover(key)],center.width>1,
                              HomeVisualGeometry.isBlank(value.location,viewport:viewport,
                                occupied:bookKeys.compactMap{capture.frames[.cover($0)]})
                        else{return}
                        closeNotebook()
                    })
 
            }
        })
        let footer=AnyView(
            VStack(spacing:0) {
                if stripHeight > 0 {
                    NotebookPageStrip(motion:notebookPagerMotion,keys:bookKeys,store:store,
                                      theme:theme,current:currentCover,
                                      deferPreviews:homeNotebookFlight != nil || coverFlight != nil) { key in
                        guard canDismissNotebookBrowser, bookKeys.contains(key) else { return }
                        changeBookDensity(1,focus:key)
                    }
                    .frame(height:stripHeight)
                    .allowsHitTesting(canDismissNotebookBrowser)
                }
                notebookNavigation
            }
            .modifier(NotebookShelfPresentation(motion:shelfMotion,active:homeNotebookFlight != nil,settled:notebookEnvironmentProgress,role:.chrome))
            .modifier(NotebookCoverChrome(motion:coverMotion,active:coverFlight != nil,reader:false))
        )
        // Keep the page edge-to-edge. Only the existing options menu is
        // visible over the artwork, with its hit area inside the safe area.
        let layout=AnyView(Group {
            if immersiveNotebookBrowse {
                ZStack(alignment:.topTrailing) {
                    pages.ignoresSafeArea(.container,edges:.all)
                    StartupDeferredView {AnyView(notebookOptions)}
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.white)
                        .shadow(color:.black.opacity(0.8),radius:2,y:1)
                        .padding(.trailing,12).padding(.top,4)
                        .modifier(NotebookShelfPresentation(motion:shelfMotion,active:homeNotebookFlight != nil,settled:notebookEnvironmentProgress,role:.chrome))
                }
            } else {
                VStack(spacing:10) {header;pages;footer}
            }
        }.foregroundStyle(Color.white).tint(Color.white))
        return AnyView(layout
        .allowsHitTesting(homeNotebookFlight==nil)
        .overlay {
            if homeNotebookFlight != nil {Color.clear.contentShape(Rectangle()).accessibilityHidden(true)}
        }
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance:24,coordinateSpace:.named("personalCapture"))
            .updating($shelfDragActive){_,state,_ in state=true}
            .onChanged(updateShelfDrag)
            .onEnded(finishShelfDrag))
        .onChange(of:shelfDragActive) {_,active in
            if !active {
                Task { @MainActor in
                    await Task.yield()
                    guard !shelfDragActive else{return}
                    shelfDragIntent=nil
                    if shelfDragBase != nil,let flight=homeNotebookFlight {settleShelfFlight(flight.id,to:1)}
                }
            }
        }
        .task(id:(currentCover ?? "")+":"+(homeNotebookFlight == nil && coverFlight == nil ? "settled":"flight")) {
            // The mounted flight and rail already request their visible
            // assets. Do not compete with opening or transient scroll targets
            // for decode/cache capacity. Warm neighbours only after settling.
            guard coverFlight==nil,homeNotebookFlight==nil,let key=currentCover else{return}
            if bookDensity==1 {
                do {try await Task.sleep(for:.milliseconds(180))} catch {return}
                while notebookPagerMotion.isScrolling {
                    do {try await Task.sleep(for:.milliseconds(80))} catch {return}
                }
            }
            guard !Task.isCancelled,currentCover==key,coverFlight==nil,homeNotebookFlight==nil else{return}
            await store.prefetchBookCovers(bookKeys,around:key,screenPixels:(capture.frames[.coverViewport]?.width ?? 0)*paperDisplayScale)
        }
        .task(id:(currentCover ?? "")+":"+(homeNotebookFlight == nil && coverFlight == nil ? "settled":"flight")) {
            guard homeNotebookFlight==nil,coverFlight==nil,let key=currentCover,bookKeys.contains(key) else{return}
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            while bookDensity==1 && notebookPagerMotion.isScrolling {
                do {try await Task.sleep(for:.milliseconds(100))} catch {return}
                guard !Task.isCancelled,currentCover==key,homeNotebookFlight==nil,coverFlight==nil else{return}
            }
            guard !Task.isCancelled,currentCover == key,capture.route == .home,activeBook != nil,scenePhase == .active else { return }
            perform { try store.rememberPage(key) }
        }
        .onChange(of: bookKeys) { previous, keys in
            if let currentCover, keys.contains(currentCover) { return }
            let index = currentCover.flatMap { previous.firstIndex(of: $0) } ?? 0
            currentCover = keys.isEmpty ? nil : keys[min(index, keys.count - 1)]
            bookFocusRequest = currentCover.map { NotebookFocusRequest(key: $0, density: bookDensity) }
        })
    }

    private var notebookNavigation: some View {
        HStack {
            Menu {
                notebookLayoutChoices
            } label: { MomentIcon(bookDensity == 1 ? "square.grid.2x2" : "book.closed", size: 24).frame(width: 44, height: 44) }
                .accessibilityLabel("Page layout")
            Spacer()
            Button { bookJump = true } label: {
                Text(bookKeys.isEmpty ? MomentL10n.text("0 pages") : "\((currentCover.flatMap { bookKeys.firstIndex(of: $0) } ?? 0)+1) / \(bookKeys.count)")
                    .font(.system(size: 13, weight: .medium,design:.monospaced)).monospacedDigit().frame(minWidth:64,minHeight:44)
            }.buttonStyle(.plain).disabled(bookKeys.isEmpty).accessibilityIdentifier("notebook-page-jump")
            Spacer()
            Button {beginCreation(.journal,day:PersonalDay.today,preferred:activeBook)} label: {
                MomentIcon("plus", size: 22).frame(width: 44, height: 44).background(Color.white.opacity(0.18), in: Circle())
            }.buttonStyle(.plain).accessibilityLabel("New page").accessibilityIdentifier("notebook-new-page")
        }.foregroundStyle(Color.white)
            .padding(.horizontal,20).padding(.bottom,8)
    }

    private var canDismissNotebookBrowser:Bool {
        capture.route == .home && activeBook != nil && capture.held == nil &&
        homeNotebookFlight == nil && coverFlight == nil && !bookTouches.blocked &&
        !bookMorphing && coverAppearanceRef == nil && !settings
    }

    private func changeBookDensity(_ density:Int,focus:String?=nil,focalY:CGFloat?=nil,fraction:CGFloat?=nil) {
        let next = min(4, max(1, density))
        let keys = bookKeys
        guard let key = (focus ?? currentCover).flatMap({ keys.contains($0) ? $0 : nil }) ?? keys.first else { return }
        guard next != bookDensity || focus != nil else { return }
        currentCover = key
        bookFocusRequest=NotebookFocusRequest(key:key,density:next,focalY:focalY,focalFraction:fraction)
        withAnimation(bookMorphing || reduceMotion ? nil:.easeOut(duration:0.22)) { bookDensity=next }
    }

    private func selectNotebookPresentation(_ value:NotebookBrowsePresentation) {
        guard canDismissNotebookBrowser,!notebookPagerMotion.isScrolling,
              value != .fullScreen || canUseFullScreenPaging else{return}
        updateNotebookPresentation(value,showSinglePage:true)
    }

    private func updateNotebookPresentation(_ value:NotebookBrowsePresentation,showSinglePage:Bool) {
        guard value != preferredNotebookPresentation || (showSinglePage && bookDensity != 1) else{return}
        let key=currentCover ?? bookKeys.first
        let anchor=activeBook != nil && (showSinglePage || bookDensity==1)
        var tx=Transaction(animation:nil);tx.disablesAnimations=true
        withTransaction(tx) {
            preferredNotebookPresentation=value
            if anchor {
                notebookFrameCache.values=[:]
                currentCover=key
                bookDensity=1
                bookFocusRequest=key.map{NotebookFocusRequest(key:$0,density:1)}
            }
        }
    }

    private func bookScrollBinding(_ density: Int) -> Binding<String?> {
        Binding(get: { currentCover }, set: { key in
            // A disappearing ScrollView can report nil or a stale first row.
            // Do not let that overwrite the explicit destination.
            guard capture.route == .home, bookDensity == density, bookFocusRequest == nil, notebookPagerMotion.stripStart == nil,
                  let key, bookKeys.contains(key) else { return }
            if currentCover != key {currentCover = key}
        })
    }

    private var bookPages: some View {
        GeometryReader { geometry in
            let density = bookDensity
            let keys = bookKeys
            let labels = store.browserLabels(keys)
            ScrollViewReader { proxy in
                Group {
                    if density == 1 {
                        let presentation=notebookBrowsePresentation
                        let stride = NotebookBrowseGeometry.stride(geometry.size.width,reduced:!homeMotionEnabled,presentation:presentation)
                        ScrollView(.horizontal) {
                            LazyHStack(spacing: 0) {
                                ForEach(keys,id:\.self) { key in
                                    Color.clear.frame(width:stride,height:max(1,geometry.size.height))
                                        .accessibilityHidden(true).id(key)
                                }
                            }.scrollTargetLayout()
                                .overlay(alignment:.topLeading) {
                                    NotebookPagerArtwork(motion:notebookPagerMotion,keys:keys,viewport:geometry.size,reduced:!homeMotionEnabled,presentation:presentation,
                                        playbackEnabled:!reduceMotion && scenePhase == .active && !bookMorphing && capture.route == .home && capture.held == nil && !settings && coverAppearanceRef == nil && coverFlight == nil && homeNotebookFlight == nil,
                                        openingProgress:notebookEnvironmentProgress,arrivalKey:currentCover,revision:store.contentRevision,shelfMotion:shelfMotion,shelfFlightActive:homeNotebookFlight != nil,
                                        prepare:{ key in
                                            let page=store.displayPage(key)
                                            let extent=page.compositionExtent()
                                            let size=NotebookBrowseGeometry.paperSize(in:geometry.size,extent:CGSize(width:extent.width,height:extent.height),pageCount:keys.count,presentation:presentation)
                                            let count=page.items.filter {
                                                JournalPlaybackBudget.playsInReader($0) || JournalPlaybackBudget.playsAuthoredEffect($0)
                                            }.count+(page.paperBackground?.movie != nil ? 1:0)
                                            let label=labels[key] ?? store.pageLabel(key)
                                            let line=page.allText.split(separator:"\n").first.map(String.init) ?? ""
                                            return NotebookPagerPagePlan(page:page,size:size,motionCount:count,accessibilityTitle:label+", "+(line.isEmpty ? label:String(line.prefix(55))))
                                        }) { key,index,plan in
                                            journalCover(key,plan:plan) {
                                                guard !bookTouches.blocked, !bookMorphing, !notebookPagerMotion.sample.moving,
                                                      coverFlight == nil, homeNotebookFlight == nil else { return }
                                                if currentCover != key || abs(notebookPagerMotion.sample.position-CGFloat(index))>0.12 {
                                                    withAnimation(homeMotionEnabled ? .timingCurve(0.2, 0.76, 0.22, 1, duration:0.34) : nil) {
                                                        currentCover=key
                                                        proxy.scrollTo(key,anchor:.center)
                                                    }
                                                } else { openCover(key) }
                                            }
                                            .contextMenu {
                                                if !bookMorphing && !bookTouches.blocked { pageActions(key) }
                                            }
                                            .background { notebookFrame(key) }
                                            .modifier(NotebookImmersivePageSurface(presentation:presentation,
                                                viewport:geometry.size,page:plan.page,theme:theme,store:store))
                                        }
                                }
                                .background {
                                    CaptureScrollProbe(tracksLayout:true) { scroll in
                                        notebookPagerMotion.connect(scroll,stride:stride,reduced:!homeMotionEnabled)
                                    }
                                }
                        }
                        .contentMargins(.horizontal,max(0,(geometry.size.width-stride)/2),for:.scrollContent)
                        .modifier(NotebookBrowseSnap(presentation:presentation))
                        .scrollPosition(id: bookScrollBinding(density), anchor: .center)
                        .scrollIndicators(.hidden).personalRegion(.coverViewport)
                        .onDisappear { notebookPagerMotion.stop() }
                    } else {
                        ScrollView {
                            let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: density)
                            LazyVGrid(columns: columns, spacing: 12) {
                                ForEach(keys, id: \.self) { key in
                                    Button {
                                        guard !bookTouches.blocked else { return }
                                        changeBookDensity(1, focus: key)
                                    } label: {
                                        notebookOverviewArt(key,label:labels[key] ?? MomentL10n.text("Page"),
                                            reveal:bookMorphing || bookTouches.blocked ? .immediate:.reveal)
                                            .journalScrollReveal(enabled:!reduceMotion && !bookMorphing && !bookTouches.blocked)
                                    }.buttonStyle(CalendarTapOnlyStyle()).contextMenu {
                                        if !bookMorphing && !bookTouches.blocked { pageActions(key) }
                                    }.id(key)
                                        .accessibilityIdentifier("notebook-grid-" + key)
                                        .background { notebookFrame(key) }
                                }
                            }.scrollTargetLayout().padding(.horizontal,15).padding(.vertical,6)
                                .background { CaptureScrollProbe(tracksLayout:true) { bookDensityScroll.connect($0) } }
                        }.scrollPosition(id: bookScrollBinding(density), anchor: .top).scrollIndicators(.hidden)
                    }
                }
                .task(id: bookFocusRequest) {
                    guard let request = bookFocusRequest, request.density == density else { return }
                    // Wait for the destination hierarchy, not the previous
                    // layout's scroll binding, to receive the page ID.
                    await Task.yield()
                    guard !Task.isCancelled, bookFocusRequest == request, bookDensity == density,
                          bookKeys.contains(request.key) else { return }
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        proxy.scrollTo(request.key, anchor: density == 1 ? .center : .top)
                    }
                    if density != 1,let y=request.focalY,let fraction=request.focalFraction {
                        // Wait for the actual new row, not the old layout's
                        // preference value, then restore the intra-tile focus.
                        for _ in 0..<8 {
                            try? await Task.sleep(for:.milliseconds(16))
                            guard !Task.isCancelled,bookFocusRequest==request else { return }
                            if let frame=notebookFrameCache.values[request.key],
                               abs(frame.width-(geometry.size.width-30-CGFloat(density-1)*10)/CGFloat(density))<4 {
                                bookDensityScroll.align(frame:frame,fraction:fraction,at:y)
                                break
                            }
                        }
                        if bookFocusRequest==request { bookFocusRequest=nil }
                    } else {
                        await Task.yield()
                        guard !Task.isCancelled,bookFocusRequest==request else { return }
                        if let frame=notebookFrameCache.values[request.key],
                           density != 1 || abs(frame.midX-geometry.size.width/2)<=2 { bookFocusRequest=nil }
                    }
                }
                .coordinateSpace(name:"notebookViewport")
                .accessibilityIdentifier("book-pages-viewport")
                .onPreferenceChange(NotebookThumbnailFrames.self) { frames in
                    notebookFrameCache.values = frames
                    guard let request=bookFocusRequest,request.density==density,request.focalY==nil,
                          let frame=frames[request.key] else { return }
                    if density != 1 || abs(frame.midX - geometry.size.width / 2) <= 2 {
                        bookFocusRequest = nil
                    }
                }
                .scrollDisabled(bookMorphing)
                .opacity(bookMorphing || coverFlight != nil ? 0:1)
                .accessibilityHidden(bookMorphing || coverFlight != nil)
                .overlay {
                    if bookMorphing {
                        DensityMorphOverlay(feedback:bookMorph) { key,frame,density in
                            if density<1.15 {
                                JournalCoverPreview(day:key,page:store.displayPage(key),theme:theme,store:store)
                                    .clipShape(RoundedRectangle(cornerRadius:16))
                            } else {
                                notebookOverviewArt(key,label:labels[key] ?? MomentL10n.text("Page"))
                            }
                        }
                    }
                }
                .background {
                    InteractionTouchProbe(gate:bookTouches,enabled:capture.route == .home,
                        begin:{ point in
                            guard let session=DensityMorphSession(kind:.book,keys:keys,viewport:geometry.size,
                                start:density,frames:notebookFrameCache.values,point:point) else { return }
                            bookMorphID=UUID();bookFocusRequest=nil
                            bookMorph.begin(session);bookMorphing=true
                        },
                        changed:{ scale,translation in
                            guard bookMorphing else { return }
                            bookMorph.update(scale,translation:.zero)
                        },
                        ended:{ scale,translation,cancelled in
                            guard bookMorphing,let session=bookMorph.snapshot?.session else { return }
                            let next=cancelled ? session.start:session.snapped(scale)
                            let token=UUID();bookMorphID=token
                            withAnimation(reduceMotion ? nil:.easeOut(duration:0.14)) { bookMorph.settle(next,translation:.zero) }
                            changeBookDensity(next,focus:session.key,
                                focalY:next==1 ? nil:session.focal.y,fraction:session.fraction.y)
                            Task { @MainActor in
                                try? await Task.sleep(for:.milliseconds(reduceMotion ? 0:280))
                                guard bookMorphID==token else { return }
                                bookMorphing=false;bookMorph.clear()
                            }
                        })
                }
                .simultaneousGesture(DragGesture(minimumDistance:12).onChanged { _ in
                    if !bookMorphing && bookFocusRequest != nil { bookFocusRequest=nil }
                })
                .onDisappear { bookMorphID=UUID();bookMorphing=false;bookMorph.clear() }

            }
            .clipped()
        }
    }

    private func notebookFrame(_ key: String) -> some View {
        GeometryReader { item in
            Color.clear.preference(key: NotebookThumbnailFrames.self,
                value: [key: item.frame(in: .named("notebookViewport"))])
        }
    }

    @ViewBuilder private func pageActions(_ key: String) -> some View {
        Button("Rename page") {
            pageRenameKey = key; notebookRenameValue = store.notebook.pageNames?[key] ?? ""; pageRename = true
        }
        if let ref = activeBook, ref != .diary {
            Button("Duplicate page") { perform { changeBookDensity(1, focus: try store.appendBookPage(ref, copying: key)) } }
            Button("Move earlier") { perform { try store.reorderPage(key, delta: -1) } }
                .disabled(bookKeys.first == key)
            Button("Move later") { perform { try store.reorderPage(key, delta: 1) } }
                .disabled(bookKeys.last == key)
        }
        if !store.books.isEmpty { Button("Copy to notebook") { movingWholePage = false; copyPageKey = key } }
        if PageRef.isCustom(key), store.books.contains(where: { NotebookRef.custom($0.id) != store.bookRef(key) }) {
            Button("Move to notebook") { movingWholePage = true; copyPageKey = key }
        }
        Button("Delete page", role: .destructive) { deleteDay = key }
    }

    private func newPage() {
        guard let ref = activeBook else { return }
        perform {
            let key = try store.beginCreationDraft(in:ref,day:PersonalDay.today)
            rememberDraftReturn(key)
            open(key)
        }
    }

    private var createBookSheet: some View {
        NavigationStack {
            Form {
                TextField("Notebook name", text: $newBookName).accessibilityIdentifier("notebook-name")
                Section("Paper size") {
                    HStack(spacing:12) {
                        ForEach(JournalPaperRatio.allCases) {ratio in
                            Button {newBookRatio=ratio} label:{
                                VStack(spacing:6) {
                                    RoundedRectangle(cornerRadius:5).fill(theme.tint.opacity(0.26))
                                        .overlay {RoundedRectangle(cornerRadius:5).strokeBorder(newBookRatio==ratio ? theme.ink:theme.ink.opacity(0.15),lineWidth:newBookRatio==ratio ? 2:1)}
                                        .frame(width:min(62,76*340/ratio.height),height:min(76,62*ratio.height/340))
                                    Text(ratio.rawValue).font(.caption.weight(.medium))
                                }.frame(maxWidth:.infinity,minHeight:108)
                            }.buttonStyle(.plain).accessibilityIdentifier("notebook-ratio-"+ratio.rawValue)
                                .accessibilityAddTraits(newBookRatio==ratio ? .isSelected:[])
                        }
                    }
                    Text("All pages in this notebook use this size.").font(.caption).foregroundStyle(.secondary)
                }
                Picker("Paper", selection: $newBookFinish) {
                    ForEach(PaperFinish.allCases, id: \.self) { Text(MomentL10n.text($0.rawValue)).tag($0) }
                }
            }.scrollContentBackground(immersivePetDemo && activeBook == nil ? .hidden : .automatic)
                .navigationTitle("New notebook").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { bookCreation = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Create") {
                            perform {
                                let key = try store.createBook(name: newBookName, finish: newBookFinish, ratio:newBookRatio)
                                pendingCreatedBookPage = key
                                bookCreation = false
                            }
                        }.disabled(newBookName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("notebook-create-confirm")
                    }
                }
        }.presentationDetents([.large])
            .presentationBackground {
                if immersivePetDemo && activeBook == nil {
                    Rectangle().fill(.regularMaterial).ignoresSafeArea()
                } else { Color(uiColor:.systemBackground).ignoresSafeArea() }
            }
    }

    private var bookJumpSheet: some View {
        NotebookJumpView(store: store, keys: bookKeys, current: currentCover) { key in
            pendingBookJump = key
            bookJump = false
        }.presentationDetents([.medium, .large])
    }

    private var copyPageSheet: some View {
        NavigationStack {
            List(store.books.filter { book in !movingWholePage || copyPageKey.map { store.bookRef($0) != .custom(book.id) } == true }) { book in
                Button(book.name) {
                    guard let key = copyPageKey else { return }
                    perform {
                        if movingWholePage {
                            let previousIndex = bookKeys.firstIndex(of: key) ?? 0
                            _ = try store.moveBookPage(key, to: book.id)
                            if currentCover == key {
                                currentCover = bookKeys.isEmpty ? nil : bookKeys[min(previousIndex, bookKeys.count - 1)]
                            }
                        } else { _ = try store.appendBookPage(.custom(book.id), copying: key) }
                        copyPageKey = nil; show(movingWholePage ? "Page moved." : "Page copied.")
                    }
                }
            }.navigationTitle(movingWholePage ? "Move to notebook" : "Copy to notebook")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { copyPageKey = nil } } }
        }.presentationDetents([.medium, .large])
    }

    private func journalCover(_ day: String, plan: NotebookPagerPagePlan, activate: @escaping () -> Void) -> some View {
        Button(action:activate) {
            // Adjacent real pages must be visible *during* native paging,
            // not revealed after the bound page ID changes.
            Group {
                if homeNotebookFlight?.page == day {
                    // The flight owns this paper's renderer until handoff;
                    // keep only its real destination geometry in the pager.
                    Color.clear
                } else {
                    NotebookPagerPaper(day:day,page:plan.page,theme:theme,store:store,revision:store.contentRevision,mediaEpoch:store.previewCacheEpoch)
                        .equatable()
                        .environment(\.notebookPlaybackScope,notebookPlaybackScope(day))
                        .id(day)
                        .modifier(NotebookBrowsePaperEdge(presentation:notebookBrowsePresentation,width:plan.size.width))
                }
            }
            .frame(width:plan.size.width,height:plan.size.height)
        }
        .buttonStyle(CalendarTapOnlyStyle())
        .accessibilityLabel(plan.accessibilityTitle)
        .accessibilityIdentifier("cover-\(day)")
        .personalRegion(.cover(day))
        .opacity(homeNotebookFlight?.page == day ? 0 : 1)
    }

    private func libraryOptions(includeSettings: Bool, inTray: Bool = false) -> some View {
        let recent = inTray ? trayRecentOnly : recentOnly
        let query = inTray ? trayQuery : libraryQuery
        let requestedID = inTray ? trayCollectionID : collectionID
        let groupID = validCollectionScope(requestedID)
        return Menu {
            if !inTray {
                Button("Take photo") {
                    guard !camera,!gallery,!cameraPermissionInFlight,!loadingPhoto else {return}
                    picker=[];pickerDay=nil;replacementID=nil;globalCaptureDay=nil
                    libraryImportTarget=LibraryImportTarget(scope:validCollectionScope(collectionID))
                    takePhoto()
                }.accessibilityIdentifier("library-take-photo")
                Button("Extract dynamic stickers from Live Photos") {beginLibraryDynamicSticker()}
                    .disabled(!libraryImportEnabled)
                    .accessibilityIdentifier("library-extract-live-stickers")
                Button("Receive work") { workReceive = true }.accessibilityIdentifier("library-receive-work")
                Button("New collection") { collectionEditID = nil; collectionName = ""; collectionNameOpen = true }
                    .accessibilityIdentifier("library-menu-new-collection")
                if let id = collectionID, let group = store.collections.first(where: { $0.id == id }) {
                    Button("Send collection") {
                        let keys=store.notebook.stickers.values.filter{$0.collectionID==id}.map(\.id).sorted()
                        if !keys.isEmpty { workSend=WorkSendRequest(stickerIDs:keys) }
                    }.accessibilityIdentifier("library-send-collection")
                    Button("Share collection images") {
                        let keys=store.notebook.stickers.values.filter{$0.collectionID==id}.map(\.id).sorted()
                        if !keys.isEmpty { batchStickerShare=BatchStickerShareRequest(keys:keys) }
                    }.accessibilityIdentifier("library-share-collection-images")
                    Button("Add stickers") { collectionAddID = id }
                    Button("Rename collection") { collectionEditID = id; collectionName = group.name; collectionNameOpen = true }
                    Button("Delete collection", role: .destructive) { collectionDeleteOpen = true }
                }
                Divider()
            }
            if inTray {
                Button {
                    traySearchVisible = true; traySearchFocused = true
                } label: { Label("Search stickers", systemImage: "magnifyingglass") }
            }
            Button {
                if inTray { trayRecentOnly = false; trayAnchor = nil }
                else { recentOnly = false; libraryAnchor = nil }
            } label: {
                Label(MomentL10n.text(groupID == nil ? "All stickers" : "All in collection"), systemImage: recent ? "square.grid.2x2" : "checkmark")
            }
            .accessibilityIdentifier(inTray ? "tray-filter-all" : "library-filter-all")
            Button {
                if inTray { trayRecentOnly = true; trayAnchor = nil }
                else { recentOnly = true; libraryAnchor = nil }
            } label: {
                Label("Recently used", systemImage: recent ? "checkmark" : "clock")
            }
            .accessibilityIdentifier(inTray ? "tray-filter-recent" : "library-filter-recent")
            Button {
                if inTray { trayOldestFirst.toggle();trayAnchor=nil }
                else { libraryOldestFirst.toggle();libraryAnchor=nil }
            } label: {
                Label(MomentL10n.text((inTray ? trayOldestFirst : libraryOldestFirst) ? "Newest first" : "Oldest first"),systemImage:"arrow.up.arrow.down")
            }.accessibilityIdentifier(inTray ? "tray-sort-time" : "library-sort-time")
            if !inTray {
                Button {
                    librarySweep.abandon()
                    selectingLibrary.toggle()
                    librarySelection.removeAll()
                } label: {
                    Label(MomentL10n.text(selectingLibrary ? "Cancel selection" : "Select stickers"),
                          systemImage: selectingLibrary ? "xmark" : "checkmark.circle")
                }
            }
            if !inTray {
                Menu("Grid size") {
                    ForEach(Array(StickerCollectionDensity.range), id: \.self) { count in
                        Button {
                            changeLibraryColumns(count, focus: libraryAnchor)
                        } label: {
                            Label("\(count) columns", systemImage: StickerCollectionDensity.clamp(libraryColumns) == count ? "checkmark" : "square.grid.2x2")
                        }
                        .accessibilityIdentifier("sticker-columns-\(count)")
                    }
                }
            }
            if includeSettings {
                Divider()
                Button { settings = true } label: { Label("Settings", systemImage: "gearshape") }
            }
        } label: {
            MomentIcon("ellipsis", size: 21)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .overlay(alignment: .topTrailing) {
                    if recent || !query.isEmpty || selectingLibrary {
                        Circle().fill(theme.ink).frame(width: 5, height: 5).padding(8)
                            .allowsHitTesting(false)
                    }
                }
        }
        .accessibilityLabel("Sticker options")
        .accessibilityIdentifier("library-options")
        .accessibilityValue(recent ? "Recently used" : "All stickers")
    }

    private func librarySearchRow(inTray: Bool) -> some View {
        HStack(spacing: 10) {
            MomentIcon("magnifyingglass", size: 20).foregroundStyle(.secondary)
            TextField("Search name or date", text: inTray ? $trayQuery : $libraryQuery)
                .textFieldStyle(.plain)
                .focused(inTray ? $traySearchFocused : $librarySearchFocused)
                .submitLabel(.search)
                .onSubmit {
                    if inTray { traySearchFocused = false }
                    else { librarySearchFocused = false }
                }
                .accessibilityIdentifier(inTray ? "tray-search" : "library-search")
            Button {
                if inTray { traySearchFocused = false; trayQuery = ""; traySearchVisible = false }
                else { librarySearchFocused = false; libraryQuery = ""; librarySearchVisible = false }
            } label: {
                MomentIcon("xmark", size: 18).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Close sticker search")
        }
        .padding(.horizontal, inTray ? 22 : 14)
        .background {
            if !inTray {
                if reduceTransparency { RoundedRectangle(cornerRadius: 18).fill(ivory) }
                else { RoundedRectangle(cornerRadius: 18).fill(.regularMaterial) }
            }
        }
        .overlay(alignment: .bottom) {
            if inTray { Rectangle().fill(theme.ink.opacity(0.16)).frame(height: 0.5).padding(.horizontal, 22) }
        }
        .padding(.horizontal, inTray ? 0 : 14)
    }

    private func collectionTabs(inTray: Bool,target:Bool=false) -> some View {
        ScrollView(.horizontal) {
            MomentGlassSelectionGroup(nativeGlass:immersivePetDemo && !inTray && !target) { namespace in
            HStack(spacing: 8) {
                collectionTab(nil, name: MomentL10n.text("All"), samples: [], inTray: inTray,target:target,namespace:namespace)
                collectionTab(StickerLibraryScope.defaultID,name:MomentL10n.text("Default"),samples:[],inTray:inTray,target:target,namespace:namespace)
                ForEach(store.collections) { group in
                    let samples = store.libraryStickerSamples(group.id)
                    collectionTab(group.id, name: group.name, samples: samples, inTray: inTray,target:target,namespace:namespace)
                }
                if !inTray && !target {
                    Button {
                        collectionEditID = nil; collectionName = ""; collectionNameOpen = true
                    } label: {
                        let dark=MomentGlassChrome.darkSurface(libraryAppearance)
                        MomentIcon("plus", size: 18)
                            .foregroundStyle(MomentGlassChrome.foreground(selected:false,darkSurface:dark))
                            .frame(width: 44, height: 46)
                            .background {
                                MomentGlassCapsule(active:false,tint:theme.tint,control:ivory,
                                    reducedTransparency:reduceTransparency,darkSurface:dark)
                            }
                    }.buttonStyle(.plain).accessibilityLabel("New collection").accessibilityIdentifier("library-new-collection")
                }
            }
            .padding(.horizontal, 20)
            .animation(reduceMotion || target ? nil : .spring(response: 0.36, dampingFraction: 0.82),
                       value: target ? targetCollectionID : inTray ? trayCollectionID : collectionID)
            }
        }
        .scrollIndicators(.hidden)
        .modifier(ConditionalRegion(region:target ? .targetCollectionViewport:nil))
        .alert(collectionEditID == nil ? "New collection" : "Rename collection", isPresented: $collectionNameOpen) {
            TextField("Name", text: $collectionName)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                perform {
                    if let id = collectionEditID { try store.renameCollection(id, name: collectionName) }
                    else {
                        collectionID = try store.createCollection(name: collectionName)
                        libraryQuery = ""
                        recentOnly = false
                        libraryAnchor = nil
                        librarySearchFocused = false
                        selectingLibrary = false
                        librarySelection.removeAll()
                    }
                }
            }
        }
        .confirmationDialog("Delete collection?", isPresented: $collectionDeleteOpen) {
            Button("Delete", role: .destructive) {
                if let id = collectionID,id != StickerLibraryScope.defaultID { perform { try store.deleteCollection(id); collectionID = StickerLibraryScope.defaultID; libraryAnchor=nil; selectingLibrary=false; librarySelection.removeAll() } }
            }
        } message: { Text("Your stickers and journals will stay.") }
    }

    private func collectionTab(_ id: UUID?, name: String, samples: [PersonalSticker], inTray: Bool,target:Bool=false,namespace:Namespace.ID) -> some View {
        let requested = target ? targetCollectionID : inTray ? trayCollectionID : collectionID
        let active = validCollectionScope(requested)
        let palette = !inTray && !target ? spacePalette:nil
        let darkSurface = !inTray && !target && MomentGlassChrome.darkSurface(libraryAppearance)
        return Button {
            if target { capture.activateTarget(.collection(id));return }
            if inTray { trayCollectionID = id; trayAnchor = nil }
            else {
                guard !selectingLibrary,!libraryMorphing else{return}
                switchLibraryScope(id)
            }
            selectingLibrary = inTray
            librarySelection.removeAll()
        } label: {
            HStack(spacing: 8) {
                Text(name).font(.system(size: 14, weight: active == id ? .semibold : .medium))
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                if !samples.isEmpty {
                    HStack(spacing: -9) {
                        ForEach(samples) { item in
                            CollectionStickerArtwork(store:store,id:item.id,tier:.small,widthScale:0.15,surfaceBackdrop:false).frame(width:28,height:31)
                        }
                    }.accessibilityHidden(true)
                }
            }
            .foregroundStyle(MomentGlassChrome.foreground(selected:active==id && (!target || capture.hoveredAction != .collection(id)),darkSurface:darkSurface))
            .animation(nil,value:active==id)
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background {
                MomentGlassCapsule(active:target && active==id && capture.hoveredAction != .collection(id),tint:palette?.tint.color ?? theme.tint,
                    control:palette?.control.color ?? ivory,reducedTransparency:reduceTransparency || target || inTray,darkSurface:darkSurface)
                if !target && active==id {
                    MomentGlassSelectionIndicator(tint:palette?.tint.color ?? theme.tint,
                        namespace:namespace,nativeGlass:immersivePetDemo && !inTray && !target,darkSurface:darkSurface)
                }
                if target && capture.hoveredAction == .collection(id) {Capsule().fill(theme.tint.opacity(0.65))}
            }
            .overlay(alignment:.bottom) {
                if target && capture.hoveredAction == .collection(id) {
                    HoverProgress(tint:theme.ink,duration:PersonalCapture.hoverDuration,reduceMotion:reduceMotion).id(id)
                }
            }
        }
        .buttonStyle(GlassDockPressStyle(reduced:reduceMotion || target))
        .animation(reduceMotion || target ? nil:.easeOut(duration:0.20),value:active)
        .accessibilityAddTraits(active == id ? .isSelected : [])
        .accessibilityIdentifier((target ? "capture-category-" : inTray ? "tray-category-" : "library-category-") + (id == StickerLibraryScope.defaultID ? "default" : id?.uuidString ?? "all"))
        .modifier(ConditionalRegion(region:target ? .targetAction(.collection(id)):nil))
    }

    private func collection(inTray: Bool = false, _ pick: @escaping (PersonalSticker) -> Void) -> some View {
        let query = (inTray ? trayQuery : libraryQuery).trimmingCharacters(in: .whitespacesAndNewlines)
        let recent = inTray ? trayRecentOnly : recentOnly
        let requested = inTray ? trayCollectionID : collectionID
        let activeCollection = validCollectionScope(requested)
        let oldestFirst = inTray ? trayOldestFirst : libraryOldestFirst
        let items = store.libraryStickerItems(scope:activeCollection,query:query,recent:recent,oldestFirst:oldestFirst)
        return VStack(spacing: 8) {
            if inTray {
                HStack(spacing: 0) {
                    collectionTabs(inTray: true)
                        .frame(maxWidth: .infinity)
                    Button {
                        traySweep.abandon()
                        selectingLibrary.toggle()
                        librarySelection.removeAll()
                    } label: {
                        MomentIcon(selectingLibrary ? "checkmark.circle.fill" : "checkmark.circle", size: 21)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(browseInk)
                    .accessibilityLabel(MomentL10n.text(selectingLibrary ? "Cancel selection" : "Select stickers"))
                    .accessibilityAddTraits(selectingLibrary ? .isSelected : [])
                    .accessibilityIdentifier("tray-select-stickers")
                    libraryOptions(includeSettings: false, inTray: true)
                }.padding(.trailing, 10)
            } else {
                AnyView(collectionTabs(inTray: false))
            }
            if inTray ? traySearchVisible : librarySearchVisible { AnyView(librarySearchRow(inTray: inTray)) }
            if items.isEmpty {
                if !inTray && !recent && query.isEmpty {
                    libraryGrid(items,pick:pick)
                    Text("No stickers yet").font(.callout).foregroundStyle(.secondary)
                    if let id=activeCollection,id != StickerLibraryScope.defaultID,!store.notebook.stickers.isEmpty {
                        Button("Add stickers") { collectionAddID=id }
                            .font(.system(size:15,weight:.semibold))
                            .foregroundStyle(browseInk).padding(.horizontal,22).frame(minHeight:44)
                            .background(browseTile,in:Capsule()).buttonStyle(.plain)
                            .accessibilityIdentifier("collection-add")
                            .padding(.bottom,selectingLibrary ? 0:82)
                    }
                } else if store.notebook.stickers.isEmpty {
                    if capture.route == .home { empty("No stickers yet", icon: "square.grid.2x2") }
                    else {
                        VStack(spacing: 14) {
                            Text("No stickers yet").font(.headline)
                            // The normal Content drawer already owns these actions in
                            // its five-item dock. Only expose the fallback when that
                            // dock is absent; duplicate camera controls make the
                            // accessible action ambiguous and clutter the empty state.
                            if !inTray || templateSelectionID != nil || layoutAfterPicker {
                                Button("Take photo") { beginTrayCapture(camera: true) }
                                Button("Photo library") { beginTrayCapture(camera: false) }
                            }
                        }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    ContentUnavailableView {
                        Label("No matching stickers", systemImage: "magnifyingglass")
                    } actions: {
                        if recent || !query.isEmpty {
                            Button("Clear filters") {
                                if inTray { trayRecentOnly = false; trayQuery = ""; traySearchFocused = false }
                                else { recentOnly = false; libraryQuery = ""; librarySearchFocused = false }
                            }
                        }
                    }
                }
            } else {
                if inTray {
                    stickerGrid(items, columns: StickerCollectionDensity.clamp(libraryColumns), inTray: true, pick: pick)
                        .scrollPosition(id: $trayAnchor)
                        .modifier(ConditionalRegion(region: .trayViewport))
                } else {
                    libraryGrid(items, pick: pick)
                }
            }
            if selectingLibrary {
                HStack {
                    let visible=Set(items.map(\.id))
                    let allSelected = !visible.isEmpty && (librarySelection == visible || (inTray && templateSelectionID == nil && librarySelection.count == min(visible.count,explicitFillRemaining ?? JournalFreeStickerImport.limit)))
                    Button(allSelected ? "Deselect all" : "Select all") {
                        if allSelected {setLibrarySelection([])}
                        else {setLibrarySelection(visible,ordered:items.map(\.id))}
                    }.buttonStyle(.plain).font(.system(size:13,weight:.semibold))
                        .accessibilityIdentifier("sticker-select-all").disabled(items.isEmpty)
                    Spacer()
                }.padding(.horizontal,22).frame(minHeight:32)
                if capture.route == .home {
                    HStack(spacing: 10) {
                        Button {
                            selectingLibrary = false
                            librarySelection.removeAll()
                        } label: {
                            MomentIcon("xmark", size: 18).frame(width: 44, height: 44)
                        }.buttonStyle(.plain).accessibilityLabel("Cancel sticker selection")
                        Spacer(minLength: 0)
                        Text("\(librarySelection.count) selected")
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(browseInk)
                        Spacer(minLength: 0)
                        Button {
                            let keys=orderedLibraryKeys(items)
                            guard (1...JournalFreeStickerImport.limit).contains(keys.count) else {
                                show(studioText("一次最多添加 30 张贴纸","Add up to 30 stickers in one batch."));return
                            }
                            beginCreation(.reuse,day:PersonalDay.today,reuse:keys)
                        } label:{MomentIcon("book.closed",size:21).frame(width:44,height:44)}
                            .buttonStyle(.plain).disabled(librarySelection.isEmpty)
                            .accessibilityLabel(studioText("贴到手帐","Add to journal"))
                            .accessibilityIdentifier("library-place-selected")
                        Menu {
                            if let activeCollection,activeCollection != StickerLibraryScope.defaultID {
                                Button("Move out of collection") {
                                    perform {
                                        try store.assignCollection(librarySelection, to: nil)
                                        librarySelection.removeAll(); selectingLibrary = false
                                        show(MomentL10n.text("Moved out of collection."))
                                    }
                                }
                            } else if activeCollection == nil {
                                Button("Default") {
                                    perform {
                                        try store.assignCollection(librarySelection, to: nil)
                                        librarySelection.removeAll(); selectingLibrary = false
                                        show(MomentL10n.text("Stickers unfiled."))
                                    }
                                }
                            }
                            ForEach(store.collections.filter { $0.id != activeCollection }) { group in
                                Button(group.name) {
                                    perform {
                                        try store.assignCollection(librarySelection, to: group.id)
                                        librarySelection.removeAll(); selectingLibrary = false
                                        show("Moved to " + group.name + ".")
                                    }
                                }
                            }
                        } label: {
                            MomentIcon("folder", size: 22).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Move selected")
                        .disabled(librarySelection.isEmpty)
                        Button {
                            let records=items.filter{librarySelection.contains($0.id)}
                            if !records.isEmpty {libraryArtRequest=LibraryStickerArtRequest(records:records)}
                        } label: {
                            MomentIcon("paintbrush.pointed",size:21).frame(width:44,height:44)
                        }.buttonStyle(.plain).accessibilityLabel(MomentL10n.text("Art"))
                            .accessibilityIdentifier("library-art-selected").disabled(librarySelection.isEmpty)
                        Button {
                            batchOutlineRequest=BatchStickerOutlineRequest(assets:librarySelection)
                        } label:{MomentIcon("square.dashed",size:21).frame(width:44,height:44)}
                            .buttonStyle(.plain).accessibilityLabel("Outline")
                            .accessibilityIdentifier("library-outline-selected").disabled(librarySelection.isEmpty)
                        Menu {
                            Button("Share images") {
                                batchStickerShare=BatchStickerShareRequest(keys:librarySelection.sorted())
                            }.accessibilityIdentifier("library-share-selected-images")
                            Button("Send work") {
                                workSend=WorkSendRequest(stickerIDs:librarySelection.sorted())
                            }.accessibilityIdentifier("library-send-selected")
                        } label: {
                            MomentIcon("square.and.arrow.up",size:21).frame(width:44,height:44).contentShape(Rectangle())
                        }.accessibilityLabel("Share selected stickers")
                            .accessibilityIdentifier("library-share-selected").disabled(librarySelection.isEmpty)
                        Button(role: .destructive) { batchRemove = true } label: {
                            MomentIcon("trash", size: 21).frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove selected (\(librarySelection.count))")
                        .disabled(librarySelection.isEmpty)
                    }
                    .padding(.horizontal, 8)
                    .foregroundStyle(browseInk)
                    .background(browseTile, in: RoundedRectangle(cornerRadius: 17))
                    .padding(.horizontal, 18).padding(.bottom, 5)
                    .confirmationDialog("Remove selected stickers from library?", isPresented: $batchRemove) {
                        Button("Remove", role: .destructive) {
                            perform {
                                try store.removeStickers(librarySelection)
                                librarySelection.removeAll(); selectingLibrary = false
                                show(MomentL10n.text("Stickers removed from library."))
                            }
                        }
                    } message: { Text("Existing placements stay in your journals.") }
                } else {
                    Button(templateSelectionID == nil ? "Add selected (\(librarySelection.count))" : "Generate (\(librarySelection.count))") {
                        guard case .paper(let day) = capture.route else { return }
                        if let id=templateSelectionID {
                            let keys=orderedLibraryKeys(items)
                            let request=JournalTemplateRequest(day:day,source:store.displayPage(day),keys:keys,initialTemplate:id)
                            librarySelection.removeAll();selectingLibrary=false;palette=false;templateSelectionID=nil
                            vectorTemplateReview=request
                            return
                        }
                        perform {
                            let previous = store.page(day).layers
                            let keys=orderedLibraryKeys(items)
                            if layoutAfterPicker {
                                if studioFillDay==day {
                                    let staged=try store.stageLayoutMedia(keys,day:day,appending:studioDraft != nil ? stagedLayoutMedia:nil)
                                    try finishStudioFill(staged,day:day)
                                    layoutAfterPicker=false;librarySelection.removeAll();selectingLibrary=false;palette=false
                                    return
                                }
                                let staged=try store.stageLayoutMedia(keys,day:day,appending:stagedLayoutMedia)
                                if calendarDraft != nil || calendarLayoutDay==day {
                                    try updateStagedLayout(staged,day:day)
                                    selection=nil;editorSession.editorInspector = .studio
                                } else {
                                    guard commitOrdinaryLayoutStage(staged,day:day,group:directImportGroup) else{return}
                                }
                                layoutAfterPicker=false
                                librarySelection.removeAll();selectingLibrary=false;palette=false
                                return
                            }
                            let inserted = try store.appendCreationMedia([],stickerIDs:keys,day:day,
                                expected:store.displayPage(day),automatic:false)
                            librarySelection.removeAll(); selectingLibrary = false; palette = false
                            finishOrdinaryImport(inserted,day:day)
                            if inserted.count==1 {show(MomentL10n.text("Stickers added."), undo: { try store.replaceLayers(previous, day: day) })}
                        }
                    }.buttonStyle(.borderedProminent).disabled(librarySelection.isEmpty || librarySelection.count > (explicitFillRemaining ?? JournalFreeStickerImport.limit))
                        .accessibilityIdentifier(templateSelectionID == nil ? "tray-add-selected" : "generate-vector-template")
                    Text("\(librarySelection.count) / \(explicitFillRemaining ?? JournalFreeStickerImport.limit)").font(.caption.monospacedDigit())
                }
            }
        }
        .onChange(of: items.map(\.id)) { _, visible in
            (inTray ? traySweep:librarySweep).abandon()
            librarySelection.formIntersection(Set(visible))
        }
        .onDisappear { (inTray ? traySweep:librarySweep).abandon();selectingLibrary = false; librarySelection.removeAll() }
    }

    private func beginTrayCapture(camera: Bool,intent:EditorPhotoImportIntent = .choose) {
        guard case .paper(let day) = capture.route else { return }
        closePalette()
        confirmingSource = false
        if camera {beginPaperCapture(day)}
        else {beginPaperCapture(day,fromLibrary:true,intent:intent)}
    }

    private var searchView: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(store.searchDays(searchText), id: \.self) { day in
                        Button {
                            searchAnchor = day
                            returnToSearch = true
                            searchOpen = false
                            open(day)
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 7) {
                                    browseDate(day)
                                    let note = store.displayPage(day).allText.trimmingCharacters(in: .whitespacesAndNewlines)
                                    if !note.isEmpty {
                                        Text(note).font(.system(size: 14))
                                            .lineLimit(2).multilineTextAlignment(.leading)
                                            .foregroundStyle(browseInk)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if !JournalBrowseContent.timelineMedia(store.displayPage(day)).isEmpty {
                                    JournalMomentArt(page: store.displayPage(day), theme: theme, store: store)
                                        .frame(width: 104, height: 76)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, minHeight: 86, alignment: .leading)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("search-journal-\(day)")
                        .id(day)
                    }
                }
                .scrollTargetLayout()
                .padding(16)
                if store.searchDays(searchText).isEmpty {
                    Text("No matching journals").font(.callout).foregroundStyle(.secondary).padding(24)
                }
            }
            .background(ivory.ignoresSafeArea())
            .scrollPosition(id: $searchAnchor)
            .searchable(text: $searchText, prompt: "Text or date")
            .onChange(of: searchText) { _, _ in searchAnchor = nil }
            .navigationTitle("Find a journal")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { searchOpen = false } } }
        }
    }

    private func empty(_ title: String, icon: String, create: Bool = true) -> some View {
        VStack(spacing: 15) {
            Text(MomentL10n.text(title)).font(.system(.callout, design: .serif)).foregroundStyle(.secondary)
            // Home always exposes the independent Write today action.
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private func paper(_ day: String) -> AnyView {
        let stagedSource = editorSession.editorInspector == .pageLayout ? layoutBaseline(day) : store.displayPage(day)
        let failedPreview=pendingDirectSave.flatMap{ $0.day==day && $0.revision==store.contentRevision && $0.source==store.displayPage(day) ? $0.preview:nil }
        var page=failedPreview ?? legacyPaperPairPreview ?? directParameterPreview ?? legacyMultiTransformPreview ?? pageStyleDraft?.previewPage ?? (calendarDraft?.day==day ? calendarDraft?.proposed:nil) ?? (layoutDraft?.day==day ? layoutDraft?.proposed:nil) ?? (studioDraft?.day==day ? studioDraft?.proposed:nil) ?? stagedSource
        if comparingBatchPhotoGrade,let draft=pageStyleDraft {page=draft.photoComparisonPage}
        if comparingPageGrade {page.pageGrade=nil}
        if let original = inlineText {
            let draft = inlineTextPreview(original,text:inlineDraft,day:day)
            if let index = page.items.firstIndex(where: { $0.id == original.id }) { page.items[index] = draft }
            else { page.items.insert(draft, at: min(inlineIndex, page.items.count)) }
        }
        if let proposal = stylePreview, let index = page.items.firstIndex(where: { $0.id == proposal.id }) {
            page.items[index] = proposal
        }
        if let proposal = editorSession.cropDraft, let index = page.items.firstIndex(where: { $0.id == proposal.id }) {
            page.items[index] = proposal
        }
        if editorSession.inspectorDay == day, let proposal = editorSession.inspectorProposal,
           let index = page.items.firstIndex(where: { $0.id == proposal.id }) {
            page.items[index] = proposal
        }
        if let proposal = legacyWidthProposal, let index = page.items.firstIndex(where: { $0.id == proposal.id }) {
            page.items[index] = proposal
        }
        if editorSession.editorInspector?.isErase == true,let id=comparingEraserID,id==selection,
           let index=page.items.firstIndex(where:{$0.id==id}) {page.items[index].eraserHistory=nil}
        let activePaper = capture.route == .paper(day)
        return AnyView(GeometryReader { workspace in
            // Keep one fit reference through drawer and keyboard height changes.
            // A width change (rotation/window resize) establishes a new workspace.
            let validReference = paperWorkspaceSize.width>100 && paperWorkspaceSize.height>240
            let reference = validReference && abs(paperWorkspaceSize.width-workspace.size.width)<1
                ? paperWorkspaceSize : CGSize(width:max(1,workspace.size.width),
                    height:workspace.size.height>240 ? workspace.size.height:max(360,workspace.size.width*1.45))
            // Paper scale belongs to the workspace, not the drawer. Opening
            // a panel only changes the visible scroll viewport.
            let fitViewport = EditorV3Geometry.workspaceFitViewport(reference)
            VStack(spacing: 0) {
                StartupDeferredView { paperHeader(day,page:page,activePaper:activePaper) }
                    .modifier(NotebookCoverChrome(motion:coverMotion,active:coverFlight != nil,reader:true))
                StartupDeferredView { AnyView(paperViewport(day,page:page,activePaper:activePaper,fitViewport:fitViewport)) }
                    .opacity(coverFlight == nil ? 1 : 0)
                    .allowsHitTesting(pendingDirectSave==nil)
                StartupDeferredView { AnyView(paperFooter(day,page:page,activePaper:activePaper)) }
                    .modifier(NotebookCoverChrome(motion:coverMotion,active:coverFlight != nil,reader:true))
            }
            .animation(JournalMotion.panel(reduced:reduceMotion),value:editorSession.editorInspector != nil)
            // Panel height transitions, not brush/slider edits, animate.
            .animation(JournalMotion.panel(reduced:reduceMotion),value:textInspectorOpen && page.items.contains(where:{$0.id==selection && $0.isText}) ? editorSession.editorInspector:nil)
            .animation(JournalMotion.panel(reduced:reduceMotion),value:editorSession.cropOriginal != nil)
            .onAppear {
                if workspace.size.width>100,workspace.size.height>240,
                   !validReference || abs(paperWorkspaceSize.width-workspace.size.width)>=1 {
                    paperWorkspaceSize=workspace.size
                }
            }
            .onChange(of: inlineText != nil || (textInspectorOpen && page.items.contains(where:{$0.id==selection && $0.isText}))) { _, active in
                if active {boardScroll.beginTextViewport()}
                else {boardScroll.endTextViewport()}
            }
            .onChange(of:workspace.size) { _, next in
                // Never freeze a transient zero-sized GeometryReader layout.
                guard next.width>100,next.height>240 else{return}
                if paperWorkspaceSize.height<=240 || abs(paperWorkspaceSize.width-next.width)>=1 {
                    paperWorkspaceSize=next
                }
            }
        }
        // Fixed and legacy free paper use the same workbench. The sheet
        // itself still owns its color, texture, geometry and export data.
        .background {
            if !notebookReaderEnvironment && !themedPaperWorkspace { paperWorkspaceChrome.ignoresSafeArea() }
        }
        .onChange(of:directGroupGestureActive) {was,active in
            if was && !active {
                let token=directGroupGesture?.token
                Task { @MainActor in
                    await Task.yield()
                    if !directGroupGestureActive,directGroupGesture?.token==token,token != nil {clearDirectGroupInteraction()}
                }
            }
        }
        .onChange(of:studioSlotGestureActive) {was,active in
            if was && !active {
                let id=calendarSlotDragID
                Task { @MainActor in
                    await Task.yield()
                    if !studioSlotGestureActive,calendarSlotDragID==id,studioSlotDragSource != nil {clearStudioSlotDrag()}
                }
            }
        }
        .onChange(of:studioSlotEditing) {_,active in if !active {clearStudioSlotDrag()}}
        .onChange(of:editorSession.editorInspector) { previous,next in
            if previous != next && previous?.isErase == true {
                textBrushSizing=false;comparingEraserID=nil;eraserCheckpoint=nil
            }
            if previous == .studio,next != .studio {studioSlotEditing=false;clearStudioSlotDrag()}
            if previous == .pageLayout,next != .pageLayout,editorSession.editorInspector==next,directLayoutGroupSelection != nil {
                clearDirectGroupInteraction();directLayoutGroupSelection=nil
                invalidateArrangementImports()
            }
        }
        .onChange(of: selection) { previous, next in
            // Ignore coalesced callbacks from a selection that has already been superseded.
            guard selection==next else{return}
            if previous != next { placementActions = nil; if next != nil {templateGroupSelected=false} }
            let keepDecorLibrary = editorSession.editorInspector == .decorLibrary && next != nil && next == decorInsertedSelection
            decorInsertedSelection=nil
            // Drafts own selection until explicitly applied or discarded.
            if layoutDraft != nil || calendarDraft != nil || studioDraft != nil || stagedLayoutMedia != nil {
                if next != nil {selection=nil}
                return
            }
            if next==nil && (paperMultiSelection != nil || activeDirectGroup != nil || templateGroupSelected || editorSession.editorInspector == .studio) {return}
            if let proposal = editorSession.inspectorProposal, proposal.id != next {
                if !commitEditorProposal(day) {
                    selection = previous
                    return
                }
            }
            if previous != next,pageStyleDraft != nil {
                if !commitEditorProposal(day) {selection=previous;return}
            }
            let fillingNewFrame=editorSession.editorInspector == .shape && page.items.contains{$0.id==next && $0.isEmptyPhotoFrame}
            let keepText=next != nil && textInspectorOpen && store.displayPage(day).items.contains{$0.id==next && $0.isText}
            if previous != next {
                if keepText,let target=store.displayPage(day).items.first(where:{$0.id==next}) {
                    if textEditCheckpoint?.id != target.id || textEditCheckpoint?.day != day {
                        textEditCheckpoint=store.textSessionCheckpoint(target.id,day:day)
                    }
                    if editorSession.editorInspector == .textErase {editorSession.editorInspector = .style}
                } else if inlineText == nil {textEditCheckpoint=nil}
            }
            if !keepDecorLibrary && !fillingNewFrame && !keepText && (editorSession.editorInspector != .layers || next == nil) {editorSession.editorInspector=nil}
        }
        .alert("Adapt legacy paper?",isPresented:Binding(get:{legacyPaperPrompt==day},set:{if !$0 {legacyPaperPrompt=nil}})) {
            Button("Fit to notebook") {
                legacyPaperPrompt=nil
                perform {
                    try store.adaptLegacyPaper(day:day)
                    selection=nil;paperZoom=1;boardReserve=nil;fitRequest=UUID()
                }
            }
            Button("Keep original",role:.cancel){legacyPaperPrompt=nil}
        } message:{Text("Fit a copy of the existing layout to this notebook’s fixed paper size. Original media are preserved and you can undo. If it cannot fit, your original page stays unchanged.")}
        .onChange(of: editing) { _, active in
            if !active {
                cancelPaperPair();templateGroupSelected=false
                paperMultiSelection=nil;paperMultiPrevious=nil
                cancelPageStyle()
                realtimePreview.clearAll();editorSession.reset()
                if page.paperRatio == nil {
                    // Legacy unbounded pages have a different reader basis.
                    boardFitting = true
                    boardScroll.cancelRebase()
                    boardReserve = nil
                    paperZoom = 1
                    fitRequest = UUID()
                }
            }
        }
        .contentShape(Rectangle())
        .offset(x: reduceMotion ? 0 : edgeBackProgress)
        .simultaneousGesture(DragGesture(minimumDistance: 20, coordinateSpace: .named("personalCapture"))
            .updating($edgeBackProgress) { value, state, transaction in
                guard canTurnReaderPage(day) else { return }
                transaction.animation = nil
                state = JournalMotion.edgeProgress(startX: value.startLocation.x, translation: value.translation,
                                                   width: capture.frames[.viewport]?.width ?? 340)
            }
            .updating($readerDragActive) { _, state, _ in state = true }
            .onChanged { value in
                if coverFlight != nil && !notebookReaderCollapsing {
                    // A vertical re-grab may reverse an opening or cancelled
                    // return, from the visible presentation progress.
                    guard notebookReaderSession,!editing,capture.route == .paper(day),!paperTouches.blocked,!paperPinching else{return}
                    _=updateNotebookReaderCollapse(day,value:value)
                    return
                }
                guard canTurnReaderPage(day) else { return }
                if readerTurnSettling {
                    // Only a horizontal re-grab owns an in-flight page turn.
                    guard abs(value.translation.width)>abs(value.translation.height)*1.5,
                          value.startLocation.x>28 else{return}
                    readerTurnToken=UUID()
                    readerMotion.interrupt()
                    readerDragBase=NotebookBrowseGeometry.regrabBase(presentation:readerMotion.sample.offset,translation:value.translation.width)
                    readerTurnSettling=false;readerPageIntent=true
                }
                if readerDragBase==0 && updateNotebookReaderCollapse(day,value:value) { return }
                updateReaderTurn(day, value: value)
            }
            .onEnded { value in
                guard !readerTurnSettling else {return}
                guard canTurnReaderPage(day) else { if notebookReaderCollapsing { cancelNotebookReaderCollapse() }; resetReaderTurn(); return }
                if notebookReaderCollapsing {
                    if NotebookBrowseGeometry.shouldFinishReturn(progress:coverMotion.sample.offset,translation:value.translation,projected:value.predictedEndTranslation) {
                        leaveNotebookReader(day)
                    } else { cancelNotebookReaderCollapse() }
                    return
                }
                if notebookReaderSession && NotebookBrowseGeometry.readerReturn(translation:value.translation,projected:value.predictedEndTranslation) && readerPageIntent != true {
                    leaveNotebookReader(day)
                    return
                }
                let width = capture.frames[.viewport]?.width ?? 340
                let edge = JournalMotion.edgeProgress(startX: value.startLocation.x, translation: value.translation, width: width)
                if value.startLocation.x <= 28 && value.translation.width > 0 {
                    if JournalMotion.shouldCompleteBack(progress: edge, projected: value.predictedEndTranslation.width, width: width) {
                        leavePaper(day)
                    }
                    resetReaderTurn()
                    return
                }
                updateReaderTurn(day, value: value)
                let translation=CGSize(width:readerDragBase+value.translation.width,height:value.translation.height)
                let projected=CGSize(width:readerDragBase+value.predictedEndTranslation.width,height:value.predictedEndTranslation.height)
                settleReaderTurn(day, commit: JournalMotion.readerPageCommit(translation:translation,projected:projected,width:max(1,boardViewport.width)))
            }, including: editing ? .none : .all)
        .onChange(of: readerDragActive) { _, active in
            if !active {
                Task { @MainActor in
                    await Task.yield()
                    if !readerDragActive && !readerTurnSettling {
                        if notebookReaderCollapsing { cancelNotebookReaderCollapse(); return }
                        if readerTurn == nil {resetReaderTurn()} else {settleReaderTurn(day, commit: false)}
                    }
                }
            }
        })
    }

    private func canTurnReaderPage(_ day: String) -> Bool {
        capture.route == .paper(day) && !editing && capture.held == nil && displayedPaperZoom <= 1.001 && readingPhoto == nil && !paperPinching && !paperTouches.blocked && (coverFlight == nil || notebookReaderCollapsing)
    }

    private func readerPaperWidth(_ page: PersonalPage, viewport: CGSize) -> CGFloat {
        let available = max(1, viewport.width - (page.paperRatio == nil ? 50 : 20))
        return page.paperRatio.map { min(available, max(1,viewport.height-60)*340/$0.height) } ?? max(100,available)
    }

    private func immersiveReaderBackground(_ day:String)->AnyView {
        AnyView(GeometryReader { geo in
            ZStack(alignment:.topLeading) {
                NotebookImmersiveBackdrop(page:store.displayPage(day),theme:theme,store:store,viewport:geo.size)
                    .id(day)
                    .modifier(NotebookReaderPageOffset(motion:readerMotion))
                if let turn=readerTurn,turn.source==day {
                    NotebookImmersiveBackdrop(page:store.displayPage(turn.destination),theme:theme,store:store,viewport:geo.size)
                        .id(turn.destination)
                        .modifier(NotebookReaderPageOffset(motion:readerMotion,base:CGFloat(turn.direction)*turn.width))
                }
            }.clipped()
        }.allowsHitTesting(false).accessibilityHidden(true))
    }

    private func readerAdjacentPaper(_ key: String, viewport: CGSize, fitViewport: CGSize) -> AnyView {
        let page = store.displayPage(key)
        let extent = page.compositionExtent()
        let board = PaperBoardGeometry(extent:extent,unit:readerPaperWidth(page,viewport:fitViewport)/max(1,extent.width))
        return AnyView(NotebookReadPaper(page:page,board:board,theme:theme,store:store,play:notebookReaderSession && !reduceMotion)
            .modifier(NotebookAuthoredArrival(recipe:page.revealRecipe,itemCount:page.items.count,enabled:false))
            .environment(\.notebookPlaybackScope,notebookReaderSession ? notebookPlaybackScope(key):nil)
            .environment(\.notebookDefaultArrivalEnabled,homeMotionEnabled)
            .frame(maxWidth:.infinity,alignment:.top)
            .padding(.top,NotebookBrowseGeometry.readerTop(height:viewport.height,paper:board.size.height,
                                                            fixed:notebookReaderSession && page.paperRatio != nil))
            .frame(width:viewport.width,height:viewport.height,alignment:.top)
            .background(notebookReaderEnvironment || themedPaperWorkspace ? Color.clear : paperWorkspaceChrome)
            .clipped())
    }

    private func updateReaderTurn(_ day:String,value:DragGesture.Value) {
        if readerPageIntent == nil {
            readerPageIntent=abs(value.translation.width)>abs(value.translation.height)*1.5 && !(value.startLocation.x<=28 && value.translation.width>0)
        }
        guard readerPageIntent == true else {return}
        let translation=CGSize(width:readerDragBase+value.translation.width,height:value.translation.height)
        let direction=JournalMotion.readerPageDirection(startX:readerDragBase==0 ? value.startLocation.x:29,translation:translation)
        let width=max(1,boardViewport.width)
        let offset=reduceMotion ? 0 : JournalMotion.readerPageOffset(translation.width,width:width)
        if let turn=readerTurn,turn.source==day,turn.direction==direction,turn.width==width {
            readerMotion.drag(offset:offset,motionEnabled:notebookReaderSession && homeMotionEnabled)
            return
        }
        let keys=store.pageKeys(store.bookRef(day))
        guard direction != 0, let index=keys.firstIndex(of:day),keys.indices.contains(index+direction) else {
            readerTurn=nil
            readerMotion.drag(offset:0,motionEnabled:notebookReaderSession && homeMotionEnabled)
            return
        }
        let turn=ReaderPageTurn(source:day,destination:keys[index+direction],direction:direction,width:width)
        if readerTurn != turn { readerTurn=turn }
        readerMotion.drag(offset:offset,motionEnabled:notebookReaderSession && homeMotionEnabled)
    }

    private func resetReaderTurn() {
        readerTurnToken=UUID();readerTurn=nil;readerMotion.reset();readerDragBase=0;readerTurnSettling=false;readerPageIntent=nil
    }

    private func settleReaderTurn(_ day:String,commit:Bool) {
        guard !readerTurnSettling else {return}
        guard let turn=readerTurn,turn.source==day else {resetReaderTurn();return}
        let advance=commit && canTurnReaderPage(day) && store.canOpen(turn.destination)
        if reduceMotion || (notebookReaderSession && !homeMotionEnabled) {resetReaderTurn();if advance {open(turn.destination,edit:false)};return}
        let token=UUID();readerTurnToken=token;readerTurnSettling=true
        let target=advance ? -CGFloat(turn.direction)*turn.width:0
        let duration=NotebookBrowseGeometry.settleDuration(offset:readerMotion.sample.offset,target:target,width:turn.width)
        readerMotion.settle(to:target,
                            duration:notebookReaderSession ? duration:0.22,
                            motionEnabled:notebookReaderSession && homeMotionEnabled) {
            guard readerTurnToken==token else {return}
            var tx=Transaction(animation:nil);tx.disablesAnimations=true
            withTransaction(tx) {
                resetReaderTurn()
                if advance && canTurnReaderPage(day) {open(turn.destination,edit:false)}
            }
        }
    }

    // Keep large editor branches out of the root's generic value and stack
    // frame. Layout order, gestures, bindings and accessibility remain unchanged.
    // Keep the primary completion action uncompressed, and move secondary
    // actions into the existing page menu before they crowd the date or Done.
    private func paperEditingHeader(_ day:String,page:PersonalPage)->AnyView {
        let canSelect = !typing && inlineText==nil && editorSession.cropOriginal==nil &&
            page.items.contains(where:{$0.locked != true})
        return AnyView(
            ViewThatFits(in:.horizontal) {
                paperEditingHeaderRow(day,page:page,showSelect:canSelect,showShare:true,menuSelect:false,minimumTitleWidth:44)
                paperEditingHeaderRow(day,page:page,showSelect:canSelect,showShare:false,menuSelect:false,minimumTitleWidth:44)
                paperEditingHeaderRow(day,page:page,showSelect:false,showShare:false,menuSelect:canSelect,minimumTitleWidth:0)
                // Accessibility text sizes or unusually narrow windows: preserve
                // the full touch targets rather than force the label to wrap.
                VStack(spacing:0) {
                    HStack(spacing:4) {
                        tool("chevron.left","Back") {leavePaper(day)}.accessibilityIdentifier("journal-back")
                        Text(store.pageLabel(day)).font(.callout.weight(.semibold)).lineLimit(1)
                            .frame(maxWidth:.infinity)
                    }
                    HStack(spacing:0) {
                        Spacer(minLength:0)
                        paperEditingActions(day,page:page,showSelect:false,showShare:false,menuSelect:canSelect)
                    }
                }.padding(.horizontal,10)
            }
        )
    }

    private func paperEditingHeaderRow(_ day:String,page:PersonalPage,showSelect:Bool,showShare:Bool,menuSelect:Bool,minimumTitleWidth:CGFloat)->some View {
        HStack(spacing:4) {
            tool("chevron.left","Back") {leavePaper(day)}.accessibilityIdentifier("journal-back")
            Text(store.pageLabel(day)).font(.callout.weight(.semibold)).lineLimit(1)
                .minimumScaleFactor(0.75).truncationMode(.tail)
                .frame(minWidth:minimumTitleWidth,idealWidth:minimumTitleWidth,maxWidth:.infinity)
            paperEditingActions(day,page:page,showSelect:showSelect,showShare:showShare,menuSelect:menuSelect)
        }
        .padding(.horizontal,10)
        .frame(minHeight:49)
    }

    private func paperEditingActions(_ day:String,page:PersonalPage,showSelect:Bool,showShare:Bool,menuSelect:Bool)->AnyView {
        AnyView(
            HStack(spacing:0) {
                if showSelect {
                    tool("checkmark.circle","Select stickers") {enterPaperMulti(day)}
                        .accessibilityIdentifier("paper-multi-open")
                }
                tool("arrow.uturn.backward","Undo edit") {
                    guard commitEditorProposal(day),finishInline(day) else {return}
                    updatePaperHistory(day,redo:false)
                // Undo finalizes an in-flight inspector slider before
                // reversing it. Otherwise the debounce interval disables
                // Undo precisely when the user is most likely to tap it.
                }.disabled(editorSession.cropOriginal != nil || editorSession.inspectorFailed ||
                    (!store.canUndoEdit && inlineText == nil && editorSession.inspectorProposal == nil))
                tool("arrow.uturn.forward","Redo edit") {
                    guard commitEditorProposal(day),finishInline(day) else {return}
                    updatePaperHistory(day,redo:true)
                }.disabled(editorSession.cropOriginal != nil || editorSession.inspectorProposal != nil || !store.canRedoEdit || inlineText != nil)
                Menu {
                    if menuSelect {
                        Button {enterPaperMulti(day)} label: {
                            Label(MomentL10n.text("Select stickers"),systemImage:"checkmark.circle")
                        }.accessibilityIdentifier("paper-multi-open")
                    }
                    if !showShare {
                        Button {exportJournal(day,pdf:false)} label: {
                            Label(MomentL10n.text("Share journal"),systemImage:"square.and.arrow.up")
                        }.accessibilityIdentifier("journal-share-editing")
                    }
                    if page.paperRatio == nil {
                        Button(studioText("适应手帐纸张","Fit to notebook paper")) {
                            guard commitEditorProposal(day),finishInline(day) else{return}
                            legacyPaperPrompt=day
                        }.accessibilityIdentifier("studio-fit-legacy-paper")
                    }
                    if page.authoredClippedItems.contains(where:{$0.locked != true}) {
                        Button(studioText("纸外素材","Artwork outside paper")) { openClippedArtwork(day) }
                            .accessibilityIdentifier("paper-clipped-artwork")
                    }
                    Button(page.paperBackground == nil ? studioText("导出为模板","Export as template") : studioText("导出模板（包含背景）","Export with background")) {exportStudio(day)}
                        .accessibilityIdentifier("studio-export")
                    if store.hasVisibleContent(day) || PageRef.isCustom(day) {
                        Button("Delete journal",role:.destructive) {
                            guard commitEditorProposal(day),finishInline(day) else{return}
                            deleteDay=day
                        }.accessibilityIdentifier("editor-delete-page")
                    }
                } label: {
                    Image(systemName:showShare && !menuSelect ? "bookmark":"ellipsis").frame(width:44,height:44)
                }.accessibilityLabel(Text(showShare && !menuSelect ? studioText("模板与页面","Template and page"):studioText("更多页面操作","More page actions")))
                .accessibilityIdentifier("studio-page-menu")
                if showShare {
                    tool("square.and.arrow.up","Share journal") {exportJournal(day,pdf:false)}
                        .accessibilityIdentifier("journal-share-editing")
                }
                Button {finishPaper(day)} label: {
                    Text(MomentL10n.text("Done")).font(.callout.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal:true,vertical:true)
                        .padding(.horizontal,12)
                        .frame(minWidth:68,minHeight:34)
                        .foregroundStyle(Color.white).background(theme.ink,in:Capsule())
                        .frame(minHeight:44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("journal-done")
                .onAppear {if activeBook != nil {JournalTrace.event("NotebookEditControlsMounted")}}
            }.fixedSize(horizontal:true,vertical:false)
        )
    }

    private func paperHeader(_ day:String,page:PersonalPage,activePaper:Bool)->AnyView {
        AnyView(
            Group {
            if activePaper && capture.held == nil && editing && paperMultiSelection == nil {
                paperEditingHeader(day,page:page)
            } else if activePaper {
            bar(capture.held != nil && !capture.selectingPlacement
                ? MomentL10n.text("↑ Other pages") : store.pageLabel(day),
                emphasize: capture.held != nil && !capture.selectingPlacement, back: {
                if capture.held != nil { capture.cancel() }
                else if paperMultiSelection != nil { exitPaperMulti(day) }
                else { leavePaper(day) }
            }) {
                if capture.held == nil {
                    if let multi=paperMultiSelection,editing {
                        HStack(spacing:8) {
                            Text(MomentL10n.format("%lld selected",multi.count)).font(.caption)
                                .accessibilityIdentifier("paper-multi-count")
                            Button(MomentL10n.text("Cancel")) {exitPaperMulti(day)}
                                .frame(minHeight:44).accessibilityIdentifier("paper-multi-cancel")
                        }
                    } else {
                        HStack(spacing: 0) {
                            Button {
                                if notebookReaderSession {beginNotebookReaderEdit(day)}
                                else {store.beginHistory(); editing = true}
                            } label: {
                                MomentIcon("pencil", size: 20).frame(width: 44, height: 44)
                            }.accessibilityLabel("Edit journal")
                                .accessibilityIdentifier("journal-reader-edit")
                            tool("square.and.arrow.up", "Share journal") { exportJournal(day, pdf: false) }
                                .accessibilityIdentifier("journal-share-direct")
                            Menu {
                                Button("Auto layout") { store.beginHistory(); editing = true; requestAutoLayout(day) }
                                Button("Send work") { workSend=WorkSendRequest(pageKeys:[day]) }
                                    .accessibilityIdentifier("journal-send-work")
                                Button("Export PDF") { exportJournal(day, pdf: true) }
                                Button("Delete journal", role: .destructive) { deleteDay = day }
                            } label: { MomentIcon("ellipsis", size: 20).frame(width: 44, height: 44) }
                            .accessibilityLabel("Journal actions")
                        }
                    }
                }
            }
            } else {
                // Preserve the scroll viewport without retaining hidden
                // tappable navigation elements in the accessibility tree.
                Color.clear.frame(height: 49).accessibilityHidden(true)
            }
            }
            .foregroundStyle(notebookReaderEnvironment ? Color.white : Color.primary)
            .transaction { if !activePaper { $0.animation = nil } }
            .personalRegion(.top)
        )
    }

    private func paperViewport(_ day:String,page:PersonalPage,activePaper:Bool,fitViewport:CGSize)->AnyView {
        AnyView(
            GeometryReader { geometry in
                ScrollViewReader { scroll in
                    let availableWidth = max(1, geometry.size.width - (page.paperRatio == nil ? 50 : 20))
                    let width = readerPaperWidth(page, viewport: fitViewport)
                    let extentItems = (paperPairSession?.source.items ?? page.items).map { item in
                        if let original = editorSession.cropOriginal, original.id == item.id { return original }
                        if let original = widthOriginal, original.id == item.id { return original }
                        return item
                    }
                    let extent = page.compositionExtent(items:extentItems,reserve:editing && paperViewDay == day ? boardReserve:nil)
                    let basisWidth = editing ? PaperBoardGeometry.basis : max(1, extent.width)
                    let board = PaperBoardGeometry(extent: extent, unit: width / basisWidth * paperZoom)
                    ZStack(alignment: .topLeading) {
                        paperContent(day, page: page, board: board, baseWidth: page.paperRatio == nil ? width : availableWidth, viewportHeight:geometry.size.height)
                            .frame(width:geometry.size.width,height:geometry.size.height)
                            .clipped()
                            .modifier(NotebookReaderPageOffset(motion:readerMotion))
                        if let turn = readerTurn, turn.source == day {
                            readerAdjacentPaper(turn.destination, viewport: geometry.size,fitViewport:fitViewport)
                                .modifier(NotebookReaderAdjacentMotion(motion:readerMotion))
                                .id(turn.destination)
                                .clipped()
                                .modifier(NotebookReaderPageOffset(motion:readerMotion,base:CGFloat(turn.direction)*turn.width))
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .frame(width: geometry.size.width,height:geometry.size.height)
                    .clipped()
                    .simultaneousGesture(SpatialTapGesture(coordinateSpace:.named("personalCapture")).onEnded { value in
                        guard notebookReaderSession,canTurnReaderPage(day),!readerDragActive,!readerTurnSettling,
                              let rect=capture.frames[.paper(day)],rect.width>1,
                              !rect.insetBy(dx:-2,dy:-2).contains(value.location) else{return}
                        leaveNotebookReader(day)
                    })
                        .onAppear { boardViewport = geometry.size }
                        .onChange(of: geometry.size) { _, value in
                            boardViewport=value
                            if inlineText != nil || (textInspectorOpen && page.items.contains(where:{$0.id==selection && $0.isText})) {
                                editorSession.inspectorReveal=UUID()
                            }
                            Task { @MainActor in
                                await Task.yield()
                                guard capture.route == .paper(day) else{return}
                                boardScroll.restoreTextViewportIfReady()
                            }
                        }
                        .onChange(of: fitRequest) { _, _ in
                            boardScroll.cancelRebase()
                            scroll.scrollTo("board-top", anchor: .topLeading)
                            Task { @MainActor in await Task.yield(); boardFitting = false }
                        }
                        .onChange(of: board) { before, after in
                            guard !boardFitting, capture.route == .paper(day) else { return }
                            // Preserve the pinch anchor, or the visible center
                            // for button zoom/edge growth. Signed extent changes
                            // and scale changes use exactly the same mapping.
                            let anchor: LayerPoint
                            if let paperPinchAnchor { anchor = paperPinchAnchor }
                            else if let frame = capture.frames[.paper(day)],
                                    let viewport = capture.frames[.viewport] {
                                let visible = frame.intersection(viewport)
                                anchor = visible.isNull || visible.isEmpty ? .center :
                                    before.logical(CGPoint(x: visible.midX - frame.minX, y: visible.midY - frame.minY))
                            } else { anchor = .center }
                            boardScroll.preserveOrigin(delta: before.scrollDelta(to: after, keeping: anchor))
                        }
                        .onChange(of: editorSession.inspectorReveal) { _, request in
                            Task { @MainActor in
                                await Task.yield()
                                guard request == editorSession.inspectorReveal, capture.route == .paper(day),
                                      capture.held == nil, transformOwner == nil,
                                      let id = selection ?? (typing ? page.items.first(where: \.isPrimary)?.id : nil),
                                      let layer = inlineText.flatMap({ $0.id == id ? $0 : nil }) ?? store.displayPage(day).items.first(where: { $0.id == id }),
                                      let paper = capture.frames[.paper(day)], let viewport = capture.frames[.viewport] else { return }
                                let center = inlineText?.id == id ? textInputCenter(layer,board:board) : board.local(layer.at)
                                let bounds = layer.rotatedSize(layer.logicalSize())
                                let revealSize = inlineText?.id == id ? textInputSize(board:board) : CGSize(width:bounds.width*board.unit,height:bounds.height*board.unit)
                                let rect = CGRect(x: paper.minX + center.x - revealSize.width/2,
                                    y: paper.minY + center.y - revealSize.height/2,
                                    width: revealSize.width, height: revealSize.height)
                                boardScroll.reveal(rect: rect, within: viewport, animated: !reduceMotion)
                            }
                        }
                        .onChange(of: capture.selectingPlacement) { _, selecting in
                            if selecting && capture.source == nil { scroll.scrollTo("sticker-canvas", anchor: .top) }
                        }
                        .onChange(of: revealPaperEnd) { _, request in
                            Task { @MainActor in
                                await Task.yield()
                                guard revealPaperEnd == request, capture.route == .paper(day),
                                      capture.held == nil, transformOwner == nil else { return }
                                // The appended objects use nextPosition; keep the
                                // original horizontal zoom and reveal the new row.
                                scroll.scrollTo("paper-content-end", anchor: .bottom)
                            }
                        }
                }
            }
            .personalRegion(.viewport)
            .accessibilityHidden(!activePaper)
            .allowsHitTesting(activePaper)
            // The text inspector reduces the visible viewport. Keep zoom
            // controls away from the selected text's delete/transform handles.
            .overlay(alignment: textInspectorOpen && selection != nil ? .topTrailing : .bottomTrailing) {
                if activePaper && capture.held == nil && !typing && inlineText == nil {
                    HStack(spacing: 0) {
                        tool("minus.magnifyingglass", "Zoom out canvas") { setBoardZoom(paperZoom / 1.35) }
                        tool("arrow.up.left.and.arrow.down.right", "Fit all content") { fitBoard(day) }
                            .accessibilityValue("\(Int((displayedPaperZoom * 100).rounded()))%")
                        tool("plus.magnifyingglass", "Zoom in canvas") { setBoardZoom(paperZoom * 1.35) }
                    }
                    .foregroundStyle(MomentGlassChrome.deep)
                    .tint(MomentGlassChrome.deep)
                    .background {NotebookControlGlass()}
                    .padding(8)
                }
            }
        )
    }

    @ViewBuilder private func paperFooter(_ day:String,page:PersonalPage,activePaper:Bool)->some View {
            if editing {
                Group {
                    if activePaper {
                        if pendingDirectSave != nil {StartupDeferredView {AnyView(directSaveRecovery(day))}}
                        else {StartupDeferredView {AnyView(paperToolbar(day, page: page))}}
                    } else {
                        // Keep the paper's viewport height and the source
                        // anchor, but not any invisible buttons or menus.
                        HStack {
                            Spacer()
                            if let source = capture.source {
                                Image(uiImage: source.thumbnail).resizable().scaledToFill()
                                    .frame(width: 33, height: 37).clipShape(.rect(cornerRadius: 3))
                                    .padding(3).background(.white, in: RoundedRectangle(cornerRadius: 4))
                                    .matchedGeometryEffect(id: source.id, in: photoMotion, isSource: false)
                                    .frame(width: 44, height: 44)
                            }
                        }
                        .padding(.horizontal, 6).padding(.vertical, 3).padding(.bottom, 7)
                        .frame(height: 57)
                        .accessibilityHidden(true).allowsHitTesting(false)
                    }
                }.transaction { if !activePaper { $0.animation = nil } }
            }
    }

    private func startVectorTemplate(_ id:String,day:String) {
        guard capture.held == nil, transformOwner == nil, editorSession.cropOriginal == nil,
              commitEditorProposal(day), finishInline(day) else { return }
        typing=false;selection=nil;editorSession.editorInspector=nil
        librarySelection.removeAll();trayQuery="";trayRecentOnly=false;trayAnchor=nil
        templateSelectionID=id;selectingLibrary=true;palette=true
    }

    private func finishOrdinaryImport(_ added:[PersonalLayer],day:String,preserveCurrentTool:Bool=false,previewedTrayCount:Int?=nil) {
        let page=store.displayPage(day)
        let ids=Set(added.map(\.id))
        let onPaper=page.items.filter{ids.contains($0.id)}
        if !onPaper.isEmpty,let group=onPaper.first?.directLayoutGroup {
            if !preserveCurrentTool || directLayoutGroupSelection != group {
                directLayoutTool = .layout;directLayoutFilter="all";directLayoutScrollID=nil
            }
            directLayoutGroupSelection=group
            selection=nil;paperMultiSelection=nil;paperMultiPrevious=nil;paperMultiOrder.removeAll()
            calendarLayoutDay=nil
            editorSession.editorInspector = .pageLayout
        } else {
            selection=onPaper.last?.id
        }
        let extra=added.count-onPaper.count
        if extra>0,previewedTrayCount != extra {
            show(studioText("纸面空间不足，素材已保留在本页素材区","Not enough space. Items are retained in this page's media tray."))
        }
    }

    private func directLayoutLibrary(_ day:String,page:PersonalPage,explicit:Set<UUID>?=nil)->some View {
        let templateIDs=page.editableTemplateMemberIDs
        let eligible=page.items.filter{$0.hasMedia && $0.locked != true && !$0.isEmptyPhotoFrame && !templateIDs.contains($0.id)}
        let groups=eligible.compactMap(\.directLayoutGroup).reduce(into:[UUID]()){ result,id in
            if !result.contains(id),eligible.contains(where:{$0.directLayoutGroup==id}) {result.append(id)}
        }
        let group=directLayoutGroupSelection.flatMap{groups.contains($0) ? $0:nil} ?? (groups.count==1 ? groups.first:nil)
        let selected=selection.flatMap{id in eligible.contains(where:{$0.id==id}) ? Set([id]):nil}
            ?? (group==nil && eligible.count==1 ? Set(eligible.map(\.id)):nil)
        let members:Set<UUID> = explicit.map{$0.intersection(Set(eligible.map(\.id)))} ?? selected ?? Set(eligible.filter{ item in
            if let group {return item.directLayoutGroup==group}
            return false
        }.map(\.id))
        let lockedMember=explicit==nil && group.map{g in page.items.contains{$0.directLayoutGroup==g && $0.locked == true}} == true
        return VStack(alignment:.leading,spacing:8) {
            if lockedMember {
                Text(studioText("锁定素材不参与移动；解锁后可重新排版。","Locked items stay in place. Unlock them to reflow."))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            if !members.isEmpty && !lockedMember {naturalLayoutMenu(day,page:page,ids:members)}
            if explicit==nil && group==nil && selected==nil {
                Button(studioText("选择本页素材","Select page media")) {
                    enterPaperMulti(day)
                    editorSession.editorInspector = .pageLayout
                }.frame(minHeight:44)
                layoutSourceMenu(day)
            } else if explicit==nil && activeDirectGroup != nil && directLayoutTool != .layout {
                StartupDeferredView {AnyView(directGroupParameters(day,page:page,ids:members))}
            } else {
            if explicit==nil,let group,!lockedMember {
                HStack(spacing:12) {
                    layoutSourceMenu(day,group:group)
                    collageFillMenu(day,ids:members,groupDefault:true)
                }
            }
            JournalDirectLayoutLibrary(page:page,ids:members,ink:theme.ink,choose:{choice in
                guard flushDirectParameter(day) else{return}
                let source=store.displayPage(day)
                if explicit==nil,let group,source.items.contains(where:{$0.directLayoutGroup==group && $0.locked == true}) {
                    show(studioText("请先解锁排版中的素材","Unlock the layout members before reflowing."));return
                }
                do {
                    let next=try JournalDirectLayout.reflow(source,ids:members,choice:choice)
                    commitDirectSave(day,source:source,preview:next,action:{
                        try store.applyDirectLayout(choice,ids:members,day:day,expected:source)
                    },success:{
                        directLayoutGroupSelection=store.displayPage(day).items.first(where:{members.contains($0.id)})?.directLayoutGroup
                        paperMultiSelection=nil;paperMultiPrevious=nil;paperMultiOrder.removeAll()
                        selection=nil;directLayoutTool = .layout
                        layoutFailure=nil
                    })
                } catch {show(error.localizedDescription)}
            },ratioFilter:$directLayoutFilter,scrollID:$directLayoutScrollID)
            }
        }
    }

    private func naturalLayoutMenu(_ day:String,page:PersonalPage,ids:Set<UUID>)->some View {
        VStack(alignment:.leading,spacing:4) {
            JournalNaturalCompositionPicker(page:page,ids:ids) { composition in
                guard flushDirectParameter(day) else{return}
                let base=store.displayPage(day)
                do {
                    try store.applyNaturalComposition(composition,ids:ids,day:day,expected:base)
                    directLayoutGroupSelection=nil
                    if ids.count==1 {selection=ids.first}
                    else {
                        paperMultiSelection=ids
                        paperMultiOrder=base.items.filter{ids.contains($0.id)}.map(\.id)
                    }
                } catch {show(error.localizedDescription)}
            }
            if page.items.filter({ids.contains($0.id)}).allSatisfy({$0.previousCollage != nil}) {
                Button(studioText("恢复上次拼图","Restore previous collage")) {
                    guard flushDirectParameter(day) else{return}
                    let base=store.displayPage(day)
                    do {
                        try store.restoreCollage(ids:ids,day:day,expected:base)
                        directLayoutGroupSelection=store.displayPage(day).items.first{ids.contains($0.id)}?.directLayoutGroup
                        paperMultiSelection=nil;paperMultiPrevious=nil;paperMultiOrder.removeAll()
                        selection=nil;directLayoutTool = .layout
                    } catch {show(error.localizedDescription)}
                }.frame(minHeight:44).accessibilityIdentifier("layout-restore-collage")
            }
        }
    }

    private func collageFillMenu(_ day:String,ids:Set<UUID>,groupDefault:Bool)->some View {
        Menu {
            Button(studioText("填满","Fill frame")) {changeCollageFill(day,ids:ids,contain:false,groupDefault:groupDefault)}
            Button(studioText("完整显示","Show full image")) {changeCollageFill(day,ids:ids,contain:true,groupDefault:groupDefault)}
            if !groupDefault {
                Button(studioText("恢复组默认","Use collage default")) {changeCollageFill(day,ids:ids,contain:nil,groupDefault:false)}
            }
        } label:{
            Text(studioText("显示方式","Image fit")).font(.caption.weight(.medium)).frame(minHeight:44)
        }.accessibilityIdentifier(groupDefault ? "collage-group-fit":"collage-item-fit")
    }

    private func changeCollageFill(_ day:String,ids:Set<UUID>,contain:Bool?,groupDefault:Bool) {
        guard flushDirectParameter(day) else{return}
        let source=store.displayPage(day)
        perform {try store.setCollageContain(contain,ids:ids,groupDefault:groupDefault,day:day,expected:source)}
    }

    private func directGroupParameters(_ day:String,page:PersonalPage,ids:Set<UUID>)->some View {
        let source=store.displayPage(day)
        let first=source.items.first{ids.contains($0.id)}
        let bounds=JournalDirectLayout.groupBounds(source,ids:ids)
        let paper=JournalDirectLayout.usablePaper(source)
        let x=Double((bounds.minX-paper.minX)/max(1,paper.width-bounds.width))
        let y=Double((bounds.minY-paper.minY)/max(1,paper.height-bounds.height))
        return VStack(spacing:8) {
            switch directLayoutTool {
            case .gap:
                directParameterSlider(day,ids:ids,parameter:.gap,initial:first?.directLayoutGap ?? Double(JournalDirectLayout.gap(for:bounds,count:ids.count)),range:0...24)
            case .margin:
                directParameterSlider(day,ids:ids,parameter:.margin,initial:first?.directLayoutMargin ?? 11.9,range:0...60)
            case .corner:
                directParameterSlider(day,ids:ids,parameter:.corner,initial:first?.cornerFraction ?? 0.04,range:0...0.35)
            case .size:
                directParameterSlider(day,ids:ids,parameter:.size,initial:JournalDirectLayout.sizeFraction(source,ids:ids),range:0.01...1)
            case .position:
                directPositionPanel(day,ids:ids,x:x,y:y)
            case .shape:
                HStack {
                    ForEach(0..<4,id:\.self) {index in
                        Button {
                            guard flushDirectParameter(day) else{return}
                            let base=store.displayPage(day)
                            do {
                                let next=try JournalDirectLayout.styled(base,ids:ids,parameter:.shape,value:Double(index))
                                commitDirectSave(day,source:base,preview:next,action:{
                                    try store.applyDirectLayoutParameter(.shape,value:Double(index),ids:ids,day:day,expected:base)
                                })
                            } catch {show(error.localizedDescription)}
                        } label:{
                            VStack {
                                Image(systemName:["rectangle","square","circle","rectangle.roundedtop"][index])
                                Text([studioText("原形","Original"),studioText("方形","Square"),studioText("圆形","Circle"),studioText("圆角","Rounded")][index]).font(.caption2)
                            }.frame(minWidth:52,minHeight:44)
                        }.buttonStyle(.plain)
                    }
                }
            case .layout:EmptyView()
            }
        }.id(directLayoutTool)
    }

    private func directPositionPanel(_ day:String,ids:Set<UUID>,x:Double,y:Double)->some View {
        HStack(spacing:12) {
            VStack(spacing:4) {
                ForEach(0..<3,id:\.self) {row in
                    directPositionRow(day,ids:ids,row:row)
                }
            }
            VStack(spacing:8) {
                HStack {
                    directPositionStep(day,ids:ids,icon:"chevron.left",x:max(0,x-0.03),y:nil)
                    directPositionStep(day,ids:ids,icon:"chevron.right",x:min(1,x+0.03),y:nil)
                }
                HStack {
                    directPositionStep(day,ids:ids,icon:"chevron.up",x:nil,y:max(0,y-0.03))
                    directPositionStep(day,ids:ids,icon:"chevron.down",x:nil,y:min(1,y+0.03))
                }
            }.buttonStyle(.plain)
        }
    }
    private func directPositionRow(_ day:String,ids:Set<UUID>,row:Int)->some View {
        HStack(spacing:4) {
            ForEach(0..<3,id:\.self) {col in
                directPositionButton(day,ids:ids,row:row,col:col)
            }
        }
    }
    private func directPositionButton(_ day:String,ids:Set<UUID>,row:Int,col:Int)->some View {
        let x=Double(col)/2.0
        let y=Double(row)/2.0
        let label=studioText("对齐","Align")+" "+String(row+1)+" "+String(col+1)
        let identifier="direct-position-\(row)-\(col)"
        let alignment=alignmentForPosition(row,col)
        return Button {
            applyDirectPosition(day,ids:ids,x:x,y:y)
        } label:{
            Image(systemName:"rectangle.fill")
                .font(.system(size:12))
                .frame(width:32,height:32,alignment:alignment)
                .padding(6)
                .background(theme.ink.opacity(0.06),in:RoundedRectangle(cornerRadius:6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim:label))
        .accessibilityIdentifier(identifier)
    }
    private func directPositionStep(_ day:String,ids:Set<UUID>,icon:String,x:Double?,y:Double?)->some View {
        Button {applyDirectPosition(day,ids:ids,x:x,y:y)} label:{
            Image(systemName:icon).frame(minWidth:44,minHeight:44)
        }
    }

    private func alignmentForPosition(_ row:Int,_ col:Int)->Alignment {
        Alignment(horizontal:col==0 ? .leading:col==1 ? .center:.trailing,
                  vertical:row==0 ? .top:row==1 ? .center:.bottom)
    }
    private func applyDirectPosition(_ day:String,ids:Set<UUID>,x:Double?,y:Double?) {
        let source=store.displayPage(day)
        do {
            let next=try JournalDirectLayout.positioned(source,ids:ids,x:x,y:y)
            commitDirectSave(day,source:source,preview:next,action:{try store.applyDirectLayoutPosition(x:x,y:y,ids:ids,day:day,expected:source)})
        } catch {show(error.localizedDescription)}
    }
    private func directParameterSlider(_ day:String,ids:Set<UUID>,parameter:JournalDirectLayout.Parameter,initial:Double,range:ClosedRange<Double>)->some View {
        VStack(spacing:6) {
            HStack {
                Text(directLayoutTool.title).font(.caption)
                Spacer()
                Text(String(format:"%.0f", (directParameterValue ?? initial)*(parameter == .size || parameter == .corner ? 100:1))).font(.caption.monospacedDigit())
            }
            if parameter == .gap || parameter == .margin {
                Text(studioText("调整将重新整理当前排版，可撤销","Adjusting will reflow this layout. Undo is available.")).font(.caption2).foregroundStyle(.secondary)
            }
            if directParameterLimited {
                Text(studioText("已达到当前素材的调整边界","Reached the limit for these items"))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Slider(value:Binding(get:{min(range.upperBound,max(range.lowerBound,directParameterValue ?? initial))},set:{value in
                guard editing,capture.route == .paper(day),editorSession.editorInspector == .pageLayout,
                      !confirmingDraftExit,value.isFinite else{return}
                if let source=directParameterSource {
                    guard directParameterCommit?.day==day,directParameterCommit?.ids==ids,directParameterCommit?.parameter==parameter else{return}
                    if let next=try? JournalDirectLayout.styled(source,ids:ids,parameter:parameter,value:value) {
                        directParameterValue=parameter == .size ? JournalDirectLayout.sizeFraction(next,ids:ids):value;directParameterPreview=next
                        directParameterLimited=parameter == .size && abs((directParameterValue ?? value)-value)>0.001
                    } else {directParameterLimited=true}
                } else {
                    // VoiceOver and keyboard step adjustments may not issue
                    // a drag begin/end pair. Commit that discrete step directly.
                    let source=store.displayPage(day)
                    if let next=try? JournalDirectLayout.styled(source,ids:ids,parameter:parameter,value:value) {
                        directParameterLimited=false
                        commitDirectSave(day,source:source,preview:next,action:{try store.applyDirectLayoutParameter(parameter,value:value,ids:ids,day:day,expected:source)})
                    } else {directParameterLimited=true}
                }
            }),in:range,onEditingChanged:{active in
                if active {
                    guard editing,capture.route == .paper(day),editorSession.editorInspector == .pageLayout,
                          pendingDirectSave==nil else{return}
                    directParameterLimited=false
                    directParameterSource=store.displayPage(day)
                    directParameterCommit=DirectParameterCommit(day:day,ids:ids,parameter:parameter,revision:store.contentRevision)
                } else if directParameterCommit?.day==day,directParameterCommit?.ids==ids,directParameterCommit?.parameter==parameter {_ = flushDirectParameter(day)}
            }).accessibilityIdentifier("direct-parameter-"+directLayoutTool.rawValue)
        }.padding(.horizontal,8)
    }

    // 52.1 physical-device crash: opening the layout dock exhausted the
    // main thread's stack inside Menu.init. Build this leaf from small
    // values and callbacks; do not evaluate PersonalRoot inside builders.
    @inline(never)
    private func directGroupDock(_ day:String)->AnyView {
        EditorStackProbe.check("direct group dock")
        let group=activeDirectGroup
        let canDelete=group.map { id in
            !store.displayPage(day).items.contains{$0.directLayoutGroup==id && $0.locked == true}
        } ?? false
        let groups=store.displayPage(day).items.compactMap{item in item.locked == true ? nil:item.directLayoutGroup}.reduce(into:[UUID]()){list,id in
            if !list.contains(id) {list.append(id)}
        }
        return AnyView(DirectGroupDockSurface(
            tool:directLayoutTool,ink:theme.ink,canDelete:canDelete,groups:groups,selectedGroup:group,
            selectGroup:{selectLayoutGroup($0,day:day)},
            deleteConfirm:$directGroupDeleteConfirm,
            choose:{ tool in
                guard flushDirectParameter(day) else{return}
                clearDirectGroupInteraction()
                directLayoutTool=tool
            },
            deselect:{closeEditorInspector(day)},
            remove:{removeSelectedDirectGroup(day)}))
    }

    @inline(never)
    private func removeSelectedDirectGroup(_ day:String) {
        guard let group=activeDirectGroup else{return}
        let source=store.displayPage(day)
        guard !source.items.contains(where:{$0.directLayoutGroup==group && $0.locked == true}) else{return}
        var next=source
        next.items.removeAll{$0.directLayoutGroup==group}
        commitDirectSave(day,source:source,preview:next,action:{
            try store.removeDirectLayoutGroup(group,day:day,expected:source)
        },success:{closeEditorInspector(day)})
    }

    private struct DirectGroupDockSurface:View {
        let tool:DirectGroupTool
        let ink:Color
        let canDelete:Bool
        let groups:[UUID]
        let selectedGroup:UUID?
        let selectGroup:(UUID)->Void
        @Binding var deleteConfirm:Bool
        let choose:(DirectGroupTool)->Void
        let deselect:()->Void
        let remove:()->Void

        var body:some View {
            HStack(spacing:2) {
                ForEach(DirectGroupTool.allCases.filter{[.layout,.gap,.corner].contains($0)},id:\.self) { item in
                    Button {choose(item)} label:{
                        EditorV3DockGlyph(icon:item.icon,title:item.title,active:tool==item,ink:ink)
                            .frame(width:58,height:48)
                    }.buttonStyle(.plain).accessibilityLabel(item.title)
                        .accessibilityIdentifier("direct-group-tool-"+item.rawValue)
                }
                more
                Button(action:deselect) {
                    EditorV3DockGlyph(icon:"xmark.circle",title:"Deselect",active:false,ink:ink)
                        .frame(width:58,height:48).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(MomentL10n.text("Deselect"))
            }
            .confirmationDialog(studioText("删除整个排版？","Delete the entire layout?"),isPresented:$deleteConfirm,titleVisibility:.visible) {
                Button(studioText("删除","Delete"),role:.destructive,action:remove)
                Button(studioText("取消","Cancel"),role:.cancel){}
            } message:{
                Text(studioText("将删除纸面上的这一组素材，原始收藏不会被删除。可撤销。","Removes this group from the paper, not your collected originals. You can undo."))
            }
        }

        private var more:some View {
            Menu {
                if groups.count>1 {
                    Menu(studioText("选择排版组","Choose layout group")) {
                        ForEach(Array(groups.enumerated()),id:\.element) {index,id in
                            Button {selectGroup(id)} label:{
                                Label(studioText("排版","Layout")+" "+String(index+1),systemImage:selectedGroup==id ? "checkmark.circle":"circle")
                            }
                        }
                    }
                }
                Button {choose(.shape)} label:{
                    Label(studioText("形状","Shape"),systemImage:"square.on.circle")
                }
                Button(role:.destructive){deleteConfirm=true} label:{
                    Label(studioText("删除整组","Delete layout"),systemImage:"trash")
                }.disabled(!canDelete)
            } label:{
                EditorV3DockGlyph(icon:"ellipsis",title:studioText("更多","More"),active:tool == .shape,ink:ink)
                    .frame(width:58,height:48)
            }.accessibilityIdentifier("direct-group-more")
        }
    }

    private func requestAutoLayout(_ day: String,tab:JournalCompositionTab = .layouts) {
        guard capture.held == nil, transformOwner == nil, editorSession.cropOriginal == nil,
              commitEditorProposal(day), finishInline(day) else { return }
        let page = store.displayPage(day)
        if tab != .paper,let id=selection,let group=page.items.first(where:{$0.id==id && $0.locked != true})?.directLayoutGroup,!JournalDirectLayout.members(page,group:group).isEmpty {
            directLayoutGroupSelection=group;directLayoutTool = .layout
            selection=nil;paperMultiSelection=nil;paperMultiPrevious=nil;paperMultiOrder.removeAll()
            calendarLayoutDay=nil;editorSession.editorInspector = .pageLayout
            return
        }
        if tab != .paper,let id=selection,page.items.contains(where:{$0.id==id && $0.hasMedia && $0.locked != true}) {
            enterPaperMulti(day)
            guard paperMultiSelection?.contains(id)==true else{return}
            editorSession.editorInspector = .pageLayout
            return
        }
        typing=false;selection=nil
        if tab == .paper {beginPageStyle(day,selected:[],paperOnly:true);return}
        let groups=page.items.filter{$0.hasMedia && $0.locked != true}.compactMap(\.directLayoutGroup).filter{!JournalDirectLayout.members(page,group:$0).isEmpty}
        directLayoutTool = .layout
        if let id=directLayoutGroupSelection,!groups.contains(id) {directLayoutGroupSelection=nil}
        if directLayoutGroupSelection==nil {directLayoutGroupSelection=groups.last}
        if page.items.isEmpty || page.calendarSheet != nil || page.paperRatio != nil {editorSession.editorInspector = .pageLayout;return}
        if !page.items.contains(where:{$0.isSticker && $0.locked != true}) && !page.items.contains(where:{$0.isPhoto && $0.locked != true}) {
            editorSession.editorInspector=nil
            layoutAfterPicker=true;librarySelection.removeAll();selectingLibrary=true;palette=true
        } else {editorSession.editorInspector = .pageLayout}
    }

    private func exportJournal(_ day: String, pdf: Bool) {
        guard !promptBeforeDraftExit(day,{exportJournal(day,pdf:pdf)}) else{return}
        guard !editing || (commitEditorProposal(day) && finishInline(day)) else{return}
        perform {
            let page = store.displayPage(day)
            var keys=Set(page.items.filter { $0.hasMedia && $0.templateStickerTrim==nil }.map(\.sticker))
            if let background=page.paperBackground {keys.insert(background.still)}
            let trimmed=page.items.filter { $0.isSticker && $0.templateStickerTrim != nil }
            struct CropKey:Hashable { let media:String;let trim:TemplateStickerTrim }
            var cropCache:[CropKey:UIImage]=[:]
            var trimmedImages:[UUID:UIImage]=[:]
            var images:[String:UIImage]=[:]
            // Original immutable media is export authority; allocate bounded
            // decoded variants, cropping original pixels before downsampling.
            let variantCount=keys.count+Set(trimmed.compactMap { layer in
                layer.templateStickerTrim.map { CropKey(media:layer.sticker,trim:$0) }
            }).count
            let maxSide=min(2160,max(128,Int(sqrt(16_000_000.0/Double(max(1,variantCount))))))
            for key in keys {
                guard let bytes=store.bytes(key) else { throw PersonalStorageError.invalid }
                images[key]=try StickerShareExport.decode(bytes,maximum:maxSide)
            }
            for layer in trimmed {
                guard let trim=layer.templateStickerTrim else { throw PersonalStorageError.invalid }
                let key=CropKey(media:layer.sticker,trim:trim)
                if let cached=cropCache[key] { trimmedImages[layer.id]=cached }
                else {
                    let cropped=try autoreleasepool { try store.exportTrimmedSticker(layer,maximum:maxSide) }
                    cropCache[key]=cropped;trimmedImages[layer.id]=cropped
                }
            }
            let image=try JournalExport.render(day:day,page:page,theme:theme,images:images,
                pageTitle:PageRef.isCustom(day) ? store.pageLabel(day):nil,trimmedImages:trimmedImages)
            var preview = JournalExportPreview(day: PageRef.isCustom(day) ? store.pageLabel(day) : day, image:image,pdf:pdf,workPageKey:day,sectionRects:JournalExport.sectionRects(page:page,image:image))
            // Ordinary collages are real editable pages too; do not require a
            // studio recipe to expose the existing frame-by-frame exporter.
            let hasMotion=page.paperBackground?.movie != nil || page.items.contains {
                $0.motionPaused != true && ($0.photoMovie != nil || $0.dynamicSticker?.valid == true || ($0.decorationMotion?.valid == true && $0.decorationMotion?.paused == false))
            }
            preview.pendingMotionCount=page.items.filter{$0.deferredMotion != nil}.count
            if preview.pendingMotionCount==0,page.fixedBounds != nil && (page.studio != nil || hasMotion) {
                preview.movie = { [store,theme,images,trimmedImages] in
                    try await StudioMovie.export(page:page,store:store,theme:theme,images:images,trim:trimmedImages)
                }
            }
            journalExportPreview=preview
        }
    }

    private var displayedPaperZoom: CGFloat {
        paperZoom
    }

    private func setBoardZoom(_ zoom: CGFloat) {
        guard capture.held == nil, transformOwner == nil, !typing, inlineText == nil else { return }
        if case .paper(let day)=capture.route,store.displayPage(day).paperRatio != nil {
            paperZoom=min(3,max(1,zoom))
        } else {paperZoom=min(4,max(0.00001,zoom))}
    }

    private func fitBoard(_ day: String) {
        guard finishInline(day), capture.held == nil, transformOwner == nil else { return }
        typing = false; selection = nil
        boardFitting = true
        boardScroll.cancelRebase()
        paperPinchAnchor = nil
        let page=store.displayPage(day)
        let extent=page.compositionExtent(fitted:editing)
        paperViewDay = day; boardReserve = editing && page.paperRatio == nil ? extent : nil
        if page.paperRatio != nil {
            paperZoom = 1
            fitRequest = UUID()
            return
        }
        let fitted = PaperBoardGeometry.fitZoom(extent: extent, viewport: boardViewport,
                                                baseWidth: max(100, boardViewport.width - 50))
        paperZoom = editing ? fitted : min(4, max(0.00001, fitted * extent.width / PaperBoardGeometry.basis))
        fitRequest = UUID()
    }

    private func growBoard(_ day: String, dx: CGFloat, dy: CGFloat, holding: Bool = false) {
        guard store.displayPage(day).paperRatio == nil,editing, capture.route == .paper(day), (holding ? capture.isTracking && capture.held != nil : capture.held == nil), transformOwner == nil,
              inlineText == nil, !typing else { return }
        let current = store.displayPage(day).boardExtent(reserve:boardReserve)
        let chunk = max(340, min(3400, 340 / max(0.1, paperZoom)))
        let limit: CGFloat = 340_000
        let minX = max(-limit, current.minX + min(0, dx) * chunk)
        let minY = max(-limit, current.minY + min(0, dy) * chunk)
        let maxX = min(limit, current.maxX + max(0, dx) * chunk)
        let maxY = min(limit, current.maxY + max(0, dy) * chunk)
        guard maxX > minX, maxY > minY else { return }
        let next = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        if next != current { boardReserve = next }
    }

    private func paperContent(_ day: String, page: PersonalPage, board: PaperBoardGeometry, baseWidth: CGFloat, viewportHeight: CGFloat) -> some View {
        let centered = notebookReaderSession && !editing && page.paperRatio != nil && capture.held == nil && paperZoom <= 1.001
        let top = NotebookBrowseGeometry.readerTop(height:viewportHeight,paper:board.size.height,fixed:centered)
        return ScrollView([.vertical, .horizontal]) {
            VStack(alignment: .center, spacing: 12) {
                if capture.selectingPlacement {
                    Text("Tap a spot for the sticker.").font(.caption).foregroundStyle(theme.ink)
                }
                if editing || page.hasContent || PageRef.isCustom(day) || capture.held != nil {
                    if editing,page.fixedBounds != nil {
                        if page.studio==nil,studioDraft==nil,calendarDraft==nil,layoutDraft==nil {
                            // Normal fixed paper: only affected object leaves
                            // and the selection/arrangement overlay observe poses.
                            canvas(day,page:page,board:board,localizedTransforms:true).id("sticker-canvas")
                        } else {
                            // Structure-bearing drafts still use their exact
                            // page-local proposal, never a stale layer-only guess.
                            EditorRealtimePageSurface(presentation:realtimePreview,day:day,base:page,
                                allowGroup:directParameterPreview==nil,enabled:pendingDirectSave==nil) { preview in
                                canvas(day,page:preview,board:board)
                            }.id("sticker-canvas")
                        }
                    } else {canvas(day,page:page,board:board).id("sticker-canvas")}
                    Color.clear.frame(height: 1).padding(.top, -12)
                        .id("paper-content-end")
                        .accessibilityHidden(true)
                }
            }
            .frame(width: max(baseWidth, board.size.width), alignment: .center)
            .padding(.horizontal, page.paperRatio == nil ? 25:10).padding(.top, top).padding(.bottom, 40)
            .background {
                Color.clear.contentShape(Rectangle()).onTapGesture {
                    guard editing,!paperTouches.blocked,!paperPinching,capture.held==nil,
                          inlineText==nil,!typing,editorSession.cropOriginal==nil,
                          commitEditorProposal(day) else{return}
                    clearPaperTapSelection()
                }
            }
            .id("board-top")
            .background {
                CaptureScrollProbe { view in
                    boardScroll.connect(view)
                    boardScroll.onGrow = { dx, dy in growBoard(day, dx: dx, dy: dy) }
                    boardScroll.onHeldGrow = { dx, dy in growBoard(day, dx: dx, dy: dy, holding: true) }
                }
            }
        }
        .defaultScrollAnchor(.topLeading)
        .accessibilityIdentifier("paper-viewport")
        .scrollBounceBehavior(.always)
        .background {
            InteractionTouchProbe(gate:paperTouches,
                enabled:scenePhase == .active && !framingPaper && !typing && inlineText == nil && capture.route == .paper(day) && capture.held == nil && editorSession.cropOriginal == nil && pendingDirectSave == nil,
                pairStartsInBounds:true,
                first:{
                    selectionBeforeTouch=selection
                    selectionModeBeforeTouch=directSelection
                    studioGroupBeforeTouch = activeTemplateGroup && store.displayPage(day).studio != nil
                },
                pairBegan:{a,b in beginPaperPair(day,board:board,a:a,b:b)},
                pairChanged:{scale,translation,rotation in updatePaperPair(day,scale:scale,translation:translation,rotation:rotation)},
                pairEnded:{scale,translation,rotation,cancelled in
                    endPaperPair(day,scale:scale,translation:translation,rotation:rotation,cancelled:cancelled)
                })

        }
        // A body drag has priority on the artwork itself; toggling the native
        // scroll recognizer mid-sequence can cancel its active gesture.
        .scrollDisabled(editorSession.editorInspector?.isErase == true || framingPaper || (transformOwner != nil && objectMoveSession == nil) || objectHandleActive || (widthProposal != nil && objectMoveSession == nil) || cropGestureActive || paperPinching || capture.held != nil ||
            (notebookReaderSession && !editing && page.paperRatio != nil && displayedPaperZoom <= 1.001))
        .scrollDismissesKeyboard(inlineText != nil || typing ? .never : .interactively)
        .task(id: day) {
            guard notebookReaderSession else{return}
            do {try await Task.sleep(for:.milliseconds(400))} catch {return}
            guard !Task.isCancelled else{return}
            rememberActiveBookPage(day)
        }
        .task(id:(!editing && coverFlight==nil && readerTurn==nil && capture.held==nil) ? day:nil) {
            guard !editing,coverFlight==nil,readerTurn==nil,capture.held==nil else{return}
            do {try await Task.sleep(for:.milliseconds(140))} catch {return}
            guard !Task.isCancelled,capture.route == .paper(day) else{return}
            await store.prefetchPaperNeighbours(day,screenPixels:boardViewport.width*paperDisplayScale)
        }
    }

    private func beginPaperPair(_ day:String,board:PaperBoardGeometry,a:CGPoint,b:CGPoint) {
        guard flushDirectParameter(day),pendingDirectSave==nil else{return}
        let erasing=editorSession.editorInspector?.isErase == true
        if erasing && !editorSession.inspectorFailed {editorSession.discardProposal()}
        let mode=selectionModeBeforeTouch
        let pendingGroup=multiTransformPreview
        let pendingMove=objectMoveSession
        let pendingTranslation=move
        let pendingCorner=widthProposal
        // Use the saved page for the eventual write. Continue any visible
        // first-finger translation only when the pair owns that same object.
        cancelArrangementGesture();clearDirectGroupInteraction();resetTransform()
        guard pendingDirectSave==nil,!typing,inlineText==nil,editorSession.inspectorProposal==nil,
              let viewport=capture.frames[.viewport],let paper=capture.frames[.paper(day)],
              paper.width>0,paper.height>0,board.unit>0 else{return}
        let draftGeometry=studioGroupBeforeTouch && activeTemplateGroup && studioDraft != nil
        let source=draftGeometry ? studioWorkspacePage(day):store.displayPage(day)
        var visible=source
        if let pendingGroup,pendingGroup.items.map(\.id)==source.items.map(\.id) {visible=pendingGroup}
        if let pendingMove,pendingMove.day==day,pendingMove.revision==store.manifestRevision,
           let index=source.items.firstIndex(where:{$0.id==pendingMove.original.id && $0==pendingMove.original}) {
            if pendingMove.original.preservesStudioPhotoFrame,let pendingCorner,pendingCorner.id==pendingMove.original.id {
                visible.items[index]=pendingCorner
            } else {
                visible.items[index].at=pendingMove.board.logical(CGPoint(x:pendingMove.center.x+pendingTranslation.width,y:pendingMove.center.y+pendingTranslation.height))
            }
        } else if let pendingCorner,let index=source.items.firstIndex(where:{$0.id==pendingCorner.id}) {
            visible.items[index]=pendingCorner
        }
        func logical(_ p:CGPoint)->CGPoint {
            CGPoint(x:(viewport.minX+p.x-paper.minX)/board.unit+board.extent.minX,
                    y:(viewport.minY+p.y-paper.minY)/board.unit+board.extent.minY)
        }
        let first=logical(a),second=logical(b)
        let center=CGPoint(x:(first.x+second.x)/2,y:(first.y+second.y)/2)
        var group:Set<UUID>?
        switch mode {
        case .layout(let id):group=Set(JournalDirectLayout.members(source,group:id).map(\.id))
        case .multi(let ids):group=ids.intersection(Set(source.items.filter{$0.locked != true}.map(\.id)))
        default:break
        }
        let bounds=group.map { ids in
            let occupied=PaperBoardGeometry.occupied(visible.items.filter{ids.contains($0.id)})
            if studioGroupBeforeTouch,source.studio != nil,ids==source.editableTemplateMemberIDs {
                let transform=try? source.studioTransform(after:visible,ids:ids)
                return occupied.union(source.studioStructureBounds(transform:transform))
            }
            return occupied
        }
        let inside=bounds.map{$0.contains(first) && $0.contains(second)} ?? false
        let canEdit=editing && !erasing && calendarDraft==nil && layoutDraft==nil &&
            (studioDraft==nil || draftGeometry) && (stagedLayoutMedia==nil || draftGeometry) &&
            pageStyleDraft?.hasChanges != true && pageStyleSaveTask==nil
        let editable=Set(source.items.filter{$0.locked != true}.map(\.id))
        var slotCropID:UUID?
        let owner:PaperPairGeometry.Owner
        if canEdit,case .layout(let layoutID)=mode,browsingDirectSlots {
            let ids=Set(JournalDirectLayout.members(source,group:layoutID).map(\.id))
            let a=directGroupHit(first,page:visible),b=directGroupHit(second,page:visible)
            if let a,a==b,ids.contains(a),source.items.contains(where:{$0.id==a && $0.directLayoutGroup==layoutID && $0.isPhoto && $0.explicitPhotoFrame && $0.locked != true}) {
                slotCropID=a;owner = .object(a)
            } else {owner = .viewport}
        } else if canEdit,studioGroupBeforeTouch,source.studio != nil,group?.isEmpty == true {
            owner = inside ? .group([]):.viewport
        } else if canEdit {
            let firstHit=paperPairHit(first,page:visible,board:board)
            let secondHit=paperPairHit(second,page:visible,board:board)
            var selectedText:PaperPairGeometry.TextTarget?=nil
            if case .single(let id)=mode,let item=visible.items.first(where:{$0.id==id && $0.isText && $0.locked != true}) {
                selectedText = .init(id:id,firstInReach:paperPairTextReach(first,item:item,board:board),
                                     secondInReach:paperPairTextReach(second,item:item,board:board))
            }
            // Ordinary media pairs belong to the viewport; selected text and explicit groups retain their own contract.
            let pairEditable=group == nil ? editable.intersection(Set(source.items.filter(\.isText).map(\.id))):editable
            if group==nil,let firstHit,firstHit==secondHit,
               source.items.contains(where:{$0.id==firstHit && $0.preservesStudioPhotoFrame}) {
                slotCropID=firstHit;owner = .object(firstHit)
            } else {
                owner=PaperPairGeometry.owner(first:firstHit,second:secondHit,editable:pairEditable,group:group,
                                             insideGroup:inside,selectedText:selectedText)
            }
        } else {
            owner = .viewport
        }
        // Restore the selection existing before the tentative first drag.
        if case .single(let id)=mode {selection=id}
        else if case .none=mode {selection=nil}
        if case .object(let id)=owner,slotCropID==nil {
            paperMultiSelection=nil;paperMultiPrevious=nil;paperMultiOrder.removeAll()
            templateGroupSelected=false
            if !(selection==id && textInspectorOpen && source.items.contains(where:{$0.id==id && $0.isText})) {editorSession.editorInspector=nil}
            selection=id
        }
        var baseline=source
        let continued:Set<UUID>
        switch owner {
        case .object(let id):continued=[id]
        case .group(let ids):continued=ids
        case .viewport:continued=[]
        }
        // Keep an already visible first-finger translation if the same
        // physical target wins; commit it together with the two-finger edit.
        // Corner resizes/crops are excluded from continuation.
        if pendingCorner==nil,slotCropID==nil {
            for i in baseline.items.indices where continued.contains(baseline.items[i].id) {
                let candidate=visible.items[i]
                baseline.items[i].at=candidate.at
                baseline.items[i].scale=candidate.scale
                baseline.items[i].angle=candidate.angle
                if case .object=owner {baseline.items[i]=PaperBoardGeometry.authoredPlacement(baseline.items[i],in:source.fixedBounds)}
            }
            JournalDirectLayout.updateOuterBounds(source:source,proposed:&baseline,ids:continued)
            if !baseline.fitsPaper {baseline=source}
        }
        if let id=slotCropID,let i=baseline.items.firstIndex(where:{$0.id==id}),
           baseline.items[i].preservesStudioPhotoFrame,let current=visible.items.first(where:{$0.id==id}) {
            baseline.items[i].crop=current.crop
            selection=id
        }
        let wholeStudio:Bool
        if case .group(let ids)=owner {wholeStudio=studioGroupBeforeTouch && source.studio != nil && ids==source.editableTemplateMemberIDs}
        else {wholeStudio=false}
        if wholeStudio,continued.isEmpty {baseline.studioInstanceTransform=visible.studioInstanceTransform}
        paperPairSession=PaperPairSession(day:day,revision:store.manifestRevision,source:source,baseline:baseline,owner:owner,anchor:center,unit:board.unit,slotCropID:slotCropID,wholeStudio:wholeStudio,draftGeometry:draftGeometry)
        if baseline != source {paperPairPreview=baseline}
        if owner == .viewport {
            let local=CGPoint(x:(a.x+b.x)/2+viewport.minX-paper.minX,y:(a.y+b.y)/2+viewport.minY-paper.minY)
            paperPinchAnchor=board.logical(local)
            paperFeedback.begin(anchor:UnitPoint(x:local.x/paper.width,y:local.y/paper.height))
        }
        paperPinching=true
    }

    private func updatePaperPair(_ day:String,scale:CGFloat,translation:CGSize,rotation:Double) {
        guard let session=paperPairSession,session.day==day,paperPinching,capture.route == .paper(day) else{return}
        // A persisted revision and the frozen source are checked again at
        // commit; only unsaved studio drafts need a full equality check per sample.
        guard session.revision==store.manifestRevision,
              !session.draftGeometry || session.source==studioWorkspacePage(day) else{cancelPaperPair();return}
        if let id=session.slotCropID {
            let page:PersonalPage?
            if let i=session.baseline.items.firstIndex(where:{$0.id==id && $0.preservesStudioPhotoFrame}) {
                var candidate=session.baseline
                let item=candidate.items[i]
                let frame=CGSize(width:item.photoContentWidth*item.displayScale,height:item.photoContentHeight*item.displayScale)
                let local=EditorV3Geometry.rotatedVector(CGPoint(x:session.anchor.x-item.at.x*340,y:session.anchor.y-item.at.y*340),angle:-item.angle)
                let focus=CGPoint(x:0.5+local.x/max(1,frame.width),y:0.5+local.y/max(1,frame.height))
                candidate.items[i]=item.studioPhotoReframe(delta:CGSize(width:translation.width/session.unit,height:translation.height/session.unit),
                    frame:frame,zoom:Double(scale),focus:focus)
                page=candidate
            } else {
                page=try? JournalDirectLayout.slotCrop(session.source,id:id,anchor:session.anchor,zoom:Double(scale),translation:CGSize(width:translation.width/session.unit,height:translation.height/session.unit))
            }
            if let page {
                var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
                if paperPairPreview != page {withTransaction(transaction){paperPairPreview=page}}
            }
        } else if session.owner == .viewport {
            paperFeedback.update(zoom:paperZoom,magnification:scale,translation:translation)
        } else {
            let shift=CGSize(width:translation.width/session.unit,height:translation.height/session.unit)
            let candidate:PersonalPage?
            if session.wholeStudio,session.ids.isEmpty {
                candidate=try? session.baseline.emptyStudioTransformed(anchor:session.anchor,factor:Double(scale),
                    rotation:rotation,translation:shift)
            } else {
                candidate=try? PaperPairGeometry.transformed(session.baseline,ids:session.ids,anchor:session.anchor,
                    factor:Double(scale),rotation:{if case .object=session.owner{return rotation};return session.wholeStudio ? rotation:0}(),
                    translation:shift,allowIndependentClipping:{if case .object=session.owner{return true};return false}(),
                    allowGroupRotation:session.wholeStudio)
            }
            guard let page=candidate else{return}
            if session.wholeStudio,(try? session.source.studioTransform(after:page,ids:session.ids)) == nil {return}
            var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
            if paperPairPreview != page {withTransaction(transaction){paperPairPreview=page}}
        }
    }

    private func endPaperPair(_ day:String,scale:CGFloat,translation:CGSize,rotation:Double,cancelled:Bool) {
        guard let session=paperPairSession,session.day==day else{return}
        if !cancelled {updatePaperPair(day,scale:scale,translation:translation,rotation:rotation)}
        let proposed=paperPairPreview
        var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
        withTransaction(transaction) {
            defer {paperPairSession=nil;paperPairPreview=nil;paperFeedback.reset();paperPinching=false}
            guard !cancelled,capture.route == .paper(day),session.revision==store.manifestRevision,
                  session.source==(session.draftGeometry ? studioWorkspacePage(day):store.displayPage(day)) else{return}
            if session.owner == .viewport {
                paperZoom=session.source.paperRatio != nil ? min(3,max(1,paperZoom*scale)):min(4,max(0.00001,paperZoom*scale))
                boardScroll.preserveOrigin(delta:CGPoint(x:-translation.width,y:-translation.height))
            } else if let proposed,proposed != session.source {
                if let id=session.slotCropID {
                    commitDirectSave(day,source:session.source,preview:proposed,action:{try store.applyDirectSlotCrop(proposed,source:session.source,id:id,day:day)})
                } else {
                    finishTemplateTransform(day,source:session.source,proposed:proposed,ids:session.ids,wholeStudio:session.wholeStudio)
                }
            }
        }
        Task { @MainActor in
            await Task.yield()
            if !paperPinching {paperPinchAnchor=nil}
        }
    }

    private func paperFramingOverlay(_ day:String,size:CGSize,asset:PaperBackgroundAsset,base:PaperBackgroundFraming)->some View {
        PaperBackgroundFramingInput(size:size,base:base,preview:{liveBackgroundFrame=$0},commit:{frame in
            guard framingPaper,capture.route == .paper(day),var draft=pageStyleDraft,
                  draft.page.paperBackground==asset,(draft.page.backgroundFraming ?? .initial)==base,
                  store.displayPage(day)==draft.source else{return}
            draft.frameBackground(frame)
            // The shared page-style recovery retains this proposal if disk
            // persistence fails, offering retry/discard against the same source.
            pageStyleDraft=draft
            applyPageStyle(day)
        })
            .simultaneousGesture(LongPressGesture(minimumDuration:0.35,maximumDistance:10)
                .sequenced(before:DragGesture(minimumDistance:0)).updating($paperMotionPressed){value,state,_ in
                    if case .second(true,_) = value {state=true}
                })
            .accessibilityIdentifier("paper-background-framing")
    }

    private func canvasArtworkLayer(_ layer:PersonalLayer,day:String,size:CGSize,board:PaperBoardGeometry,index:Int,graded:Bool)->AnyView {
        // Bound each media branch before the realtime/ForEach wrappers.
        // Expanding the full paperLayer type here can overflow the device stack.
        let detached=graded || (editing && (layer.isPhoto || layer.isSticker))
        if !layer.hasMedia {
            return paperLayer(layer,image:nil,day:day,size:size,board:board,revealOrder:index,detachedChrome:detached)
        } else if let image=stagedLayoutMedia?.previewImage(layer.sticker) {
            return paperLayer(layer,image:image,day:day,size:size,board:board,revealOrder:index,detachedChrome:detached)
        } else if let image=pageStyleDraft?.art?.images[layer.sticker] {
            return paperLayer(layer,image:image,day:day,size:size,board:board,revealOrder:index,detachedChrome:detached)
        } else {
            // Selection and gesture frames must not change the decode tier.
            // The crop workspace owns its separate detail request.
            let tier:JournalPreviewTier=editing ? NotebookReaderImageBudget.editorTier(layer,unit:board.unit,
                scale:paperDisplayScale,cropping:editorSession.cropOriginal?.id == layer.id):.detail
            return AnyView(JournalPaperMedia(store:store,key:layer.sticker,tier:tier) {image in
                paperLayer(layer,image:image,day:day,size:size,board:board,revealOrder:index,detachedChrome:detached)
            })
        }
    }

    private func openReaderOriginal(_ key:String,preview:UIImage) {
        readingPhoto=JournalReadingPhoto(id:key,image:preview)
        Task { @MainActor in
            guard let image=await store.paperImage(key,tier:.detail),
                  !Task.isCancelled,readingPhoto?.id==key else{return}
            readingPhoto=JournalReadingPhoto(id:key,image:image)
        }
    }

    // Keep canvas builder branches in separate bounded view types. A single
    // expanded builder exhausts the main-thread stack on existing device pages.
    @inline(never) private func canvasPaperSurface(_ day:String,page:PersonalPage,board:PaperBoardGeometry)->AnyView {
        AnyView(Group {
            if let asset=page.paperBackground {
                PaperBackgroundSurface(asset:asset,store:store,image:studioDraft?.importedBackgroundPreview,play:studioDraft?.package == nil && capture.route == .paper(day) && !reduceMotion && (!editing || paperMotionPressed) && (readerTurn==nil || notebookReaderSession) && coverFlight==nil && !paperPinching && capture.held==nil,framing:(framingPaper ? liveBackgroundFrame:nil) ?? page.backgroundFraming ?? .initial)
                    .journalMaterial(page.paperMaterial,unit:board.unit).zIndex(-1)
            } else if let recipe=page.studio,page.paperColor==nil {StudioArtwork(recipe:recipe).journalMaterial(page.paperMaterial,unit:board.unit).zIndex(-1)}
            else if let style=page.compositionPaper {CompositionPaperSurface(style:style,board:board,visibleHeight:board.size.height).journalMaterial(page.paperMaterial,unit:board.unit).zIndex(-1)}
        })
    }

    @inline(never) private func canvasTouchSurface(_ day:String,page:PersonalPage)->AnyView {
        AnyView(Group {
            Color.clear.contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .named("personalCapture")) { point in
                    guard !paperTouches.blocked else { return }
                    if capture.selectingPlacement { capture.choosePoint(point) }
                    else if notebookReaderSession && !editing {
                        if canTurnReaderPage(day) && !readerDragActive && !readerTurnSettling {leaveNotebookReader(day)}
                    }
                    else if editing && !paperPinching && inlineText == nil && !typing && editorSession.cropOriginal == nil && commitEditorProposal(day) {clearPaperTapSelection()}
                }
                .simultaneousGesture(LongPressGesture(minimumDuration:0.35,maximumDistance:12).sequenced(before:DragGesture(minimumDistance:0))
                    .updating($paperMotionPressed){value,state,_ in if case .second(true,_) = value {state = !paperTouches.blocked}}, including:editing && page.paperBackground?.movie != nil ? .all:.subviews)
                .accessibilityLabel("Paper canvas")
                .accessibilityIdentifier(page.paperRatio == nil ? "free-paper-canvas" : "fixed-paper-canvas")
                .accessibilityAction(named: Text("Zoom in")) {
                    setBoardZoom(paperZoom * 1.35)
                }
                .accessibilityAction(named: Text("Fit all content")) { fitBoard(day) }
        })
    }

    @inline(never) private func canvasItemSurface(_ day:String,page:PersonalPage,board:PaperBoardGeometry,size:CGSize,graded:Bool,localizedTransforms:Bool,layer:PersonalLayer,index:Int,ranks:[UUID:Int])->AnyView {
        AnyView(Group {
            if !(layer.isPrimary && editing && capture.held == nil) {
                if editing && (inlineText?.id == layer.id || (graded && editorSession.cropOriginal?.id == layer.id)) {
                    // Native text controls must never be inside a colorEffect subtree.
                    EmptyView()
                } else {
                    if localizedTransforms {
                        EditorRealtimeLayerSurface(presentation:realtimePreview,day:day,base:layer,
                            allowGroup:directParameterPreview==nil,enabled:pendingDirectSave==nil,board:board,
                            allowRigid:editorSession.cropOriginal==nil && inlineText==nil && pageStyleDraft==nil && landingID != layer.id) { current in
                            canvasArtworkLayer(current,day:day,size:size,board:board,index:ranks[layer.id] ?? index,graded:graded || page.fixedBounds != nil)
                        }.zIndex(Double(index))
                    } else {
                        canvasArtworkLayer(layer,day:day,size:size,board:board,index:ranks[layer.id] ?? index,graded:graded || page.fixedBounds != nil)
                            .zIndex(Double(index))
                    }
                }
            }
        })
    }

    @inline(never) private func canvasDepthSurface(page:PersonalPage,board:PaperBoardGeometry)->AnyView {
        AnyView(Group {
            if let source=page.studioDepthSource,let depthIndex=page.studioDepthOrder,
               editorSession.cropOriginal?.id != source.id,transformOwner != source.id {
                StudioDepthPass(layer:source,board:board,store:store)
                    .zIndex(Double(depthIndex)+0.25).allowsHitTesting(false)
            }
        })
    }

    @inline(never) private func canvasPrimarySurface(_ day:String,page:PersonalPage,board:PaperBoardGeometry,size:CGSize,graded:Bool,localizedTransforms:Bool)->AnyView {
        AnyView(Group {
            if editing && capture.held == nil && (page.items.isEmpty || page.items.contains(where: \.isPrimary)) {
                // Keep the TextField at a stable structural identity when
                // the first character materializes the primary note.
                let primary = page.items.first(where: \.isPrimary) ?? emptyNote()
                if !typing && inlineText?.id != primary.id && page.items.contains(where: \.isPrimary) {
                    if localizedTransforms {
                        EditorRealtimeLayerSurface(presentation:realtimePreview,day:day,base:primary,
                            allowGroup:directParameterPreview==nil,enabled:pendingDirectSave==nil,board:board,allowRigid:false) { current in
                            paperLayer(current,image:nil,day:day,size:size,board:board,detachedChrome:graded || page.fixedBounds != nil)
                        }.zIndex(Double(page.items.firstIndex(where:\.isPrimary) ?? 0))
                    } else {
                        paperLayer(primary, image: nil, day: day, size: size, board: board,detachedChrome:graded || page.fixedBounds != nil)
                            .zIndex(Double(page.items.firstIndex(where: \.isPrimary) ?? 0))
                    }
                }
            }
        })
    }

    @inline(never) private func canvasBaseArtwork(_ day:String,page:PersonalPage,board:PaperBoardGeometry,size:CGSize,graded:Bool,localizedTransforms:Bool,rendered:[PersonalLayer],ranks:[UUID:Int])->AnyView {
        AnyView(ZStack {
            canvasPaperSurface(day,page:page,board:board)
            canvasTouchSurface(day,page:page)
            ForEach(Array(rendered.enumerated()), id: \.element.id) { index, layer in
                canvasItemSurface(day,page:page,board:board,size:size,graded:graded,localizedTransforms:localizedTransforms,layer:layer,index:index,ranks:ranks)
            }
            canvasDepthSurface(page:page,board:board)
            canvasPrimarySurface(day,page:page,board:board,size:size,graded:graded,localizedTransforms:localizedTransforms)
        }
        .background {
          if graded && page.compositionPaper == nil {
              Group {
                  if let color=page.paperColor {color.color}
                  else {PersonalPaper(theme:theme,finish:paperPreview ?? page.finish)}
              }.journalMaterial(page.basePaperMaterial,unit:board.unit)
          }
        }
        .overlay {
          if let recipe=page.studio {
              StudioMarks(recipe:recipe,replay:editorSession.editorInspector == .studio || editorSession.editorInspector == .pageMotion ? revealReplay:nil)
                  .allowsHitTesting(false)
              if studioDrawing && editing && editorSession.editorInspector == .studio {
                  StudioInk(dark:recipe.kind == .coast) {stroke in
                      guard var next=store.displayPage(day).studio else {return}
                      next.strokes=(next.strokes ?? [])+[stroke]
                      perform {try store.applyStudio(next,day:day,metadata:true)}
                  }
              }
          }
        }
        .frame(width:size.width,height:size.height)
        .modifier(JournalFixedArtworkClip(fixed:page.fixedBounds != nil))
        .journalGrade(page.pageGrade))
    }

    private func canvas(_ day: String, page: PersonalPage, board: PaperBoardGeometry,localizedTransforms:Bool=false) -> AnyView {
        // Fixed notebook pages share the read-only renderer with adjacent
        // pages. Keep the legacy/unbounded and held-capture paths unchanged.
        if notebookReaderSession && !editing && page.paperRatio != nil && capture.held == nil {
            let actions=NotebookReadActions(blank:{
                guard canTurnReaderPage(day),!readerDragActive,!readerTurnSettling else{return}
                leaveNotebookReader(day)
            },edit:{beginNotebookReaderEdit(day)},original:{layer,image in
                guard capture.route == .paper(day),!paperTouches.blocked,!paperPinching else{return}
                openReaderOriginal(layer.sticker,preview:image)
            },zoom:{setBoardZoom(paperZoom*1.35)},fit:{fitBoard(day)})
            return AnyView(PaperLiveZoom(feedback:paperFeedback) {
                NotebookReadPaper(page:page,board:board,theme:theme,store:store,
                    play:capture.route == .paper(day) && !reduceMotion && !paperPinching && coverFlight==nil && scenePhase == .active,
                    actions:actions,detail:coverFlight==nil)
                    .modifier(NotebookReaderAdjacentMotion(motion:readerMotion))
                    .personalBoard(day,board:board)
            })
        }
        return AnyView(PaperLiveZoom(feedback:paperFeedback) {
        GeometryReader { geometry in
            let size = geometry.size
            let graded=page.pageGrade?.nonNeutral != nil
            let ranks=page.revealRecipe?.ranks(in:page) ?? [:]
            let rendered=editing || page.fixedBounds == nil ? page.visiblePrintItems :
                JournalStaticCanvas.visibleItems(page.visiblePrintItems,board:board,height:size.height)
            let systemCandidates=rendered.filter{$0.decorationMotion?.systemPreset != nil && $0.decorationMotion?.paused == false}
            let activeSystemIDs=Set((editing ? systemCandidates.filter{$0.id==selection || $0.id==motionPreviewLayerID}:Array(systemCandidates.prefix(8))).map(\.id))
            let motionLoad=editing ? 1:rendered.filter { JournalPlaybackBudget.playsInReader($0) || activeSystemIDs.contains($0.id) }.count +
                (page.paperBackground?.movie == nil ? 0:1)
            ZStack {
              canvasBaseArtwork(day,page:page,board:board,size:size,graded:graded,localizedTransforms:localizedTransforms,rendered:rendered,ranks:ranks)
              if graded && editing {
                if let layer=page.items.first(where:{$0.id==editorSession.cropOriginal?.id}) {
                    JournalPaperMedia(store:store,key:layer.sticker,tier:.detail){image in
                        if let image {
                            editorCropSurface(layer,image:image,board:board,grade:page.pageGrade)
                        }
                    }.zIndex(9_991)
                }
              }
              if editing && pageStyleDraft?.hasChanges != true && pageStyleSaveTask == nil && editorSession.cropOriginal == nil {
                  if localizedTransforms {
                      EditorRealtimePageSurface(presentation:realtimePreview,day:day,base:page,
                          allowGroup:directParameterPreview==nil,enabled:pendingDirectSave==nil) { current in
                          detachedSelectionChrome(page:current,day:day,size:size,board:board,mediaOnly:false)
                      }.zIndex(9_993)
                  } else {
                      detachedSelectionChrome(page:page,day:day,size:size,board:board,mediaOnly:!graded && page.fixedBounds == nil).zIndex(9_993)
                  }
              }
                if editing && editorSession.editorInspector?.isErase == true,
                   let target=store.displayPage(day).items.first(where:{$0.id==selection && $0.locked != true &&
                       ($0.isText && editorSession.editorInspector == .textErase || !$0.isText && $0.supportsEraser && editorSession.editorInspector == .stickerErase)}) {
                    textEraseOverlay(target,day:day,board:board).zIndex(10_008)
                }
                if localizedTransforms && (activeDirectGroup != nil || activeTemplateGroup || paperPinching) {
                    EditorRealtimePageSurface(presentation:realtimePreview,day:day,base:page,
                        allowGroup:directParameterPreview==nil,enabled:pendingDirectSave==nil) { _ in
                        arrangementCanvasControls(day,board:board)
                    }.zIndex(10_009)
                } else {arrangementCanvasControls(day,board:board).zIndex(10_009)}
                if framingPaper,let asset=page.paperBackground {
                    paperFramingOverlay(day,size:size,asset:asset,base:page.backgroundFraming ?? .initial)
                        .id(asset.id).zIndex(10_010)
                }
                // Keep both the focused and the initially empty fields in the
                // unfiltered overlay, with stable identity as grade changes.
                if editing,let layer=page.items.first(where:{$0.id==inlineText?.id}) {
                    inlineField(layer,day:day,size:size,board:board,grade:page.pageGrade).zIndex(9_994)
                }
                if editing,capture.held==nil,inlineText == nil,
                   page.items.isEmpty || (typing && page.items.contains(where:\.isPrimary)) {
                    primaryField(page.items.first(where:\.isPrimary) ?? emptyNote(),day:day,size:size,board:board,grade:page.pageGrade).zIndex(9_994)
                }
                if let art = pendingArt, art.day == day {
                    let fit = PersonalCapture.fit(art.image.size, max: 108.8 * board.unit)
                    PersonalCutout(image: art.image)
                        .frame(width: fit.width, height: fit.height)
                        .position(board.local(art.point))
                        .opacity(0.82)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .zIndex(9_999)
                }
                EditorObjectAlignmentGuides(presentation:objectDragPresentation,size:size,ink:theme.ink)
                    .allowsHitTesting(false).accessibilityHidden(true).zIndex(10_000)
            }
            .overlay {
                if capture.held != nil {
                    HeldPaperBoundary(presentation: capture.presentation, ink: theme.ink, reduced: reduceMotion)
                        .allowsHitTesting(false)
                }
            }
            .environment(\.journalMotionLoad,motionLoad)
            .environment(\.journalSystemMotionIDs,activeSystemIDs)
        }
        .frame(width: board.size.width, height: board.size.height)
        .background {
            if page.pageGrade?.nonNeutral == nil && page.compositionPaper == nil {
                Group {
                    if let color = page.paperColor { color.color }
                    else { PersonalPaper(theme:theme,finish:paperPreview ?? page.finish) }
                }.journalMaterial(page.basePaperMaterial,unit:board.unit)
            }
        }
        .overlay {
            if page.paperRatio != nil {
                Rectangle().strokeBorder(theme.ink.opacity(0.12), lineWidth: 1)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .personalBoard(day, board: board)
        })
    }

    private func emptyNote() -> PersonalLayer {
        if let draft = editorSession.inspectorProposal, draft.isPrimary { return draft }
        if let template = editorSession.primaryStyleTemplate { return template }
        return blankPrimaryNote()
    }

    private func blankPrimaryNote() -> PersonalLayer {
        var note = PersonalLayer(id: PersonalPage.stableID("primary"), sticker: "", at: LayerPoint(x: 0.5, y: 38.0 / 340))
        note.kind = .text; note.primaryNote = true; note.content = ""; note.autoTextWidth = true;note.explicitTextLines=true
        let size = note.logicalSize()
        note.at = LayerPoint(x:0.5,y:(18+size.height/2)/340)
        return note
    }

    private func primaryField(_ layer: PersonalLayer, day: String, size: CGSize, board: PaperBoardGeometry,grade:ArtStudioColorGrade?=nil) -> AnyView {
        let unit = board.unit
        let logical = layer.logicalSize()
        let showArtwork = !typing && !(layer.content ?? "").isEmpty
        return AnyView(TextField("", text: Binding(
            get: { store.text(day) },
            set: { value in
                guard commitEditorProposal(day) else { return }
                perform {
                    let empty = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    if empty && !(layer.content ?? "").isEmpty { editorSession.primaryStyleTemplate = layer.reflowingText("") }
                    let existing=store.displayPage(day).items.contains(where:\.isPrimary)
                    try store.draft(value, day: day, template: editorSession.primaryStyleTemplate ?? (existing ? nil:layer))
                    if !empty { editorSession.primaryStyleTemplate = nil }
                }
            }
        ), axis: .vertical)
        .modifier(EditorV3TextInputStyle(layer:layer, unit:unit, active:typing, ink:theme.ink, showArtwork:showArtwork,grade:grade))
        .textFieldStyle(.plain)
        .focused($typing)
        .frame(width:layer.explicitTextLines == true ? min(board.size.width*0.90,max(100,logical.width*unit)):logical.width*unit,
               height:layer.explicitTextLines == true ? min(150,max(44,logical.height*unit)):logical.height*unit,alignment:.top)
        .overlay { if typing { inputTextChrome(layer,day:day,board:board) } }
        .overlay(alignment:.top) {
            if showArtwork {
                PaperObjectArt(layer:layer,image:nil,unit:unit)
                    .frame(width:logical.width*unit,height:logical.height*unit,alignment:.top)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .rotationEffect(.degrees(layer.angle))
        .modifier(EditorObjectDragPosition(presentation:objectDragPresentation,enabled:transformOwner == layer.id,center:board.local(layer.at)))
        .accessibilityLabel(Text("Write here"))
        .accessibilityIdentifier("journal-text")
        .contextMenu {
            if !(layer.content ?? "").isEmpty {
                Button("Arrange text") { typing = false; selection = layer.id }
            }
        })
    }

    /// New secondary notes reuse the existing inline edit transaction. A
    /// blank provisional note is not persisted until it contains text.
    private func addTextOnPaper(_ day: String) {
        guard capture.route == .paper(day), capture.held == nil, commitEditorProposal(day), finishInline(day) else { return }
        let page = store.displayPage(day)
        boardScroll.beginTextViewport()
        clearDirectGroupInteraction();templateGroupSelected=false;directLayoutGroupSelection=nil
        paperMultiSelection=nil;paperMultiPrevious=nil;paperMultiOrder.removeAll()
        typing = false
        editorSession.editorInspector=nil
        textEditCheckpoint=nil
        // A new title starts on the readable Text tab. Reopening an existing
        // title still uses the last chosen style tab.
        UserDefaults.standard.set(0,forKey:"moments.editor.text-style-tab.v2")
        lastTextSection = .style;inlineReturnSection = .style
        resetTransform()
        store.closeDraftGroup()
        var note = PersonalLayer(sticker: "", at: .center, kind: .text)
        note.primaryNote = false
        note.content = ""
        note.autoTextWidth = true
        note.explicitTextLines = true
        if let board=page.fixedBounds {
            let center=LayerPoint(x:0.5,y:Double(board.midY)/340)
            note.at=page.fixedFreePosition(for:note,near:center) ?? center
        } else {
            note.at = page.nextPosition(size: note.logicalSize(), topIfEmpty: true)
            note.at.x = (30 + note.logicalSize().width/2)/340
        }
        inlineIndex = page.items.count
        inlineWasNew = true
        inlineInputToken=UUID()
        inlineDraft = ""
        inlineText = note
        textEditCheckpoint=store.textSessionCheckpoint(note.id,day:day)
        selection = note.id
        editorSession.inspectorReveal = UUID()
    }

    private func beginInline(_ layer: PersonalLayer, day: String) {
        guard layer.isText, layer.locked != true, commitEditorProposal(day), finishInline(day) else { return }
        boardScroll.beginTextViewport()
        inlineReturnSection = textInspectorOpen ? (editorSession.editorInspector == .textErase ? .style : editorSession.editorInspector ?? .style) : lastTextSection
        typing = false
        editorSession.editorInspector=nil
        resetTransform()
        selection = layer.id
        store.closeDraftGroup()
        // Double-tap / direct typing must use the pre-input snapshot, not
        // establish the discard checkpoint after Done has already saved.
        if textEditCheckpoint?.id != layer.id || textEditCheckpoint?.day != day {
            textEditCheckpoint=store.textSessionCheckpoint(layer.id,day:day)
        }
        inlineIndex = store.displayPage(day).items.firstIndex(where: { $0.id == layer.id }) ?? 0
        inlineWasNew = false
        inlineInputToken=UUID()
        inlineDraft = layer.content ?? ""
        inlineText = layer
        editorSession.inspectorReveal=UUID()
    }

    private func inlineTextPreview(_ original:PersonalLayer,text:String,day:String)->PersonalLayer {
        // Existing artwork retains its layout mode and exact transform.
        // Changing content is not consent to reformat a legacy title.
        var draft=original
        draft.content=text
        return draft
    }

    @discardableResult
    private func finishInline(_ day: String) -> Bool {
        guard let original = inlineText else { return true }
        do {
            let result=try store.commitTextInput(original,text:inlineDraft,creating:inlineWasNew,day:day)
            if result==nil {selection=nil;textEditCheckpoint=nil}
            else if inlineDraft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                show(studioText("已保留原文字","Original text kept"))
            }
            store.closeDraftGroup()
            inlineFocused = false
            inlineInputToken=UUID()
            inlineText = nil
            return true
        } catch {
            show(error.localizedDescription)
            return false
        }
    }

    private func textInputSize(board:PaperBoardGeometry)->CGSize {
        // Input is a readable, upright text surface, not a transformed
        // artwork. It must remain usable at small artwork scales and angles.
        let width=max(44,min(300,min(board.size.width*0.88,max(44,boardViewport.width-24))))
        let height=max(44,min(120,boardViewport.height*0.56))
        return CGSize(width:width,height:height)
    }

    private func textInputCenter(_ layer:PersonalLayer,board:PaperBoardGeometry)->CGPoint {
        let center=board.local(layer.at),size=textInputSize(board:board)
        return CGPoint(x:min(max(size.width/2,board.size.width-size.width/2),max(size.width/2,center.x)),
                       y:min(max(size.height/2,board.size.height-size.height/2),max(size.height/2,center.y)))
    }

    private func inlineField(_ layer: PersonalLayer, day: String, size: CGSize, board: PaperBoardGeometry,grade:ArtStudioColorGrade?=nil) -> some View {
        let token=inlineInputToken
        let inputSize=textInputSize(board:board)
        return TextField("Text", text: Binding(
            get: { inlineDraft },
            set: { value in
                guard capture.route == .paper(day),inlineText?.id==layer.id,inlineInputToken==token else{return}
                inlineDraft=value
            }
        ), axis: .vertical)
            .font(.body)
            .foregroundStyle(theme.ink)
            .tint(theme.ink)
            .textFieldStyle(.plain)
            .lineLimit(1...5)
            .focused($inlineFocused)
            .padding(10)
            .frame(width:inputSize.width,height:inputSize.height,alignment:.topLeading)
            .background(ivory,in:RoundedRectangle(cornerRadius:10))
            .overlay {RoundedRectangle(cornerRadius:10).strokeBorder(theme.ink.opacity(0.18),lineWidth:1).allowsHitTesting(false)}
            .position(textInputCenter(layer,board:board))
            .accessibilityIdentifier("inline-object-text")
            .id(token)
            .onAppear {
                inlineFocused = true
                editorSession.inspectorReveal=UUID()
            }
    }

    private func inputTextChrome(_ layer:PersonalLayer,day:String,board:PaperBoardGeometry) -> some View {
        RoundedRectangle(cornerRadius:2)
            .strokeBorder(theme.ink.opacity(0.72),style:StrokeStyle(lineWidth:0.85,dash:[4,3]))
            .allowsHitTesting(false)
    }

    private func pageRevealControls(_ day:String,page:PersonalPage)->some View {
        let recipe=page.revealRecipe ?? .initial
        return VStack(alignment:.leading,spacing:4) {
            EditorInkTabs(
                values: JournalPageRevealRecipe.Effect.allCases,
                selection: recipe.effect,
                ink: theme.ink,
                title: { MomentL10n.text($0.rawValue) }
            ) { effect in
                var next = recipe
                next.effect = effect
                next.order = .layers
                if next != recipe {
                    next.stagger=nil
                    next.coastalWipe=nil
                    perform { try store.setPageReveal(next, day: day) }
                }
                selection = nil
                revealReplay = reduceMotion ? nil : UUID()
            }
            Picker("Speed",selection:Binding(get:{recipe.speed},set:{speed in
                var next=recipe;next.speed=speed;next.order = .layers
                if next != page.revealRecipe {perform {try store.setPageReveal(next,day:day)}}
                selection=nil;revealReplay=reduceMotion ? nil:UUID()
            })) {
                ForEach(JournalPageRevealRecipe.Speed.allCases,id:\.self){Text(MomentL10n.text($0.rawValue)).tag($0)}
            }.pickerStyle(.segmented).font(.caption)
            Button(studioText("重播","Replay")) {revealReplay=UUID()}
                .disabled(reduceMotion || recipe.effect == .none)
                .frame(minHeight:44)
        }
    }

    private func paperReveal(_ layer:PersonalLayer,day:String)->JournalRevealPhase {
        guard capture.route == .paper(day),capture.held == nil,!paperPinching,
              !paperTouches.blocked,selection == nil,!typing,!layer.isEmptyPhotoFrame else { return .immediate }
        if editing {
            if (editorSession.editorInspector == .pageMotion || editorSession.editorInspector == .studio),revealReplay != nil {
                return .arrival
            }
            // Returning from a draft remounts the interactive layer. Do not
            // conceal it until an entrance animation starts: the very first
            // tap after editing must resolve against the saved paper.
            return .immediate
        }
        // A notebook transition already presented the completed sheet.
        // Never start its authored arrival recipe again on a reader remount.
        return notebookReaderSession || layer.isDecoration ? .immediate:.reveal
    }

    // Both primary text and media enter here. Keep inactive modes out of
    // the caller's stack frame, including during live transform updates.
    private func paperLayer(_ layer: PersonalLayer, image: UIImage?, day: String, size: CGSize, board: PaperBoardGeometry,revealOrder:Int=0,detachedChrome:Bool=false) -> AnyView {
        let arrangementPreview = calendarDraft?.day == day || layoutDraft?.day == day || studioDraft?.day == day || stagedLayoutMedia?.day == day
        if arrangementPreview || pageStyleDraft?.hasChanges == true || pageStyleSaveTask != nil {
            return draftPaperLayer(layer,image:image,board:board,arrangementPreview:arrangementPreview)
        } else if !editing {
            return readingPaperLayer(layer,image:image,day:day,board:board,revealOrder:revealOrder)
        } else if let selected=paperMultiSelection {
            return multiPaperLayer(layer,image:image,day:day,board:board,selected:selected,detachedChrome:detachedChrome)
        } else if layer.id == editorSession.cropOriginal?.id, let image {
            return AnyView(editorCropSurface(layer, image: image, board: board))
        }
        return AnyView(editableLayer(layer,image:image,day:day,size:size,board:board,revealOrder:revealOrder,detachedChrome:detachedChrome)
            .allowsHitTesting(editorSession.cropOriginal == nil))
    }

    @inline(never) private func draftPaperLayer(_ layer:PersonalLayer,image:UIImage?,board:PaperBoardGeometry,arrangementPreview:Bool)->AnyView {
        let aspect=image.map{Double($0.size.width/max(1,$0.size.height))} ?? 1
        let logical=layer.logicalSize(aspect:aspect)
        return AnyView(PaperObjectArt(layer:layer,image:image,unit:board.unit,showCalendarSlots:editing)
            .frame(width:logical.width*board.unit,height:logical.height*board.unit,alignment:.top)
            .journalRotatedArtwork(size:CGSize(width:logical.width*board.unit,height:logical.height*board.unit),angle:layer.angle).position(board.local(layer.at))
            .allowsHitTesting(false)
            // Draft media is visible but not independently editable. Give
            // VoiceOver the real preview items without adding a tap action.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(layer.isSticker ? "Placed sticker" : "Placed photo")
            .accessibilityIdentifier("paper-object-\(layer.id.uuidString)")
            .accessibilityHidden(!arrangementPreview || (!layer.isPhoto && !layer.isSticker)))
    }

    @inline(never) private func readingPaperLayer(_ layer:PersonalLayer,image:UIImage?,day:String,board:PaperBoardGeometry,revealOrder:Int)->AnyView {
        let unit = board.unit
        let aspect = image.map { Double($0.size.width / max(1, $0.size.height)) } ?? 1
        let logical = layer.logicalSize(aspect: aspect)
        if layer.isPhoto, let image {
            return AnyView(Button {
                guard !paperTouches.blocked,!paperPinching else { return }
                if notebookReaderSession {beginNotebookReaderEdit(day)}
                else {readingPhoto = JournalReadingPhoto(id: layer.sticker, image: image)}
            } label: {
                PaperObjectArt(layer: layer, image: image, unit: unit,motionURL:motionURL(layer,day:day))
                    .journalReveal(paperReveal(layer,day:day),style:.paper,order:revealOrder,recipe:store.displayPage(day).revealRecipe,replay:(editorSession.editorInspector == .pageMotion || editorSession.editorInspector == .studio) ? revealReplay:nil)
            }
            .buttonStyle(.plain)
            .frame(width: logical.width * unit, height: logical.height * unit)
            .modifier(NotebookAuthoredLayerSample(recipe:store.displayPage(day).revealRecipe,order:revealOrder,enabled:notebookReaderSession && NotebookArrivalPolicy.eligible(layer,authored:store.displayPage(day).revealRecipe),defaultArrival:true,layer:layer))
            .journalRotatedArtwork(size:CGSize(width:logical.width*unit,height:logical.height*unit),angle:layer.angle)
            .modifier(NotebookReaderLiveLayerInertia(signal:readerMotion.layerInertia,layer:layer,order:revealOrder,enabled:notebookReaderSession && homeMotionEnabled))
            .environment(\.notebookPlaybackScope,notebookReaderSession ? notebookPlaybackScope(day).layer(layer.id):nil)
            .position(board.local(layer.at))
            .accessibilityLabel(notebookReaderSession ? "Edit journal photo":"View original photo")
            .accessibilityIdentifier(notebookReaderSession ? "notebook-reader-photo-"+layer.id.uuidString : "reader-photo-"+layer.id.uuidString)
            .contextMenu {
                if notebookReaderSession {
                    Button("View original photo") { readingPhoto=JournalReadingPhoto(id:layer.sticker,image:image) }
                }
            }
            .accessibilityAction(named:Text("View original photo")) {
                readingPhoto=JournalReadingPhoto(id:layer.sticker,image:image)
            })
        } else {
            return AnyView(PaperObjectArt(layer: layer, image: image, unit: unit,dynamicStore:capture.route == .paper(day) && !reduceMotion && !paperPinching && (readerTurn==nil || notebookReaderSession) && coverFlight==nil && capture.held==nil && JournalPlaybackBudget.playsInReader(layer) ? store:nil,playDecoration:capture.route == .paper(day) && !reduceMotion && !paperPinching && (readerTurn==nil || notebookReaderSession) && coverFlight==nil && capture.held==nil && layer.motionPaused != true)
                .journalReveal(paperReveal(layer,day:day),style:.paper,order:revealOrder,recipe:store.displayPage(day).revealRecipe,replay:(editorSession.editorInspector == .pageMotion || editorSession.editorInspector == .studio) ? revealReplay:nil)
                .frame(width: logical.width * unit, height: logical.height * unit, alignment: .top)
                .modifier(NotebookAuthoredLayerSample(recipe:store.displayPage(day).revealRecipe,order:revealOrder,enabled:notebookReaderSession && NotebookArrivalPolicy.eligible(layer,authored:store.displayPage(day).revealRecipe),defaultArrival:true,layer:layer))
                .journalRotatedArtwork(size:CGSize(width:logical.width*unit,height:logical.height*unit),angle:layer.angle)
                .modifier(NotebookReaderLiveLayerInertia(signal:readerMotion.layerInertia,layer:layer,order:revealOrder,enabled:notebookReaderSession && homeMotionEnabled))
                .environment(\.notebookPlaybackScope,notebookReaderSession ? notebookPlaybackScope(day).layer(layer.id):nil)
                .position(board.local(layer.at))
                .allowsHitTesting(false))
        }
    }

    @inline(never) private func multiPaperLayer(_ layer:PersonalLayer,image:UIImage?,day:String,board:PaperBoardGeometry,selected:Set<UUID>,detachedChrome:Bool)->AnyView {
        let unit=board.unit
        let aspect=image.map{Double($0.size.width/max(1,$0.size.height))} ?? 1
        let logical=layer.logicalSize(aspect:aspect)
        let eligible=layer.locked != true
        return AnyView(PaperObjectArt(layer:layer,image:image,unit:unit)
            .frame(width:logical.width*unit,height:logical.height*unit,alignment:.top)
            .overlay {
                if eligible && !detachedChrome {
                    RoundedRectangle(cornerRadius:3)
                        .strokeBorder(theme.ink.opacity(selected.contains(layer.id) ? 0.8:0.22),
                            style:StrokeStyle(lineWidth:1,dash:[3,3]))
                        .overlay(alignment:.topTrailing) {
                            Image(systemName:selected.contains(layer.id) ? "checkmark.circle.fill":"circle")
                                .font(.system(size:18)).foregroundStyle(theme.ink)
                                .background(.white,in:Circle())
                        }.allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .journalRotatedArtwork(size:CGSize(width:logical.width*unit,height:logical.height*unit),angle:layer.angle)
            .contentShape(JournalRotatedObjectHitShape(layer:layer,chosen:true,size:CGSize(width:logical.width*unit,height:logical.height*unit),angle:layer.angle))
            .position(board.local(layer.at))
            .onTapGesture {
                guard eligible,!paperTouches.blocked,!paperPinching else {return}
                togglePaperMulti(layer.id,day:day)
            }
            .allowsHitTesting(eligible)
            .accessibilityLabel(MomentL10n.text("Sticker layer"))
            .accessibilityIdentifier("paper-multi-layer-"+layer.id.uuidString)
            .accessibilityAddTraits(selected.contains(layer.id) ? [.isButton,.isSelected]:.isButton)
            .accessibilityAction {if eligible {togglePaperMulti(layer.id,day:day)}}
            .accessibilityHidden(!eligible))
    }

    private func editableLayer(_ layer: PersonalLayer,image:UIImage?,day:String,size:CGSize,board:PaperBoardGeometry,revealOrder:Int=0,detachedChrome:Bool=false) -> some View {
        let chosen = selection == layer.id && editing
        let unit = board.unit
        let aspect = image.map { Double($0.size.width / max(1, $0.size.height)) } ?? 1
        let logical = layer.logicalSize(aspect: aspect)
        let stamp = CGSize(width: logical.width * unit, height: logical.height * unit)
        let center = board.local(layer.at)
        let transform=DragGesture(minimumDistance:5,coordinateSpace:.named("personalCapture"))
            .updating($objectGestureActive) { _,state,transaction in
                state=true;transaction.animation=nil
            }
            .onChanged { value in
                guard !paperTouches.blocked,!paperPinching,capture.held==nil,layer.locked != true,
                      editorSession.editorInspector?.isErase != true,
                      layoutDraft==nil,calendarDraft==nil,studioDraft==nil,stagedLayoutMedia==nil,
                      (widthProposal==nil || (transformOwner==layer.id && objectMoveSession?.original.preservesStudioPhotoFrame == true)),inlineText==nil,editorSession.cropOriginal==nil,
                      editorSession.inspectorProposal==nil else { return }
                guard transformOwner==nil || transformOwner==layer.id else { return }
                guard editing, capture.route == .paper(day), paperMultiSelection == nil, activeDirectGroup == nil, !objectHandleActive,
                      board.unit.isFinite, board.unit > 0,
                      value.translation.width.isFinite, value.translation.height.isFinite else { return }
                if transformOwner==nil {
                    let page=store.displayPage(day)
                    guard let original=page.items.first(where: { $0.id == layer.id }),
                          original == layer, original.locked != true else { return }
                    let peers=page.items.filter{$0.id != layer.id}.map { item -> CGRect in
                        let imageAspect = !item.hasMedia ? 1 : store.cachedPaperImage(item.sticker).map { Double($0.size.width/max(1,$0.size.height)) } ?? 1
                        let bounds=item.rotatedSize(item.logicalSize(aspect:imageAspect))
                        let location=board.local(item.at)
                        return CGRect(x:location.x-bounds.width*unit/2,y:location.y-bounds.height*unit/2,
                                      width:bounds.width*unit,height:bounds.height*unit)
                    }.filter { [$0.minX,$0.minY,$0.width,$0.height].allSatisfy(\.isFinite) }
                    let bounds=layer.rotatedSize(logical)
                    guard [center.x,center.y,bounds.width,bounds.height,size.width,size.height].allSatisfy(\.isFinite) else { return }
                    resetTransform()
                    objectMoveSession=ObjectMoveSession(day:day,revision:store.manifestRevision,original:original,board:board,center:center,
                        bounds:bounds,paperSize:size,guides:PaperAlignment.Guides(paper:CGRect(origin:.zero,size:size),peers:peers),page:page)
                    paperTouches.claimObjectDrag()
                    transformOwner=layer.id;selection=layer.id
                }
                guard let session=objectMoveSession,session.original.id == layer.id,session.day == day,session.revision==store.manifestRevision else { return }
                let raw=value.translation
                let u=session.board.unit
                if session.original.preservesStudioPhotoFrame {
                    let frame=CGSize(width:session.original.photoContentWidth*session.original.displayScale*u,
                                     height:session.original.photoContentHeight*session.original.displayScale*u)
                    widthProposal=session.original.studioPhotoReframe(delta:raw,frame:frame)
                    return
                }
                let rect=CGRect(x:session.center.x+raw.width-session.bounds.width*u/2,
                    y:session.center.y+raw.height-session.bounds.height*u/2,width:session.bounds.width*u,height:session.bounds.height*u)
                let result=PaperAlignment.resolve(rect:rect,guides:session.guides,previous:activeAlignment)
                if result.entersGuide(from:activeAlignment) { UISelectionFeedbackGenerator().selectionChanged() }
                var next=CGSize(width:raw.width+result.dx,height:raw.height+result.dy)
                if session.original.permitsIndependentPaperClipping || session.original.supportsAuthoredMediaOverflow {
                    let desired=session.board.logical(CGPoint(x:session.center.x+next.width,y:session.center.y+next.height))
                    if let position=session.page.independentFixedPosition(for:session.original,near:desired) {
                        let local=session.board.local(position)
                        next=CGSize(width:local.x-session.center.x,height:local.y-session.center.y)
                    }
                }
                objectDragPresentation.update(translation:next,alignment:result)
            }
            .onEnded { value in
                guard transformOwner==layer.id,let session=objectMoveSession,
                      session.original.id==layer.id,session.day==day else { return }
                let raw=value.translation,u=session.board.unit
                if session.original.preservesStudioPhotoFrame {
                    let frame=CGSize(width:session.original.photoContentWidth*session.original.displayScale*u,
                                     height:session.original.photoContentHeight*session.original.displayScale*u)
                    let next=session.original.studioPhotoReframe(delta:raw,frame:frame)
                    resetTransform()
                    guard editing,capture.route == .paper(day),!paperTouches.blocked,!paperPinching,
                          capture.held==nil,selection==layer.id,session.revision==store.manifestRevision,
                          store.displayPage(day).items.contains(session.original) else{return}
                    finishObjectGesture(next,previous:session.original,day:day)
                    return
                }
                let rect=CGRect(x:session.center.x+raw.width-session.bounds.width*u/2,
                    y:session.center.y+raw.height-session.bounds.height*u/2,width:session.bounds.width*u,height:session.bounds.height*u)
                let alignment=PaperAlignment.resolve(rect:rect,guides:session.guides,previous:activeAlignment)
                let translation=CGSize(width:raw.width+alignment.dx,height:raw.height+alignment.dy)
                // Consume the session once, even if SwiftUI delivers a late
                // end/cancel from a rebuilt view. Never overwrite a newer edit.
                var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
                withTransaction(transaction) {
                    resetTransform()
                    guard editing,capture.route == .paper(day),paperMultiSelection == nil,!paperTouches.blocked,!paperPinching,
                          capture.held==nil,selection==layer.id,
                          layoutDraft==nil,calendarDraft==nil,studioDraft==nil,stagedLayoutMedia==nil,
                          let current=store.displayPage(day).items.first(where: { $0.id==layer.id }),
                          current==session.original,current.locked != true,session.revision==store.manifestRevision,
                          translation.width.isFinite,translation.height.isFinite else { return }
                    var revised=current
                    revised.at=session.board.logical(CGPoint(x:session.center.x+translation.width,y:session.center.y+translation.height))
                    guard revised.at.x.isFinite,revised.at.y.isFinite else { return }
                    let page=store.displayPage(day)
                    if (revised.permitsIndependentPaperClipping || revised.supportsAuthoredMediaOverflow),let point=page.independentFixedPosition(for:revised,near:revised.at) {
                        revised.at=point
                    } else if !revised.supportsAuthoredMediaOverflow,let paper=page.fixedBounds {
                        let box=PaperBoardGeometry.occupied([revised])
                        revised.at.x += Double(max(0,paper.minX-box.minX)+min(0,paper.maxX-box.maxX))/340
                        revised.at.y += Double(max(0,paper.minY-box.minY)+min(0,paper.maxY-box.maxY))/340
                    }
                    finishObjectGesture(revised,previous:current,day:day)
                }
            }
        let handleDoubleTap = {
            guard !paperTouches.objectDragClaimed,!paperTouches.blocked,!paperPinching,editorSession.editorInspector?.isErase != true else { return }
            if layer.isText {
                if editing {beginInline(layer,day:day)}
            }
            else if layer.isEmptyPhotoFrame && editing {beginPaperCapture(day,replacing:layer.id,fromLibrary:true)}
            else if layer.isPhoto && editing {beginEditorCrop(layer,day:day,keepingFrame:true)}
            else if let data = store.bytes(layer.isPhoto ? layer.sticker : (layer.sourcePhoto ?? "")) { openPhoto(data, day: day) }
        }
        let handleSingleTap = {
            if notebookReaderSession && !editing { beginNotebookReaderEdit(day); return }
            guard !paperTouches.objectDragClaimed,editorSession.cropOriginal==nil,editing,capture.route == .paper(day),store.displayPage(day).items.contains(where:{$0.id==layer.id}),!paperTouches.blocked,!paperPinching,editorSession.editorInspector?.isErase != true,
                  transformOwner==nil,!objectGestureActive,!objectHandleActive else{return}
            selectDirectObject(layer.id,day:day)
            if layer.isEmptyPhotoFrame && selection==layer.id {emptyTarget=StickerTarget(day:day,item:layer)}
        }
        // Resolve a stationary touch on the same hit surface as the drag.
        // A drag that crosses the threshold owns the entire sequence.
        let tap:AnyGesture<Void>
        if layer.isText || layer.isPhoto || !editing {
            tap=AnyGesture(TapGesture(count:2).exclusively(before:TapGesture()).onEnded { result in
                switch result {
                case .first:handleDoubleTap()
                case .second:handleSingleTap()
                }
            }.map { _ in () })
        } else {
            tap=AnyGesture(TapGesture().onEnded { _ in handleSingleTap() })
        }
        let bodyGesture:AnyGesture<Void>
        if editing && layer.locked != true && editorSession.editorInspector?.isErase != true {
            bodyGesture=AnyGesture(transform.simultaneously(with:tap).map { _ in () })
        } else {bodyGesture=tap}
        var visibleLayer=layer
        if comparingPhotoID==layer.id && layer.isPhoto {
            visibleLayer.photoGrade=nil;visibleLayer.photoFilter=nil;visibleLayer.photoBrightness=nil;visibleLayer.photoSaturation=nil
        }
        // Keep the gesture owner stable across poster loads, Live playback and
        // reveal transitions. A disabled playback view is only the background.
        let interaction:AnyGesture<Void>
        if editing && layer.locked != true &&
            (layer.photoMovie != nil || layer.dynamicSticker != nil || layer.decorationMotion != nil) {
            let hold=LongPressGesture(minimumDuration:0.35,maximumDistance:12)
                .sequenced(before:DragGesture(minimumDistance:0))
                .updating($motionPreviewLayerID) { phase,state,_ in
                    if case .second(true,_)=phase, !paperTouches.blocked, !paperPinching,
                       !paperTouches.objectDragClaimed, !reduceMotion, capture.held==nil {
                        state=layer.id
                    }
                }
            interaction = AnyGesture(bodyGesture.simultaneously(with: hold).map { _ in Void() })
        } else {
            interaction=bodyGesture
        }
        let playback = AnyView(PaperObjectArt(layer: visibleLayer, image: image, unit: unit,motionURL:motionURL(layer,day:day),dynamicStore:editorSession.editorInspector?.isErase != true && motionPreviewLayerID==layer.id && !reduceMotion && !paperPinching && layer.motionPaused != true ? store:nil,playDecoration:editorSession.editorInspector?.isErase != true && (motionPreviewLayerID==layer.id || (layer.decorationMotion?.systemPreset != nil && chosen && !palette)) && !reduceMotion && !paperPinching && capture.held==nil && layer.motionPaused != true,showCalendarSlots:editing,cacheTextMaskHistory:editing && selection==layer.id && editorSession.editorInspector?.isErase == true)
            .journalReveal(paperReveal(layer,day:day),style:.paper,order:revealOrder,recipe:store.displayPage(day).revealRecipe,replay:(editorSession.editorInspector == .pageMotion || editorSession.editorInspector == .studio) ? revealReplay:nil)
            .frame(width: stamp.width, height: stamp.height, alignment: .top)
            .allowsHitTesting(false))
        let artwork = AnyView(Color.clear
            .frame(width:stamp.width,height:stamp.height)
            .contentShape(JournalObjectHitShape(layer:layer,chosen:chosen))
            .highPriorityGesture(interaction)
            .background { playback }
            .overlay {
                if chosen && !detachedChrome && editorSession.editorInspector?.isErase != true {
                    RoundedRectangle(cornerRadius: 2).strokeBorder(theme.ink.opacity(0.72),
                        style: StrokeStyle(lineWidth: 0.85, dash: layer.isText ? [4, 3] : [])).allowsHitTesting(false)
                    if layer.locked != true && !paperPinching {
                        transformHandles(layer, day: day, size: size, aspect: aspect, center: center, board: board)
                    }
                }
            }
            )
        let objectScale: CGFloat = chosen ? liveScale : 1
        let landing: CGFloat = landingID == layer.id && transformOwner == nil ? landingScale : 1
        let angle: Double = layer.angle + (chosen ? liveRotation.degrees : 0)
        let positioned = AnyView(artwork
            .journalRotatedArtwork(size:stamp,angle:angle,scale:objectScale*landing)
            .contentShape(JournalRotatedObjectHitShape(layer:layer,chosen:chosen,size:stamp,angle:angle,scale:objectScale*landing))
            .modifier(EditorObjectDragPosition(presentation:objectDragPresentation,enabled:chosen,center:center)))
        let tapped:AnyView
        if layer.isPrimary {
            tapped=AnyView(positioned
            .onLongPressGesture(minimumDuration:0.4) {
                guard editing,layer.isPrimary,selection != layer.id,!(layer.content ?? "").isEmpty,
                      inlineText==nil,!typing,!paperTouches.blocked,!paperPinching,!objectGestureActive,
                      !objectHandleActive,editorSession.editorInspector?.isErase != true else{return}
                selectDirectObject(layer.id,day:day)
            }
            )
        } else {tapped=positioned}
        let observed = AnyView(tapped.onChange(of: objectGestureActive) { wasActive, active in
                guard wasActive, !active, transformOwner == layer.id else { return }
                // onEnded commits synchronously; interruption has no commit.
                let token=objectMoveSession?.token
                Task { @MainActor in
                    await Task.yield()
                    if !objectGestureActive && transformOwner == layer.id && objectMoveSession?.token == token { resetTransform() }
                }
            }
            .onChange(of:objectHandleActive) { was,active in
                if was && !active && chosen {
                    Task { @MainActor in await Task.yield(); if !objectHandleActive && transformOwner == nil { resetTransform() } }
                }
            }
            .allowsHitTesting(capture.held == nil && (editing || layer.isPhoto)))
        // Decorative raster frames have no accessibility node of their own.
        // Expose one stable editing target independently of animation frames.
        // Detached selection controls remain siblings on the paper.
        let target:AnyView
        if detachedChrome && layer.isDecoration && layer.decorationMotion?.systemPreset != nil {
            target=AnyView(observed.accessibilityElement(children:.ignore))
        } else {target=observed}
        let accessible = AnyView(target.accessibilityLabel(layer.isSticker ? "Placed sticker" : layer.isPhoto ? "Placed photo" : layer.isDecoration ? (layer.decorationMotion?.systemPreset?.name ?? "Decoration \(layer.decoration?.kind.rawValue ?? "")") : (layer.content ?? "Text"))
            .accessibilityIdentifier(layer.isPrimary ? "journal-text" : "paper-object-\(layer.id.uuidString)")
            .accessibilityValue(layer.isText ? (layer.content ?? "") : "")
            .accessibilityAddTraits(layer.isText ? (editing ? [] : .isStaticText) : .isButton))
        return accessible.accessibilityAction {
                if editing && editorSession.cropOriginal == nil && commitEditorProposal(day) && finishInline(day) {
                    selectDirectObject(layer.id,day:day)
                }
            }
            .accessibilityAction(named: Text("Edit text on paper")) {
                if editing && layer.isText && layer.locked != true {
                    beginInline(layer,day:day)
                }
            }
    }

    @ViewBuilder private func detachedSelectionChrome(page:PersonalPage,day:String,size:CGSize,board:PaperBoardGeometry,mediaOnly:Bool)->some View {
        ForEach(page.items,id:\.id){layer in
            let multi=paperMultiSelection != nil
            let chosen=multi ? paperMultiSelection?.contains(layer.id)==true : selection==layer.id
            if chosen && editorSession.editorInspector?.isErase != true && (!mediaOnly || layer.isPhoto || layer.isSticker) && (!multi || layer.locked != true) && layer.id != inlineText?.id && !(layer.isPrimary && typing) {
                let aspect=layer.photoAspect ?? layer.stickerAspect ?? 1
                let logical=layer.logicalSize(aspect:aspect)
                let center=board.local(layer.at)
                ZStack {
                    RoundedRectangle(cornerRadius:2).strokeBorder(theme.ink.opacity(0.72),style:StrokeStyle(lineWidth:0.85,dash:multi || layer.isText ? [4,3]:[])).allowsHitTesting(false)
                    if multi {
                        Image(systemName:"checkmark.circle.fill").font(.system(size:18)).foregroundStyle(theme.ink).background(.white,in:Circle())
                            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing).allowsHitTesting(false)
                    } else if layer.locked != true && !paperPinching && (layer.isText || layer.decoration?.kind == .curve) {
                        transformHandles(layer,day:day,size:size,aspect:aspect,center:center,board:board)
                    }
                }.frame(width:logical.width*board.unit,height:logical.height*board.unit)
                    .scaleEffect(multi ? 1:liveScale)
                    .rotationEffect(.degrees(layer.angle+(multi ? 0:liveRotation.degrees)))
                    .modifier(EditorObjectDragPosition(presentation:objectDragPresentation,enabled:!multi,center:center))
                if !multi && layer.locked != true && !paperPinching && !layer.isText && layer.decoration?.kind != .curve {
                    EditorObjectDragHandles(presentation:objectDragPresentation,center:center) { liveCenter in
                        mediaScreenHandles(layer,day:day,size:size,aspect:aspect,center:liveCenter,logical:logical,board:board)
                    }
                }
            }
        }
    }

    /// A separate full-paper overlay makes outboard control hit areas real,
    /// rather than descendants of a tiny rotated/clipped media frame.
    @ViewBuilder private func mediaScreenHandles(_ layer:PersonalLayer,day:String,size:CGSize,aspect:Double,center:CGPoint,logical:CGSize,board:PaperBoardGeometry)->some View {
        let origin=capture.frames[.paper(day)]?.origin ?? .zero
        let anchor=CGPoint(x:origin.x+center.x,y:origin.y+center.y)
        let stamp=CGSize(width:logical.width*board.unit,height:logical.height*board.unit)
        let points=PaperBoardGeometry.mediaHandleCenters(center:center,
            size:CGSize(width:stamp.width*liveScale,height:stamp.height*liveScale),
            angle:layer.angle+liveRotation.degrees)
        if layer.isPhoto && !layer.isEmptyPhotoFrame {
            directCropHandle(layer,day:day,board:board,point:points[0])
        } else {
            objectCornerHandle(layer,day:day,corner:0,handleSize:stamp,anchor:anchor,size:size,aspect:aspect,center:center,board:board,screenPosition:points[0])
        }
        objectRotationHandle(layer,day:day,anchor:anchor).position(points[1])
        placementMenu(layer,day:day).position(points[2])
        objectCornerHandle(layer,day:day,corner:3,handleSize:stamp,anchor:anchor,size:size,aspect:aspect,center:center,board:board,screenPosition:points[3])
    }

    private func preparedCornerGuides(_ layer:PersonalLayer,day:String,board:PaperBoardGeometry)->PaperAlignment.Guides {
        if let cornerAlignmentGuides {return cornerAlignmentGuides}
        let peers=store.displayPage(day).items.filter{$0.id != layer.id}.map {item -> CGRect in
            let bounds=item.rotatedSize(item.logicalSize(aspect:item.photoAspect ?? item.stickerAspect ?? 1))
            let center=board.local(item.at)
            return CGRect(x:center.x-bounds.width*board.unit/2,y:center.y-bounds.height*board.unit/2,
                          width:bounds.width*board.unit,height:bounds.height*board.unit)
        }.filter{[$0.minX,$0.minY,$0.width,$0.height].allSatisfy(\.isFinite)}
        let guides=PaperAlignment.Guides(paper:CGRect(origin:.zero,size:board.size),peers:peers)
        cornerAlignmentGuides=guides
        return guides
    }

    private func directCropHandle(_ layer:PersonalLayer,day:String,board:PaperBoardGeometry,point:CGPoint)->some View {
        let gesture=DragGesture(minimumDistance:3,coordinateSpace:.named("personalCapture"))
            .updating($objectHandleActive){_,active,transaction in active=true;transaction.animation=nil}
            .onChanged {value in updateDirectCropCorner(layer,day:day,board:board,delta:value.translation)}
            .onEnded {value in
                updateDirectCropCorner(layer,day:day,board:board,delta:value.translation)
                guard !paperTouches.blocked,!paperPinching,let old=widthOriginal,old.id==layer.id,
                      let next=widthProposal,capture.route == .paper(day),
                      store.displayPage(day).items.contains(old) else{resetTransform();return}
                var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
                withTransaction(transaction) {resetTransform();finishObjectGesture(next,previous:old,day:day)}
            }
        return Image(systemName:"crop").font(.system(size:10,weight:.semibold))
            .foregroundStyle(theme.ink).frame(width:21,height:21).background(theme.tint,in:Circle())
            .frame(width:44,height:44).contentShape(Rectangle()).position(point)
            .highPriorityGesture(gesture.exclusively(before:TapGesture().onEnded { _ in
                beginEditorCrop(layer,day:day)
            }))
            .onChange(of:objectHandleActive){was,active in
                if was && !active && widthOriginal?.id==layer.id {
                    Task { @MainActor in
                        await Task.yield()
                        if !objectHandleActive && widthOriginal?.id==layer.id {resetTransform()}
                    }
                }
            }
            .accessibilityLabel(studioText("纸面裁剪","Crop on paper"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction{beginEditorCrop(layer,day:day)}
            .accessibilityIdentifier("object-crop-handle")
    }

    private func updateDirectCropCorner(_ layer:PersonalLayer,day:String,board:PaperBoardGeometry,delta:CGSize) {
        guard editing,capture.route == .paper(day),selection==layer.id,!paperTouches.blocked,!paperPinching,
              capture.held==nil,transformOwner==nil,editorSession.cropOriginal==nil,pendingDirectSave==nil,
              layer.isPhoto,!layer.isEmptyPhotoFrame,layer.locked != true,board.unit>0,
              delta.width.isFinite,delta.height.isFinite else{return}
        if widthOriginal==nil {
            guard let stored=store.displayPage(day).items.first(where:{$0.id==layer.id}),stored==layer else{return}
            widthOriginal=stored
        }
        guard let original=widthOriginal,original.id==layer.id else{return}
        let content=CGSize(width:original.photoContentWidth,height:original.photoContentHeight)
        let frame=CGSize(width:content.width*original.displayScale*board.unit,height:content.height*original.displayScale*board.unit)
        if original.preservesStudioPhotoFrame || original.displayPhotoShape != .original || original.photoContour != nil {
            // Fixed masks retain the authored frame: drag changes the focal
            // point; pinch/double tap can additionally change magnification.
            let crop=original.effectivePhotoCrop
            var next=original
            let local=EditorV3Geometry.rotatedVector(CGPoint(x:delta.width,y:delta.height),angle:-original.angle)
            next.crop=EditorV3Geometry.focusedCrop(PhotoCrop(x:crop.minX,y:crop.minY,width:crop.width,height:crop.height),
                dx:local.x/max(1,frame.width),dy:local.y/max(1,frame.height),zoom:1,anchor:CGPoint(x:0.5,y:0.5))
            widthProposal=next
            return
        }
        let rect=original.effectivePhotoCrop
        let source=PhotoCrop(x:rect.minX,y:rect.minY,width:rect.width,height:rect.height)
        let center=board.local(original.at)
        // The shortcut is placed on the OUTER photo frame, including print
        // padding. Use that same visual corner for alignment, not the crop pixels.
        let outer=original.logicalSize()
        let corner=EditorV3Geometry.rotatedVector(CGPoint(x:-outer.width*board.unit/2,y:-outer.height*board.unit/2),angle:original.angle)
        let guides=preparedCornerGuides(original,day:day,board:board)
        let snap=PaperAlignment.freeCorner(point:CGPoint(x:center.x+corner.x+delta.width,y:center.y+corner.y+delta.height),
            guides:guides,previous:activeAlignment)
        let proposedDelta=CGSize(width:delta.width+snap.dx,height:delta.height+snap.dy)
        func proposal(_ offset:CGSize)->PersonalLayer? {
            guard let result=EditorV3Geometry.directCornerCrop(source:source,content:content,scale:original.displayScale,
                angle:original.angle,delta:offset,unit:board.unit) else{return nil}
            var next=original
            next.crop=result.crop;next.photoFrameWidth=result.size.width;next.photoFrameHeight=result.size.height;next.photoRatioLocked=false
            next.at=LayerPoint(x:original.at.x+result.shift.x/340,y:original.at.y+result.shift.y/340)
            if let bounds=store.displayPage(day).fixedBounds {
                guard PaperBoardGeometry.validAuthoredPlacement(next,in:bounds) else{return nil}
                next=PaperBoardGeometry.authoredPlacement(next,in:bounds)
            }
            return next.editorPropertiesValid ? next:nil
        }
        guard let next=proposal(proposedDelta) ?? proposal(delta) else{return}
        // Report only guides that the clamped geometry really reaches.
        let newCenter=board.local(next.at)
        let newOuter=next.logicalSize()
        let newCorner=EditorV3Geometry.rotatedVector(CGPoint(x:-newOuter.width*board.unit/2,
            y:-newOuter.height*board.unit/2),angle:next.angle)
        var actual=snap
        if let x=actual.x,abs(newCenter.x+newCorner.x-x.guide)>1 {actual.x=nil}
        if let y=actual.y,abs(newCenter.y+newCorner.y-y.guide)>1 {actual.y=nil}
        if actual.entersGuide(from:activeAlignment) {UISelectionFeedbackGenerator().selectionChanged()}
        objectDragPresentation.update(translation:.zero,alignment:actual)
        widthProposal=next
    }

    private func resetTransform() {
        objectDragPresentation.reset()
        transformOwner = nil; objectMoveSession = nil
        widthProposal = nil; widthOriginal = nil;cornerAlignmentGuides=nil
        objectAnchor = nil; objectDrag = .zero
    }

    private func commitTransform(_ layer: PersonalLayer, day: String, size: CGSize, aspect: Double, center: CGPoint, board: PaperBoardGeometry) {
        guard !paperTouches.blocked,!paperPinching else { resetTransform();return }
        var revised = layer
        if layer.supportsFreeStickerSizing {
            revised=JournalFreeStickerImport.resized(layer,to:layer.stickerLongestEdge*liveScale,paper:store.displayPage(day).fixedBounds)
        } else {revised.scale = min(2.5, max(0.25, layer.displayScale * liveScale))}
        revised.angle = (layer.angle + liveRotation.degrees).truncatingRemainder(dividingBy: 360)
        revised.at = board.logical(CGPoint(x: center.x + move.width, y: center.y + move.height))
        resetTransform()
        changeSticker(revised, previous: layer, day: day)
    }

    private func curveEndpointHandles(_ layer: PersonalLayer, day: String, size: CGSize, board: PaperBoardGeometry) -> some View {
        ForEach([true,false],id:\.self) { movingStart in
            Circle().fill(theme.tint).overlay(Circle().strokeBorder(theme.ink,lineWidth:1))
                .frame(width:8,height:8).frame(width:44,height:44).contentShape(Rectangle())
                .position(x:movingStart ? 0 : size.width,y:size.height/2)
                .highPriorityGesture(DragGesture(minimumDistance:2,coordinateSpace:.named("personalCapture"))
                    .updating($objectHandleActive) { _,state,transaction in state=true; transaction.animation=nil }
                    .onChanged { value in
                        guard !paperTouches.blocked,!paperPinching else { return }
                        if widthOriginal == nil { widthOriginal=layer }
                        guard let original=widthOriginal, original.id == layer.id, var decor=original.decoration else { return }
                        let unit=max(0.01,board.unit), scale=original.displayScale
                        let result=EditorV3Geometry.curveEndpoint(center:CGPoint(x:original.at.x*340,y:original.at.y*340),
                            length:decor.width*scale,angle:original.angle,movingStart:movingStart,
                            translation:CGSize(width:value.translation.width/unit,height:value.translation.height/unit),
                            minLength:12*scale,maxLength:680*scale)
                        var next=original
                        decor.width=result.length/scale
                        next.decoration=decor; next.angle=result.angle
                        next.at.x=PaperBoardGeometry.clamp(result.center.x/340)
                        next.at.y=PaperBoardGeometry.clamp(result.center.y/340)
                        widthProposal=next
                    }.onEnded { _ in
                        guard !paperTouches.blocked,!paperPinching,let original=widthOriginal,let next=widthProposal else { resetTransform(); return }
                        resetTransform(); _=changeSticker(next,previous:original,day:day)
                    })
                .accessibilityLabel(movingStart ? "Curve start" : "Curve end")
        }
    }

    private func placementMenu(_ layer:PersonalLayer,day:String)->some View {
        let target = StickerTarget(day:day,item:layer)
        let label = layer.isDecoration ? studioText("更多装饰操作","More decoration actions"):MomentL10n.text(layer.isPhoto ? "More photo actions":"More sticker actions")
        // Keep the in-canvas trigger purely SwiftUI. A native Menu at this
        // position can be drawn as a placeholder by the artwork renderer.
        return Button {
            guard capture.route == .paper(day), selection == layer.id, !paperPinching else { return }
            placementActions = target
        } label: {
            HStack(spacing:2) {
                ForEach(0..<3) { _ in Circle().fill(theme.ink).frame(width:2.5,height:2.5) }
            }
            .frame(width:21,height:21).background(theme.tint,in:Circle())
            .frame(width:44,height:44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier("paper-object-more-actions")
        .confirmationDialog(label,isPresented:Binding(
            get:{ placementActions?.id == target.id },
            set:{ if !$0 && placementActions?.id == target.id { placementActions = nil } }
        ),titleVisibility:.hidden) {
            if layer.locked != true && (layer.isPhoto || (layer.isSticker && layer.studioSlotIndex != nil)) {
                Button("Photo"){beginPaperCapture(day,replacing:layer.id,fromLibrary:true)}
                Button("Live Photo"){beginLivePhotoImport(replacing:layer.id)}
                if acceptsStudioSticker(layer,day:day) {
                    Button(studioText("提取贴纸替换","Replace with extracted sticker")) {beginLivePhotoImport(replacing:layer.id,mixed:true,extract:true)}
                }
            }
            if !layer.isDecoration && acceptsStudioSticker(layer,day:day) {
                Button(MomentL10n.text("Stickers")) {
                    if commitEditorProposal(day) {stickerTarget=StickerTarget(day:day,item:layer)}
                }
            }
            Button(MomentL10n.text("Arrange")) {
                if commitEditorProposal(day) {editorSession.editorInspector = .layers}
            }
            Divider()
            Button(MomentL10n.text("Duplicate")) {
                guard commitEditorProposal(day) else{return}
                perform {selection=try store.duplicateLayer(layer,day:day).id}
            }
            Button(MomentL10n.text("Lock")) {
                var next=layer;next.locked=true
                _=commitEditorStyle(next,day:day,expected:layer)
            }
            Button(role:.destructive) {
                guard commitEditorProposal(day),store.displayPage(day).items.contains(layer) else{return}
                perform {try store.remove(layer.id,day:day);selection=nil;editorSession.editorInspector=nil}
            } label:{Label(MomentL10n.text("Delete"),systemImage:"trash")}
            Button(MomentL10n.text("Cancel"),role:.cancel) {placementActions=nil}
        }
    }

    private func transformHandles(_ layer: PersonalLayer, day: String, size: CGSize, aspect: Double, center: CGPoint, board: PaperBoardGeometry) -> some View {
        GeometryReader { proxy in
            let root: CGPoint = capture.frames[.paper(day)]?.origin ?? .zero
            let anchor = CGPoint(x: root.x + center.x, y: root.y + center.y)
            let handleSize=proxy.size
            if layer.isText {
                if textInspectorOpen && editorSession.editorInspector?.isErase != true {
                    let xPad=max(0,(54-handleSize.width)/2)
                    let yPad=max(0,(54-handleSize.height)/2)
                    textActionHandle("xmark",label:"Delete") {
                        deleteSelectedText(layer.id,day:day)
                    }.accessibilityIdentifier("text-delete-handle").position(x:handleSize.width+xPad,y:-yPad)
                    textActionHandle("plus.square.on.square",label:"Duplicate") {
                        duplicateSelectedText(layer.id,day:day)
                    }.accessibilityIdentifier("text-duplicate-handle").position(x:-xPad,y:handleSize.height+yPad)
                    textTransformHandle(layer,day:day,anchor:anchor)
                        .position(x:handleSize.width+xPad,y:handleSize.height+yPad)
                }
            } else if layer.decoration?.kind == .curve {
                curveEndpointHandles(layer, day: day, size: handleSize, board: board)
            } else {
                let xPad=max(0,(88-handleSize.width)/2),yPad=max(0,(88-handleSize.height)/2)
                if layer.isPhoto && !layer.isEmptyPhotoFrame {
                    textActionHandle("crop",label:studioText("纸面裁剪","Crop on paper")) {beginEditorCrop(layer,day:day)}
                        .position(x:-xPad,y:-yPad).accessibilityIdentifier("object-crop-handle")
                } else {
                    objectCornerHandle(layer,day:day,corner:0,handleSize:handleSize,anchor:anchor,size:size,aspect:aspect,center:center,board:board)
                        .offset(x:-xPad,y:-yPad)
                }
                objectRotationHandle(layer,day:day,anchor:anchor).position(x:handleSize.width+xPad,y:-yPad)
                placementMenu(layer,day:day).position(x:-xPad,y:handleSize.height+yPad)
                objectCornerHandle(layer,day:day,corner:3,handleSize:handleSize,anchor:anchor,size:size,aspect:aspect,center:center,board:board)
                    .offset(x:xPad,y:yPad)
            }
        }
    }

    private func textActionHandle(_ icon:String,label:String,action:@escaping ()->Void)->some View {
        Button(action:action) {
            Image(systemName:icon).font(.system(size:10,weight:.semibold))
                .foregroundStyle(theme.ink).frame(width:22,height:22)
                .background(theme.tint,in:Circle()).frame(width:44,height:44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label)
    }

    private func deleteSelectedText(_ id:UUID,day:String) {
        guard selection==id,commitEditorProposal(day),finishInline(day) else{return}
        let source=store.displayPage(day)
        guard source.items.contains(where:{$0.id==id && $0.isText && $0.locked != true}) else{return}
        commitDirectSave(day,source:source,action:{try store.remove(id,day:day)},success:{
            selection=nil;editorSession.editorInspector=nil;textEditCheckpoint=nil
        })
    }

    private func duplicateSelectedText(_ id:UUID,day:String) {
        guard selection==id,commitEditorProposal(day),finishInline(day) else{return}
        let source=store.displayPage(day)
        guard let current=source.items.first(where:{$0.id==id && $0.isText && $0.locked != true}) else{return}
        commitDirectSave(day,source:source,action:{
            let copy=try store.duplicateLayer(current,day:day)
            if let checkpoint=textEditCheckpoint,checkpoint.id==id,checkpoint.day==day {
                textEditCheckpoint=checkpoint.followingDuplicate(copy.id)
            }
            selection=copy.id
        })
    }

    private func updatePaperHistory(_ day:String,redo:Bool) {
        let current=selection
        let keepText=current.map { id in store.displayPage(day).items.contains{$0.id==id && $0.isText} } ?? false
        perform {
            if redo {try store.redoEdit()} else {try store.undoEdit()}
            let page=store.displayPage(day)
            // The shared eraser is an object-local editing session. Undo/redo
            // must not clear a photo/sticker/decoration selection and unmount
            // its panel (including the only Cancel action). The same checkpoint
            // continues to own the target and its original mask.
            if editorSession.editorInspector?.isErase == true,
               let checkpoint=eraserCheckpoint,checkpoint.day==day {
                comparingEraserID=nil
                if let target=page.items.first(where:{$0.id==checkpoint.id}),
                   target.supportsEraser,target.locked != true {
                    selection=target.id
                } else {
                    eraserCheckpoint=nil;textBrushSizing=false
                    editorSession.editorInspector=nil
                    selection=nil
                }
            } else if textInspectorOpen,let checkpoint=textEditCheckpoint,checkpoint.day==day,
               let active=checkpoint.withPresentTarget(in:page) {
                textEditCheckpoint=active
                selection=active.id
            } else {
                selection=keepText ? current.flatMap { id in page.items.contains{$0.id==id} ? id:nil } : nil
            }
            show(MomentL10n.text(redo ? "Redone.":"Undone."))
        }
    }

    private func textTransformHandle(_ layer:PersonalLayer,day:String,anchor:CGPoint)->some View {
        Image(systemName:"rotate.right").font(.system(size:10,weight:.semibold))
            .foregroundStyle(theme.ink).frame(width:22,height:22)
            .background(theme.tint,in:Circle()).frame(width:44,height:44).contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance:3,coordinateSpace:.named("personalCapture"))
                .updating($objectHandleActive){_,active,transaction in active=true;transaction.animation=nil}
                .onChanged {value in
                    if widthOriginal==nil,
                       canTransformText(layer.id,day:day) {
                        widthOriginal=store.displayPage(day).items.first{$0.id==layer.id && $0.locked != true}
                    }
                    previewTextHandle(value,layerID:layer.id,day:day,anchor:anchor)
                }.onEnded {value in
                    guard canTransformText(layer.id,day:day),let old=widthOriginal,old.id==layer.id,
                          store.displayPage(day).items.contains(old) else{resetTransform();return}
                    previewTextHandle(value,layerID:layer.id,day:day,anchor:anchor)
                    let next=widthProposal
                    resetTransform()
                    if let next {_ = changeSticker(next,previous:old,day:day)}
                })
            .onChange(of:objectHandleActive) { was,active in
                if was && !active && widthOriginal?.id==layer.id {
                    Task { @MainActor in
                        await Task.yield()
                        if !objectHandleActive && widthOriginal?.id==layer.id {resetTransform()}
                    }
                }
            }
            .accessibilityLabel(studioText("缩放与旋转文字","Scale and rotate text"))
            .accessibilityIdentifier("text-transform-handle")
    }

    private func canTransformText(_ id:UUID,day:String)->Bool {
        editing && capture.route == .paper(day) && selection==id && textInspectorOpen &&
        editorSession.editorInspector?.isErase != true && inlineText==nil && !paperTouches.blocked &&
        !paperPinching && transformOwner==nil && editorSession.inspectorProposal==nil && pendingDirectSave==nil
    }

    private func previewTextHandle(_ value:DragGesture.Value,layerID:UUID,day:String,anchor:CGPoint) {
        guard canTransformText(layerID,day:day),let original=widthOriginal,original.id==layerID,
              let resolved=JournalTextTransform.resolve(start:value.startLocation,current:value.location,center:anchor,
                scale:original.displayScale,angle:original.angle,previousAngle:widthProposal?.angle) else{return}
        var next=original
        next.scale=resolved.scale;next.angle=resolved.angle
        if !next.permitsTextPaperClipping,let paper=store.displayPage(day).fixedBounds {
            let center=CGPoint(x:original.at.x*340,y:original.at.y*340)
            guard let scale=JournalTextTransform.containedScale(next.displayScale,
                rotatedSize:next.rotatedSize(next.logicalSize()),center:center,paper:paper) else{return}
            next.scale=scale
        }
        if resolved.snapped && widthProposal?.angle != resolved.angle && original.angle != resolved.angle {
            UISelectionFeedbackGenerator().selectionChanged()
        }
        widthProposal=next
    }

    private func objectRotationHandle(_ layer:PersonalLayer,day:String,anchor:CGPoint)->some View {
        Image(systemName:"rotate.right").font(.system(size:10,weight:.semibold))
            .foregroundStyle(theme.ink).frame(width:20,height:20)
            .background(theme.tint,in:Circle()).frame(width:44,height:44).contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance:3,coordinateSpace:.named("personalCapture"))
                .updating($objectHandleActive){_,active,transaction in active=true;transaction.animation=nil}
                .onChanged {value in
                    guard !paperTouches.blocked,!paperPinching,selection==layer.id,capture.route == .paper(day),
                          layer.locked != true,transformOwner==nil else{return}
                    if widthOriginal==nil {widthOriginal=store.displayPage(day).items.first{$0.id==layer.id}}
                    guard let original=widthOriginal,original.id==layer.id else{return}
                    let start=atan2(value.startLocation.y-anchor.y,value.startLocation.x-anchor.x)
                    let now=atan2(value.location.y-anchor.y,value.location.x-anchor.x)
                    let raw=original.angle+Double(atan2(sin(now-start),cos(now-start)))*180/Double.pi
                    let snap=(raw/45).rounded()*45
                    var next=original
                    next.angle=abs(raw-snap)<3 ? snap:raw
                    if !next.permitsIndependentPaperClipping && !next.supportsAuthoredMediaOverflow,let paper=store.displayPage(day).fixedBounds,!JournalRecipeGeometry.contains(paper,PaperBoardGeometry.occupied([next])) {return}
                    if next.angle==snap,widthProposal?.angle != snap {UISelectionFeedbackGenerator().selectionChanged()}
                    widthProposal=next
                }.onEnded {_ in
                    guard !paperTouches.blocked,!paperPinching,let old=widthOriginal,let next=widthProposal,
                          old.id==layer.id,capture.route == .paper(day),
                          store.displayPage(day).items.first(where:{$0.id==old.id})==old else{resetTransform();return}
                    resetTransform();finishObjectGesture(next,previous:old,day:day)
                })
            .onChange(of:objectHandleActive){was,active in
                if was && !active && widthOriginal?.id==layer.id {
                    Task { @MainActor in
                        await Task.yield()
                        if !objectHandleActive && widthOriginal?.id==layer.id {resetTransform()}
                    }
                }
            }
            .accessibilityLabel(studioText("旋转元素","Rotate object"))
            .accessibilityAction{rotateSelectedObject(layer,day:day)}
            .accessibilityIdentifier("object-rotation-handle")
    }

    private func objectCornerHandle(_ layer: PersonalLayer, day: String, corner: Int,
                                    handleSize: CGSize, anchor: CGPoint, size: CGSize,
                                    aspect: Double, center: CGPoint, board: PaperBoardGeometry,screenPosition:CGPoint?=nil) -> some View {
        let x: CGFloat = corner.isMultiple(of: 2) ? 0 : handleSize.width
        let y: CGFloat = corner < 2 ? 0 : handleSize.height
        let gesture = DragGesture(minimumDistance: 0, coordinateSpace: .named("personalCapture"))
            .updating($objectHandleActive) { _, state, transaction in
                state = true; transaction.animation = nil
            }
            .onChanged { value in
                guard !paperTouches.blocked,!paperPinching else { return }
                updateObjectCorner(layer, day: day, corner: corner, aspect: aspect, board: board, value: value)
            }
            .onEnded { value in
                guard !paperTouches.blocked,!paperPinching else { resetTransform();return }
                if hypot(value.translation.width,value.translation.height)<4 {resetTransform();return}
                // UIKit can deliver a final movement only at gesture end.
                // Commit the same anchored solution that the preview uses.
                updateObjectCorner(layer,day:day,corner:corner,aspect:aspect,board:board,value:value)
                guard let original = widthOriginal, let next = widthProposal,
                      original.id == layer.id, capture.route == .paper(day),
                      store.displayPage(day).items.first(where: { $0.id == original.id }) == original else {
                    resetTransform(); return
                }
                var transaction = Transaction(animation:nil); transaction.disablesAnimations = true
                withTransaction(transaction) {
                    resetTransform()
                    finishObjectGesture(next,previous:original,day:day)
                }
            }
        let artwork=AnyView(Group {
            Image(systemName:"arrow.up.left.and.arrow.down.right").font(.system(size:10,weight:.semibold))
                .foregroundStyle(theme.ink).frame(width:21,height:21).background(theme.tint,in:Circle())
        }.frame(width:44,height:44).contentShape(Rectangle()).position(screenPosition ?? CGPoint(x:x,y:y)))
        return artwork.highPriorityGesture(gesture)
            .onChange(of:objectHandleActive){was,active in
                if was && !active && widthOriginal?.id==layer.id {
                    Task { @MainActor in
                        await Task.yield()
                        if !objectHandleActive && widthOriginal?.id==layer.id {resetTransform()}
                    }
                }
            }
            .accessibilityLabel(studioText("缩放元素","Resize object"))
            .accessibilityIdentifier("object-corner-"+String(corner))
    }

    private func updateObjectCorner(_ layer: PersonalLayer, day: String, corner: Int, aspect: Double,
                                    board: PaperBoardGeometry, value: DragGesture.Value) {
        guard capture.route == .paper(day), selection == layer.id, layer.locked != true,
              transformOwner == nil, board.unit.isFinite, board.unit > 0,
              value.translation.width.isFinite,value.translation.height.isFinite,
              !paperTouches.blocked,!paperPinching,pendingDirectSave==nil else { return }
        if widthOriginal == nil {
            guard let stored = store.displayPage(day).items.first(where: { $0.id == layer.id }),
                  stored == layer else { return }
            widthOriginal = stored
        }
        guard let original = widthOriginal, original.id == layer.id else { return }
        let originalCenter = CGPoint(x: original.at.x * 340, y: original.at.y * 340)
        let before = original.logicalSize(aspect: aspect)
        let delta = CGSize(width: value.translation.width / board.unit, height: value.translation.height / board.unit)
        let fixedBounds = store.displayPage(day).fixedBounds
        let sx: CGFloat = corner.isMultiple(of: 2) ? -1 : 1
        let sy: CGFloat = corner < 2 ? -1 : 1
        if original.isDecoration, let decor = original.decoration, original.freeDecorationRatio {
            let local = EditorV3Geometry.rotatedVector(CGPoint(x: delta.width, y: delta.height), angle: -original.angle)
            let factor = max(0.01, original.displayScale)
            let targetW = min(680, max(12, decor.width + sx * local.x / factor))
            let targetH = min(680, max(12, decor.height + sy * local.y / factor))
            func proposal(_ fraction: Double) -> PersonalLayer {
                var next = original
                var shape = decor
                shape.width = decor.width + (targetW - decor.width) * fraction
                shape.height = decor.height + (targetH - decor.height) * fraction
                next.decoration = shape
                let after = next.logicalSize()
                let shift = EditorV3Geometry.rotatedVector(
                    CGPoint(x: sx * (after.width-before.width)/2, y: sy * (after.height-before.height)/2),
                    angle: original.angle)
                next.at = LayerPoint(x: (originalCenter.x+shift.x)/340, y: (originalCenter.y+shift.y)/340)
                return next
            }
            func fits(_ candidate: PersonalLayer) -> Bool {
                guard PaperBoardGeometry.limit.contains(candidate.at.x), PaperBoardGeometry.limit.contains(candidate.at.y) else { return false }
                guard let fixedBounds else { return true }
                if candidate.supportsAuthoredMediaOverflow {return PaperBoardGeometry.validAuthoredPlacement(candidate,in:fixedBounds)}
                return fixedBounds.insetBy(dx:-0.005,dy:-0.005).contains(PaperBoardGeometry.occupied([candidate]))
            }
            var next = proposal(1)
            if !fits(next) {
                var low = 0.0, high = 1.0
                for _ in 0..<18 {
                    let mid = (low+high)/2
                    if fits(proposal(mid)) { low = mid } else { high = mid }
                }
                next = proposal(low)
            }
            if fits(next) { widthProposal = next }
        } else {
            let minScale=CGFloat(PaperPairGeometry.minimumScaleFactor(original,paper:fixedBounds))
            let maxScale=CGFloat(PaperPairGeometry.maximumScaleFactor(original,paper:fixedBounds))
            let limit=(original.permitsIndependentPaperClipping || original.supportsAuthoredMediaOverflow) ? nil:fixedBounds
            func solve(_ shift:CGSize)->(center:CGPoint,scale:CGFloat) {
                EditorV3Geometry.anchoredCornerScale(center:originalCenter,size:before,angle:original.angle,corner:corner,
                    translation:shift,minScale:minScale,maxScale:maxScale,bounds:limit)
            }
            let raw=solve(delta)
            let diagonal=EditorV3Geometry.rotatedVector(CGPoint(x:sx*before.width,y:sy*before.height),angle:original.angle)
            let rawCorner=board.local(LayerPoint(x:(raw.center.x+diagonal.x*raw.scale/2)/340,y:(raw.center.y+diagonal.y*raw.scale/2)/340))
            let snap=PaperAlignment.constrainedCorner(point:rawCorner,vector:diagonal,
                guides:preparedCornerGuides(original,day:day,board:board),previous:activeAlignment)
            let result=solve(CGSize(width:delta.width+snap.correction.width/board.unit,height:delta.height+snap.correction.height/board.unit))
            var next = original
            if original.supportsFreeStickerSizing {
                next=JournalFreeStickerImport.resized(original,to:original.stickerLongestEdge*Double(result.scale),paper:fixedBounds)
            } else {next.scale = min(2.5,max(0.25,original.displayScale*Double(result.scale)))}
            next.at = LayerPoint(x:result.center.x/340,y:result.center.y/340)
            guard PaperBoardGeometry.limit.contains(next.at.x),PaperBoardGeometry.limit.contains(next.at.y) else { return }
            if let paper=fixedBounds {
                if original.supportsAuthoredMediaOverflow {
                    guard PaperBoardGeometry.validAuthoredPlacement(next,in:paper) else{return}
                } else if original.permitsIndependentPaperClipping {
                    guard paper.insetBy(dx:-0.01,dy:-0.01).contains(result.center) else{return}
                }
            }
            let actualCenter=board.local(next.at)
            let after=next.logicalSize(aspect:aspect)
            let edge=EditorV3Geometry.rotatedVector(CGPoint(x:sx*after.width*board.unit/2,y:sy*after.height*board.unit/2),angle:next.angle)
            var actual=snap.result
            if let x=actual.x,abs(actualCenter.x+edge.x-x.guide)>1 {actual.x=nil}
            if let y=actual.y,abs(actualCenter.y+edge.y-y.guide)>1 {actual.y=nil}
            if actual.entersGuide(from:activeAlignment) {UISelectionFeedbackGenerator().selectionChanged()}
            objectDragPresentation.update(translation:.zero,alignment:actual)
            widthProposal = next
        }
    }

    @inline(never)
    private func finishObjectGesture(_ next:PersonalLayer,previous:PersonalLayer,day:String) {
        guard next != previous else{return}
        guard previous.isSticker || previous.isPhoto else {
            _=changeSticker(next,previous:previous,day:day);return
        }
        flushMediaGesture()
        guard pendingDirectSave==nil else{return}
        let edit=MediaGestureEdit(day,previous,next)
        mediaGestureEdit=edit
        Task { @MainActor in
            guard mediaGestureEdit === edit else{return}
            flushMediaGesture()
        }
    }

    @inline(never)
    private func flushMediaGesture() {
        guard let edit=mediaGestureEdit else{return}
        mediaGestureEdit=nil
        guard capture.route == .paper(edit.day),editing,pendingDirectSave==nil,
              store.displayPage(edit.day).items.contains(edit.previous) else{return}
        var transaction=Transaction(animation:nil)
        transaction.disablesAnimations=true
        withTransaction(transaction) {
            _=changeSticker(edit.revised,previous:edit.previous,day:edit.day)
        }
    }

    @discardableResult
    private func changeSticker(_ revised: PersonalLayer, previous: PersonalLayer, day: String) -> Bool {
        guard revised != previous else { return true }
        do {
            let next = revised.isText && revised.at == previous.at && revised.scale == previous.scale && revised.angle == previous.angle ? previous.anchoredLayout(revised) : revised
            let committed=PaperBoardGeometry.authoredEdit(next,previous:previous,in:store.displayPage(day).fixedBounds)
            if store.historyActive && editing {
                let source=store.displayPage(day)
                guard source.items.contains(previous) else{return false}
                var preview=source
                if let index=preview.items.firstIndex(where:{$0.id==committed.id}) {preview.items[index]=committed}
                return commitDirectSave(day,source:source,preview:preview,action:{try store.update(committed,day:day,expected:previous)})
            }
            try store.update(committed, day: day,expected:previous)
            // The editing history is the single source of truth. A second
            // inverse write from the toast would itself create a new command.
            if !store.historyActive {show(MomentL10n.text("Updated."), undo: { try store.update(previous, day: day) })}
            return true
        } catch {
            show(error.localizedDescription)
            return false
        }
    }

    @ViewBuilder
    private func paperToolbar(_ day: String, page: PersonalPage) -> some View {
        if capture.selectingPlacement {
            // Explicit tap placement has its own stationary touch targets.
            // Do not compete with the legacy scrolling transform toolbar.
            HStack(spacing:12) {
                Button {capture.cancel()} label:{
                    Text(MomentL10n.text("Cancel placement")).font(.callout)
                        .frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Button {
                    capture.placeInCenter(preferVisibleGeometry:false) { held,destination,original in
                        commitExplicitCenter(held,destination:destination,original:original)
                    }
                } label:{
                    Text(MomentL10n.text("Place in center")).font(.callout.weight(.semibold))
                        .frame(maxWidth:.infinity,minHeight:44)
                        .background(theme.ink.opacity(0.10),in:RoundedRectangle(cornerRadius:10))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityIdentifier("place-sticker-center")
                    .accessibilityLabel(MomentL10n.text("Place in center"))
            }.padding(.horizontal,16).padding(.vertical,6)
                .background(paperWorkspaceChrome)
        } else if capture.held != nil {
            StartupDeferredView {AnyView(legacyPaperToolbar(day, page: page))}
        } else if let selected=paperMultiSelection {
            StartupDeferredView {AnyView(paperMultiToolbar(day,page:page,selected:selected))}
        } else if let draft = editorSession.cropDraft {
            StartupDeferredView {AnyView(editorCropToolbar(day, layer: draft, finish: page.finish))}
        } else if editorSession.editorInspector == .studio,calendarLayoutDay != day,
                  selection == nil,inlineText == nil,!typing {
            StartupDeferredView {studioWorkspaceToolbar(day,page:page)}
        } else {
            let selected = inlineText.flatMap { draft in page.items.first(where: { $0.id == draft.id }) ?? draft }
                ?? (typing ? page.items.first(where: \.isPrimary) ?? emptyNote() : nil)
                ?? page.items.first(where: { $0.id == selection })
            let surface = EditorV3Surface(theme: theme, finish: paperPreview ?? page.finish)
            let isTyping = typing || inlineText != nil
            VStack(spacing: 8) {
                if selected != nil, let section = editorSession.editorInspector, section != .decorLibrary {
                    StartupDeferredView {paperInspectorContent(section,day:day,page:page,selected:selected,surface:surface)}
                }
                HStack(spacing: 0) {
                    ScrollView(.horizontal) {
                        StartupDeferredView {paperDockContent(day,page:page,selected:selected,isTyping:isTyping)}
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("editor-scroll-dock")
                    .id(selected?.id)
                    if isTyping, let layer = selected {
                        if inlineText != nil {
                            editorDockButton("xmark",studioText("取消","Cancel"),"Cancel text input") {
                                let existing=store.displayPage(day).items.first(where:{$0.id==layer.id})
                                inlineFocused=false;inlineInputToken=UUID();inlineText=nil;inlineDraft="";typing=false
                                selection=existing?.id
                                if existing == nil {textEditCheckpoint=nil}
                                editorSession.editorInspector=existing == nil ? nil:inlineReturnSection
                            }
                        }
                        editorDockButton("checkmark", "Done", "Done editing text") {
                            if commitEditorProposal(day), finishInline(day) {
                                typing=false
                                selection=store.displayPage(day).items.contains(where:{$0.id==layer.id}) ? layer.id:nil
                                if let current=store.displayPage(day).items.first(where:{$0.id==selection}), textEditCheckpoint?.id != current.id {
                                    textEditCheckpoint=store.textSessionCheckpoint(current.id,day:day)
                                }
                                editorSession.editorInspector=selection == nil ? nil:inlineReturnSection
                            }
                        }
                    }
            if !capture.selectingPlacement && inlineText == nil && selected?.isText != true {
                if let source = capture.source {
                    Button { capture.reopenPhoto() } label: {
                        Image(uiImage: source.thumbnail).resizable().scaledToFill()
                            .frame(width: 33, height: 37).clipShape(.rect(cornerRadius: 3))
                            .padding(3).background(.white, in: RoundedRectangle(cornerRadius: 4))
                            .matchedGeometryEffect(id: source.id, in: photoMotion, isSource: capture.route != .photo)
                            .animation(JournalMotion.route(reduced: reduceMotion), value: capture.route)
                    }
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Reopen original photo")
                    .overlay {
                        if capture.returningToSource {
                            RoundedRectangle(cornerRadius: 5).strokeBorder(theme.ink, lineWidth: 1.5)
                                .allowsHitTesting(false)
                        }
                    }
                    .personalRegion(.sourceThumbnail)
                    .disabled(capture.held != nil)
                } else if let source = page.items.reversed().compactMap({ $0.isPhoto ? $0.sticker : $0.sourcePhoto }).first {
                    Button {
                        if let original = store.bytes(source) { openPhoto(original, day: day) }
                    } label: {
                        JournalThumbnail(store: store, key: source, tier: .small, showProgress: false) { image in
                            Image(uiImage: image).resizable().scaledToFill()
                        }.frame(width: 33, height: 37).clipShape(.rect(cornerRadius: 3))
                    }
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Reopen original photo")
                }
            }

                }
                .frame(height: 58)
                .padding(.horizontal, 3)
                // The primary dock belongs to the workbench, not a second floating panel.
                .background(Color.clear)
                .foregroundStyle(theme.ink)
                .disabled(editorSession.inspectorFailed || editorSession.inspectorProposal != nil)
                if let section = editorSession.editorInspector, selected == nil || section == .decorLibrary {
                    StartupDeferredView {paperInspectorContent(section,day:day,page:page,selected:selected,surface:surface)}
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 7)
            .animation(JournalMotion.panel(reduced: reduceMotion), value: editorSession.editorInspector != nil)
        }
    }

    // Template tabs are a fixed bottom dock, like the existing object/text
    // tools. Only the upper drawer changes height; the paper's fit reference
    // is still owned by the stable workspace.
    @inline(never)
    private func studioWorkspaceToolbar(_ day:String,page:PersonalPage)->AnyView {
        let surface=EditorV3Surface(theme:theme,finish:paperPreview ?? page.finish)
        return AnyView(VStack(spacing:4) {
            StartupDeferredView {AnyView(studioPanel(day,surface:surface))}
            StartupDeferredView {paperDockContent(day,page:page,selected:nil,isTyping:false)}
                .frame(maxWidth:.infinity)
                .frame(height:58)
                .disabled(editorSession.inspectorFailed || editorSession.inspectorProposal != nil)
        }
        .padding(.horizontal,12).padding(.bottom,7)
        .foregroundStyle(theme.ink))
    }

    // Separate the inspector and dock at their construction boundaries, rather
    // than erasing only the already-built outer toolbar. Empty pages never
    // construct an inspector; keep the existing conditional layout and IDs.
    private var activeStudioTool: StudioTool? {
        switch editorSession.editorInspector {
        case .studio: return .template
        case .pageLayout: return .layout
        case .pageStyle: return paperStyleOnly ? .background : .style
        case .pageMotion: return .motion
        default: return nil
        }
    }

    private func chooseStudioTool(_ tool: StudioTool,day: String) {
        if activeStudioTool == tool {closeEditorInspector(day);return}
        guard !promptBeforeDraftExit(day,{chooseStudioTool(tool,day:day)}),
              commitEditorProposal(day),finishInline(day) else {return}
        if editorSession.editorInspector == .pageLayout {
            invalidateArrangementImports();leaveLayoutGroup()
        }
        clearStudioFill()
        studioSlotEditing=false;clearStudioSlotDrag()
        clearDirectGroupInteraction();templateGroupSelected=false
        typing=false
        selection=nil
        editorSession.editorInspector=nil
        switch tool {
        case .template: studioWorkspaceTab = .templates;editorSession.editorInspector = .studio
        case .media:
            layoutAfterPicker=false
            librarySelection.removeAll()
            selectingLibrary=false
            showsEditorSources=true;showsTrayStickers=false
            palette=true
        case .background: beginPageStyle(day,selected:[],paperOnly:true)
        case .layout: requestAutoLayout(day)
        case .style: beginPageStyle(day,selected:[])
        case .text: addTextOnPaper(day)
        case .motion: editorSession.editorInspector = .pageMotion
        }
    }

    private func exportStudio(_ day:String) {
        guard !promptBeforeDraftExit(day,{exportStudio(day)}) else{return}
        guard commitEditorProposal(day),finishInline(day) else{return}
        do {
            let value=try MomentTemplate.capture(store.displayPage(day))
            let data=try store.studioFile(value)
            let url=FileManager.default.temporaryDirectory.appendingPathComponent("Moments-\(UUID().uuidString).json")
            try data.write(to:url,options:.atomic)
            UserDefaults.standard.set(try JSONEncoder().encode(value),forKey:MomentTemplate.savedKey)
            sharedFile=JournalSharedFile(url:url)
        } catch {show(error.localizedDescription)}
    }

    private func clearStudioFill() {
        studioFillDay=nil;studioFillBaseline=nil;studioFillSlot=nil;studioFillChoice=false
    }

    private func beginStudioFill(_ day:String,slot:Int?=nil) {
        var source=store.displayPage(day)
        let preview=studioDraft.flatMap{$0.day==day && $0.source==source ? $0.proposed:nil}
        if preview == nil {
            guard !promptBeforeDraftExit(day,{beginStudioFill(day,slot:slot)}),commitEditorProposal(day),finishInline(day) else{return}
            source=store.displayPage(day)
        }
        guard (preview ?? source).studio != nil else{chooseStudioTool(.media,day:day);return}
        let vacant=store.studioVacantSlots(in:preview ?? source)
        guard !vacant.isEmpty,slot.map(vacant.contains) ?? true else {
            if slot==nil && preview==nil {
                clearStudioFill()
                chooseStudioTool(.media,day:day)
                show(studioText("没有可填空位，继续自由添加。","No available slots. Add independent media instead."))
            } else {
                show(studioText("没有可填空位，请选择其他位置或先使用模板。","No available slot. Choose another slot or use the template first."))
            }
            return
        }
        invalidateArrangementImports()
        studioFillDay=day;studioFillBaseline=source;studioFillSlot=slot;studioFillChoice=true
    }

    private func acceptStudioPhotos(_ entries:[PickedPaperBackground],day:String,cameraAspect:JournalCameraAspect?=nil)throws {
        let staged=try store.stageLayoutPhotos(entries,day:day,appending:studioDraft != nil ? stagedLayoutMedia:nil,cameraAspect:cameraAspect)
        try finishStudioFill(staged,day:day)
    }

    private func finishStudioFill(_ staged:PersonalStore.StagedLayoutMedia,day:String)throws {
        guard studioFillDay==day,let expected=studioFillBaseline,expected==staged.baseline,
              store.displayPage(day)==expected else{throw PersonalStorageError.invalid}
        if let draft=studioDraft,draft.day==day,draft.source==expected {
            // The source selector supplies additional preview media without
            // applying the theme or writing resources to the notebook.
            let assigned=try store.assigningStudioPreviewFill(staged,preview:draft.proposed,slot:studioFillSlot)
            let proposed=try store.studioFilledPreview(assigned,preview:draft.proposed,slot:studioFillSlot)
            stagedLayoutMedia=assigned
            studioDraft=StudioDraft(day:day,source:expected,proposed:proposed,recipe:draft.recipe,keeping:nil,
                package:draft.package,importedBackgroundPreview:draft.importedBackgroundPreview,preserveGrid:false)
        } else {
            _=try store.fillStudioFromStage(staged,day:day,slot:studioFillSlot)
        }
        clearStudioFill()
        selection=nil;editorSession.editorInspector = .studio
        show(MomentL10n.text("Photos added."))
    }

    @ViewBuilder private func studioPanel(_ day:String,surface:EditorV3Surface) -> some View {
        let source=calendarDraft?.source ?? layoutBaseline(day)
        if calendarLayoutDay==day {
            EditorV3Panel(title:"Calendar",surface:surface,close:{closeEditorInspector(day)}) {
                CalendarLayoutPanel(source:source,store:store,ink:theme.ink,rebuilding:source.calendarSheet != nil,stage:{recipe,autoFill,proposed,draftID,assignments,overflowIDs in
                    guard capture.route == .paper(day),layoutBaseline(day)==source else{return}
                    calendarDraft=CalendarDraft(day:day,source:source,recipe:recipe,autoFill:autoFill,proposed:proposed,rebuilding:source.calendarSheet != nil,draftID:draftID,assignments:assignments,overflowIDs:overflowIDs)
                    layoutFailure=nil
                },discard:{invalidateArrangementImports();calendarDraft=nil;layoutFailure=nil},chooseMedia:{
                    if calendarDraft != nil {layoutSourceMenuAction(day)}
                    else {show(studioText("先选择日历模板","Choose a calendar template first"))}
                },canvasTransform:calendarDraft?.recipe.draftTransform,canvasRecipe:calendarDraft?.recipe,canvasAssignments:calendarDraft?.assignments,canvasOverflowIDs:calendarDraft?.overflowIDs,canvasDraftID:calendarDraft?.draftID,previewImage:{stagedLayoutMedia?.previewImage($0)})
                if calendarDraft != nil {layoutSourceMenu(day)}
                layoutDraftActions(day);layoutRecovery(day)
            }
        } else {
            EditorV3Panel(title:"Presets",surface:surface,close:{closeEditorInspector(day)},compactContent:true,
                          compactContentLimit:min(300,max(132,paperWorkspaceSize.height>240 ? paperWorkspaceSize.height*0.38:240))) {
                // Older pages keep their saved calendar data until an explicit
                // template replacement. The same library is available here;
                // no independent calendar rebuild is entered by a new edit.
                if let calendar=source.calendarSheet,studioDraft==nil {
                    HStack {
                        Button {perform {try store.navigateCalendar(day,delta:-1)}} label:{Image(systemName:"chevron.left").frame(minWidth:44,minHeight:44)}
                        Spacer()
                        Text(calendar.title).font(.caption.weight(.medium))
                        Spacer()
                        Button {perform {try store.navigateCalendar(day,delta:1)}} label:{Image(systemName:"chevron.right").frame(minWidth:44,minHeight:44)}
                    }.buttonStyle(.plain)
                    Text(calendar.subtitle).font(.caption2).foregroundStyle(.secondary)
                    Button(studioText("整体编辑","Edit template group")) {selectTemplateGroup(day)}.frame(minHeight:44)
                        .disabled(source.editableTemplateMemberIDs.count<2).accessibilityIdentifier("template-group-select")
                    ScrollView(.horizontal,showsIndicators:false) {
                        HStack(spacing:8) {
                            ForEach(source.items.filter{$0.calendarSlotDate != nil},id:\.id) {slot in
                                Button {
                                    editorSession.editorInspector=nil;selection=slot.id
                                } label:{
                                    VStack(spacing:3) {
                                        Image(systemName:slot.isEmptyPhotoFrame ? "plus.rectangle":"photo")
                                        Text(slot.calendarSlotDate ?? "").font(.caption2)
                                    }.padding(8)
                                }.buttonStyle(.bordered)
                            }
                        }
                    }
                }
                Color.clear.frame(height:0)
                .confirmationDialog(studioText("移除模板主题？","Remove template theme?"),
                    isPresented:Binding(get:{templateThemeRemovalDay==day},set:{if !$0 {templateThemeRemovalDay=nil}}),
                    titleVisibility:.visible) {
                        Button(studioText("移除主题","Remove theme"),role:.destructive) {
                            perform {try store.removeStudioTheme(day:day,expected:source)}
                        }
                    } message:{Text(studioText("保留素材、手动内容和已更换的背景。","Keeps media, authored content and any background you replaced."))}
                StudioPicker(page:store.displayPage(day),previewPage:studioDraft?.proposed,store:store,drawing:$studioDrawing,slotEditing:$studioSlotEditing,workspaceTab:$studioWorkspaceTab,
                    groupActive:activeTemplateGroup,endGroup:{templateGroupSelected=false;clearDirectGroupInteraction()},
                    alignGroup:{direction in
                        let alignment:StudioGroupAlignment = direction == "left" ? .left:direction == "right" ? .right:direction == "top" ? .top:direction == "bottom" ? .bottom:.center
                        adjustTemplateGroup(day,factor:1,alignment:alignment)
                    },scaleGroup:{adjustTemplateGroup(day,factor:$0)},stagedImage:{stagedLayoutMedia?.previewImage($0)},exportTemplate:{exportStudio(day)},apply:{value,keeping,metadata in
                    guard capture.route == .paper(day),editing else{return}
                    perform {
                        if let value {try store.applyStudio(value,day:day,keeping:keeping,metadata:metadata)}
                        else {try store.detachStudioLayout(day:day,expected:store.displayPage(day))}
                        selection=nil
                        if !metadata {revealReplay=reduceMotion ? nil:UUID()}
                    }
                },preview:{recipe,keeping,package,preserveGrid in
                    stageStudio(recipe,keeping:keeping,day:day,package:package,preserveGrid:preserveGrid)
                },commitPreview:{
                    guard commitEditorProposal(day,applyArrangement:true) else{return false}
                    // The compact preset drawer has no own close button and
                    // can cover lower slots. Return to the editable paper on
                    // success; on write failure leave the retryable draft open.
                    editorSession.editorInspector=nil
                    studioDrawing=false
                    return true
                },discardPreview:{
                    invalidateArrangementImports();studioDraft=nil;stagedLayoutMedia=nil;clearStudioFill();layoutFailure=nil
                },media:{beginStudioFill(day)},selectGroup:{selectTemplateGroup(day,keepingStudio:true)},
                adjustStructure:{recipe,finished in
                    adjustStudioStructure(recipe,day:day,finished:finished)
                },cancelAdjustment:{directParameterPreview=nil},
                removeTheme:{templateThemeRemovalDay=day},slot:{beginStudioFill(day,slot:$0)},error:{show($0)})
                layoutRecovery(day)
            }
        }
    }

    private func adjustStudioStructure(_ recipe:MomentTemplate,day:String,finished:Bool)->Bool {
        guard pendingDirectSave==nil,editing,capture.route == .paper(day),
              editorSession.editorInspector == .studio else{return false}
        let source=studioWorkspacePage(day)
        do {
            let next=try store.studioAdjustedProposal(recipe,source:source)
            if finished {
                directParameterPreview=nil
                if studioDraft != nil {return replaceStudioDraft(day,source:source,proposed:next)}
                return commitDirectSave(day,source:source,preview:next,action:{
                    try store.applyStudio(recipe,day:day,metadata:true,expected:source)
                })
            }
            var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
            withTransaction(transaction){directParameterPreview=next}
            return true
        } catch {
            if finished {directParameterPreview=nil;show(error.localizedDescription)}
            return false
        }
    }

    private func layoutSourceMenuAction(_ day:String) {
        calendarSlotImportTarget=nil
        beginPaperCapture(day,fromLibrary:true,intent:.originals,layoutDraftOnly:true)
    }

    private var textInspectorOpen:Bool {
        editorSession.editorInspector.map{[EditorV3Section.style,.font,.textPreset,.textErase].contains($0)} == true
    }

    @ViewBuilder private func textDock(_ layer:PersonalLayer,day:String,isTyping:Bool)->some View {
        if isTyping {
            // Keyboard owns editing; Done is the existing adjacent dock action.
            Text(studioText("输入文字","Enter text")).font(.caption).foregroundStyle(.secondary).padding(.horizontal,12)
        } else if textInspectorOpen {
            editorDockButton("text.cursor",studioText("改字","Edit"),"Edit text on paper") {
                // Keep the inspector and failed preview visible until its save
                // succeeds; entering input must never silently lose a style.
                guard commitEditorProposal(day),finishInline(day) else{return}
                if let current=store.displayPage(day).items.first(where:{$0.id==layer.id}) {beginInline(current,day:day)}
            }
            editorSectionButton(.textPreset,icon:"square.grid.2x2",label:studioText("预设","Presets"),day:day)
            if editorSession.editorInspector == .textErase {
                editorSectionButton(.style,icon:"chevron.left",label:studioText("返回样式","Style"),day:day)
            } else {
                editorSectionButton(.style,icon:"paintbrush",label:studioText("样式","Style"),day:day)
            }
            editorSectionButton(.font,icon:"textformat",label:studioText("字体","Font"),day:day)
        } else {
            editorDockButton("textformat",studioText("编辑文字","Edit text"),"Edit text") {
                guard commitEditorProposal(day),finishInline(day) else{return}
                if let current=store.displayPage(day).items.first(where:{$0.id==layer.id}) {
                    textEditCheckpoint=store.textSessionCheckpoint(current.id,day:day)
                }
                boardScroll.beginTextViewport()
                editorSession.editorInspector = lastTextSection;editorSession.inspectorReveal=UUID()
            }.accessibilityIdentifier("editor-text-open")
        }
    }

    @ViewBuilder private func textExclusiveDock(_ layer:PersonalLayer,day:String,page:PersonalPage,isTyping:Bool)->some View {
        HStack(spacing:2) {
            if isTyping {
                textDock(layer,day:day,isTyping:true)
            } else if layer.locked == true {
                editorDockButton("lock.open","Unlock","Unlock") {
                    var next=layer;next.locked=false;_ = commitEditorStyle(next,day:day)
                }
                textMoreMenu(layer,day:day,page:page)
            } else {
                textDock(layer,day:day,isTyping:false)
                if textInspectorOpen {
                    textMoreMenu(layer,day:day,page:page)
                } else {
                    if page.editableTemplateMemberIDs.contains(layer.id) && page.editableTemplateMemberIDs.count>=2 {
                        editorDockButton("rectangle.3.group",studioText("整体","Group"),studioText("选中模板整体","Select template group")) {selectTemplateGroup(day)}
                    }
                    editorSectionButton(.layers,icon:"square.3.layers.3d",label:"Arrange",day:day)
                    textMoreMenu(layer,day:day,page:page)
                }
            }
        }
    }

    private func textMoreMenu(_ layer:PersonalLayer,day:String,page:PersonalPage)->some View {
        Menu {
            if textInspectorOpen {
                if layer.supportsExplicitTextEditing && layer.explicitTextLines != true {
                    Button {
                        guard commitEditorProposal(day),let current=store.displayPage(day).items.first(where:{$0.id==layer.id}) else{return}
                        var next=current;next.explicitTextLines=true;next.autoTextWidth=true;next.textWidth=nil
                        _ = commitEditorStyle(next,day:day,expected:current)
                    } label:{Label(studioText("改为手动换行","Use manual line breaks"),systemImage:"return")}
                }
                Button {
                    guard commitEditorProposal(day),finishInline(day) else{return}
                    textEditCheckpoint=nil;editorSession.editorInspector = .layers
                } label:{Label(MomentL10n.text("Arrange"),systemImage:"square.3.layers.3d")}
            }
            if layer.locked != true {
                if !textInspectorOpen {
                    Button {duplicateSelectedText(layer.id,day:day)} label:{Label(MomentL10n.text("Duplicate"),systemImage:"plus.square.on.square")}
                }
                Button {
                    guard commitEditorProposal(day),let current=store.displayPage(day).items.first(where:{$0.id==layer.id}) else{return}
                    var next=current;next.locked=true
                    if commitEditorStyle(next,day:day,expected:current) {textEditCheckpoint=nil;editorSession.editorInspector=nil}
                } label:{Label(MomentL10n.text("Lock"),systemImage:"lock")}
            }
            Button {guard commitEditorProposal(day),finishInline(day) else{return};transferMoving=true;transferDate = .now;transferBookPage=nil;transferOpen=true} label:{Label(MomentL10n.text("Move to another page"),systemImage:"arrow.right")}
            Button {guard commitEditorProposal(day),finishInline(day) else{return};transferMoving=false;transferDate = .now;transferBookPage=nil;transferOpen=true} label:{Label(MomentL10n.text("Copy to another page"),systemImage:"calendar.badge.plus")}
            Button {guard commitEditorProposal(day),finishInline(day) else{return};selection=nil;editorSession.editorInspector=nil} label:{Label(MomentL10n.text("Deselect"),systemImage:"xmark.circle")}
            if !textInspectorOpen {
                Button(role:.destructive) {
                    deleteSelectedText(layer.id,day:day)
                } label:{Label(MomentL10n.text("Delete"),systemImage:"trash")}
            }
        } label:{
            EditorV3DockGlyph(icon:"ellipsis",title:studioText("更多","More"),active:false,ink:theme.ink).frame(width:58,height:48).contentShape(Rectangle())
        }.accessibilityLabel(studioText("更多文字操作","More text actions")).accessibilityIdentifier("editor-text-more")
    }

    @MainActor private func textColorPaper(_ day:String)throws->JournalPaperColorSource {
        guard capture.route == .paper(day),commitEditorProposal(day),finishInline(day) else{throw PersonalStorageError.invalid}
        let page=store.displayPage(day)
        let extent=page.boardExtent()
        let unit=min(520/max(1,extent.width),1024/max(1,extent.height))
        let board=PaperBoardGeometry(extent:extent,unit:unit)
        var keys=Set(page.items.filter{$0.hasMedia && $0.templateStickerTrim==nil}.map(\.sticker))
        if let background=page.paperBackground {keys.insert(background.still)}
        var images:[String:UIImage]=[:]
        var trimmed:[UUID:UIImage]=[:]
        let maximum=min(768,max(128,Int(sqrt(4_000_000.0/Double(max(1,keys.count+page.items.filter{$0.templateStickerTrim != nil}.count))))))
        for key in keys {
            guard let bytes=store.bytes(key) else{throw PersonalStorageError.invalid}
            images[key]=try StickerShareExport.decode(bytes,maximum:maximum)
        }
        for layer in page.items where layer.isSticker && layer.templateStickerTrim != nil {
            trimmed[layer.id]=try store.exportTrimmedSticker(layer,maximum:maximum)
        }
        let paperTheme=theme
        let originalStore=store
        @MainActor func render(_ framePage:PersonalPage,_ frameImages:[String:UIImage],_ frameTrim:[UUID:UIImage],sampleTime:Double?=nil)throws->UIImage {
        let (renderedPage, renderedImages) = try JournalExport.rasterInputs(page: framePage, images: frameImages)
        let content = JournalStaticCanvas(page: renderedPage, board: board, visibleHeight: board.size.height,
                                          images: renderedImages, trimmedImages: frameTrim, rasterGrade: true,sampleTime:sampleTime)
            .background {
                if page.compositionPaper == nil {
                    Group {
                        if let color = page.paperColor { color.color }
                        else { PersonalPaper(theme: paperTheme, finish: page.finish) }
                    }.journalMaterial(page.basePaperMaterial,unit:board.unit)
                }
            }
        let renderer=ImageRenderer(content:content)
        renderer.scale=1
        guard let image=renderer.uiImage else{throw PersonalStorageError.invalid}
        return try JournalGradeRaster.apply(image,grade:page.pageGrade)
        }
        let still=try render(page,images,trimmed)
        let hasMotion=page.paperBackground?.movie != nil || page.items.contains {
            $0.motionPaused != true && ($0.photoMovie != nil || $0.dynamicSticker?.valid == true || ($0.decorationMotion?.valid == true && $0.decorationMotion?.paused == false))
        }
        guard hasMotion else {return JournalPaperColorSource(still:still)}
        return JournalPaperColorSource(still:still,motion:{ time in
            let samples=try await StudioMovie.previewMovieSamples(page:page,store:originalStore,time:time)
            try Task.checkCancellation()
            let frame=try StudioMovie.sampledInputs(page:page,images:images,trim:trimmed,
                samples:samples,time:time,frameData:{originalStore.bytes($0)})
            return try render(frame.page,frame.images,frame.trim,sampleTime:time)
        },motionDuration:{
            try await StudioMovie.previewDuration(page:page,store:originalStore)
        })
    }

    private func textEraseOverlay(_ target:PersonalLayer,day:String,board:PaperBoardGeometry)->some View {
        let section:EditorV3Section=target.isText ? .textErase:.stickerErase
        return JournalTextEraseSurface(target:target,center:board.local(target.at),unit:board.unit,
            diameter:textBrushDiameter,hardness:textBrushHardness,restore:textBrushRestore,
            ownsBrushInput: !paperTouches.blocked && !paperPinching && comparingEraserID == nil,
            showsSizePreview:textBrushSizing,
            canDraw:{canEditTextInspector(target.id,day:day,section:section) && !paperTouches.blocked && !paperPinching && comparingEraserID == nil},
            preview:{value,baseline in
                guard canEditTextInspector(target.id,day:day,section:section),
                      store.displayPage(day).items.first(where:{$0.id==target.id})==baseline else{return}
                stageEditorStyle(value,day:day,expected:baseline)
            },
            finish:{if canEditTextInspector(target.id,day:day,section:section) {_ = commitEditorProposal(day)}},
            cancel:{}, // A cancelled stroke has never staged a store proposal.
            limit:{show(studioText("笔迹已达上限，可撤销或恢复全部后继续","Brush limit reached. Undo or restore all to continue."))})
            .id(target.id)
    }

    private func textEraseControls(_ layer:PersonalLayer,day:String)->some View {
        VStack(spacing:3) {
            HStack(spacing:8) {
                Picker("Brush",selection:$textBrushRestore) {
                    Text(studioText("擦除","Erase")).tag(false)
                    Text(studioText("恢复","Restore")).tag(true)
                }.pickerStyle(.segmented).accessibilityLabel(studioText("笔刷模式","Brush mode"))
                Button(studioText("恢复全部","Restore all")) {
                    guard commitEditorProposal(day),var current=store.displayPage(day).items.first(where:{$0.id==layer.id}) else{return}
                    let previous=current;current.eraserHistory=nil
                    _=commitEditorStyle(current,day:day,expected:previous)
                }.font(.caption).frame(minHeight:44).disabled(layer.eraserHistory?.isEmpty != false)
                Image(systemName:"square.split.2x1").font(.system(size:16)).frame(width:44,height:44)
                    .contentShape(Rectangle())
                    .onLongPressGesture(minimumDuration:0.12,pressing:{pressed in
                        comparingEraserID=pressed && selection==layer.id ? layer.id:nil
                    },perform:{})
                    .accessibilityLabel(studioText("按住查看擦除前","Hold to compare before erasing"))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction {comparingEraserID=comparingEraserID==layer.id ? nil:layer.id}
            }
            HStack {
                Text(studioText("尺寸","Size")).font(.caption).frame(minWidth:48,alignment:.leading)
                Slider(value:$textBrushDiameter,in:6...100,step:1,onEditingChanged:{textBrushSizing=$0})
                    .accessibilityLabel(studioText("笔刷尺寸","Brush size"))
                Text("\(Int(textBrushDiameter))").font(.caption.monospacedDigit()).frame(width:40,alignment:.trailing)
            }.frame(minHeight:40)
            HStack {
                Text(studioText("硬度","Hardness")).font(.caption).frame(minWidth:48,alignment:.leading)
                Slider(value:$textBrushHardness,in:0...1,step:0.05)
                    .accessibilityLabel(studioText("笔刷硬度","Brush hardness"))
                Text("\(Int(textBrushHardness*100))%").font(.caption.monospacedDigit()).frame(width:40,alignment:.trailing)
            }.frame(minHeight:40)
        }.tint(theme.ink)
        .onAppear {
            if eraserCheckpoint?.id != layer.id || eraserCheckpoint?.day != day {
                eraserCheckpoint=store.textSessionCheckpoint(layer.id,day:day)
                textBrushRestore=false
            }
        }
        .onDisappear {textBrushSizing=false;comparingEraserID=nil}
        .id(layer.id)
    }

    private func finishEraser(_ day:String) {
        guard commitEditorProposal(day) else{return}
        comparingEraserID=nil;textBrushSizing=false;eraserCheckpoint=nil
        closeEditorInspector(day) // Preserve the existing Done path to normal paper selection.
    }

    private func discardEraser(_ day:String) {
        guard let checkpoint=eraserCheckpoint,checkpoint.day==day,selection==checkpoint.id,
              capture.route == .paper(day),pendingDirectSave==nil,
              let current=store.displayPage(day).items.first(where:{$0.id==checkpoint.id}),current.locked != true else{return}
        do {
            try store.discardTextSession(checkpoint,expected:current,allowArtwork:true)
            editorSession.discardProposal();eraserCheckpoint=nil;comparingEraserID=nil;textBrushSizing=false
            editorSession.editorInspector = current.isText ? .style:nil
        } catch {show(error.localizedDescription)}
    }

    // Recovery sits above scrolling controls so a failed text edit never
    // appears to be saved or forces the user to hunt for Retry.
    private func textSaveRecovery(_ day:String)->some View {
        VStack(alignment:.leading,spacing:4) {
            Label(studioText("修改尚未保存","Changes not saved"),systemImage:"exclamationmark.circle")
                .font(.caption.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text(studioText("预览已保留，可以重试或放弃此次未保存的修改。","Preview kept. Retry or discard the unsaved change."))
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal:false,vertical:true)
            HStack(spacing:12) {
                Button(studioText("重试","Retry")) {_ = commitEditorProposal(day)}
                    .font(.subheadline.weight(.semibold)).frame(minHeight:44)
                Spacer(minLength:0)
                Button(studioText("放弃未保存修改","Discard unsaved change")) {editorSession.discardProposal()}
                    .font(.caption).frame(minHeight:44)
            }.buttonStyle(.plain)
        }.padding(8)
            .background(theme.ink.opacity(0.08),in:RoundedRectangle(cornerRadius:10))
            .accessibilityIdentifier("text-save-recovery")
    }

    private func paperInspectorContent(_ section:EditorV3Section,day:String,page:PersonalPage,selected:PersonalLayer?,surface:EditorV3Surface)->AnyView {
        AnyView(Group {
            if section.isErase,let layer=selected,layer.locked != true,
               (layer.isText && section == .textErase || !layer.isText && layer.supportsEraser && section == .stickerErase) {
                EditorV3Panel(title:layer.isText ? "Text eraser":studioText("橡皮擦","Eraser"),surface:surface,close:{finishEraser(day)},confirmClose:true,cancel:{discardEraser(day)},cancelImmediately:true) {
                    if editorSession.inspectorFailed {textSaveRecovery(day)}
                    textEraseControls(layer,day:day)
                        .disabled(editorSession.inspectorFailed)
                }
            } else if section == .studio {
                StartupDeferredView {AnyView(studioPanel(day,surface:surface))}
            } else if section == .pageLayout {
                EditorV3Panel(title:"Layout",surface:surface,close:{closeEditorInspector(day)}) {
                    let source=layoutBaseline(day)
                    StartupDeferredView {AnyView(directLayoutLibrary(day,page:source))}
                    StartupDeferredView {AnyView(layoutRecovery(day))}
                }
            } else if section == .pageStyle,let draft=pageStyleDraft {
                EditorV3Panel(title:paperStyleOnly ? "Paper":"Style",surface:surface,close:{_ = commitEditorProposal(day)},compactContent:true) {
                    PageStylePanel(draft:draft,ink:theme.ink,update:{pageStyleDraft=$0},
                        art:{openPageStyleArt(day)},apply:{applyPageStyle(day)},cancel:{_ = commitEditorProposal(day)},
                        saving:pageStyleSaveTask != nil,progress:pageStyleProgress,backgroundStore:store,importBackground:{kind in beginPaperBackgroundImport(day,kind:kind)},compareGrade:{comparingPageGrade=$0},comparePhotos:{comparingBatchPhotoGrade=$0},failure:pageStyleFailure,discard:{discardPageStyle(day)},paperOnly:paperStyleOnly,advance:{chooseStudioTool(paperStyleOnly ? .layout : .motion,day:day)})
                }
            } else if section == .pageMotion {
                EditorV3Panel(title:"Motion",surface:surface,close:{revealReplay=nil;closeEditorInspector(day)}) {
                    pageRevealControls(day,page:page)
                }
            } else if section == .decorLibrary {
                EditorV3Panel(title:"Decor",surface:surface,close:{editorSession.editorInspector=nil}) {
                    VectorKitLibrary(day:PageRef.isCustom(day) ? PersonalDay.today : day,ink:theme.ink,
                        addAnimated:{value,motion,keepOpen in
                            insertSystemDecor(value,motion:motion,day:day,keepOpen:keepOpen,fromTray:false)
                        }) { value,keepOpen in
                            insertSystemDecor(value,motion:nil,day:day,keepOpen:keepOpen,fromTray:false)
                        }
                }
            } else if section == .paper {
                EditorV3Panel(title: "Paper", surface: surface, close: { editorSession.editorInspector = nil }) {
                    HStack(spacing: 6) {
                        ForEach(PaperFinish.allCases, id: \.self) { finish in
                            Button {
                                perform { try store.paper(finish, day: day) }
                            } label: {
                                VStack(spacing: 3) {
                                    PersonalPaper(theme: theme, finish: finish)
                                        .frame(height: 35).clipShape(RoundedRectangle(cornerRadius: 7))
                                    Text(MomentL10n.text(finish.rawValue)).font(.system(size: 10)).lineLimit(1)
                                }.frame(maxWidth: .infinity, minHeight: 44)
                            }.buttonStyle(.plain)
                            .accessibilityIdentifier("paper-" + finish.rawValue)
                            .accessibilityAddTraits(page.finish == finish ? .isSelected : [])
                        }
                    }
                }
            } else if section == .layers, let layer = selected {
                EditorV3Panel(title:"Layers",surface:surface,close:{ closeEditorInspector(day) }) {
                    editorLayerStrip(day,page:page,selected:layer)
                }
            } else if let layer = selected, layer.locked != true {
                EditorV3Panel(title: section == .material ? studioText("材质","Material"):section.rawValue, surface: surface, close: { closeEditorInspector(day) },textInspector:layer.isText && [.style,.font,.textPreset].contains(section),fixedTextTabs:layer.isText && section == .style,textWorkspaceHeight:layer.isText ? paperWorkspaceSize.height:nil,confirmClose:layer.isText,cancel:layer.isText && textEditCheckpoint?.id==layer.id ? {discardTextEdit(day)}:nil) {
                    if layer.isText && editorSession.inspectorFailed {textSaveRecovery(day)}
                    EditorV3Inspector(section: section, layer: layer, store: store, ink: theme.ink,
                        change: {
                            guard !layer.isText || canEditTextInspector(layer.id,day:day,section:section) else{return false}
                            return commitEditorStyle($0,day:day,expected:layer)
                        },
                        preview: {
                            guard !layer.isText || canEditTextInspector(layer.id,day:day,section:section) else{return}
                            stageEditorStyle($0,day:day,expected:layer)
                        },
                        finish: {
                            guard !layer.isText || canEditTextInspector(layer.id,day:day,section:section) else{return false}
                            return commitEditorProposal(day)
                        },
                        discard: {
                            discardEditorInspectorPreview(layer, day: day, section: section)
                        },comparePhoto:{active in
                            comparingPhotoID=active ? layer.id:nil
                        },componentText:Binding(get:{
                            store.displayPage(day).items.first(where:{$0.id==layer.id})?.decoration?.kitText ?? ""
                        },set:{ value in
                            // Fast typing may deliver several callbacks before the inspector redraws.
                            // Merge just this field into the current live layer, not a stale snapshot.
                            guard capture.route == .paper(day),selection==layer.id,
                                  editorSession.editorInspector == .decorStyle,
                                  var current=store.displayPage(day).items.first(where:{$0.id==layer.id}),
                                  current.locked != true,current.decoration?.kitComponentSpec?.textKind=="text" else{return}
                            let before=current
                            current.decoration?.kitText=String(value.prefix(60))
                            _ = commitEditorStyle(current,day:day,expected:before)
                        }),openTextErase:{
                            guard layer.isText,selection==layer.id,commitEditorProposal(day),finishInline(day) else{return}
                            editorSession.editorInspector = .textErase
                            editorSession.inspectorReveal=UUID()
                        },colorPaper:layer.isText ? {try textColorPaper(day)}:nil)
                    .id(layer.id)
                    .disabled(layer.isText && editorSession.inspectorFailed)
                    if !layer.isText && editorSession.inspectorFailed {
                        HStack {
                            Button("Retry") { commitEditorProposal(day) }
                            Spacer()
                            Button("Discard") { editorSession.discardProposal() }
                        }.font(.caption).frame(minHeight: 44)
                    }
                }
                .id(section)
            }
        })
    }

    private func paperDockContent(_ day:String,page:PersonalPage,selected:PersonalLayer?,isTyping:Bool)->AnyView {
        // Select the dock before building any variadic SwiftUI content.
        // 54.1 exhausted the stack at directGroupDock entry, with the
        // parent GeometryReader/VStack/HStack/ScrollView still on stack.
        if editorSession.editorInspector == .studio,calendarLayoutDay != day,selected == nil {
            return AnyView(StudioWorkspaceDock(active:studioWorkspaceTab,recipe:studioDraft?.proposed.studio ?? page.studio,ink:theme.ink,close:{
                guard !promptBeforeDraftExit(day,{closeEditorInspector(day)}) else{return}
                closeEditorInspector(day)
            },choose:{tab in
                guard studioWorkspaceTab != tab,pendingDirectSave==nil else{return}
                clearDirectGroupInteraction();templateGroupSelected=false;studioSlotEditing=false;clearStudioSlotDrag();studioDrawing=false
                studioWorkspaceTab=tab
                if tab == .group,!studioWorkspacePage(day).studioHasLockedMembers {selectTemplateGroup(day,keepingStudio:true)}
            }).foregroundStyle(theme.ink).padding(.horizontal,4))
        }
        if activeTemplateGroup {
            return AnyView(TemplateGroupDockSurface(ink:theme.ink,adjust:{factor,alignment in
                guard editing,capture.route == .paper(day),activeTemplateGroup else{return}
                adjustTemplateGroup(day,factor:factor,alignment:alignment)
            },deselect:{
                guard capture.route == .paper(day),activeTemplateGroup else{return}
                templateGroupSelected=false;clearDirectGroupInteraction()
            }).padding(.horizontal,4))
        }
        if activeDirectGroup != nil {
            return AnyView(StartupDeferredView {directGroupDock(day)}.padding(.horizontal,4))
        }
        // Text has one exclusive dock. Never append the old object/Precision actions.
        if let layer=selected,layer.isText {
            return AnyView(StartupDeferredView {AnyView(textExclusiveDock(layer,day:day,page:page,isTyping:isTyping))}.padding(.horizontal,4))
        }
        return AnyView(
        HStack(spacing: 2) {
            if let layer = selected {
                if page.editableTemplateMemberIDs.contains(layer.id) && page.editableTemplateMemberIDs.count>=2 {
                    editorDockButton("rectangle.3.group",studioText("整体","Group"),studioText("选中模板整体","Select template group")) {selectTemplateGroup(day)}
                        .accessibilityIdentifier("editor-template-group")
                } else if layer.hasMedia,let group=layer.directLayoutGroup,layer.locked != true,!JournalDirectLayout.members(page,group:group).isEmpty {
                    editorDockButton("rectangle.3.group",studioText("整体","Group"),studioText("选中整体","Select layout group")) {requestAutoLayout(day)}
                        .accessibilityIdentifier("editor-layout-selected")
                }
                if layer.locked == true {
                    editorDockButton("lock.open", "Unlock", "Unlock") {
                        var next = layer; next.locked = false; commitEditorStyle(next, day: day)
                    }
                } else if layer.isDecoration {
                    editorSectionButton(.decorStyle,icon:"paintbrush",label:"Style",day:day)
                    if layer.supportsEraser {editorSectionButton(.stickerErase,icon:"eraser",label:studioText("橡皮擦","Eraser"),day:day)}
                    if layer.decorationMotion?.isSystemPreset != true && layer.decoration?.isKitComponentFixedColor != true && (layer.decoration?.isKitVector != true || layer.decoration?.canTintKit == true) {
                        editorSectionButton(.color,icon:"paintpalette",label:"Color",day:day)
                    }
                    if layer.decorationMotion?.isSystemPreset != true && layer.decoration?.isKitArtwork != true {
                        editorSectionButton(.decorStroke,icon:"lineweight",label:"Stroke",day:day)
                    }
                    editorSectionButton(.decorSize,icon:"arrow.up.left.and.arrow.down.right",label:"Size",day:day)
                    editorDockButton("checkmark.circle","Select","Select decorations") {enterPaperMulti(day)}
                        .accessibilityIdentifier("editor-decoration-select")
                } else if layer.isSticker {
                    editorSectionButton(.outline, icon: "circle.dashed", label: "Outline", day: day)
                    editorSectionButton(.stickerErase,icon:"eraser",label:studioText("橡皮擦","Eraser"),day:day)
                    editorPrecisionButton(layer)
                    // A primary transform belongs next to Outline, not
                    // behind secondary tools in the horizontal dock.
                    editorDockButton("rotate.right", "Rotate", "Rotate sticker") {
                        guard commitEditorProposal(day),
                              let current = store.displayPage(day).items.first(where: { $0.id == layer.id }),
                              current.locked != true else { return }
                        var next = current
                        next.angle = (next.angle + 15).truncatingRemainder(dividingBy: 360)
                        _ = commitEditorStyle(next, day: day, expected: current)
                    }
                    editorSectionButton(.effect, icon: "square.on.square", label: "Effect", day: day)
                    editorDockButton("paintbrush.pointed", "Art", "Art") { openCanvasArt(day,selected:layer.id) }
                        .accessibilityIdentifier("editor-sticker-art")
                    editorDockButton("checkmark.circle","Select","Select stickers") {enterPaperMulti(day)}
                        .accessibilityIdentifier("editor-sticker-select")
                    editorSectionButton(.flip, icon: "arrow.left.and.right", label: "Flip", day: day)
                    editorDuplicateButton(layer, day: day)
                } else {
                    editorDockButton("crop", layer.preservesStudioPhotoFrame ? "Reframe":"Crop", "Crop photo") { beginEditorCrop(layer, day: day) }.disabled(layer.isEmptyPhotoFrame)
                    if layer.supportsEraser {editorSectionButton(.stickerErase,icon:"eraser",label:studioText("橡皮擦","Eraser"),day:day)}
                    editorDockButton("photo.badge.plus", layer.isEmptyPhotoFrame ? "Fill":"Replace", "Replace photo") {
                        beginPaperCapture(day,replacing:layer.id)
                    }
                    editorSectionButton(.shape, icon: "square.on.circle", label: "Shape", day: day)
                    editorSectionButton(.frame, icon: "photo.artframe", label: "Frame", day: day)
                    if !layer.isEmptyPhotoFrame {editorSectionButton(.material,icon:"square.grid.3x3.fill",label:studioText("材质","Material"),day:day)}
                }
                if layer.locked != true && (layer.photoMovie != nil || layer.dynamicSticker != nil) {
                    editorDockButton(layer.motionPaused == true ? "play.fill":"pause.fill",layer.motionPaused == true ? "Play":"Pause","Motion playback") {
                        var next=layer;next.motionPaused=layer.motionPaused == true ? nil:true
                        _ = commitEditorStyle(next,day:day)
                    }.accessibilityIdentifier("editor-motion-playback")
                }
                if !isTyping && layer.hasMedia && layer.locked != true && layer.directLayoutGroup==nil && !layer.isPhoto {
                    editorDockButton("rectangle.3.group","Layout","Layout") {requestAutoLayout(day)}
                        .accessibilityIdentifier("editor-layout-selected")
                }
                if !isTyping {
                    if layer.isPhoto {
                        StartupDeferredView {photoMoreMenu(layer,day:day,page:page)}
                    } else {
                        StartupDeferredView {AnyView(editorDirectActions(layer,day:day,page:page))}
                    }
                }
            } else {
                StudioBookmarks(active:activeStudioTool,theme:theme,offPaperCount:page.offPaperMedia.count,
                    decorActive:editorSession.editorInspector == .decorLibrary,decor:{
                        guard commitEditorProposal(day),finishInline(day) else{return}
                        editorSession.editorInspector = .decorLibrary
                    }) { tool in
                    chooseStudioTool(tool,day:day)
                }
            }
        }
        .padding(.horizontal, 4)
        )
    }

    private func selectTemplateGroup(_ day:String,keepingStudio:Bool=false) {
        if keepingStudio,let draft=studioDraft {
            guard draft.day==day,draft.source==store.displayPage(day),pendingDirectSave==nil,
                  inlineText==nil,!typing else{return}
        } else {
            guard commitEditorProposal(day),finishInline(day) else{return}
        }
        let page=studioWorkspacePage(day)
        guard page.studio != nil || page.editableTemplateMemberIDs.count>=2 else{return}
        if page.studioHasLockedMembers {show(studioText("请先解锁模板内的元素","Unlock template elements first"));return}
        clearDirectGroupInteraction();resetTransform()
        selection=nil;paperMultiSelection=nil;paperMultiPrevious=nil;paperMultiOrder.removeAll()
        if keepingStudio {editorSession.editorInspector = .studio;studioWorkspaceTab = .group}
        else {editorSession.editorInspector=nil}
        templateGroupSelected=true
    }

    // A native Menu with five actions must not capture the entire root
    // and its editor state separately for each result-builder branch.
    private struct TemplateGroupDockSurface:View {
        let ink:Color
        let adjust:(Double,StudioGroupAlignment?)->Void
        let deselect:()->Void
        private func tool(_ icon:String,_ title:String,_ label:String,action:@escaping()->Void)->some View {
            Button(action:action) {
                EditorV3DockGlyph(icon:icon,title:title,active:false,ink:ink)
                    .frame(width:58,height:48).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(MomentL10n.text(label))
        }
        var body:some View {
            let _=EditorStackProbe.check("template group dock")
            HStack(spacing:2) {
                Text(studioText("模板整体","Template group")).font(.caption.weight(.medium)).padding(.horizontal,8)
                tool("minus.magnifyingglass","Smaller","Scale template down"){adjust(0.9,nil)}
                tool("plus.magnifyingglass","Larger","Scale template up"){adjust(1.1,nil)}
                Menu {
                    Button(studioText("居中","Center")){adjust(1,.center)}
                    Button(studioText("靠左","Align left")){adjust(1,.left)}
                    Button(studioText("靠右","Align right")){adjust(1,.right)}
                    Button(studioText("靠上","Align top")){adjust(1,.top)}
                    Button(studioText("靠下","Align bottom")){adjust(1,.bottom)}
                } label:{
                    EditorV3DockGlyph(icon:"viewfinder",title:studioText("位置","Position"),active:false,ink:ink)
                        .frame(width:58,height:48)
                }.accessibilityIdentifier("studio-group-position")
                tool("xmark.circle","Deselect","Deselect"){deselect()}
            }
        }
    }

    private enum StudioGroupAlignment {case center,left,right,top,bottom}
    private func adjustTemplateGroup(_ day:String,factor:Double,alignment:StudioGroupAlignment?=nil) {
        let source=studioWorkspacePage(day),ids=activeTemplateIDs
        let occupied=PaperBoardGeometry.occupied(source.items.filter{ids.contains($0.id)})
        let box=source.studio != nil ? occupied.union(source.studioStructureBounds()):occupied
        guard !box.isNull else{return}
        let pivot=CGPoint(x:box.midX,y:box.midY)
        let paper=source.fixedBounds ?? source.boardExtent()
        let delta:CGSize
        switch alignment {
        case .center:delta=CGSize(width:paper.midX-box.midX,height:paper.midY-box.midY)
        case .left:delta=CGSize(width:paper.minX-box.minX,height:0)
        case .right:delta=CGSize(width:paper.maxX-box.maxX,height:0)
        case .top:delta=CGSize(width:0,height:paper.minY-box.minY)
        case .bottom:delta=CGSize(width:0,height:paper.maxY-box.maxY)
        case nil:delta = .zero
        }
        do {
            let next:PersonalPage
            if source.studio != nil,ids.isEmpty {
                next=try source.emptyStudioTransformed(anchor:pivot,factor:factor,rotation:0,translation:delta)
            } else {
                next=try PaperPairGeometry.transformed(source,ids:ids,anchor:pivot,factor:factor,rotation:0,translation:delta,allowIndependentClipping:false)
            }
            if source.studio != nil {_ = try source.studioTransform(after:next,ids:ids)}
            finishTemplateTransform(day,source:source,proposed:next,ids:ids,wholeStudio:source.studio != nil)
        } catch {show(error.localizedDescription)}
    }

    // Construct menu rows from small values and deferred commands. Never
    // expand PersonalRoot's editor builders inside SwiftUI Menu.init.
    private struct PaperMenuCommand:Identifiable {
        var id:String
        var title:String
        var icon:String? = nil
        var destructive:Bool = false
        var disabled:Bool = false
        var action:()->Void
    }
    private struct PaperCommandMenu<Trigger:View>:View {
        let commands:[PaperMenuCommand]
        let trigger:Trigger
        var body:some View {
            Menu {
                ForEach(commands) { command in
                    Button(role:command.destructive ? .destructive:nil,action:command.action) {
                        if let icon=command.icon {Label(command.title,systemImage:icon)}
                        else {Text(command.title)}
                    }.disabled(command.disabled).accessibilityIdentifier(command.id)
                }
            } label:{trigger}
        }
    }

    @inline(never)
    private func photoMoreMenu(_ layer:PersonalLayer,day:String,page:PersonalPage)->AnyView {
        let commands=photoMenuCommands(layer,day:day,page:page)
        let glyph=EditorV3DockGlyph(icon:"ellipsis",title:studioText("更多","More"),active:false,ink:theme.ink).frame(width:58,height:48)
        return AnyView(PaperCommandMenu(commands:commands,trigger:glyph)
            .accessibilityLabel(studioText("更多编辑操作","More editing tools"))
            .accessibilityIdentifier("editor-photo-more"))
    }

    @inline(never)
    private func photoMenuCommands(_ layer:PersonalLayer,day:String,page:PersonalPage)->[PaperMenuCommand] {
        var rows:[PaperMenuCommand]=[]
        func section(_ section:EditorV3Section) {
            if editorSession.editorInspector==section {closeEditorInspector(day)}
            else if commitEditorProposal(day) {
                let opening=editorSession.editorInspector==nil
                editorSession.editorInspector=section
                if opening {editorSession.inspectorReveal=UUID()}
            }
        }
        if layer.locked != true {
            rows.append(.init(id:"editor-replace-live-photo",title:MomentL10n.text("Replace with Live Photo"),icon:"livephoto",action:{beginLivePhotoImport(replacing:layer.id)}))
            rows.append(.init(id:"editor-tool-adjust",title:MomentL10n.text("Adjust"),icon:"sun.max",action:{section(.adjust)}))
            rows.append(.init(id:"photo-rotate",title:studioText("旋转","Rotate"),icon:"rotate.right",action:{rotateSelectedObject(layer,day:day)}))
            if acceptsStudioSticker(layer,day:day) {
                rows.append(.init(id:"photo-replace-sticker",title:studioText("替换贴纸","Replace with sticker"),icon:"seal",action:{stickerTarget=StickerTarget(day:day,item:layer)}))
                rows.append(.init(id:"photo-replace-extracted-sticker",title:studioText("提取贴纸替换","Replace with extracted sticker"),icon:"scissors",action:{beginLivePhotoImport(replacing:layer.id,mixed:true,extract:true)}))
            }
            if layer.directLayoutGroup==nil {
                rows.append(.init(id:"editor-layout-selected",title:MomentL10n.text("Layout"),icon:"rectangle.3.group",action:{requestAutoLayout(day)}))
            }
            rows.append(.init(id:"photo-multi-select",title:studioText("多选","Multi-select"),icon:"checkmark.circle",action:{enterPaperMulti(day)}))
        }
        rows.append(.init(id:"editor-tool-layers",title:MomentL10n.text("Arrange"),icon:"square.3.layers.3d",action:{section(.layers)}))
        rows.append(.init(id:"photo-duplicate",title:MomentL10n.text("Duplicate"),icon:"plus.square.on.square",action:{
            perform {
                let copy=try store.duplicateLayer(layer,day:day);selection=copy.id
                show(MomentL10n.text("Duplicated."),undo:{try store.remove(copy.id,day:day)})
            }
        }))
        if layer.locked != true {
            rows.append(.init(id:"photo-lock",title:MomentL10n.text("Lock"),icon:"lock",action:{
                var next=layer;next.locked=true;_=commitEditorStyle(next,day:day)
            }))
            rows.append(.init(id:"photo-precision",title:MomentL10n.text("Precise transform and advanced style"),icon:"slider.horizontal.3",action:{
                editorSession.editorInspector=nil;objectStyleDetent = .large;objectStyle=true
            }))
        }
        if let source=layer.sticker as String? {
            rows.append(.init(id:"photo-original",title:MomentL10n.text("Open original photo"),icon:"photo",action:{
                if let data=store.bytes(source) {openPhoto(data,day:day)}
            }))
        }
        rows.append(.init(id:"photo-move",title:MomentL10n.text("Move to another page"),icon:"arrow.right",action:{
            transferMoving=true;transferDate = .now;transferBookPage=nil;transferOpen=true
        }))
        rows.append(.init(id:"photo-copy-day",title:MomentL10n.text("Copy to another page"),icon:"calendar.badge.plus",action:{
            transferMoving=false;transferDate = .now;transferBookPage=nil;transferOpen=true
        }))
        rows.append(.init(id:"photo-deselect",title:MomentL10n.text("Deselect"),icon:"xmark.circle",action:{selection=nil;editorSession.editorInspector=nil}))
        rows.append(.init(id:"photo-delete",title:MomentL10n.text("Remove placement"),icon:"trash",destructive:true,action:{
            let index=page.items.firstIndex(where:{$0.id==layer.id}) ?? 0
            perform {
                try store.remove(layer.id,day:day);selection=nil;editorSession.editorInspector=nil
                show(MomentL10n.text("Removed."),undo:store.historyActive ? nil:{try store.restoreRemovedLayer(layer,day:day,index:index)})
            }
        }))
        return rows
    }

    private func rotateSelectedObject(_ layer:PersonalLayer,day:String) {
        guard commitEditorProposal(day),let current=store.displayPage(day).items.first(where:{$0.id==layer.id}),current.locked != true else{return}
        var next=current
        next.angle=(next.angle+15).truncatingRemainder(dividingBy:360)
        _=changeSticker(next,previous:current,day:day)
    }

    private func beginEditorCrop(_ layer: PersonalLayer, day: String,keepingFrame:Bool=false) {
        guard editing,editorSession.cropOriginal==nil,!paperPinching,!paperTouches.blocked,
              capture.route == .paper(day) else{return}
        let id=layer.id, asset=layer.sticker
        let previousSelection=selection
        // Let SwiftUI finish dispatching the handle tap before removing the
        // handle tree. Resolve the current layer after any pending drag save.
        Task { @MainActor in
            guard editing,capture.route == .paper(day),selection==previousSelection,
                  editorSession.cropOriginal==nil,!paperPinching,!paperTouches.blocked,
                  capture.held==nil,transformOwner==nil,!objectHandleActive else{return}
            flushMediaGesture()
            guard let current=store.displayPage(day).items.first(where:{$0.id==id}),
                  current.sticker==asset else{return}
            openEditorCrop(current,day:day,keepingFrame:keepingFrame)
        }
    }

    @inline(never)
    private func openEditorCrop(_ layer: PersonalLayer, day: String,keepingFrame:Bool) {
        guard layer.isPhoto,!layer.isEmptyPhotoFrame,layer.locked != true,
              commitEditorProposal(day),finishInline(day),
              capture.route == .paper(day),store.displayPage(day).items.contains(layer) else{return}
        realtimePreview.clearCrop()
        editorSession.editorInspector=nil
        selection=layer.id
        editorSession.cropOriginal=layer
        editorSession.cropDay=day
        editorSession.cropSaveFailed=false
        editorSession.cropKeepsFrame=keepingFrame || layer.preservesStudioPhotoFrame
        var draft = layer
        if layer.displayPhotoShape.squareAspect || layer.explicitPhotoFrame || layer.photoContour != nil {
            let window = layer.effectivePhotoCrop
            let adjusted = PhotoCrop(x: window.minX, y: window.minY, width: window.width, height: window.height)
            if adjusted.valid { draft.crop = adjusted }
        }
        editorSession.cropDraft=draft
        editorSession.cropInitialDraft=draft
        editorSession.cropDisplayWindow=EditorV3Geometry.cropDisplayWindow(draft.normalizedCrop,sourceAspect:draft.photoAspect ?? 1)
        editorSession.cropGestureStart = nil
        editorSession.cropGestureWindow = nil
        editorSession.inspectorReveal = UUID()
    }

    private func clearCropGuides() {
        cropGestureGeneration=UUID()
        activeCropResizeHandle=nil;cornerAlignmentGuides=nil
        objectDragPresentation.reset()
    }

    private func cancelEditorCrop() {
        clearCropGuides()
        realtimePreview.clearCrop()
        editorSession.cancelCrop()
    }

    @discardableResult
    private func commitEditorCrop(_ day: String,close:Bool=true) -> Bool {
        clearCropGuides()
        if let sample=realtimePreview.crop, sample.day==day, sample.layer.id==editorSession.cropOriginal?.id {
            editorSession.cropDraft=sample.layer
            editorSession.cropDisplayWindow=sample.window
        }
        realtimePreview.clearCrop()
        guard var draft = editorSession.cropDraft else { return editorSession.cropOriginal == nil }
        guard capture.route == .paper(day),editorSession.cropDay==day,let baseline=editorSession.cropOriginal,
              store.displayPage(day).items.first(where:{$0.id==draft.id})==baseline else {
            editorSession.cropSaveFailed=true
            show("The photo changed. Discard crop and reopen it.");return false
        }
        guard draft.editorPropertiesValid,draft.normalizedCrop.valid else {
            editorSession.cropSaveFailed=true
            return false
        }
        do {
            if draft != editorSession.cropInitialDraft {
                draft=PaperBoardGeometry.authoredEdit(draft,previous:baseline,in:store.displayPage(day).fixedBounds)
                try store.update(draft,day:day,expected:baseline)
                draft=store.displayPage(day).items.first(where:{$0.id==draft.id}) ?? draft
                editorSession.cropOriginal=draft
            }
            if close {cancelEditorCrop()}
            else {
                editorSession.cropDraft=draft;editorSession.cropInitialDraft=draft
                editorSession.cropGestureStart=nil;editorSession.cropGestureWindow=nil
                editorSession.cropDisplayWindow=EditorV3Geometry.cropDisplayWindow(draft.normalizedCrop,sourceAspect:draft.photoAspect ?? 1)
                editorSession.cropSaveFailed=false
            }
            return true
        } catch {editorSession.cropSaveFailed=true;show(error.localizedDescription);return false}
    }

    private func editorCropToolbar(_ day: String, layer: PersonalLayer, finish: PaperFinish) -> some View {
        let surface = EditorV3Surface(theme: theme, finish: finish)
        return VStack(spacing: 8) {
            EditorV3Panel(title: editorSession.cropKeepsFrame ? studioText("取景","Reframe"):"Crop", surface: surface, close: { _ = commitEditorCrop(day) }) {
                HStack(spacing: 3) {
                    if !editorSession.cropKeepsFrame && layer.displayPhotoShape == .original && layer.photoContour==nil {
                        Text("Free").font(.caption.weight(.semibold)).frame(minHeight:44)
                        ForEach([("1:1", 1.0), ("4:3", 4.0/3), ("3:4", 3.0/4), ("16:9", 16.0/9)], id: \.0) { item in
                            Button(item.0) {
                                guard var next = editorSession.cropDraft else { return }
                                let c = next.normalizedCrop
                                let rect = CGRect(x:c.x,y:c.y,width:c.width,height:c.height)
                                if let target = EditorV3Geometry.presetWindow(rect, sourceAspect: next.photoAspect ?? 1, targetAspect: item.1) {
                                    next.crop = PhotoCrop(x:target.minX,y:target.minY,width:target.width,height:target.height)
                                    // A free crop sets an explicit size; presets still change its ratio.
                                    // Fixed template slots are excluded by cropKeepsFrame.
                                    if next.explicitPhotoFrame {
                                        let w=min(next.photoContentWidth,next.photoContentHeight*item.1)
                                        let h=w/item.1
                                        guard w>=12,h>=12,w<=680,h<=680 else {show(MomentL10n.text("This ratio is unavailable for the original photo."));return}
                                        next.photoFrameWidth=w;next.photoFrameHeight=h
                                    }
                                    editorSession.cropDraft = next
                                    editorSession.cropDisplayWindow = EditorV3Geometry.cropDisplayWindow(next.normalizedCrop,sourceAspect:next.photoAspect ?? 1)
                                    _=commitEditorCrop(day,close:false)
                                } else { show(MomentL10n.text("This ratio is unavailable for the original photo.")) }
                            }.font(.caption.weight(.medium)).frame(maxWidth:.infinity,minHeight:44)
                        }
                    }
                    Button("Reset") {
                        if var next = editorSession.cropDraft {
                            next.crop = nil
                            if next.photoContour != nil && !next.explicitPhotoFrame,let original=editorSession.cropOriginal {
                                if let rect=EditorV3Geometry.presetWindow(CGRect(x:0,y:0,width:1,height:1),sourceAspect:next.photoAspect ?? 1,targetAspect:original.logicalAspect*(original.photoContour?.paired == true ? 2:1)) {
                                    next.crop=PhotoCrop(x:rect.minX,y:rect.minY,width:rect.width,height:rect.height)
                                }
                            }
                            if editorSession.cropKeepsFrame,let original=editorSession.cropOriginal {
                                let rect=EditorV3Geometry.presetWindow(CGRect(x:0,y:0,width:1,height:1),
                                    sourceAspect:next.photoAspect ?? 1,targetAspect:original.logicalAspect*(original.photoContour?.paired == true ? 2:1))
                                if let rect {next.crop=PhotoCrop(x:rect.minX,y:rect.minY,width:rect.width,height:rect.height)}
                            } else if next.displayPhotoShape.squareAspect || next.explicitPhotoFrame {
                                let w = next.effectivePhotoCrop
                                let c = PhotoCrop(x:w.minX,y:w.minY,width:w.width,height:w.height)
                                if c.valid { next.crop = c }
                            }
                            editorSession.cropDraft = next
                            editorSession.cropDisplayWindow = EditorV3Geometry.cropDisplayWindow(next.normalizedCrop,sourceAspect:next.photoAspect ?? 1)
                            _=commitEditorCrop(day,close:false)
                        }
                    }.font(.caption.weight(.medium)).frame(maxWidth:.infinity,minHeight:44)
                }.buttonStyle(.plain)
            }
            HStack {
                if editorSession.cropSaveFailed {
                    Text("Crop not saved").font(.caption)
                    Spacer()
                    Button("Retry"){_=commitEditorCrop(day,close:false)}
                    Button("Discard",role:.cancel){cancelEditorCrop()}
                } else {
                    Text("Crop changes save automatically").font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Button("Close"){_=commitEditorCrop(day)}
                }
            }.font(.caption).padding(.horizontal,12)
            .frame(height:58)
            .background { surface.chrome(corner:24) }
        }
        .padding(.horizontal,12).padding(.bottom,7)
        .foregroundStyle(theme.ink)
    }

    private func editorCropSurface(_ layer: PersonalLayer, image: UIImage, board: PaperBoardGeometry,grade:ArtStudioColorGrade?=nil) -> some View {
        EditorRealtimeCropSurface(presentation:realtimePreview,day:editorSession.cropDay,layer:layer) { candidate,window in
            StartupDeferredView {
                AnyView(editorCropArtworkSurface(candidate,image:image,board:board,grade:grade,liveWindow:window))
            }
        }
    }

    private func editorCropArtworkSurface(_ layer:PersonalLayer,image:UIImage,board:PaperBoardGeometry,grade:ArtStudioColorGrade?,liveWindow:PhotoCrop?) -> some View {
        let original = editorSession.cropOriginal ?? layer
        let source = layer.normalizedCrop
        let imageAspect: Double = Double(image.size.width / max(1, image.size.height))
        let sourceAspect: Double = layer.photoAspect ?? imageAspect
        let window = liveWindow ?? editorSession.cropDisplayWindow ?? EditorV3Geometry.cropDisplayWindow(source, sourceAspect: sourceAspect)
        // Derive the crop workspace from the original artwork at its current
        // paper scale. Opening a drawer cannot enlarge the source photograph.
        let originalCrop = original.effectivePhotoCrop
        let initial = EditorV3Geometry.cropDisplayWindow(
            PhotoCrop(x:originalCrop.minX,y:originalCrop.minY,width:originalCrop.width,height:originalCrop.height),
            sourceAspect:sourceAspect)
        let logical = original.logicalSize()
        let padding = original.photoPadding
        let contentWidth = max(1, (logical.width - 2 * padding.side * original.displayScale) * board.unit)
        let paired = original.photoContour?.paired == true
        let contentHeight = max(1, (logical.height - (padding.side + padding.bottom) * original.displayScale) * board.unit * (paired ? 0.5 : 1))
        let full = EditorV3Geometry.cropWorkspaceSize(visibleSize:CGSize(width:contentWidth,height:contentHeight),window:initial)
        let center = board.local(original.at)
        // Resolve mixed Double/CGFloat geometry before building the SwiftUI view.
        let paddingDelta: CGFloat = CGFloat(padding.side) - CGFloat(padding.bottom)
        let paddingShift: CGFloat = paddingDelta * CGFloat(original.displayScale) * board.unit / 2
        let cropDirection: CGFloat = CGFloat(original.photoContour?.cropDirection ?? 1)
        let pairedShift: CGFloat = paired ? (logical.height * board.unit / 4) * cropDirection : 0
        let verticalShift: CGFloat = paddingShift + pairedShift
        let padShift = EditorV3Geometry.rotatedVector(
            CGPoint(x: 0, y: verticalShift), angle: original.angle)
        let cropCenter = CGPoint(x:center.x+padShift.x,y:center.y+padShift.y)
        // Keep gesture coordinates on the original full virtual workspace.
        // Clip only rendering, never change source zoom, crop or saved geometry.
        let fullRegion=CGRect(origin:.zero,size:full)
        let oversized=EditorV3Geometry.oversizedCropSource(full:full,window:window,source:source)
        let visible:CGRect = {
            if let day=editorSession.cropDay,let paper=capture.frames[.paper(day)],
               let viewport=capture.frames[.viewport],viewport.width>0,viewport.height>0 {
                return viewport.offsetBy(dx:-paper.minX,dy:-paper.minY)
            }
            return CGRect(x:cropCenter.x-640,y:cropCenter.y-640,width:1280,height:1280)
        }()
        let region=oversized ? EditorV3Geometry.cropRenderRegion(full:full,center:cropCenter,visible:visible,angle:original.angle):fullRegion
        let frame = CGRect(x: CGFloat(window.x) * full.width-region.minX,
                           y: CGFloat(window.y) * full.height-region.minY,
                           width: CGFloat(window.width) * full.width, height: CGFloat(window.height) * full.height)
        let regionShift=EditorV3Geometry.rotatedVector(CGPoint(x:region.midX-full.width/2,y:region.midY-full.height/2),angle:original.angle)
        let renderCenter=CGPoint(x:cropCenter.x+regionShift.x,y:cropCenter.y+regionShift.y)
        let angle: Double = original.angle * Double.pi / 180
        let artwork:AnyView
        if oversized {
            artwork=AnyView(EditorBoundedCropArtwork(image:image,source:source,frame:frame,size:region.size,
                shape:layer.displayPhotoShape,fraction:layer.cornerFraction,contour:layer.photoContour,
                filter:layer.photoFilter,grade:layer.photoGrade,brightness:layer.photoBrightness ?? 0,
                saturation:layer.photoSaturation ?? 1).journalGrade(grade).allowsHitTesting(false))
        } else if let contour=layer.photoContour {
            artwork=AnyView(JournalContourCropArtwork(image:image,source:source,frame:frame,size:full,shape:layer.displayPhotoShape,contour:contour,fraction:layer.cornerFraction,brightness:layer.photoBrightness ?? 0,saturation:layer.photoSaturation ?? 1,filter:layer.photoFilter,grade:layer.photoGrade).journalGrade(grade).allowsHitTesting(false))
        } else {
            artwork=AnyView(EditorV31CropArtwork(image:image,source:source,window:window,size:full,shape:layer.displayPhotoShape,fraction:layer.cornerFraction)
                .journalGrade(layer.photoFilter?.grade).journalGrade(layer.photoGrade)
                .brightness(layer.photoBrightness ?? 0).saturation(layer.photoSaturation ?? 1)
                .journalGrade(grade).allowsHitTesting(false))
        }
        let panSurface = AnyView(cropPanSurface(frame: frame, angle: angle))
        let outlineShape = paired ? AnyView(JournalRainPairMask(positive:false,kind:original.photoContour?.kind ?? .rainPair).stroke(.white,lineWidth:1)) : AnyView(JournalEditorPhotoMask(shape:layer.displayPhotoShape,fraction:layer.cornerFraction,contour:layer.photoContour).stroke(.white,lineWidth:1))
        let outline = AnyView(outlineShape.frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY).allowsHitTesting(false))
        let content = AnyView(ZStack(alignment: .topLeading) {
            // The artwork owns the crop coordinate space. The handles are
            // separate controls with their full 44pt targets outside its edges.
            ZStack(alignment:.topLeading) {
                artwork
                panSurface
                outline
            }
            .frame(width:region.width,height:region.height)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel("Crop photo on paper")
            .accessibilityIdentifier("editor-crop-surface")
            if !editorSession.cropKeepsFrame && layer.displayPhotoShape == .original && layer.photoContour==nil {
                if editorSession.cropGestureStart != nil {cropGuideGrid(frame:frame)}
                cropResizeHandles(frame:frame,full:full,angle:angle,board:board,cropCenter:cropCenter)
            }
        })
        return content.frame(width:region.width,height:region.height)
            .rotationEffect(Angle.degrees(original.angle))
            .position(renderCenter)
            .onChange(of: cropGestureActive) { was, active in
                if was && !active {
                    let generation=cropGestureGeneration
                    let session=editorSession.inspectorReveal
                    Task { @MainActor in
                        await Task.yield()
                        // A cancelled recognizer must not leave an uncommitted
                        // crop that later gets saved by closing the drawer.
                        if generation==cropGestureGeneration,session==editorSession.inspectorReveal,
                           !cropGestureActive,editorSession.cropGestureStart != nil,!editorSession.cropSaveFailed {
                            realtimePreview.clearCrop()
                            editorSession.cropDraft=editorSession.cropInitialDraft
                            if let initial=editorSession.cropInitialDraft {
                                editorSession.cropDisplayWindow=EditorV3Geometry.cropDisplayWindow(initial.normalizedCrop,sourceAspect:initial.photoAspect ?? 1)
                            }
                            editorSession.cropGestureStart=nil;editorSession.cropGestureWindow=nil
                            clearCropGuides()
                        }
                    }
                }
            }
    }

    private func cropPanSurface(frame: CGRect, angle: Double) -> some View {
        let pan = DragGesture(minimumDistance: 3, coordinateSpace: .named("personalCapture"))
            .simultaneously(with: MagnifyGesture())
            .updating($cropGestureActive) { _, state, transaction in
                state = true; transaction.animation = nil
            }
            .onChanged { value in
                let delta: CGSize = value.first?.translation ?? .zero
                let focus: UnitPoint = value.second?.startAnchor ?? .center
                let zoom: Double = Double(value.second?.magnification ?? 1)
                updateCropPan(delta: delta, focus: focus, zoom: zoom, frame: frame, angle: angle)
            }
            .onEnded { value in
                guard activeCropResizeHandle==nil,editorSession.cropGestureStart != nil,!editorSession.cropSaveFailed else{return}
                updateCropPan(delta:value.first?.translation ?? .zero,focus:value.second?.startAnchor ?? .center,
                    zoom:Double(value.second?.magnification ?? 1),frame:frame,angle:angle)
                editorSession.cropGestureStart=nil
                if let day=editorSession.cropDay {_ = commitEditorCrop(day,close:false)}
            }
        let surface = AnyView(Rectangle().fill(.clear).contentShape(Rectangle())
            .frame(width: frame.width, height: frame.height).position(x: frame.midX, y: frame.midY))
        return surface.gesture(pan)
    }

    private func updateCropPan(delta: CGSize, focus: UnitPoint, zoom: Double, frame: CGRect, angle: Double) {
        guard let day=editorSession.cropDay,capture.route == .paper(day),!editorSession.cropSaveFailed,
              activeCropResizeHandle==nil,delta.width.isFinite,delta.height.isFinite,focus.x.isFinite,focus.y.isFinite,zoom.isFinite,zoom>0,
              frame.width.isFinite,frame.height.isFinite,frame.width>0,frame.height>0,angle.isFinite else{return}
        if editorSession.cropGestureStart == nil {
            cropGestureGeneration=UUID()
            editorSession.cropGestureStart = editorSession.cropDraft
        }
        guard let start = editorSession.cropGestureStart else { return }
        let tx = Double(delta.width), ty = Double(delta.height)
        let dx: Double = (tx * cos(angle) + ty * sin(angle)) / max(1, Double(frame.width))
        let dy: Double = (-tx * sin(angle) + ty * cos(angle)) / max(1, Double(frame.height))
        var next = start
        next.crop = EditorV3Geometry.focusedCrop(start.normalizedCrop, dx: dx, dy: dy, zoom: zoom,
                                                 anchor: CGPoint(x: focus.x, y: focus.y))
        guard next.normalizedCrop.valid,next.editorPropertiesValid else{return}
        realtimePreview.setCrop(.init(day:day,layer:next,window:editorSession.cropDisplayWindow))
    }

    private func cropGuideGrid(frame: CGRect) -> some View {
        Path { path in
            let fractions: [CGFloat] = [1.0 / 3, 2.0 / 3]
            for fraction in fractions {
                let x: CGFloat = frame.minX + frame.width * fraction
                let y: CGFloat = frame.minY + frame.height * fraction
                path.move(to: CGPoint(x: x, y: frame.minY))
                path.addLine(to: CGPoint(x: x, y: frame.maxY))
                path.move(to: CGPoint(x: frame.minX, y: y))
                path.addLine(to: CGPoint(x: frame.maxX, y: y))
            }
        }.stroke(.white.opacity(0.6), lineWidth: 0.5).allowsHitTesting(false)
    }

    private func cropResizeHandles(frame:CGRect,full:CGSize,angle:Double,board:PaperBoardGeometry,cropCenter:CGPoint)->some View {
        ForEach(PhotoCrop.Handle.allCases,id:\.self) {handle in
            // A side handle must not disappear from the hierarchy while the
            // same finger shrinks the frame below its normal touch threshold.
            if activeCropResizeHandle==handle || (handle.xSide != 0 && handle.ySide != 0) ||
                (handle.xSide == 0 ? frame.width >= 88 : frame.height >= 88) {
                cropResizeHandle(handle,frame:frame,full:full,angle:angle,board:board,cropCenter:cropCenter)
            }
        }
    }

    private func cropResizeHandle(_ handle:PhotoCrop.Handle,frame:CGRect,full:CGSize,angle:Double,board:PaperBoardGeometry,cropCenter:CGPoint)->some View {
        let x: CGFloat = handle.xSide < 0 ? frame.minX : handle.xSide > 0 ? frame.maxX : frame.midX
        let y: CGFloat = handle.ySide < 0 ? frame.minY : handle.ySide > 0 ? frame.maxY : frame.midY
        let width: CGFloat = handle.xSide == 0 ? 16 : 5
        let height: CGFloat = handle.ySide == 0 ? 16 : 5
        let gesture = DragGesture(minimumDistance: 2, coordinateSpace: .named("personalCapture"))
            .updating($cropGestureActive) { _, state, transaction in
                state = true; transaction.animation = nil
            }
            .onChanged { value in
                updateCropResize(handle,delta:value.translation,full:full,angle:angle,board:board,cropCenter:cropCenter)
            }
            .onEnded { value in
                guard activeCropResizeHandle==handle,editorSession.cropGestureStart != nil,!editorSession.cropSaveFailed else{return}
                updateCropResize(handle,delta:value.translation,full:full,angle:angle,board:board,cropCenter:cropCenter)
                editorSession.cropGestureStart=nil;editorSession.cropGestureWindow=nil
                if let day=editorSession.cropDay {_ = commitEditorCrop(day,close:false)}
            }
        let artwork = AnyView(RoundedRectangle(cornerRadius: 2).fill(.white)
            .frame(width: width, height: height).shadow(color: .black.opacity(0.45), radius: 1)
            .frame(width: 44, height: 44).contentShape(Rectangle()).position(x: x, y: y))
        return artwork.highPriorityGesture(gesture)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel("Crop handle " + String(describing: handle))
            .accessibilityIdentifier("crop-resize-"+String(describing:handle))
    }

    private func updateCropResize(_ handle:PhotoCrop.Handle,delta:CGSize,full:CGSize,angle:Double,
                                  board:PaperBoardGeometry,cropCenter:CGPoint) {
        guard let day=editorSession.cropDay,capture.route == .paper(day),!editorSession.cropSaveFailed,
              delta.width.isFinite,delta.height.isFinite,full.width.isFinite,full.height.isFinite,
              full.width>0,full.height>0,angle.isFinite,
              cropCenter.x.isFinite,cropCenter.y.isFinite,board.unit.isFinite,board.unit>0,
              let original=editorSession.cropOriginal,editorSession.cropDraft?.id==original.id else{return}
        if editorSession.cropGestureStart==nil {
            cropGestureGeneration=UUID()
            editorSession.cropGestureStart=editorSession.cropDraft
            editorSession.cropGestureWindow=editorSession.cropDisplayWindow
            activeCropResizeHandle=handle
        }
        guard activeCropResizeHandle==handle,let start=editorSession.cropGestureStart,
              let initial=editorSession.cropGestureWindow,initial.valid else{return}
        let bounds=store.displayPage(day).fixedBounds
        func solve(_ offset:CGSize)->(source:PhotoCrop,window:PhotoCrop) {
            let tx=Double(offset.width),ty=Double(offset.height)
            let dx=(tx*cos(angle)+ty*sin(angle))/max(1,Double(full.width))
            let dy=(-tx*sin(angle)+ty*cos(angle))/max(1,Double(full.height))
            return EditorV3Geometry.resizeCrop(source:start.normalizedCrop,window:initial,handle:handle,dx:dx,dy:dy,
                content:CGSize(width:start.photoContentWidth,height:start.photoContentHeight))
        }
        func point(_ window:PhotoCrop)->CGPoint {
            let x=handle.xSide<0 ? window.x:handle.xSide>0 ? window.x+window.width:window.x+window.width/2
            let y=handle.ySide<0 ? window.y:handle.ySide>0 ? window.y+window.height:window.y+window.height/2
            let offset=EditorV3Geometry.rotatedVector(CGPoint(x:x*full.width-full.width/2,y:y*full.height-full.height/2),angle:start.angle)
            return CGPoint(x:cropCenter.x+offset.x,y:cropCenter.y+offset.y)
        }
        func proposal(_ result:(source:PhotoCrop,window:PhotoCrop))->PersonalLayer? {
            guard result.source.valid,result.window.valid else{return nil}
            var next=start
            next.crop=result.source
            let width=start.photoContentWidth*result.window.width/initial.width
            let height=start.photoContentHeight*result.window.height/initial.height
            guard (11.999999...680.000001).contains(width),(11.999999...680.000001).contains(height) else{return nil}
            let w=min(680,max(12,width)),h=min(680,max(12,height))
            let dx=(result.window.x+result.window.width/2-initial.x-initial.width/2)*start.photoContentWidth/initial.width*start.displayScale
            let dy=(result.window.y+result.window.height/2-initial.y-initial.height/2)*start.photoContentHeight/initial.height*start.displayScale
            let shift=EditorV3Geometry.rotatedVector(CGPoint(x:dx,y:dy),angle:start.angle)
            next.photoFrameWidth=w;next.photoFrameHeight=h;next.photoRatioLocked=false
            next.at=LayerPoint(x:start.at.x+Double(shift.x)/340,y:start.at.y+Double(shift.y)/340)
            if let bounds {
                guard PaperBoardGeometry.validAuthoredPlacement(next,in:bounds) else{return nil}
                next=PaperBoardGeometry.authoredPlacement(next,in:bounds)
            }
            return next.editorPropertiesValid ? next:nil
        }
        let raw=solve(delta)
        guard raw.source.valid,raw.window.valid else{return}
        let rawPoint=point(raw.window)
        guard rawPoint.x.isFinite,rawPoint.y.isFinite else{return}
        let guides=preparedCornerGuides(start,day:day,board:board)
        let correction:CGSize
        var alignment:PaperAlignment.Result
        if handle.xSide != 0 && handle.ySide != 0 {
            alignment=PaperAlignment.freeCorner(point:rawPoint,guides:guides,previous:activeAlignment)
            correction=CGSize(width:alignment.dx,height:alignment.dy)
        } else {
            let axis=EditorV3Geometry.rotatedVector(CGPoint(x:CGFloat(handle.xSide),y:CGFloat(handle.ySide)),angle:start.angle)
            let snap=PaperAlignment.constrainedCorner(point:rawPoint,vector:axis,guides:guides,previous:activeAlignment)
            correction=snap.correction;alignment=snap.result
        }
        var result=solve(CGSize(width:delta.width+correction.width,height:delta.height+correction.height))
        var candidate=proposal(result)
        if candidate==nil {result=raw;candidate=proposal(raw)}
        guard let next=candidate else{return}
        let actual=point(result.window)
        if let x=alignment.x,abs(actual.x-x.guide)>1 {alignment.x=nil}
        if let y=alignment.y,abs(actual.y-y.guide)>1 {alignment.y=nil}
        if alignment.entersGuide(from:activeAlignment) {UISelectionFeedbackGenerator().selectionChanged()}
        objectDragPresentation.update(translation:.zero,alignment:alignment)
        realtimePreview.setCrop(.init(day:day,layer:next,window:result.window))
    }

    @inline(never)
    private func openClippedArtwork(_ day:String) {
        guard commitEditorProposal(day),finishInline(day),capture.route == .paper(day),
              let item=store.displayPage(day).authoredClippedItems.reversed().first(where:{$0.locked != true}) else{return}
        leaveLayoutGroup();typing=false;selection=item.id;editorSession.editorInspector = .layers
    }

    private func recoverClippedArtwork(_ day:String,id:UUID) {
        guard commitEditorProposal(day),capture.route == .paper(day),
              let item=store.displayPage(day).items.first(where:{$0.id==id && $0.permitsAuthoredMediaOverflow && $0.locked != true}),
              let bounds=store.displayPage(day).fixedBounds else{return}
        var next=item
        next.at=LayerPoint(x:bounds.midX/340,y:bounds.midY/340)
        _=changeSticker(next,previous:item,day:day)
    }

    private func editorLayerStrip(_ day: String, page: PersonalPage, selected: PersonalLayer) -> some View {
        let index = page.items.firstIndex(where: { $0.id == selected.id }) ?? 0
        return VStack(spacing:3) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing:5) {
                        ForEach(Array(page.items.reversed())) { layer in
                            Button {
                                if commitEditorProposal(day) && finishInline(day) {
                                    typing = false
                                    selection = layer.id
                                }
                            } label: {
                                VStack(spacing:2) {
                                    if layer.isText {
                                        Text(layer.content ?? "").font(.system(size:10)).lineLimit(2)
                                            .frame(width:44,height:36)
                                    } else if layer.isDecoration, let decor=layer.decoration {
                                        if layer.decorationMotion?.isSystemPreset == true {
                                            JournalSystemMotionLayerThumbnail(layer:layer).frame(width:44,height:36)
                                        }
                                        else {JournalDecorationArt(value:decor,unit:0.35).frame(width:44,height:36)}
                                    } else {
                                        JournalThumbnail(store:store,key:layer.sticker,tier:.small,showProgress:false) { image in
                                            let size=layer.logicalSize(aspect:image.size.width/max(1,image.size.height))
                                            let unit=min(42/max(1,size.width),36/max(1,size.height))
                                            PaperObjectArt(layer:layer,image:image,unit:unit)
                                                .frame(width:size.width*unit,height:size.height*unit)
                                        }.frame(width:44,height:36)
                                    }
                                    Image(systemName:layer.locked == true ? "lock" : "circle.fill")
                                        .font(.system(size:7)).opacity(layer.locked == true ? 1 : 0.25)
                                }.frame(width:54,height:52)
                                    .background(layer.id == selected.id ? theme.ink.opacity(0.12) : .clear,in:RoundedRectangle(cornerRadius:9))
                            }.buttonStyle(.plain)
                                .accessibilityLabel(layer.isText ? (layer.content ?? "Text") : layer.isPhoto ? "Photo layer" : layer.isDecoration ? "Decoration layer" : "Sticker layer")
                                .accessibilityAddTraits(layer.id == selected.id ? .isSelected : [])
                                .id(layer.id)
                                .draggable(layer.id.uuidString)
                                .dropDestination(for:String.self){values,_ in
                                    guard let source=values.first.flatMap(UUID.init(uuidString:)),source != layer.id,
                                          commitEditorProposal(day),finishInline(day) else{return false}
                                    perform{try store.reorderLayer(source,before:layer.id,day:day)}
                                    return true
                                }
                        }
                    }
                }.scrollIndicators(.hidden)
                    .onAppear { proxy.scrollTo(selected.id,anchor:.center) }
                    .onChange(of:selected.id) { _, id in proxy.scrollTo(id,anchor:.center) }
            }
            if page.authoredClippedItems.contains(where:{$0.id==selected.id}) && selected.locked != true {
                Button {recoverClippedArtwork(day,id:selected.id)} label:{
                    Label(studioText("移至纸面中央","Move to paper center"),systemImage:"viewfinder")
                        .font(.caption).frame(maxWidth:.infinity,minHeight:44)
                }.buttonStyle(.plain).accessibilityIdentifier("paper-return-clipped-artwork")
            }
            HStack {
                ForEach([("Front",page.items.count),("Forward",1),("Backward",-1),("Back",-page.items.count)],id:\.0) { action in
                    Button(action.0) {
                        perform { try store.arrangeLayer(selected.id,day:day,offset:action.1) }
                    }.font(.system(size:11,weight:.medium)).frame(maxWidth:.infinity,minHeight:44)
                        .disabled(action.1 > 0 ? index == page.items.count-1 : index == 0)
                }
            }.buttonStyle(.plain)
        }
    }

    private func enterPaperMulti(_ day:String) {
        guard editing,capture.route == .paper(day),capture.held==nil,
              editorSession.cropOriginal==nil,commitEditorProposal(day),finishInline(day) else {return}
        let eligible=Set(store.displayPage(day).items.filter{$0.locked != true}.map(\.id))
        guard !eligible.isEmpty else {return}
        clearDirectGroupInteraction();templateGroupSelected=false
        paperMultiPrevious=selection
        paperMultiSelection=selection.map{Set([$0]).intersection(eligible)} ?? []
        paperMultiOrder=selection.map { eligible.contains($0) ? [$0]:[] } ?? []
        resetTransform();typing=false;selection=nil;editorSession.editorInspector=nil
    }

    private func exitPaperMulti(_ day:String) {
        guard !promptBeforeDraftExit(day,{exitPaperMulti(day)}),commitEditorProposal(day) else {return}
        let previous=paperMultiPrevious
        paperMultiSelection=nil;paperMultiPrevious=nil
        if editorSession.editorInspector == .pageLayout {editorSession.editorInspector=nil}
        selection=store.displayPage(day).items.contains(where:{$0.id==previous}) ? previous:nil
    }

    private func togglePaperMulti(_ id:UUID,day:String) {
        guard var selected=paperMultiSelection,
              commitEditorProposal(day),store.displayPage(day).items.contains(where:{$0.id==id && $0.locked != true}) else {return}
        if selected.contains(id) {selected.remove(id);paperMultiOrder.removeAll{$0==id}}
        else {selected.insert(id);paperMultiOrder.append(id)}
        paperMultiSelection=selected
    }

    private func paperMultiToolbar(_ day:String,page:PersonalPage,selected:Set<UUID>)->some View {
        let eligible=page.items.filter{$0.locked != true}
        let ids=Set(eligible.map(\.id))
        let current=selected.intersection(ids)
        let stickers=Set(eligible.filter(\.isSticker).map(\.id)).intersection(current)
        let surface=EditorV3Surface(theme:theme,finish:page.finish)
        return VStack(spacing:5) {
            if let draft=pageStyleDraft {
                EditorV3Panel(title:"Style",surface:surface,close:{_ = commitEditorProposal(day)},compactContent:true) {
                    PageStylePanel(draft:draft,ink:theme.ink,update:{pageStyleDraft=$0},art:{openPageStyleArt(day)},apply:{applyPageStyle(day)},cancel:{_ = commitEditorProposal(day)},
                                saving:pageStyleSaveTask != nil,progress:pageStyleProgress,backgroundStore:store,importBackground:{kind in beginPaperBackgroundImport(day,kind:kind)},compareGrade:{comparingPageGrade=$0},comparePhotos:{comparingBatchPhotoGrade=$0},failure:pageStyleFailure,discard:{discardPageStyle(day)})
                }
            }
            if editorSession.editorInspector == .pageLayout,pageStyleDraft==nil {
                EditorV3Panel(title:"Layout",surface:surface,close:{closeEditorInspector(day)}) {
                    StartupDeferredView {AnyView(directLayoutLibrary(day,page:layoutBaseline(day),explicit:current))}
                    StartupDeferredView {AnyView(layoutRecovery(day))}
                }
            }
            // A second route to overlapping or offscreen objects. The same
            // placement IDs drive both the live canvas and this layer strip.
            ScrollView(.horizontal) {
                HStack(spacing:8) {
                    ForEach(eligible) {layer in
                        Button {togglePaperMulti(layer.id,day:day)} label:{
                            Group {
                                if layer.hasMedia {
                                    JournalThumbnail(store:store,key:layer.sticker,tier:.small,showProgress:false) {image in
                                        Image(uiImage:image).resizable().scaledToFit()
                                    }
                                } else if layer.isText {
                                    Text(layer.content ?? "").font(.caption2).lineLimit(2)
                                } else if let decoration=layer.decoration,layer.isDecoration {
                                    if layer.decorationMotion?.isSystemPreset == true {
                                            JournalSystemMotionLayerThumbnail(layer:layer)
                                        }
                                    else {JournalDecorationArt(value:decoration,unit:0.3)}
                                } else {Image(systemName:"square.on.circle")}
                            }.frame(width:42,height:42).padding(3)
                                .overlay(alignment:.topTrailing) {
                                    Image(systemName:current.contains(layer.id) ? "checkmark.circle.fill":"circle").font(.caption)
                                }
                                .background(theme.ink.opacity(current.contains(layer.id) ? 0.14:0.035),in:RoundedRectangle(cornerRadius:8))
                        }.buttonStyle(.plain)
                            .accessibilityIdentifier("paper-multi-thumb-"+layer.id.uuidString)
                            .accessibilityLabel(MomentL10n.text(layer.isDecoration ? "Decoration layer" : layer.isText ? "Text layer" : "Sticker layer"))
                            .accessibilityAddTraits(current.contains(layer.id) ? .isSelected:[])
                    }
                }.padding(.horizontal,8)
            }.scrollIndicators(.hidden)
            HStack {
                Button(MomentL10n.text(current==ids ? "Deselect all":"Select all")) {
                    guard commitEditorProposal(day) else {return}
                    paperMultiSelection=current==ids ? []:ids
                    paperMultiOrder=current==ids ? []:eligible.map(\.id)
                }.frame(minHeight:44).accessibilityIdentifier("paper-multi-all").disabled(ids.isEmpty)
                if eligible.contains(where:{ $0.isDecoration }) {
                    multiDecorationMenu(day,eligible:eligible)
                }
                Spacer()
                editorDockButton("paintbrush","Style","Style") {
                    if !promptBeforeDraftExit(day,{beginPageStyle(day,selected:current)}) {beginPageStyle(day,selected:current)}
                }.disabled(current.isEmpty).accessibilityIdentifier("paper-multi-style")
                editorDockButton("paintbrush.pointed","Art","Art") {
                    guard !stickers.isEmpty,pageStyleDraft==nil else {return}
                    canvasArtRequest=CanvasStickerArtRequest(day:day,source:store.displayPage(day),initial:stickers)
                }.disabled(stickers.isEmpty || pageStyleDraft != nil).accessibilityIdentifier("paper-multi-art")
                multiArrangeMenu(day,eligible:eligible,current:current)
                Spacer()
                Button(MomentL10n.text("Cancel")) {exitPaperMulti(day)}
                    .frame(minHeight:44)
            }.padding(.horizontal,12)
        }.padding(6).background{surface.chrome(corner:24)}
            .foregroundStyle(theme.ink)
    }

    @inline(never)
    private func multiDecorationMenu(_ day:String,eligible:[PersonalLayer])->AnyView {
        let command=PaperMenuCommand(id:"paper-multi-decorations",title:MomentL10n.text("Select decorations"),action:{
            guard commitEditorProposal(day) else{return}
            let decorations=eligible.filter{$0.isDecoration}.map(\.id)
            paperMultiSelection=Set(decorations);paperMultiOrder=decorations
        })
        return AnyView(PaperCommandMenu(commands:[command],trigger:Image(systemName:"square.stack").frame(minWidth:44,minHeight:44))
            .accessibilityLabel(MomentL10n.text("Selection options")))
    }

    @inline(never)
    private func multiArrangeMenu(_ day:String,eligible:[PersonalLayer],current:Set<UUID>)->AnyView {
        var commands:[PaperMenuCommand]=[.init(id:"paper-multi-layout",title:"Layout selected",disabled:!eligible.contains{$0.hasMedia && current.contains($0.id)},action:{
            guard commitEditorProposal(day),!current.isEmpty else{return}
            editorSession.editorInspector = .pageLayout
        })]
        for action in JournalFixedLayout.BatchArrangement.allCases {
            let disabled=current.count<action.minimumCount ||
                ((action == .sameWidth || action == .sameHeight) && eligible.contains{$0.isText && current.contains($0.id)})
            commands.append(.init(id:"paper-multi-"+action.rawValue,title:MomentL10n.text(action.rawValue),disabled:disabled,action:{
                guard commitEditorProposal(day) else{return}
                perform {
                    let source=store.displayPage(day)
                    let proposal=try JournalFixedLayout.arrangeSelection(source,ids:current,action:action)
                    try store.applyAutoLayout(proposal,source:source,day:day)
                }
            }))
        }
        let trigger=VStack(spacing:3) {
            Image(systemName:"align.horizontal.center").font(.system(size:17))
            Text(MomentL10n.text("Arrange")).font(.system(size:10))
        }.frame(minWidth:44,minHeight:44)
        return AnyView(PaperCommandMenu(commands:commands,trigger:trigger)
            .disabled(current.isEmpty || pageStyleDraft != nil)
            .accessibilityIdentifier("paper-multi-arrange"))
    }

    private func beginPageStyle(_ day:String,selected:Set<UUID>,paperOnly:Bool=false) {
        guard commitEditorProposal(day),finishInline(day),capture.held==nil else {return}
        typing=false
        pageStyleFailure=nil
        paperStyleOnly=paperOnly
        pageStyleDraft=PageStyleDraft(source:store.displayPage(day),selected:selected)
        withAnimation(JournalMotion.panel(reduced:reduceMotion)) {editorSession.editorInspector = .pageStyle}
    }

    private func cancelPageStyle() {
        comparingPageGrade=false;comparingBatchPhotoGrade=false
        pageStyleSaveTask?.cancel();pageStyleSaveTask=nil;pageStyleProgress=nil;pageStyleFailure=nil
        pageStyleArtRequest=nil;pageStyleDraft=nil;paperStyleOnly=false
        if editorSession.editorInspector == .pageStyle {
            withAnimation(JournalMotion.panel(reduced:reduceMotion)) {editorSession.editorInspector=nil}
        }
    }

    private func beginDynamicSticker() {
        guard case .paper(let day)=capture.route,editing,commitEditorProposal(day),finishInline(day) else{return}
        dynamicStickerDay=day
        dynamicStickerDestination = .paper(day)
        if let selected=selection,let layer=store.displayPage(day).items.first(where:{$0.id==selected}),
           let picked=store.pickedLivePhoto(for:layer) {
            dynamicStickerSources=[picked]
        } else {dynamicStickerSources=[]}
        palette=false
        Task { @MainActor in
            try? await Task.sleep(nanoseconds:300_000_000)
            guard capture.route == .paper(day),dynamicStickerDay==day,dynamicStickerDestination != nil else{return}
            dynamicStickerOpen=true
        }
    }
    private func beginLibraryDynamicSticker() {
        guard capture.route == .home,tab == .library,libraryImportEnabled,
              !dynamicStickerOpen,dynamicStickerDestination==nil else{return}
        let target=LibraryImportTarget(scope:validCollectionScope(collectionID))
        dynamicStickerDay=PersonalDay.today
        dynamicStickerDestination = .library(collection:target.collection,assignDefault:target.assignDefault)
        dynamicStickerSources=[]
        Task { @MainActor in
            try? await Task.sleep(nanoseconds:300_000_000)
            guard capture.route == .home,tab == .library,dynamicStickerDestination != nil else{return}
            dynamicStickerOpen=true
        }
    }
    private func acceptsStudioSticker(_ layer:PersonalLayer,day:String)->Bool {
        guard let index=layer.studioSlotIndex else{return true}
        return store.displayPage(day).studio?.fitsRole(index,sticker:true) ?? true
    }

    private func beginLivePhotoImport(replacing:UUID?=nil,layoutDraftOnly:Bool=false,mixed:Bool=false,photosOnly:Bool=false,extract:Bool=false) {
        guard case .paper(let day)=capture.route,editing,livePhotoImportTask==nil,!livePhotoImportOpen,livePhotoImportSession==nil,
              (layoutDraftOnly || commitEditorProposal(day)),finishInline(day) else{return}
        if let replacing {
            guard let target=store.displayPage(day).items.first(where:{$0.id==replacing && ($0.isPhoto || ($0.isSticker && $0.studioSlotIndex != nil)) && $0.locked != true}) else{return}
            livePhotoReplacement=target
        } else {livePhotoReplacement=nil}
        if !layoutDraftOnly {clearStudioFill();directImportGroup=nil}
        layoutExternalImportDay=layoutDraftOnly ? day:nil
        layoutImportEpoch=layoutDraftOnly ? arrangementEpoch:nil
        let lift=livePhotoReplacement?.studioSlotIndex.map{store.displayPage(day).studio?.fitsRole($0,sticker:false)==false} ?? false
        mixedForegroundImport=mixed;livePhotoImportPhotosOnly=photosOnly;livePhotoImportExtract=extract || lift
        livePhotoImportDay=day;palette=false
        let session=UUID()
        livePhotoImportSession=session;livePhotoImportStartEpoch=arrangementEpoch
        livePhotoImportBaseline=store.displayPage(day)
        Task { @MainActor in
            await Task.yield()
            guard capture.route == .paper(day),livePhotoImportDay==day,livePhotoImportSession==session else{return}
            livePhotoImportOpen=true
        }
    }
    private var existingMediaImportView:some View {
        let day=livePhotoImportDay,session=livePhotoImportSession
        let replacement=livePhotoReplacement,mixed=mixedForegroundImport
        let photosOnly=livePhotoImportPhotosOnly,extract=livePhotoImportExtract
        let handoff=paperLayoutImportHandoff(day:day,session:session)
        let remaining=directImportGroup.map{group in day.map{12-JournalDirectLayout.members(store.displayPage($0),group:group).count} ?? 12} ?? 12
        let matchingCount=studioFillCount(sticker:extract)
        let limit=replacement == nil ? max(1,min(extract ? 30:12,matchingCount ?? explicitFillRemaining ?? (extract ? 30:12),handoff == nil ? 30:remaining)):1
        let group=directImportGroup
        let fixed=layoutImportEpoch != nil || group != nil
        let studioFill=studioFillDay==day && studioFillDay != nil
        let calendarFill=calendarDraft != nil && calendarLayoutDay==day
        let expectedStage=stagedLayoutMedia?.source,expectedStudio=studioDraft?.proposed,expectedCalendar=calendarDraft?.draftID
        let expectedSlot=studioFillSlot,expectedCalendarSlot=calendarSlotImportTarget
        let reviewLimit=replacement != nil || expectedCalendarSlot != nil ? 1 : (fixed || studioFill || calendarFill ? max(1,min(12,remaining,matchingCount ?? explicitFillRemaining ?? 12)) : JournalFreeStickerImport.limit)
        let subjectCommit:(([JournalLayoutPreparedMedia])throws->Void)? = (extract || handoff != nil) ? {media in
            guard let day,let session,livePhotoImportSession==session,let baseline=livePhotoImportBaseline,
                  capture.route == .paper(day),editing,scenePhase == .active,(!privacyEnabled || unlocked),
                  arrangementEpoch==livePhotoImportStartEpoch,store.displayPage(day)==baseline,
                  !media.isEmpty,media.count<=reviewLimit else{throw PersonalStorageError.invalid}
            if let replacement {
                guard media.count==1,let item=media.first else{throw PersonalStorageError.invalid}
                try store.replaceWithReviewedSticker(item,target:replacement,day:day,expected:baseline)
                selection=replacement.id;livePhotoImportSession=nil;return
            }
            if studioFill || calendarFill {
                guard arrangementImportIsCurrent(layoutImportEpoch,day:day),
                      stagedLayoutMedia?.source==expectedStage,studioDraft?.proposed==expectedStudio,
                      calendarDraft?.draftID==expectedCalendar,studioFillSlot==expectedSlot,
                      calendarSlotImportTarget==expectedCalendarSlot else{throw PersonalStorageError.invalid}
                if studioFill {
                    try finishStudioFill(store.stageReviewedLayoutMedia(media,day:day,appending:studioDraft != nil ? stagedLayoutMedia:nil),day:day)
                } else {
                    try updateStagedLayout(store.stageReviewedLayoutMedia(media,day:day,appending:stagedLayoutMedia),day:day)
                    selection=nil;editorSession.editorInspector = .studio
                }
                livePhotoImportSession=nil;return
            }
            let added:[PersonalLayer]
            if fixed {
                added=try store.commitImportedLayoutMedia(media,day:day,group:group,expected:baseline)
            } else {
                added=try store.appendCreationMedia(media,stickerIDs:[],day:day,expected:baseline,automatic:false)
            }
            directImportGroup=nil
            livePhotoImportSession=nil
            finishOrdinaryImport(added,day:day,preserveCurrentTool:group != nil)
        }:nil
        return JournalNewPageImportFlow(store:store,request:JournalImportRequest(day:day ?? PersonalDay.today,preferred:nil),
            commit:{_,_,media in
                guard let day,let session,livePhotoImportSession==session,
                      capture.route == .paper(day),editing,scenePhase == .active,(!privacyEnabled || unlocked),
                      arrangementEpoch==livePhotoImportStartEpoch,store.displayPage(day)==livePhotoImportBaseline else{
                    throw PersonalStorageError.invalid
                }
                if studioFill {
                    // The picker owns its retry and the exact original selection.
                    guard let epoch=layoutImportEpoch,arrangementImportIsCurrent(epoch,day:day),
                          studioFillDay==day,studioFillSlot==expectedSlot,
                          studioDraft?.proposed==expectedStudio,stagedLayoutMedia?.source==expectedStage
                    else {throw PersonalStorageError.invalid}
                    try acceptStudioPhotos(media,day:day)
                } else if let epoch=layoutImportEpoch {
                    guard arrangementImportIsCurrent(epoch,day:day),acceptLayoutPhotos(media,day:day) else{throw PersonalStorageError.invalid}
                } else if let replacement {
                    guard media.count==1,let picked=media.first,
                          store.displayPage(day).items.first(where:{$0.id==replacement.id})==replacement else{throw PersonalStorageError.invalid}
                    try store.replacePhoto(picked.still,objectID:replacement.id,day:day,movie:picked.movie)
                    selection=replacement.id
                } else if extract {
                    throw PersonalStorageError.invalid
                } else {
                    let added=try store.keepMediaBatch(media,day:day,automatic:false,natural:true)
                    finishOrdinaryImport(added,day:day)
                }
                livePhotoImportSession=nil
            },close:{if livePhotoImportSession==session || livePhotoImportSession==nil {livePhotoImportOpen=false}},
            requiresNotebook:false,mixed:mixed,limit:limit,photosOnly:photosOnly,onLayoutSelection:handoff,
            onSubjectSelection:subjectCommit,extractOnly:extract,subjectSelectionLimit:reviewLimit,
            templateFillRemaining:studioFill ? matchingCount:nil).tint(theme.ink)
    }

    private struct PaperLayoutImport {
        let day:String
        let group:UUID?
        let epoch:UUID
        let baseline:PersonalPage
        let providers:[JournalImportSelection]
        let shots:[PickedPaperBackground]
        let mode:JournalLayoutImportMode
        let fixed:Bool
        var count:Int {providers.count+shots.count}
    }
    private typealias PaperLayoutPrepared=JournalLayoutPreparedMedia
    private func paperLayoutImportHandoff(day:String?,session:UUID?)->(([JournalImportSelection],[PickedPaperBackground],JournalLayoutImportMode)->Bool)? {
        guard let day,let session,mixedForegroundImport,!livePhotoImportPhotosOnly,!livePhotoImportExtract,
              livePhotoReplacement==nil,studioFillDay==nil,studioDraft==nil,calendarDraft==nil,
              calendarLayoutDay==nil,layoutDraft==nil,stagedLayoutMedia==nil else{return nil}
        return {providers,shots,mode in
            guard livePhotoImportSession==session,let baseline=livePhotoImportBaseline,
                  capture.route == .paper(day),editing,scenePhase == .active,(!privacyEnabled || unlocked),
                  arrangementEpoch==livePhotoImportStartEpoch,store.displayPage(day)==baseline,
                  batchTask==nil else{return false}
            let request=PaperLayoutImport(day:day,group:directImportGroup,epoch:arrangementEpoch,baseline:baseline,
                                          providers:providers,shots:shots,mode:mode,fixed:layoutImportEpoch != nil || directImportGroup != nil)
            let existing=request.group.map{JournalDirectLayout.members(baseline,group:$0).count} ?? 0
            guard request.count>0,request.count+existing<=12 else{
                show(studioText("每组最多12项素材，请减少选择","A layout holds up to 12 items."));return false
            }
            deferredExistingImport={startPaperLayoutImport(request,indices:Array(0..<request.count))}
            livePhotoImportSession=nil
            return true
        }
    }
    private func paperLayoutImportIsCurrent(_ request:PaperLayoutImport)->Bool {
        guard capture.route == .paper(request.day),editing,scenePhase == .active,
              (!privacyEnabled || unlocked),arrangementEpoch==request.epoch,
              store.displayPage(request.day)==request.baseline else{return false}
        if let group=request.group {
            return !JournalDirectLayout.members(request.baseline,group:group).isEmpty
        }
        return true
    }
    private func startPaperLayoutImport(_ request:PaperLayoutImport,indices:[Int],prior:[Int:PaperLayoutPrepared]=[:],retained:[Int:PickedPaperBackground]=[:]) {
        guard batchTask==nil,!indices.isEmpty,paperLayoutImportIsCurrent(request) else{return}
        let token=UUID()
        paperLayoutImportToken=token
        batchImportMessage=nil;batchTotal=request.count;batchCompleted=prior.count
        batchProgress=studioText("正在导入素材","Importing media")
        batchTask=Task { @MainActor in
            defer {
                if paperLayoutImportToken==token {paperLayoutImportToken=nil;batchTask=nil}
            }
            var prepared=prior
            var failed:[Int]=[]
            var failedSources:[Int:PickedPaperBackground]=[:]
            // Retry the already-read original before asking an expiring photo
            // provider again. Reserve its bytes until its turn in the batch.
            var remainingSources=retained
            var remainingSourceBytes=retained.values.reduce(0){$0+$1.still.count+($1.movie?.count ?? 0)}
            var retainedFailureBytes=0
            func retainFailureSource(_ picked:PickedPaperBackground,index:Int,preparedBytes:Int) {
                let bytes=picked.still.count+(picked.movie?.count ?? 0)
                guard JournalImportBudget.fits(adding:bytes,occupied:[preparedBytes,retainedFailureBytes,remainingSourceBytes]) else{return}
                failedSources[index]=picked;retainedFailureBytes+=bytes
            }
            var reasons:[String]=[]
            func note(_ reason:String) {if !reasons.contains(reason) {reasons.append(reason)}}
            var byteCount=prior.values.reduce(0){$0+$1.byteCount}
            for index in indices {
                guard !Task.isCancelled,paperLayoutImportToken==token,paperLayoutImportIsCurrent(request) else{return}
                var loadedSource:PickedPaperBackground?
                do {
                    batchProgress=studioText("正在读取素材","Reading media")
                    let picked:PickedPaperBackground
                    if let retainedSource=remainingSources.removeValue(forKey:index) {
                        picked=retainedSource
                        remainingSourceBytes-=retainedSource.still.count+(retainedSource.movie?.count ?? 0)
                    } else if request.providers.indices.contains(index) {
                        picked=try await PaperBackgroundLoader.loadForeground(request.providers[index].provider,mixed:true)
                    } else {
                        guard request.shots.indices.contains(index-request.providers.count) else{throw PersonalStorageError.invalid}
                        picked=request.shots[index-request.providers.count]
                    }
                    loadedSource=picked
                    try Task.checkCancellation()
                    let result:PaperLayoutPrepared
                    switch request.mode {
                    case .photo:
                        batchProgress=studioText("正在准备照片","Preparing photos")
                        result = .photo(try await Task.detached(priority:.userInitiated){try picked.preparingImportGeometry()}.value)
                    case .sticker:
                        batchProgress=picked.movie == nil ? studioText("正在提取主体","Extracting subjects"):studioText("正在跟踪动态主体","Tracking moving subjects")
                        result = .sticker(try await JournalLayoutPreparedSticker.extract(picked))
                    }
                    try Task.checkCancellation()
                    guard paperLayoutImportIsCurrent(request) else{return}
                    if !JournalImportBudget.fits(adding:result.byteCount,occupied:[byteCount,retainedFailureBytes,remainingSourceBytes]) {
                        failed.append(index)
                        retainFailureSource(picked,index:index,preparedBytes:byteCount)
                        note(studioText("本批素材超出处理容量，可使用已处理素材、原图或减少数量。","This batch exceeds the processing limit. Use loaded items, originals, or choose fewer."))
                        batchCompleted+=1
                        continue
                    }
                    prepared[index]=result;byteCount+=result.byteCount
                } catch {
                    if Task.isCancelled || !paperLayoutImportIsCurrent(request) {return}
                    failed.append(index)
                    if let picked=loadedSource {
                        retainFailureSource(picked,index:index,preparedBytes:byteCount)
                        if case .sticker=request.mode {
                            note(studioText("未能识别或跟踪主体，可重试失败项。","A subject could not be detected or tracked. Retry the failed items."))
                        } else {
                            note(studioText("素材准备失败，可重试已读取的原图。","Media preparation failed. Retry the original when available."))
                        }
                    } else {note(studioText("素材读取失败，请重试。","Media could not be read. Try again."))}
                }
                batchCompleted+=1
            }
            guard !Task.isCancelled,paperLayoutImportToken==token,paperLayoutImportIsCurrent(request) else{return}
            if failed.isEmpty {
                commitPaperLayoutImport(request,prepared:prepared)
            } else {
                presentPaperLayoutFailure(request,prepared:prepared,failed:failed,failedSources:failedSources,reason:reasons.isEmpty ? nil:reasons.joined(separator:"\n"))
            }
        }
    }
    private func presentPaperLayoutFailure(_ request:PaperLayoutImport,prepared:[Int:PaperLayoutPrepared],
                                          failed:[Int],failedSources:[Int:PickedPaperBackground],reason:String?) {
        guard paperLayoutImportIsCurrent(request) else{return}
        let useLoaded:(()->Void)? = prepared.isEmpty ? nil:{commitPaperLayoutImport(request,prepared:prepared)}
        var pending=PendingOrderedImport(retry:{startPaperLayoutImport(request,indices:failed,prior:prepared,retained:failedSources)},
            useLoaded:useLoaded,loaded:prepared.count,total:request.count,reason:reason)
        if case .sticker=request.mode,let index=failed.sorted().first(where:{failedSources[$0] != nil}),let source=failedSources[index] {
            pending.manual={
                guard paperLayoutImportIsCurrent(request) else{return}
                paperLayoutManualResume={presentPaperLayoutFailure(request,prepared:prepared,failed:failed,failedSources:failedSources,reason:reason)}
                paperLayoutManual=PaperLayoutManualRequest(source:source,save:{item in
                    guard paperLayoutImportIsCurrent(request) else{throw PersonalStorageError.invalid}
                    let otherSources=failedSources.filter{$0.key != index}.values
                        .reduce(0){$0+$1.still.count+($1.movie?.count ?? 0)}
                    guard JournalImportBudget.fits(adding:item.byteCount,
                        occupied:[prepared.values.reduce(0,{$0+$1.byteCount}),otherSources]) else{throw PersonalStorageError.invalid}
                    var recovered=prepared;recovered[index] = .sticker(item)
                    let remaining=failed.filter{$0 != index}
                    var sources=failedSources;sources[index]=nil
                    paperLayoutManualResume={
                        if remaining.isEmpty {commitPaperLayoutImport(request,prepared:recovered)}
                        else {presentPaperLayoutFailure(request,prepared:recovered,failed:remaining,failedSources:sources,reason:reason)}
                    }
                })
            }
            pending.fallback={
                guard paperLayoutImportIsCurrent(request) else{return}
                var recovered=prepared
                var budget=128_000_000-prepared.values.reduce(0,{$0+$1.byteCount})
                var remaining:[Int]=[]
                for index in failed.sorted() {
                    guard let source=failedSources[index] else{remaining.append(index);continue}
                    let item=PaperLayoutPrepared.photo(source)
                    guard item.byteCount<=budget else{remaining.append(index);continue}
                    recovered[index]=item;budget-=item.byteCount
                }
                if remaining.isEmpty {commitPaperLayoutImport(request,prepared:recovered)}
                else if recovered.count>prepared.count {
                    presentPaperLayoutFailure(request,prepared:recovered,failed:remaining,failedSources:failedSources.filter{remaining.contains($0.key)},reason:reason)
                } else {
                    let message=studioText("素材超出导入容量，请减少数量","Import capacity exceeded. Use fewer items.")
                    show(message,retry:{presentPaperLayoutFailure(request,prepared:prepared,failed:failed,failedSources:failedSources,reason:reason)})
                }
            }
        }
        pendingOrderedImport=pending;orderedImportChoice=true
    }
    private func commitPaperLayoutImport(_ request:PaperLayoutImport,prepared:[Int:PaperLayoutPrepared]) {
        guard !prepared.isEmpty,paperLayoutImportIsCurrent(request) else{return}
        do {
            let ordered=prepared.sorted{$0.key<$1.key}.map(\.value)
            let added:[PersonalLayer]
            if !request.fixed {
                added=try store.appendCreationMedia(ordered,stickerIDs:[],day:request.day,
                    expected:request.baseline,automatic:false)
            } else {switch request.mode {
            case .photo:
                let media=ordered.compactMap{item -> PickedPaperBackground? in if case .photo(let value)=item{return value};return nil}
                guard media.count==ordered.count else{throw PersonalStorageError.invalid}
                let staged=try store.stageLayoutPhotos(media,day:request.day)
                added=try store.commitStagedDirectBatch(staged,day:request.day,group:request.group)
            case .sticker:
                added=try store.commitImportedLayoutMedia(ordered,day:request.day,group:request.group,expected:request.baseline)
            }}
            directImportGroup=nil
            finishOrdinaryImport(added,day:request.day,preserveCurrentTool:request.group != nil)
            let ids=Set(added.map(\.id))
            if !added.isEmpty,store.displayPage(request.day).items.filter({ids.contains($0.id)}).count==added.count {
                show(studioText("已导入","Imported")+" "+String(added.count)+studioText(" 项素材"," items"))
            }
        } catch PersonalStorageError.paperOverflow where request.group != nil {
            let fresh=PaperLayoutImport(day:request.day,group:nil,epoch:request.epoch,baseline:request.baseline,
                                        providers:request.providers,shots:request.shots,mode:request.mode,fixed:true)
            var pending=PendingOrderedImport(retry:{commitPaperLayoutImport(request,prepared:prepared)},
                useLoaded:nil,loaded:prepared.count,total:request.count,
                reason:studioText("当前排版空间不足，已保留处理好的素材。可新建排版，不必重新选材。","This layout has no room. Prepared items are retained; create a new layout without selecting again."))
            pending.retryAvailable=false
            pending.newLayout={commitPaperLayoutImport(fresh,prepared:prepared)}
            pendingOrderedImport=pending;orderedImportChoice=true
        } catch {
            show(error.localizedDescription,retry:{commitPaperLayoutImport(request,prepared:prepared)})
        }
    }

    private func finishExistingMediaImport() {
        let cancelled=livePhotoImportSession != nil
        livePhotoImportSession=nil;livePhotoImportStartEpoch=nil;livePhotoImportBaseline=nil
        livePhotoImportDay=nil;livePhotoReplacement=nil;mixedForegroundImport=false
        livePhotoImportPhotosOnly=false;livePhotoImportExtract=false
        layoutExternalImportDay=nil;layoutImportEpoch=nil
        let deferred=deferredExistingImport;deferredExistingImport=nil
        if cancelled {calendarSlotImportTarget=nil;directImportGroup=nil;clearStudioFill()}
        else {deferred?()}
    }

    private func loadLivePhotos(_ providers:[NSItemProvider],day:String,replacement:PersonalLayer?=nil,mixed:Bool=false,
                                positions:[Int]?=nil,prior:PersonalStore.OrderedLayoutImport = .init()) {
        guard livePhotoImportTask==nil else{return}
        let epoch=layoutImportEpoch,ordinaryEpoch=arrangementEpoch
        let forDraft=epoch != nil && replacement==nil
        guard !forDraft || arrangementImportIsCurrent(epoch,day:day) else{return}
        let forFill=studioFillDay==day && forDraft
        let baseline=store.displayPage(day)
        let target=calendarSlotImportTarget
        guard providers.count+prior.entries.count<=(replacement == nil ? min(12,explicitFillRemaining ?? 12):1) else {
            show(studioText("每次最多导入12项，请分批添加","Import up to 12 items at a time."));return
        }
        let batch=providers
        let indices=positions ?? Array(batch.indices)
        guard batch.count==indices.count else{return}
        importTotal=batch.count+prior.entries.count;importDone=prior.entries.count
        livePhotoImportTask=Task { @MainActor in
            defer {livePhotoImportTask=nil;if forDraft && layoutImportEpoch==epoch {layoutExternalImportDay=nil;layoutImportEpoch=nil}}
            var ordered=prior
            var failed:[NSItemProvider]=[]
            var failedPositions:[Int]=[]
            for (index,provider) in zip(indices,batch) {
                defer {importDone+=1}
                guard !Task.isCancelled,editing,capture.route == .paper(day),!forDraft || arrangementImportIsCurrent(epoch,day:day) else{return}
                do {
                    let picked=try await PaperBackgroundLoader.loadForeground(provider,mixed:mixed)
                    try Task.checkCancellation()
                    guard (mixed || picked.movie != nil),ordered.insert(picked,at:index) else {
                        failed.append(provider);failedPositions.append(index);continue
                    }
                } catch {
                    if Task.isCancelled {return}
                    failed.append(provider);failedPositions.append(index)
                }
            }
            guard !Task.isCancelled,paperImportContextIsCurrent(day),arrangementEpoch==ordinaryEpoch,store.displayPage(day)==baseline,!forDraft || arrangementImportIsCurrent(epoch,day:day) else{return}
            let loaded=ordered.ordered
            if forDraft {
                if failed.isEmpty {_=acceptLayoutPhotos(loaded,day:day)}
                else {
                    let retained=ordered,missing=failed,missingPositions=failedPositions
                    presentOrderedImport(day:day,epoch:epoch,baseline:baseline,forFill:forFill,target:target,
                        loaded:loaded,missingCount:missing.count,retry:{
                            loadLivePhotos(missing,day:day,replacement:replacement,mixed:mixed,positions:missingPositions,prior:retained)
                        })
                }
                return
            }
            let retained=ordered,missing=failed,missingPositions=failedPositions
            @MainActor func commitLoaded() {
                guard paperImportContextIsCurrent(day),arrangementEpoch==ordinaryEpoch,
                      store.displayPage(day)==baseline,!loaded.isEmpty else{return}
                do {
                    if let replacement {
                        guard store.displayPage(day).items.first(where:{$0.id==replacement.id})==replacement,
                              let picked=loaded.first,let movie=picked.movie else{throw PersonalStorageError.invalid}
                        try store.replacePhoto(picked.still,objectID:replacement.id,day:day,movie:movie)
                        selection=replacement.id
                    } else {
                        let added=try store.keepMediaBatch(loaded,day:day,automatic:false,natural:true)
                        finishOrdinaryImport(added,day:day)
                    }
                } catch {show(error.localizedDescription,retry:{commitLoaded()})}
            }
            if failed.isEmpty {commitLoaded();return}
            let retry:()->Void = {
                guard capture.route == .paper(day),editing,livePhotoImportTask==nil,!loadingPhoto,
                      arrangementEpoch==ordinaryEpoch,store.displayPage(day)==baseline else{return}
                loadLivePhotos(missing,day:day,replacement:replacement,mixed:mixed,positions:missingPositions,prior:retained)
            }
            let useLoaded:(()->Void)? = loaded.isEmpty ? nil:{commitLoaded()}
            pendingOrderedImport=PendingOrderedImport(retry:retry,useLoaded:useLoaded,loaded:loaded.count,total:loaded.count+missing.count)
            orderedImportChoice=true
        }
    }
    private func motionURL(_ layer:PersonalLayer,day:String)->URL? {
        guard capture.route == .paper(day),!reduceMotion,!paperPinching,(readerTurn==nil || notebookReaderSession),coverFlight==nil,capture.held==nil,
              !editing || (editorSession.editorInspector?.isErase != true && motionPreviewLayerID==layer.id && editorSession.cropOriginal?.id != layer.id),
              layer.motionPaused != true,let key=layer.photoMovie else{return nil}
        return store.paperMovieURL(key)
    }

    private func beginPaperBackgroundImport(_ day:String,kind:PaperBackgroundImportKind) {
        guard editing,capture.route == .paper(day),
              pageStyleDraft?.selected.isEmpty==true,paperBackgroundImport==nil else {return}
        paperBackgroundImport=PaperBackgroundImportRequest(day:day,kind:kind)
    }

    private func discardPageStyle(_ day:String) {
        guard let draft=pageStyleDraft,capture.route == .paper(day) else{return}
        pageStyleSaveTask?.cancel();pageStyleSaveTask=nil;pageStyleProgress=nil;pageStyleFailure=nil;comparingPageGrade=false;comparingBatchPhotoGrade=false
        pageStyleDraft=PageStyleDraft(source:store.displayPage(day),selected:draft.selected)
    }
    private func applyPageStyle(_ day:String) {
        guard capture.route == .paper(day),let draft=pageStyleDraft,pageStyleSaveTask==nil,draft.hasChanges else {return}
        pageStyleFailure=nil
        if let art=draft.art {
            let count=Set(draft.page.items.filter{art.selected.contains($0.id)}.map{$0.artInput(for:art.recipe)}).count
            pageStyleProgress="0 / \(art.recipe == nil ? 0:count)"
            pageStyleSaveTask=Task { @MainActor in
                do {
                    try await commitCanvasStickerArt(store:store,source:draft.page,selected:art.selected,recipe:art.recipe,
                        apply:{files in
                            try Task.checkCancellation()
                            guard capture.route == .paper(day),pageStyleDraft?.source==draft.source else {throw PersonalStorageError.invalid}
                            try store.applyPageStyle(draft,day:day,rendered:files)
                        },progress:{pageStyleProgress="\($0) / \(count)"})
                    pageStyleSaveTask=nil;pageStyleProgress=nil
                    pageStyleDraft=PageStyleDraft(source:store.displayPage(day),selected:draft.selected)
                } catch {
                    guard !Task.isCancelled else {return}
                    pageStyleSaveTask=nil;pageStyleProgress=nil
                    pageStyleFailure=error.localizedDescription
                    show(error.localizedDescription)
                }
            }
        } else {
            do {
                try store.applyPageStyle(draft,day:day)
                pageStyleDraft=PageStyleDraft(source:store.displayPage(day),selected:draft.selected)
            } catch {
                pageStyleFailure=error.localizedDescription
                show(error.localizedDescription)
            }
        }
    }

    private func openPageStyleArt(_ day:String) {
        guard pageStyleSaveTask==nil else {return}
        if pageStyleDraft?.hasChanges == true {applyPageStyle(day)}
        guard let draft=pageStyleDraft,pageStyleSaveTask==nil,pageStyleFailure==nil else {return}
        let ids=Set(draft.targets(.stickers).map(\.id))
        guard !ids.isEmpty else {return}
        pageStyleArtRequest=CanvasStickerArtRequest(day:day,source:draft.page,
            initial:draft.art?.selected ?? ids,allowed:ids,
            initialRecipe:draft.art == nil ? .init():draft.art?.recipe)
    }

    private func openCanvasArt(_ day:String,selected:UUID?) {
        guard commitEditorProposal(day),finishInline(day) else {return}
        typing=false
        editorSession.editorInspector=nil
        let page=store.displayPage(day)
        let eligible=page.items.filter{$0.isSticker && $0.locked != true}.map(\.id)
        guard !eligible.isEmpty else {return}
        canvasArtRequest=CanvasStickerArtRequest(day:day,source:page,initial: selected.map{Set([$0])} ?? Set(eligible))
    }

    @ViewBuilder private func editorPrecisionButton(_ layer:PersonalLayer)->some View {
        if !layer.isText { editorDockButton("slider.horizontal.3","Precision","Precise transform and advanced style") {
            editorSession.editorInspector=nil
            if layer.isSticker {stickerStyle=true}
            else {objectStyleDetent = .large;objectStyle=true}
        } }
    }

    private func editorDockButton(_ icon: String, _ title: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { EditorV3DockGlyph(icon: icon, title: title, active: false, ink: theme.ink).frame(width: 58, height: 48).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(MomentL10n.text(label))
    }
    private func editorSectionButton(_ section: EditorV3Section, icon: String, label: String, day: String) -> some View {
        Button {
            if editorSession.editorInspector == section {
                // A tab is not an exit action in the dedicated text editor.
                if !([EditorV3Section.style,.font,.textPreset,.textErase].contains(section) && store.displayPage(day).items.contains(where:{$0.id==selection && $0.isText})) {closeEditorInspector(day)}
            }
            else {
                guard commitEditorProposal(day) else { return }
                let opening = editorSession.editorInspector == nil
                if [.style,.font,.textPreset].contains(section),store.displayPage(day).items.contains(where:{$0.id==selection && $0.isText}) {
                    lastTextSection=section
                }
                if section == .stickerErase {textBrushRestore=false}
                editorSession.editorInspector = section
                if opening { editorSession.inspectorReveal = UUID() }
            }
        } label: { EditorV3DockGlyph(icon: icon, title: label, active: editorSession.editorInspector == section, ink: theme.ink).frame(width: 58, height: 48).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityLabel(MomentL10n.text(section == .paper ? "Paper finish" : label))
            .accessibilityAddTraits(editorSession.editorInspector == section ? .isSelected : [])
            .accessibilityIdentifier(eraserDockIdentifier(section,day:day))
    }
    private func eraserDockIdentifier(_ section:EditorV3Section,day:String)->String {
        if section == .stickerErase,let selected=store.displayPage(day).items.first(where:{$0.id==selection}) {
            if selected.isPhoto {return "editor-tool-Photo eraser"}
            if selected.isDecoration {return "editor-tool-Decoration eraser"}
        }
        return "editor-tool-" + section.rawValue
    }

    private func editorDuplicateButton(_ layer: PersonalLayer, day: String) -> some View {
        editorDockButton("plus.square.on.square", "Copy", "Duplicate") {
            perform {
                let copy = try store.duplicateLayer(layer, day: day)
                selection = copy.id
                show(MomentL10n.text("Duplicated."), undo: { try store.remove(copy.id, day: day) })
            }
        }
    }

    @ViewBuilder private func editorDirectActions(_ layer: PersonalLayer, day: String, page: PersonalPage) -> some View {
        editorSectionButton(.layers, icon: "square.3.layers.3d", label: "Arrange", day: day)
        if !layer.isSticker { editorDuplicateButton(layer, day: day) }
        if layer.locked != true && layer.isPhoto && layer.directLayoutGroup != nil &&
            layer.displayPhotoShape.isRectangular && layer.photoContour==nil {
            collageFillMenu(day,ids:[layer.id],groupDefault:false)
        }
        if layer.locked != true {
            editorDockButton("lock", "Lock", "Lock") {
                var next = layer; next.locked = true; _ = commitEditorStyle(next, day: day)
            }
            if !layer.isDecoration && !layer.isSticker && !layer.isText { editorPrecisionButton(layer) }
            if layer.isSticker {
                    editorDockButton("wand.and.stars","Refine","Refine sticker") {
                        guard commitEditorProposal(day),let current=store.displayPage(day).items.first(where:{$0.id==layer.id}) else{return}
                        refineDay=day;refineLayer=current
                    }.accessibilityIdentifier("editor-sticker-refine")
                editorDockButton("paintbrush", "Copy style", "Copy style") { copiedStickerStyle = layer }
                if let style = copiedStickerStyle {
                    editorDockButton("paintbrush.pointed", "Paste style", "Paste style") {
                        _ = commitEditorStyle(layer.applyingStickerAppearance(style), day: day)
                    }
                }
                editorDockButton("calendar", "Calendar", "Use in calendar") {
                    perform { try store.representative(day, id: layer.id) }
                }
            }
        }
        if let source = layer.isPhoto ? layer.sticker : layer.sourcePhoto {
            editorDockButton("photo", "Original", "Open original photo") {
                if let data = store.bytes(source) { openPhoto(data, day: day) }
            }
        }
        editorDockButton("arrow.right", "Move", "Move to another page") {
            transferMoving = true; transferDate = .now; transferBookPage = nil; transferOpen = true
        }
        editorDockButton("calendar.badge.plus", "Copy day", "Copy to another page") {
            transferMoving = false; transferDate = .now; transferBookPage = nil; transferOpen = true
        }
        editorDockButton("xmark.circle", "Deselect", "Deselect") { selection = nil; editorSession.editorInspector = nil }
        editorDockButton("trash", "Delete", "Remove placement") {
            let index = page.items.firstIndex(where: { $0.id == layer.id }) ?? 0
            perform {
                try store.remove(layer.id, day: day); selection = nil; editorSession.editorInspector = nil
                // Active history restores the entire pre-deletion snapshot,
                // including a surviving member's group metadata. A local inverse
                // write could restore only the photo, not the dissolved group.
                show(MomentL10n.text("Removed."), undo: store.historyActive ? nil : { try store.restoreRemovedLayer(layer, day: day, index: index) })
            }
        }
    }

    @ViewBuilder private func arrangementCanvasControls(_ day:String,board:PaperBoardGeometry)->some View {
        if editing,!paperPinching,let group=activeDirectGroup {
            let source=store.displayPage(day)
            let ids=Set(JournalDirectLayout.members(source,group:group).map(\.id))
            if !ids.isEmpty {directGroupCanvas(day,source:source,ids:ids,board:board)}
        } else if editing,!paperPinching,activeTemplateGroup {
            directGroupCanvas(day,source:studioWorkspacePage(day),ids:activeTemplateIDs,board:board)
        } else if editing,paperPinching,let session=paperPairSession,case .group(let ids)=session.owner {
            let preview=paperPairPreview ?? session.baseline
            let occupied=PaperBoardGeometry.occupied(preview.items.filter{ids.contains($0.id)})
            let transform=session.wholeStudio ? try? session.source.studioTransform(after:preview,ids:ids):nil
            let bounds=session.wholeStudio ? occupied.union(session.source.studioStructureBounds(transform:transform)):occupied
            if !bounds.isNull {
                let center=board.local(LayerPoint(x:bounds.midX/340,y:bounds.midY/340))
                if !browsingDirectSlots {
                    RoundedRectangle(cornerRadius:2).strokeBorder(theme.ink.opacity(0.8),lineWidth:1.2)
                        .frame(width:bounds.width*board.unit,height:bounds.height*board.unit).position(center).allowsHitTesting(false)
                }
            }
        }
        if editing,!paperPinching,editorSession.editorInspector == .studio,
           calendarDraft==nil,selection==nil,studioFillDay==nil,pendingDirectSave==nil,!activeTemplateGroup,
           studioWorkspaceTab == .fill || studioSlotEditing {
            let page=directParameterPreview ?? studioDraft?.proposed ?? store.displayPage(day)
            if page.studio != nil {
                studioVacantCanvasGuides(day,page:page,board:board,allowFill:directParameterPreview==nil && !studioSlotEditing)
                if studioSlotEditing,directParameterPreview==nil {
                    studioSlotEditCanvas(day,page:page,board:board)
                }
            }
        }
        if editing,!paperPinching,let draft=calendarDraft,draft.day==day {
            ForEach(draft.proposed.items.filter{$0.calendarSlotDate != nil && $0.locked != true}) {layer in
                calendarDraftSlotControl(layer,day:day,board:board)
            }
        }
        if editing,!paperPinching,let draft=layoutDraft,draft.day==day,draft.options.composition == .cluster {
            ForEach(draft.proposed.items.filter{$0.hasMedia && $0.locked != true && (draft.options.selected?.contains($0.id) ?? true)}) {layer in
                clusterDraftSlotControl(layer,day:day,board:board)
            }
        }
        if editing,!paperPinching,let box=arrangementBounds(day),!box.isEmpty {
            let origin=board.local(LayerPoint(x:Double(box.minX/340),y:Double(box.minY/340)))
            let width=box.width*board.unit,height=box.height*board.unit
            RoundedRectangle(cornerRadius:3)
                .strokeBorder(theme.ink.opacity(0.68),style:StrokeStyle(lineWidth:1,dash:[5,3]))
                .frame(width:width,height:height).allowsHitTesting(false)
                .position(x:origin.x+width/2,y:origin.y+height/2).accessibilityHidden(true)
            arrangementHandle(.move,icon:"arrow.up.and.down.and.arrow.left.and.right",label:"Move layout group",
                at:origin,day:day,board:board,box:box)
            arrangementHandle(.rotation,icon:"rotate.right",label:"Rotate layout group",
                at:CGPoint(x:origin.x+width,y:origin.y),day:day,board:board,box:box)
            arrangementHandle(.scale,icon:"arrow.up.left.and.arrow.down.right",label:"Scale layout group",
                at:CGPoint(x:origin.x+width,y:origin.y+height),day:day,board:board,box:box)
        }
    }

    private func directGroupHit(_ point:CGPoint,page:PersonalPage,checkingSlot:Bool=false)->UUID? {
        for layer in page.items.reversed() {
            if layer.decoration?.studioAmbient==true {continue}
            if checkingSlot,layer.studioOrnament==true,let asset=layer.decoration?.studioBitmap,
               asset.hasPrefix("mat-") || asset=="art-garlandMat" {continue}
            let size=layer.logicalSize()
            let cx=CGFloat(layer.at.x)*340,cy=CGFloat(layer.at.y)*340
            let a = -layer.angle * Double.pi / 180
            let dx=point.x-cx,dy=point.y-cy
            let local=CGPoint(x:dx*CGFloat(cos(a))-dy*CGFloat(sin(a))+size.width/2,
                              y:dx*CGFloat(sin(a))+dy*CGFloat(cos(a))+size.height/2)
            guard JournalObjectHitShape(layer:layer,chosen:false).path(in:CGRect(origin:.zero,size:size)).contains(local),layer.displayOpacity>0.04 else{continue}
            if layer.isSticker,layer.backing==nil,size.width>0,size.height>0,
               let image=store.cachedThumbnail(layer.sticker,tier:.medium) ?? store.cachedPaperImage(layer.sticker),
               let cropped=JournalStickerAlpha.crop(image,trim:layer.templateStickerTrim) {
                let visible=JournalStickerRefineRaster.apply(cropped,recipe:layer.refinement,key:layer.sticker+String(describing:layer.templateStickerTrim))
                if let pixels=visible.cgImage {
                    let x=local.x/size.width,y=local.y/size.height
                    let point=CGPoint(x:layer.flippedX == true ? 1-x:x,y:layer.flippedY == true ? 1-y:y)
                    if !JournalLayoutHitTest.opaquePixel(pixels,at:point) {continue}
                }
            }
            return layer.id
        }
        return nil
    }

    private func paperPairHit(_ point:CGPoint,page:PersonalPage,board:PaperBoardGeometry)->UUID? {
        guard board.extent.contains(point) else{return nil}
        return directGroupHit(point,page:page)
    }

    private func paperPairTextReach(_ point:CGPoint,item:PersonalLayer,board:PaperBoardGeometry)->Bool {
        guard board.extent.contains(point) else{return false}
        let delta=CGPoint(x:point.x-item.at.x*340,y:point.y-item.at.y*340)
        let local=EditorV3Geometry.rotatedVector(delta,angle:-item.angle)
        let size=item.logicalSize()
        let minimum=22/board.unit
        return abs(local.x)<=max(size.width/2,minimum) && abs(local.y)<=max(size.height/2,minimum)
    }

    private func directSlotBounds(_ layer:PersonalLayer)->CGRect {
        let size=layer.logicalSize(),fit=layer.directLayoutSlotFit ?? CGSize(width:1,height:1)
        let w=size.width*fit.width,h=size.height*fit.height
        return CGRect(x:layer.at.x*340-w/2,y:layer.at.y*340-h/2,width:w,height:h)
    }
    private func directSlotHit(_ point:CGPoint,page:PersonalPage,ids:Set<UUID>)->UUID? {
        for layer in page.items.reversed() where ids.contains(layer.id) && layer.locked != true {
            let bounds=directSlotBounds(layer)
            let vector=EditorV3Geometry.rotatedVector(CGPoint(x:point.x-bounds.midX,y:point.y-bounds.midY),angle:-layer.angle)
            if bounds.contains(CGPoint(x:bounds.midX+vector.x,y:bounds.midY+vector.y)) {return layer.id}
        }
        return nil
    }

    // Layout panels shorten the viewport without resizing the sheet. Keep
    // the group controls reachable while leaving the drawn group bounds and
    // persisted transform anchor at their actual paper positions.
    private func reachableGroupHandle(_ point:CGPoint,day:String,group:CGRect)->CGPoint {
        guard let paper=capture.frames[.paper(day)],let viewport=capture.frames[.viewport] else{return point}
        let local=viewport.offsetBy(dx:-paper.minX,dy:-paper.minY)
        guard local.width>56,local.height>112,local.intersects(group) else{return point}
        let inset:CGFloat=24
        let x=max(local.minX+inset,min(local.maxX-inset,point.x))
        // The floating zoom strip owns the lower-right corner of the viewport.
        let zoomStripInset:CGFloat=x>local.maxX-168 ? 56:0
        let y=max(local.minY+inset,min(local.maxY-inset-zoomStripInset,point.y))
        return CGPoint(x:x,y:y)
    }

    private func clearStudioSlotDrag() {
        if studioSlotDragSource != nil {calendarSlotDragID=nil;calendarSlotDragOffset = .zero}
        studioSlotDragTarget=nil;studioSlotDragSource=nil
    }

    private func studioSlotTarget(at point:LayerPoint,page:PersonalPage,excluding origin:Int)->Int? {
        guard let recipe=page.studio,let paper=page.fixedBounds else{return nil}
        let transform=page.studioInstanceTransform ?? StudioInstanceTransform()
        let local=transform.unproject(point)
        let x=CGFloat(local.x)*340,y=CGFloat(local.y)*340
        return page.studioAvailableIndices(for:recipe,usingInstance:true).filter{$0 != origin}.first {index in
            if recipe.slots.indices.contains(origin),let role=recipe.slots[origin].role,
               !recipe.fitsRole(index,sticker:role == .sticker) {return false}
            let spec=recipe.slot(index,in:paper),frame=spec.frame
            let center=CGPoint(x:frame.midX*paper.width,y:frame.midY*paper.height)
            let relative=EditorV3Geometry.rotatedVector(CGPoint(x:x-center.x,y:y-center.y),angle:-spec.angle)
            return abs(relative.x)<=frame.width*paper.width/2 && abs(relative.y)<=frame.height*paper.height/2
        }
    }

    private func studioSlotSourceIsCurrent(_ day:String,page:PersonalPage)->Bool {
        if let draft=studioDraft {
            return draft.day==day && draft.proposed==page && store.displayPage(day)==draft.source
        }
        return store.displayPage(day)==page
    }

    private func completeStudioSlotMove(_ day:String,page:PersonalPage,id:UUID,target:Int) {
        guard studioSlotEditing,editing,capture.route == .paper(day),
              editorSession.editorInspector == .studio,
              !paperTouches.blocked,!paperPinching,studioSlotSourceIsCurrent(day,page:page) else{return}
        do {
            if let draft=studioDraft {
                let staged=try store.stagingStudioPreviewMove(id,to:target,day:day,preview:page,
                    expected:draft.source,staged:stagedLayoutMedia)
                let proposed=try store.studioMovedMediaProposal(page,id:id,to:target)
                invalidateArrangementImports()
                stagedLayoutMedia=staged
                studioDraft=StudioDraft(day:day,source:draft.source,proposed:proposed,
                    recipe:draft.recipe,keeping:nil,package:draft.package,
                    importedBackgroundPreview:draft.importedBackgroundPreview,preserveGrid:false)
                UISelectionFeedbackGenerator().selectionChanged()
                return
            }
            let next=try store.studioMovedMediaProposal(page,id:id,to:target)
            if commitDirectSave(day,source:page,preview:next,action:{try store.moveStudioMedia(id,to:target,day:day,expected:page)}) {
                UISelectionFeedbackGenerator().selectionChanged()
            }
        } catch {show(error.localizedDescription)}
    }

    @ViewBuilder private func studioSlotEditCanvas(_ day:String,page:PersonalPage,board:PaperBoardGeometry)->some View {
        if let recipe=page.studio,let paper=page.fixedBounds {
            let transform=page.studioInstanceTransform ?? StudioInstanceTransform()
            if let target=studioSlotDragTarget {
                let spec=recipe.slot(target,in:paper),frame=spec.frame
                let center=transform.point(LayerPoint(x:Double(frame.midX),y:Double(frame.midY)*Double(paper.height)/340))
                let scale=CGFloat(transform.factor)*board.unit
                RoundedRectangle(cornerRadius:4).strokeBorder(theme.ink,lineWidth:2)
                    .frame(width:frame.width*paper.width*scale,
                           height:frame.height*paper.height*scale)
                    .rotationEffect(.degrees(spec.angle+transform.angle)).position(board.local(center))
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            ForEach(page.items.filter{$0.studioMedia && $0.studioSlotIndex != nil}) {layer in
                studioSlotDragControl(layer,day:day,page:page,board:board)
            }
            if let id=calendarSlotDragID,studioSlotDragSource==page,
               let item=page.items.first(where:{$0.id==id}) {
                directSwapFeedback(item,source:page,board:board)
            }
        }
    }

    private func selectStudioMedia(_ id:UUID,day:String,page:PersonalPage) {
        guard editing,capture.route == .paper(day),studioSlotSourceIsCurrent(day,page:page),
              !paperPinching,!paperTouches.blocked,pendingDirectSave==nil,
              page.items.contains(where:{$0.id==id && $0.studioMedia && $0.studioSlotIndex != nil}) else{return}
        let select = {
            guard editing,capture.route == .paper(day),
                  store.displayPage(day).items.contains(where:{$0.id==id && $0.studioMedia}) else{return}
            selectDirectObject(id,day:day)
        }
        // A tap must never implicitly apply or discard a changed preview.
        guard !promptBeforeDraftExit(day,select) else{return}
        select()
    }

    private func studioSlotDragControl(_ layer:PersonalLayer,day:String,page:PersonalPage,board:PaperBoardGeometry)->some View {
        let center=board.local(layer.at),size=layer.rotatedSize(layer.logicalSize())
        let origin=layer.studioSlotIndex ?? -1
        return Rectangle().fill(.clear)
            .frame(width:max(1,size.width*board.unit),height:max(1,size.height*board.unit))
            .contentShape(Rectangle()).position(center)
            .gesture(LongPressGesture(minimumDuration:0.35,maximumDistance:8)
                .sequenced(before:DragGesture(minimumDistance:0,coordinateSpace:.named("personalCapture")))
                .updating($studioSlotGestureActive){_,active,transaction in active=true;transaction.animation=nil}
                .onChanged {value in
                    guard studioSlotEditing,!paperTouches.blocked,!paperPinching,studioSlotSourceIsCurrent(day,page:page),
                          case .second(true,let drag)=value else{return}
                    if studioSlotDragSource==nil {
                        studioSlotDragSource=page;calendarSlotDragID=layer.id
                        UISelectionFeedbackGenerator().selectionChanged()
                    }
                    guard studioSlotDragSource==page,calendarSlotDragID==layer.id else{return}
                    calendarSlotDragOffset=drag?.translation ?? .zero
                    let point=board.logical(CGPoint(x:center.x+calendarSlotDragOffset.width,y:center.y+calendarSlotDragOffset.height))
                    studioSlotDragTarget=studioSlotTarget(at:point,page:page,excluding:origin)
                }.onEnded {value in
                    defer {clearStudioSlotDrag()}
                    guard studioSlotDragSource==page,calendarSlotDragID==layer.id,
                          case .second(true,let drag?)=value else{return}
                    let point=board.logical(CGPoint(x:center.x+drag.translation.width,y:center.y+drag.translation.height))
                    if let target=studioSlotTarget(at:point,page:page,excluding:origin) {
                        completeStudioSlotMove(day,page:page,id:layer.id,target:target)
                    }
                }.exclusively(before:TapGesture().onEnded {
                    guard studioSlotEditing,studioSlotDragSource==nil,calendarSlotDragID==nil else{return}
                    selectStudioMedia(layer.id,day:day,page:page)
                }))
            .accessibilityLabel(studioText("移动模板素材","Move template media")+" "+String(origin+1))
            .accessibilityIdentifier("studio-swap-media-"+layer.id.uuidString)
    }

    @ViewBuilder private func studioVacantCanvasGuides(_ day:String,page:PersonalPage,board:PaperBoardGeometry,
                                                        transform:StudioInstanceTransform?=nil,allowFill:Bool) -> some View {
        if let recipe=page.studio,let paper=page.fixedBounds {
            let geometry=transform ?? page.studioInstanceTransform ?? StudioInstanceTransform()
            ForEach(page.studioVacantIndices,id:\.self) {index in
                let spec=recipe.slot(index,in:paper),frame=spec.frame
                let center=geometry.point(LayerPoint(x:Double(frame.midX),y:Double(frame.midY)*Double(paper.height)/340))
                let position=board.local(center)
                let scale=CGFloat(geometry.factor)*board.unit
                let width=frame.width*paper.width*scale
                let height=frame.height*paper.height*scale
                RoundedRectangle(cornerRadius:3)
                    .strokeBorder(theme.ink.opacity(0.30),style:StrokeStyle(lineWidth:1,dash:[3,3]))
                    .frame(width:width,height:height).rotationEffect(.degrees(spec.angle+geometry.angle))
                    .position(position).allowsHitTesting(false).accessibilityHidden(true)
                // Keep real artwork's hit priority. The existing list of
                // slot buttons remains a precise alternative for tiny cells.
                if allowFill,directGroupHit(CGPoint(x:center.x*340,y:center.y*340),page:page,checkingSlot:true)==nil {
                    let hit=min(44,max(1,min(width,height)))
                    Button {beginStudioFill(day,slot:index)} label:{
                        Image(systemName:"plus").font(.system(size:min(14,max(7,hit*0.38)),weight:.medium))
                            .foregroundStyle(theme.ink.opacity(0.70))
                            .frame(width:hit,height:hit).contentShape(Rectangle())
                    }.buttonStyle(.plain).position(position)
                        .accessibilityLabel(studioText("填充空位","Fill slot")+" "+String(index+1))
                        .accessibilityIdentifier("studio-canvas-slot-"+String(index))
                }
            }
        }
    }

    @ViewBuilder private func directGroupCanvas(_ day:String,source:PersonalPage,ids:Set<UUID>,board:PaperBoardGeometry)->some View {
        let preview=directParameterPreview ?? multiTransformPreview ?? source
        let sourceMembers=source.items.filter{ids.contains($0.id)}
        let previewMembers=preview.items.filter{ids.contains($0.id)}
        let choice=JournalDirectLayout.choice(sourceMembers.first?.directLayoutChoice)
        let wholeStudio=source.studio != nil && activeTemplateGroup
        let slotTransform=wholeStudio ? try? source.studioTransform(after:preview,ids:ids):nil
        let previewBox=browsingDirectSlots ? JournalDirectLayout.outerBounds(previewMembers,choice:choice):JournalDirectLayout.groupBounds(preview,ids:ids)
        let originalBox=browsingDirectSlots ? JournalDirectLayout.outerBounds(sourceMembers,choice:choice):JournalDirectLayout.groupBounds(source,ids:ids)
        let actual=wholeStudio ? previewBox.union(source.studioStructureBounds(transform:slotTransform)):previewBox
        let baseBox=wholeStudio ? originalBox.union(source.studioStructureBounds()):originalBox
        let hitBox=directGroupGesture.flatMap{$0.slotBrowsing ? nil:$0.box} ?? baseBox
        if !actual.isNull,!hitBox.isNull {
            if wholeStudio {studioVacantCanvasGuides(day,page:source,board:board,transform:slotTransform,allowFill:false)}
            let origin=board.local(LayerPoint(x:Double(hitBox.minX/340),y:Double(hitBox.minY/340)))
            let visibleOrigin=board.local(LayerPoint(x:Double(actual.minX/340),y:Double(actual.minY/340)))
            let w=hitBox.width*board.unit,h=hitBox.height*board.unit
            let vw=actual.width*board.unit,vh=actual.height*board.unit
            directGroupBody(day,source:source,ids:ids,box:hitBox,board:board)
                .accessibilityLabel(studioText("整体排版","Layout group"))
                .accessibilityIdentifier("direct-layout-body")
                .accessibilityAction(named: Text(studioText("居中","Center"))) {
                    if activeTemplateGroup {adjustTemplateGroup(day,factor:1,alignment:.center)}
                    else {applyDirectPosition(day,ids:ids,x:0.5,y:0.5)}
                }
            RoundedRectangle(cornerRadius:2).strokeBorder(theme.ink.opacity(0.8),lineWidth:1.2)
                .frame(width:vw,height:vh).position(x:visibleOrigin.x+vw/2,y:visibleOrigin.y+vh/2)
                .allowsHitTesting(false).accessibilityHidden(true)
            let artworkBounds=CGRect(origin:visibleOrigin,size:CGSize(width:vw,height:vh))
            let gestureBounds=CGRect(origin:origin,size:CGSize(width:w,height:h))
            ForEach(0..<4,id:\.self) {index in
                let right=index%2==1,bottom=index>=2
                let marker=CGPoint(x:visibleOrigin.x+(right ? vw:0),y:visibleOrigin.y+(bottom ? vh:0))
                let target=CGPoint(x:origin.x+(right ? w:0),y:origin.y+(bottom ? h:0))
                Circle().fill(theme.tint).overlay(Circle().strokeBorder(theme.ink,lineWidth:1))
                    .frame(width:9,height:9)
                    .position(reachableGroupHandle(marker,day:day,group:artworkBounds))
                    .allowsHitTesting(false).accessibilityHidden(true)
                Rectangle().fill(.clear).frame(width:44,height:44).contentShape(Rectangle())
                    .highPriorityGesture(directGroupDrag(day,source:source,ids:ids,box:hitBox,unit:board.unit,corner:index,body:false))
                    .position(reachableGroupHandle(target,day:day,group:gestureBounds))
                    .accessibilityLabel(studioText("缩放整体","Scale group"))
                    .accessibilityIdentifier("direct-group-corner-"+String(index))
            }
            Capsule().fill(theme.ink.opacity(0.75)).frame(width:28,height:7)
                .position(reachableGroupHandle(CGPoint(x:visibleOrigin.x+vw/2,y:visibleOrigin.y),day:day,group:artworkBounds))
                .allowsHitTesting(false).accessibilityHidden(true)
            Rectangle().fill(.clear).frame(width:48,height:44).contentShape(Rectangle())
                .highPriorityGesture(directGroupDrag(day,source:source,ids:ids,box:hitBox,unit:board.unit,corner:nil,body:false))
                .position(reachableGroupHandle(CGPoint(x:origin.x+w/2,y:origin.y),day:day,group:gestureBounds))
                .accessibilityLabel(studioText("移动整体","Move group"))
                .accessibilityIdentifier("direct-group-move")
            if let id=calendarSlotDragID,let item=source.items.first(where:{$0.id==id}) {
                directSwapFeedback(item,source:source,board:board)
            }
        }
    }

    // A single body hit surface owns all layout groups. The shape covers
    // their artwork bounds plus the active authored whitespace, not the
    // entire scrollable viewport. The four handles remain separate.
    private func directGroupBody(_ day:String,source:PersonalPage,ids:Set<UUID>,box:CGRect,board:PaperBoardGeometry)->AnyView {
        let bodyBox=browsingDirectSlots ? board.extent:box
        let origin=board.local(LayerPoint(x:bodyBox.minX/340,y:bodyBox.minY/340))
        let width=bodyBox.width*board.unit,height=bodyBox.height*board.unit
        func local(_ bounds:CGRect)->CGRect {
            CGRect(x:(bounds.minX-bodyBox.minX)*board.unit,y:(bounds.minY-bodyBox.minY)*board.unit,
                   width:bounds.width*board.unit,height:bounds.height*board.unit)
        }
        var hit=Path();hit.addRect(local(box))
        if browsingDirectSlots {
            for layer in source.items where layer.directLayoutGroup != nil && !ids.contains(layer.id) {
                hit.addRect(local(PaperBoardGeometry.occupied([layer])))
            }
        }
        let surface=Rectangle().fill(.clear).frame(width:width,height:height).contentShape(hit)
        return AnyView(surface
            .highPriorityGesture(directGroupDrag(day,source:source,ids:ids,box:bodyBox,unit:board.unit,corner:nil,body:true))
            .position(x:origin.x+width/2,y:origin.y+height/2))
    }

    @ViewBuilder private func directSwapFeedback(_ item:PersonalLayer,source:PersonalPage,board:PaperBoardGeometry)->some View {
        let slot=directSlotBounds(item)
        let width=slot.width*board.unit,height=slot.height*board.unit
        RoundedRectangle(cornerRadius:5).fill(Color.white.opacity(0.65))
            .frame(width:width,height:height).rotationEffect(.degrees(item.angle))
            .position(board.local(item.at)).allowsHitTesting(false)
        if let target=directGroupGesture?.swapTarget,let other=source.items.first(where:{$0.id==target}) {
            let bounds=directSlotBounds(other)
            RoundedRectangle(cornerRadius:5).strokeBorder(theme.ink,lineWidth:2.5)
                .frame(width:bounds.width*board.unit,height:bounds.height*board.unit)
                .rotationEffect(.degrees(other.angle))
                .position(board.local(other.at)).allowsHitTesting(false)
        }
        Group {
            if let image=stagedLayoutMedia?.previewImage(item.sticker) {
                Image(uiImage:image).resizable().aspectRatio(contentMode:item.isSticker ? .fit:.fill)
            } else {
                JournalThumbnail(store:store,key:item.sticker,tier:.small,showProgress:false) {image in
                    Image(uiImage:image).resizable().aspectRatio(contentMode:item.isSticker ? .fit:.fill)
                }
            }
        }
        .frame(width:width,height:height).clipShape(RoundedRectangle(cornerRadius:5))
        .overlay(RoundedRectangle(cornerRadius:5).strokeBorder(theme.ink,lineWidth:1.5))
        .rotationEffect(.degrees(item.angle))
        .opacity(0.88).position(board.local(item.at)).offset(calendarSlotDragOffset).allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func directGroupDrag(_ day:String,source:PersonalPage,ids:Set<UUID>,box:CGRect,unit:CGFloat,corner:Int?,body:Bool)->some Gesture {
        DragGesture(minimumDistance:0,coordinateSpace:.local)
            .updating($directGroupGestureActive){_,state,transaction in state=true;transaction.animation=nil}
            .onChanged {value in
                updateDirectGroupDrag(value,day:day,source:source,ids:ids,box:box,unit:unit,corner:corner,body:body)
            }
            .onEnded {value in
                endDirectGroupDrag(value,day:day,corner:corner,body:body)
            }
    }

    private func updateDirectGroupDrag(_ value:DragGesture.Value,day:String,source:PersonalPage,ids:Set<UUID>,box:CGRect,unit:CGFloat,corner:Int?,body:Bool) {
        guard capture.route == .paper(day),editing,!paperPinching,!paperTouches.blocked,
              unit>0,(activeDirectGroup != nil || activeTemplateGroup),directParameterSource==nil else{return}
        if directGroupGesture==nil {
            let point=CGPoint(x:box.minX+value.startLocation.x/unit,y:box.minY+value.startLocation.y/unit)
            let topHit=directGroupHit(point,page:source)
            // Empty/transparent padding still belongs to the authored slot in layout mode.
            // A different visible object above the group keeps its existing hit priority.
            let eligible=JournalLayoutHitTest.eligibleSwapSlots(visibleHit:topHit,members:ids)
            let slotHit=directSlotHit(point,page:source,ids:eligible)
            let seed=DirectGroupGesture(day:day,revision:store.contentRevision,source:source,ids:ids,box:box,unit:unit,
                hit:body ? (browsingDirectSlots ? slotHit:topHit):nil,corner:corner,
                slotBrowsing:body && browsingDirectSlots,wholeStudio:activeTemplateGroup && source.studio != nil)
            directGroupGesture=seed
            if seed.slotBrowsing,seed.hit != nil {
                let token=seed.token
                Task { @MainActor in
                    try? await Task.sleep(for:.milliseconds(350))
                    guard !Task.isCancelled,directGroupGesture?.token==token,
                          paperTouches.qualifiesForSlotHold else{return}
                    recognizeDirectSlotSwap(day)
                }
            }
        }
        // If a frame was skipped, settle ownership before applying movement.
        if let pending=directGroupGesture,pending.slotBrowsing,!pending.moving,!pending.swapping,
           paperTouches.qualifiesForSlotHold {
            recognizeDirectSlotSwap(day)
        }
        guard var seed=directGroupGesture,seed.day==day,seed.corner==corner,
              seed.revision==store.contentRevision,(seed.wholeStudio ? studioWorkspacePage(day):store.displayPage(day))==seed.source else{return}
        let dx=value.translation.width/seed.unit,dy=value.translation.height/seed.unit
        let tapSlop:CGFloat = seed.slotBrowsing || (seed.wholeStudio && body && seed.hit != nil) ? 8:3
        if !seed.moving && !seed.swapping && hypot(value.translation.width,value.translation.height)>=tapSlop {
            seed.moving=true
            directGroupGesture=seed
        }
        if seed.swapping {
            calendarSlotDragOffset=value.translation
            let point=CGPoint(x:seed.box.minX+value.location.x/seed.unit,y:seed.box.minY+value.location.y/seed.unit)
            let target=directSlotHit(point,page:seed.source,ids:seed.ids)
            seed.swapTarget=target==seed.hit ? nil:target
            directGroupGesture=seed
            return
        }
        guard seed.moving else{return}
        if seed.slotBrowsing {
            guard let hit=seed.hit else{return}
            let point=CGPoint(x:seed.box.minX+value.startLocation.x/seed.unit,y:seed.box.minY+value.startLocation.y/seed.unit)
            if let next=try? JournalDirectLayout.slotCrop(seed.source,id:hit,anchor:point,zoom:1,translation:CGSize(width:dx,height:dy)) {
                var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
                withTransaction(transaction){multiTransformPreview=next}
            }
            return
        }
        do {
            let proposed:PersonalPage
            if let corner=seed.corner {
                let sx:CGFloat=corner%2==1 ? 1:-1,sy:CGFloat=corner>=2 ? 1:-1
                let vx=seed.box.width*sx,vy=seed.box.height*sy
                let factor=Double(1+(dx*vx+dy*vy)/max(1,vx*vx+vy*vy))
                let anchor=CGPoint(x:sx>0 ? seed.box.minX:seed.box.maxX,y:sy>0 ? seed.box.minY:seed.box.maxY)
                if seed.wholeStudio,seed.ids.isEmpty {
                    proposed=try seed.source.emptyStudioTransformed(anchor:anchor,factor:max(0.01,factor),rotation:0,translation:.zero)
                } else {
                    proposed=try PaperPairGeometry.transformed(seed.source,ids:seed.ids,anchor:anchor,factor:max(0.01,factor),rotation:0,translation:.zero,allowIndependentClipping:false)
                }
            } else {
                let anchor=CGPoint(x:seed.box.midX,y:seed.box.midY)
                if seed.wholeStudio,seed.ids.isEmpty {
                    proposed=try seed.source.emptyStudioTransformed(anchor:anchor,factor:1,rotation:0,translation:CGSize(width:dx,height:dy))
                } else {
                    proposed=try PaperPairGeometry.transformed(seed.source,ids:seed.ids,anchor:anchor,factor:1,rotation:0,translation:CGSize(width:dx,height:dy),allowIndependentClipping:false)
                }
            }
            if seed.wholeStudio {_ = try seed.source.studioTransform(after:proposed,ids:seed.ids)}
            var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
            withTransaction(transaction){multiTransformPreview=proposed}
        } catch { /* retain the last legal preview */ }
    }

    private func recognizeDirectSlotSwap(_ day:String) {
        guard var seed=directGroupGesture,seed.day==day,seed.slotBrowsing,
              let hit=seed.hit,seed.ids.contains(hit),!seed.moving,!seed.swapping,
              capture.route == .paper(day),activeDirectGroup != nil,
              !paperTouches.blocked,!paperPinching,store.contentRevision==seed.revision,
              store.displayPage(day)==seed.source else{return}
        seed.swapping=true;directGroupGesture=seed
        calendarSlotDragID=hit
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func endDirectGroupDrag(_ value:DragGesture.Value,day:String,corner:Int?,body:Bool) {
        guard let initial=directGroupGesture,initial.day==day,initial.corner==corner else{return}
        guard !paperTouches.blocked,!paperPinching,capture.route == .paper(day),
              initial.revision==store.contentRevision,(initial.wholeStudio ? studioWorkspacePage(day):store.displayPage(day))==initial.source else{
            clearDirectGroupInteraction();return
        }
        // SwiftUI may deliver the final translation only to onEnded. Recompute
        // from the immutable gesture seed before consuming it; never commit a
        // stale preview or a late event from an already cancelled touch.
        updateDirectGroupDrag(value,day:day,source:initial.source,ids:initial.ids,box:initial.box,
                              unit:initial.unit,corner:corner,body:body)
        guard let seed=directGroupGesture,seed.token==initial.token else{return}
        let proposed=multiTransformPreview
        clearDirectGroupInteraction()
        if seed.swapping,let hit=seed.hit {
            let point=CGPoint(x:seed.box.minX+value.location.x/seed.unit,y:seed.box.minY+value.location.y/seed.unit)
            if let target=directSlotHit(point,page:seed.source,ids:seed.ids),target != hit {
                do {
                    let next=try JournalDirectLayout.swapped(seed.source,first:hit,second:target)
                    commitDirectSave(day,source:seed.source,preview:next,action:{try store.swapDirectLayoutSlots(hit,target,day:day,expected:seed.source)})
                } catch {show(error.localizedDescription)}
            }
        } else if seed.moving,let proposed,proposed != seed.source {
            var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
            if seed.slotBrowsing,let hit=seed.hit {
                withTransaction(transaction){commitDirectSave(day,source:seed.source,preview:proposed,action:{try store.applyDirectSlotCrop(proposed,source:seed.source,id:hit,day:day)})}
            } else if !seed.slotBrowsing {
                withTransaction(transaction){finishTemplateTransform(day,source:seed.source,proposed:proposed,ids:seed.ids,wholeStudio:seed.wholeStudio)}
            }
        } else if body && seed.slotBrowsing && !seed.moving {
            let point=CGPoint(x:seed.box.minX+value.location.x/seed.unit,y:seed.box.minY+value.location.y/seed.unit)
            if let hit=directGroupHit(point,page:seed.source),
               let group=seed.source.items.first(where:{$0.id==hit && $0.locked != true})?.directLayoutGroup {
                selectLayoutGroup(group,day:day)
            } else if !JournalDirectLayout.outerBounds(seed.source.items.filter{seed.ids.contains($0.id)},choice:JournalDirectLayout.choice(seed.source.items.first(where:{seed.ids.contains($0.id)})?.directLayoutChoice)).contains(point),directGroupHit(point,page:seed.source)==nil {
                clearPaperTapSelection()
            }
        } else if body && !seed.slotBrowsing && !seed.moving {
            if seed.wholeStudio,let hit=seed.hit,
               seed.source.items.contains(where:{$0.id==hit && $0.studioMedia && $0.studioSlotIndex != nil}) {
                selectStudioMedia(hit,day:day,page:seed.source)
                return
            }
            if seed.wholeStudio,studioDraft != nil {return}
            if let hit=seed.hit {selectDirectObject(hit,day:day)}
            else {templateGroupSelected=false;editorSession.editorInspector=nil;selection=nil}
        }
    }

    private func clusterDraftSlotControl(_ layer:PersonalLayer,day:String,board:PaperBoardGeometry)->some View {
        let center=board.local(layer.at)
        let size=layer.rotatedSize(layer.logicalSize())
        return Rectangle().fill(.clear)
            .frame(width:max(12,size.width*board.unit),height:max(12,size.height*board.unit))
            .contentShape(Rectangle())
            .overlay {
                if calendarSlotDragID==layer.id {
                    RoundedRectangle(cornerRadius:4).strokeBorder(theme.ink,lineWidth:1.5)
                        .offset(calendarSlotDragOffset).allowsHitTesting(false)
                }
            }
            .position(center)
            .gesture(LongPressGesture(minimumDuration:0.35,maximumDistance:8)
                .sequenced(before:DragGesture(minimumDistance:0,coordinateSpace:.named("personalCapture")))
                .onChanged {value in
                    guard !paperTouches.blocked,!paperPinching else{return}
                    if case .second(true,let drag)=value {
                        if calendarSlotDragID==nil {UISelectionFeedbackGenerator().selectionChanged()}
                        calendarSlotDragID=layer.id;calendarSlotDragOffset=drag?.translation ?? .zero
                    }
                }.onEnded {value in
                    defer {calendarSlotDragID=nil;calendarSlotDragOffset = .zero}
                    guard calendarSlotDragID==layer.id,!paperTouches.blocked,!paperPinching,
                          case .second(true,let drag?)=value,let draft=layoutDraft,draft.day==day,
                          layoutBaseline(day)==draft.source else{return}
                    let point=board.logical(CGPoint(x:center.x+drag.translation.width,y:center.y+drag.translation.height))
                    let logical=CGPoint(x:point.x*340,y:point.y*340)
                    let target=draft.proposed.items.reversed().first {
                        $0.id != layer.id && $0.hasMedia && $0.locked != true &&
                        (draft.options.selected?.contains($0.id) ?? true) &&
                        PaperBoardGeometry.occupied([$0]).contains(logical)
                    }
                    guard let target,let options=JournalFixedLayout.swapDraftOrder(draft.options,source:draft.source,first:layer.id,second:target.id) else{return}
                    do {
                        let page=try JournalFixedLayout.arrange(draft.source,ratio:draft.source.paperRatio ?? .portrait,options:options)
                        stageLayout(page,options:options,day:day);UISelectionFeedbackGenerator().selectionChanged()
                    } catch {show(error.localizedDescription)}
                })
            .accessibilityIdentifier("cluster-draft-media-"+layer.id.uuidString)
    }

    private func calendarAssignments(_ draft:CalendarDraft)->[String:UUID] {
        Dictionary(uniqueKeysWithValues:draft.proposed.items.compactMap {item -> (String,UUID)? in
            guard let slot=item.calendarSlotDate,item.hasMedia,item.locked != true else{return nil}
            return (slot,item.id)
        })
    }

    private func moveCalendarDraftMedia(_ id:UUID,to slot:String,day:String) {
        guard let draft=calendarDraft,draft.day==day,layoutBaseline(day)==draft.source,
              !paperTouches.blocked,!paperPinching else{return}
        let assignments=PersonalStore.calendarDraftAssignments(calendarAssignments(draft),moving:id,to:slot)
        let overflow=draft.overflowIDs.subtracting([id])
        do {
            let proposed=try store.calendarProposal(draft.recipe,source:draft.source,autoFill:draft.autoFill,
                rebuilding:draft.rebuilding,draftID:draft.draftID,assignments:assignments,overflowIDs:overflow)
            calendarDraft=CalendarDraft(day:day,source:draft.source,recipe:draft.recipe,autoFill:draft.autoFill,
                proposed:proposed,rebuilding:draft.rebuilding,draftID:draft.draftID,assignments:assignments,overflowIDs:overflow)
            layoutFailure=nil;UISelectionFeedbackGenerator().selectionChanged()
        } catch {show(error.localizedDescription)}
    }

    @ViewBuilder private func calendarDraftSlotControl(_ layer:PersonalLayer,day:String,board:PaperBoardGeometry)->some View {
        let center=board.local(layer.at)
        let size=layer.rotatedSize(layer.logicalSize())
        let width=max(12,size.width*board.unit),height=max(12,size.height*board.unit)
        if let slot=layer.calendarSlotDate {
            if layer.isEmptyPhotoFrame {
                Menu {
                    if let draft=calendarDraft {
                        ForEach(draft.source.retainedItems.filter{$0.hasMedia && $0.locked != true && !calendarAssignments(draft).values.contains($0.id)}) {item in
                            Button {moveCalendarDraftMedia(item.id,to:slot,day:day)} label:{
                                Label(item.isSticker ? "Sticker":"Photo",systemImage:item.isSticker ? "sparkles":"photo")
                            }
                        }
                    }
                    Button(MomentL10n.text("Photo library")) {calendarSlotImportTarget=slot;beginPaperCapture(day,fromLibrary:true,intent:.originals,layoutDraftOnly:true)}
                    Button(studioText("从照片提取贴纸","Extract stickers from photos")) {calendarSlotImportTarget=slot;beginPaperCapture(day,fromLibrary:true,intent:.extract,layoutDraftOnly:true)}
                    Button(MomentL10n.text("Live Photos")) {calendarSlotImportTarget=slot;beginLivePhotoImport(layoutDraftOnly:true)}
                    Button(MomentL10n.text("Take photo")) {calendarSlotImportTarget=slot;beginPaperCapture(day,intent:.originals,layoutDraftOnly:true)}
                    Button(MomentL10n.text("Choose from stickers")) {
                        calendarSlotImportTarget=slot;layoutAfterPicker=true;librarySelection.removeAll();selectingLibrary=true;palette=true
                    }
                } label:{
                    Image(systemName:"plus").font(.system(size:min(15,max(8,width/3)),weight:.medium))
                        .foregroundStyle(theme.ink).frame(width:width,height:height).contentShape(Rectangle())
                }.buttonStyle(.plain).position(center)
                    .accessibilityIdentifier("calendar-draft-fill-"+slot)
            } else {
                Rectangle().fill(.clear).frame(width:width,height:height).contentShape(Rectangle())
                    .overlay {
                        if calendarSlotDragID==layer.id {
                            RoundedRectangle(cornerRadius:4).strokeBorder(theme.ink,lineWidth:1.5)
                                .offset(calendarSlotDragOffset).allowsHitTesting(false)
                        }
                    }
                    .position(center)
                    .gesture(LongPressGesture(minimumDuration:0.35,maximumDistance:8)
                        .sequenced(before:DragGesture(minimumDistance:0,coordinateSpace:.named("personalCapture")))
                        .onChanged {value in
                            guard !paperTouches.blocked,!paperPinching else{return}
                            if case .second(true,let drag)=value {
                                if calendarSlotDragID==nil {UISelectionFeedbackGenerator().selectionChanged()}
                                calendarSlotDragID=layer.id
                                calendarSlotDragOffset=drag?.translation ?? .zero
                            }
                        }.onEnded {value in
                            defer {calendarSlotDragID=nil;calendarSlotDragOffset = .zero}
                            guard calendarSlotDragID==layer.id,!paperTouches.blocked,!paperPinching,
                                  case .second(true,let drag?)=value,let draft=calendarDraft,draft.day==day else{return}
                            let point=board.logical(CGPoint(x:center.x+drag.translation.width,y:center.y+drag.translation.height))
                            if let target=PersonalStore.calendarDraftSlot(at:point,in:draft.proposed,excluding:layer.id) {
                                moveCalendarDraftMedia(layer.id,to:target,day:day)
                            }
                        })
                    .accessibilityIdentifier("calendar-draft-media-"+slot)
            }
        }
    }

    private func arrangementBounds(_ day:String)->CGRect? {
        if let draft=calendarDraft,draft.day==day {
            let members=draft.proposed.items.filter{$0.calendarSlotDate != nil || $0.calendarLabelDate != nil || $0.calendarHeaderRole != nil}
            guard !members.isEmpty else{return nil}
            return PaperBoardGeometry.occupied(members)
        }
        if let draft=layoutDraft,draft.day==day {
            let members=draft.proposed.items.filter {
                $0.locked != true && $0.hasMedia && (draft.options.selected?.contains($0.id) ?? true)
            }
            guard !members.isEmpty else{return nil}
            return PaperBoardGeometry.occupied(members)
        }
        if let selected=paperMultiSelection,editorSession.editorInspector == nil,pageStyleDraft==nil {
            let page=multiTransformPreview ?? store.displayPage(day)
            let members=page.items.filter{selected.contains($0.id) && $0.hasMedia && $0.locked != true}
            guard !members.isEmpty else{return nil}
            return PaperBoardGeometry.occupied(members)
        }
        return nil
    }

    private func arrangementHandle(_ op:ArrangementHandle,icon:String,label:String,at point:CGPoint,
                                   day:String,board:PaperBoardGeometry,box:CGRect)->some View {
        Image(systemName:icon).font(.system(size:10,weight:.semibold))
            .foregroundStyle(theme.ink).frame(width:22,height:22)
            .background(theme.tint,in:Circle()).frame(width:44,height:44).contentShape(Rectangle())
            .position(point)
            .gesture(DragGesture(minimumDistance:3,coordinateSpace:.named("personalCapture"))
                .updating($arrangementHandleActive){_,state,_ in state=true}
                .onChanged { value in
                    guard capture.route == .paper(day),!paperPinching,!paperTouches.blocked,board.unit>0 else{return}
                    if arrangementGesture==nil {
                        let multi=(layoutDraft==nil && calendarDraft==nil && editorSession.editorInspector==nil) ? paperMultiSelection:nil
                        let source=multi.map{_ in store.displayPage(day)}
                        let ids=Set(source?.items.filter{($0.hasMedia && $0.locked != true && (multi?.contains($0.id) ?? false))}.map(\.id) ?? [])
                        guard layoutDraft != nil || calendarDraft != nil || !ids.isEmpty else{return}
                        arrangementGesture=ArrangementGesture(day:day,handle:op,box:box,layout:layoutDraft,calendar:calendarDraft,multiSource:source,multiIDs:ids)
                    }
                    updateArrangementGesture(day,op:op,dx:value.translation.width/board.unit,dy:value.translation.height/board.unit)
                }
                .onEnded { _ in
                    guard let seed=arrangementGesture,seed.day==day,seed.handle==op else{return}
                    let proposed=multiTransformPreview
                    arrangementGesture=nil;multiTransformPreview=nil
                    if let source=seed.multiSource,let proposed,!paperTouches.blocked,!paperPinching,capture.route == .paper(day) {
                        commitDirectSave(day,source:source,preview:proposed,action:{try store.applySelectionTransform(proposed,source:source,ids:seed.multiIDs,day:day)})
                    }
                })
            .onChange(of:arrangementHandleActive){was,active in
                if was && !active,arrangementGesture?.handle==op {
                    Task { @MainActor in
                        await Task.yield()
                        if !arrangementHandleActive,arrangementGesture?.handle==op {cancelArrangementGesture()}
                    }
                }
            }
            .accessibilityLabel(MomentL10n.text(label))
            .accessibilityIdentifier("arrangement-handle-"+String(describing:op))
    }

    private func cancelArrangementGesture() {
        calendarSlotDragID=nil;calendarSlotDragOffset = .zero
        multiTransformPreview=nil
        guard let seed=arrangementGesture else{return}
        arrangementGesture=nil
        guard capture.route == .paper(seed.day) else{return}
        layoutDraft=seed.layout
        calendarDraft=seed.calendar
    }

    private func updateArrangementGesture(_ day:String,op:ArrangementHandle,dx:CGFloat,dy:CGFloat) {
        guard let seed=arrangementGesture,seed.day==day,seed.handle==op else{return}
        let diagonal=max(1,hypot(seed.box.width,seed.box.height))
        let delta=Double((dx*seed.box.width+dy*seed.box.height)/(diagonal*diagonal))
        let factor=min(2.5,max(0.25,1+delta))
        let rotationDelta=JournalFixedLayout.rotationDelta(box:seed.box,translation:CGSize(width:dx,height:dy))
        if let source=seed.multiSource {
            guard source==store.displayPage(day) else{cancelArrangementGesture();return}
            var shift=CGSize.zero,rotation=0.0,scale=1.0
            switch op {
            case .move:shift=CGSize(width:dx,height:dy)
            case .rotation:rotation=rotationDelta
            case .scale:
                let members=source.items.filter{seed.multiIDs.contains($0.id)}
                if members.contains(where: \.supportsFreeStickerSizing) {
                    let lower=members.map{PaperPairGeometry.minimumScaleFactor($0,paper:source.fixedBounds)}.max() ?? 1
                    var upper=members.map{PaperPairGeometry.maximumScaleFactor($0,paper:source.fixedBounds)}.min() ?? 1
                    if let paper=source.fixedBounds {
                        upper=min(upper,Double(paper.width/max(0.001,seed.box.width)),Double(paper.height/max(0.001,seed.box.height)))
                    }
                    guard upper>=lower else{return}
                    scale=min(upper,max(lower,1+delta))
                } else {scale=factor}
                shift=CGSize(width:seed.box.width*(CGFloat(scale)-1)/2,height:seed.box.height*(CGFloat(scale)-1)/2)
            }
            if let page=try? JournalFixedLayout.transformDraft(source,ids:seed.multiIDs,translation:shift,rotation:rotation,scale:scale) {
                multiTransformPreview=page
            }
        } else if let draft=seed.layout {
            var options=draft.options
            switch op {
            case .move: options.translation.width+=dx;options.translation.height+=dy
            case .rotation:options.groupRotation=min(180,max(-180,options.groupRotation+rotationDelta))
            case .scale:
                let originalScale=options.groupScale
                options.groupScale=min(2.5,max(0.25,originalScale*factor))
                let actual=options.groupScale/originalScale
                options.translation.width+=seed.box.width*(CGFloat(actual)-1)/2
                options.translation.height+=seed.box.height*(CGFloat(actual)-1)/2
            }
            guard let page=try? JournalFixedLayout.arrange(draft.source,ratio:draft.source.paperRatio ?? .portrait,options:options) else{return}
            stageLayout(page,options:options,day:day)
        } else if let draft=seed.calendar {
            var recipe=draft.recipe
            var change=recipe.draftTransform ?? .init()
            switch op {
            case .move:change.dx+=Double(dx);change.dy+=Double(dy)
            case .rotation:change.rotation=min(180,max(-180,change.rotation+rotationDelta))
            case .scale:
                let originalScale=change.scale ?? 1
                let nextScale=min(2.5,max(0.25,originalScale*factor))
                change.scale=nextScale
                let actual=nextScale/originalScale
                change.dx+=Double(seed.box.width)*(actual-1)/2
                change.dy+=Double(seed.box.height)*(actual-1)/2
            }
            recipe.draftTransform=change
            guard let page=try? store.calendarProposal(recipe,source:draft.source,autoFill:draft.autoFill,rebuilding:draft.rebuilding,
                                                       draftID:draft.draftID,assignments:draft.assignments,overflowIDs:draft.overflowIDs) else{return}
            calendarDraft=CalendarDraft(day:day,source:draft.source,recipe:recipe,autoFill:draft.autoFill,proposed:page,
                rebuilding:draft.rebuilding,draftID:draft.draftID,assignments:draft.assignments,overflowIDs:draft.overflowIDs)
        }
    }

    @inline(never)
    private func layoutSourceMenu(_ day:String,group:UUID?=nil)->AnyView {
        var commands:[PaperMenuCommand]=[] 
        if let group,store.displayPage(day).items.filter({$0.directLayoutGroup==group}).count<12 {
            commands += [
                .init(id:"layout-add-group-photos",title:studioText("添加到当前排版","Add to this layout"),action:{directImportGroup=group;calendarSlotImportTarget=nil;beginPaperCapture(day,fromLibrary:true,intent:.originals,layoutDraftOnly:true)}),
                .init(id:"layout-add-group-stickers",title:studioText("添加贴纸到当前组","Add stickers to this layout"),action:{directImportGroup=group;calendarSlotImportTarget=nil;layoutAfterPicker=true;librarySelection.removeAll();selectingLibrary=true;palette=true})
            ]
        }
        commands += [
             .init(id:"layout-source-photos",title:group == nil ? MomentL10n.text("Photo library"):studioText("新建排版","New layout"),action:{directImportGroup=nil;calendarSlotImportTarget=nil;beginPaperCapture(day,fromLibrary:true,intent:.originals,layoutDraftOnly:true)}),
            .init(id:"layout-source-stickers",title:group == nil ? MomentL10n.text("Choose from stickers"):studioText("新建排版（贴纸）","New layout (stickers)"),action:{directImportGroup=nil;calendarSlotImportTarget=nil;layoutAfterPicker=true;librarySelection.removeAll();selectingLibrary=true;palette=true})
        ]
        return AnyView(PaperCommandMenu(commands:commands,trigger:Label(group == nil ? MomentL10n.text("Choose media"):studioText("添加素材","Add media"),systemImage:"photo.on.rectangle").font(.caption).frame(minHeight:44))
            .accessibilityIdentifier("layout-choose-media"))
    }

    private func updateStagedLayout(_ staged:PersonalStore.StagedLayoutMedia,day:String) throws {
        defer {calendarSlotImportTarget=nil}
        if let draft=calendarDraft,draft.day==day {
            let oldIDs=Set(draft.source.items.map(\.id))
            let added=staged.source.items.filter{$0.hasMedia && !oldIDs.contains($0.id)}
            var assignments=calendarAssignments(draft)
            var vacant=draft.proposed.items.filter{$0.isEmptyPhotoFrame && $0.locked != true}.compactMap(\.calendarSlotDate)
            if let target=calendarSlotImportTarget {
                guard vacant.contains(target),added.count<=vacant.count else{throw PersonalStorageError.paperOverflow}
                vacant.removeAll{$0==target};vacant.insert(target,at:0)
            }
            for (slot,item) in zip(vacant,added) {assignments[slot]=item.id}
            let overflow=draft.overflowIDs.union(added.dropFirst(vacant.count).map(\.id)).subtracting(assignments.values)
            let proposed=try store.calendarProposal(draft.recipe,source:staged.source,autoFill:draft.autoFill,
                rebuilding:draft.rebuilding,draftID:draft.draftID,assignments:assignments,overflowIDs:overflow)
            calendarDraft=CalendarDraft(day:day,source:staged.source,recipe:draft.recipe,autoFill:draft.autoFill,
                proposed:proposed,rebuilding:draft.rebuilding,draftID:draft.draftID,assignments:assignments,overflowIDs:overflow)
        } else {layoutDraft=nil}
        stagedLayoutMedia=staged
        layoutFailure=nil
    }

    @discardableResult private func commitOrdinaryLayoutStage(_ staged:PersonalStore.StagedLayoutMedia,day:String,group:UUID?)->Bool {
        guard capture.route == .paper(day),editing,store.displayPage(day)==staged.baseline else{return false}
        do {
            let added=try store.commitStagedDirectBatch(staged,day:day,group:group)
            directImportGroup=nil;stagedLayoutMedia=nil;layoutDraft=nil
            layoutAfterPicker=false;librarySelection.removeAll();selectingLibrary=false;palette=false
            finishOrdinaryImport(added,day:day)
            return true
        } catch PersonalStorageError.paperOverflow where group != nil {
            show(studioText("当前组空间不足，重试将新建排版，素材不会丢失。","Not enough room in this layout. Retry to add a new layout."),retry:{
                _=commitOrdinaryLayoutStage(staged,day:day,group:nil)
            })
        } catch {
            show(error.localizedDescription,retry:{_=commitOrdinaryLayoutStage(staged,day:day,group:group)})
        }
        return false
    }

    @discardableResult private func acceptLayoutPhotos(_ entries:[PickedPaperBackground],day:String,cameraAspect:JournalCameraAspect?=nil)->Bool {
        guard capture.route == .paper(day),editing,!entries.isEmpty else{return false}
        // Preserve loaded bytes and the exact original destination on a
        // storage or staging failure, even after the picker has dismissed.
        let epoch=arrangementEpoch,baseline=store.displayPage(day)
        let priorStage=stagedLayoutMedia?.source,calendarID=calendarDraft?.draftID
        let calendarDay=calendarLayoutDay,target=calendarSlotImportTarget
        let forFill=studioFillDay==day,fillBaseline=studioFillBaseline,fillSlot=studioFillSlot
        let group=directImportGroup,inspector=editorSession.editorInspector
        do {
            if forFill {
                try acceptStudioPhotos(entries,day:day,cameraAspect:cameraAspect)
                return true
            }
            let staged=try store.stageLayoutPhotos(entries,day:day,appending:stagedLayoutMedia,cameraAspect:cameraAspect)
            if calendarDraft != nil || calendarLayoutDay==day {
                try updateStagedLayout(staged,day:day)
                selection=nil;editorSession.editorInspector = .studio
            } else {
                return commitOrdinaryLayoutStage(staged,day:day,group:directImportGroup)
            }
            return true
        } catch {
            show(error.localizedDescription,retry:{
                guard capture.route == .paper(day),editing,scenePhase == .active,
                      (!privacyEnabled || unlocked),arrangementEpoch==epoch,
                      store.displayPage(day)==baseline,stagedLayoutMedia?.source==priorStage,
                      calendarDraft?.draftID==calendarID,calendarLayoutDay==calendarDay,
                      editorSession.editorInspector==inspector else {
                    show(studioText("页面或导入目标已改变，请重新选择素材。","Page or import target changed. Select media again."))
                    return
                }
                if forFill {studioFillDay=day;studioFillBaseline=fillBaseline;studioFillSlot=fillSlot}
                calendarSlotImportTarget=target;directImportGroup=group
                _=acceptLayoutPhotos(entries,day:day,cameraAspect:cameraAspect)
            })
            return false
        }
    }

    private func presentOrderedImport(day:String,epoch:UUID?,baseline:PersonalPage,forFill:Bool,target:String?,
                                      loaded:[PickedPaperBackground],missingCount:Int,retry:@escaping ()->Void) {
        let expectedStage=stagedLayoutMedia?.source
        let expectedCalendar=calendarDraft?.draftID,expectedStudioSlot=studioFillSlot
        // Keep successful bytes in the pending transaction. Retrying fills
        // the original selection indices; never append a successful suffix
        // ahead of a failed earlier item.
        let restore:()->Bool = {
            guard arrangementEpoch==epoch,paperImportContextIsCurrent(day),
                  !loadingPhoto,livePhotoImportTask==nil,store.displayPage(day)==baseline,
                  stagedLayoutMedia?.source==expectedStage,calendarDraft?.draftID==expectedCalendar else{return false}
            if forFill {
                guard editorSession.editorInspector == .studio else{return false}
                studioFillDay=day;studioFillBaseline=baseline;studioFillSlot=expectedStudioSlot
            } else {guard editorSession.editorInspector == .pageLayout else{return false}}
            layoutExternalImportDay=day;layoutImportEpoch=epoch;calendarSlotImportTarget=target
            return true
        }
        let useLoaded:(()->Void)? = loaded.isEmpty ? nil:{
            guard restore() else{return}
            defer {layoutExternalImportDay=nil;layoutImportEpoch=nil}
            _=acceptLayoutPhotos(loaded,day:day)
        }
        pendingOrderedImport=PendingOrderedImport(retry:{if restore(){retry()}},useLoaded:useLoaded,
            loaded:loaded.count,total:loaded.count+missingCount)
        orderedImportChoice=true
    }

    private func readLayoutPhotos(_ items:[PhotosPickerItem],day:String,positions:[Int]?=nil,
                                  prior:PersonalStore.OrderedLayoutImport = .init()) {
        let epoch=layoutImportEpoch
        guard arrangementImportIsCurrent(epoch,day:day) else{return}
        let forFill=studioFillDay==day
        let baseline=store.displayPage(day),target=calendarSlotImportTarget
        let indices=positions ?? Array(items.indices)
        guard indices.count==items.count else{return}
        loadingPhoto=true;importTotal=items.count+prior.entries.count;importDone=prior.entries.count
        photoReadTask=Task { @MainActor in
            defer {loadingPhoto=false;photoReadTask=nil;if layoutImportEpoch==epoch {layoutExternalImportDay=nil;layoutImportEpoch=nil}}
            var ordered=prior
            var failed:[PhotosPickerItem]=[]
            var failedPositions:[Int]=[]
            for (index,item) in zip(indices,items) {
                defer {importDone+=1}
                guard !Task.isCancelled,arrangementImportIsCurrent(epoch,day:day) else{return}
                if let data=try? await JournalImportDeadline.run({try await item.loadTransferable(type:Data.self)}),
                   data.count<=min(128_000_000-ordered.byteCount,40_000_000),PersonalStore.previewImage(data) != nil,
                   ordered.insert(.init(still:data,movie:nil),at:index) {continue}
                failed.append(item);failedPositions.append(index)
            }
            guard !Task.isCancelled,arrangementImportIsCurrent(epoch,day:day),store.displayPage(day)==baseline else{return}
            let loaded=ordered.ordered
            if failed.isEmpty {_=acceptLayoutPhotos(loaded,day:day)}
            else {
                let retained=ordered,missing=failed,missingPositions=failedPositions
                presentOrderedImport(day:day,epoch:epoch,baseline:baseline,forFill:forFill,target:target,
                    loaded:loaded,missingCount:missing.count,retry:{
                        readLayoutPhotos(missing,day:day,positions:missingPositions,prior:retained)
                    })
            }
        }
    }

    private func layoutBaseline(_ day:String)->PersonalPage {
        let actual=store.displayPage(day)
        if let staged=stagedLayoutMedia,staged.day==day,staged.baseline==actual {return staged.source}
        return actual
    }

    private func stageLayout(_ proposed:PersonalPage,options:JournalFixedLayout.Options,day:String) {
        let source=layoutDraft?.source ?? layoutBaseline(day)
        guard capture.route == .paper(day),layoutBaseline(day)==source else{return}
        layoutDraft=LayoutDraft(day:day,source:source,proposed:proposed,options:options)
        layoutFailure=nil
    }

    private func stageStudio(_ recipe:MomentTemplate,keeping:Set<UUID>?,day:String,package:StudioPackage?=nil,preserveGrid:Bool=false)->Int? {
        let source=store.displayPage(day)
        guard capture.route == .paper(day),editing,editorSession.editorInspector == .studio else{return nil}
        invalidateArrangementImports()
        let existing=Set((stagedLayoutMedia?.source ?? source).studioMediaCandidates.map(\.id))
        let keeping=keeping?.intersection(existing)
        do {
            if let draft=studioDraft,keeping==nil,package==nil,draft.day==day,draft.source==source,
               draft.recipe.periodDriven,draft.recipe != recipe,
               draft.recipe.settingPeriod(recipe.calendarDefinition?.date ?? recipe.first)==recipe {
                let next=try store.studioAdjustedProposal(recipe,source:draft.proposed)
                guard replaceStudioDraft(day,source:draft.proposed,proposed:next) else{return nil}
                return next.offPaperMedia.count
            }
            var retainedPackage=package
            if retainedPackage == nil,let draft=studioDraft,let prior=draft.package,
               draft.recipe.catalogID==recipe.catalogID,prior.template.background==recipe.background {
                var updated=prior;updated.template=recipe;retainedPackage=updated
            }
            let backgroundPreview:UIImage?
            if let retainedPackage {
                guard retainedPackage.template==recipe else {throw PersonalStorageError.invalid}
                backgroundPreview=try store.previewStudioPackage(retainedPackage)
            } else {backgroundPreview=nil}
            let proposed:PersonalPage
            if let staged=stagedLayoutMedia {proposed=try store.studioStagedProposal(recipe,staged:staged,keeping:keeping)}
            else {proposed=try store.studioProposal(recipe,source:source,keeping:keeping,preserveLamplightGrid:preserveGrid)}
            studioDraft=StudioDraft(day:day,source:source,proposed:proposed,recipe:recipe,keeping:keeping,package:retainedPackage,importedBackgroundPreview:backgroundPreview,preserveGrid:preserveGrid)
            layoutFailure=nil
            return proposed.offPaperMedia.count
        } catch {show(error.localizedDescription);return nil}
    }

    private func discardArrangementDraft() {
        invalidateArrangementImports()
        offPaperDrag=nil
        clearStudioFill()
        clearDirectGroupInteraction()
        arrangementGesture=nil;multiTransformPreview=nil;layoutExternalImportDay=nil;calendarSlotImportTarget=nil
        calendarSlotDragID=nil;calendarSlotDragOffset = .zero
        layoutDraft=nil;calendarDraft=nil;studioDraft=nil;stagedLayoutMedia=nil;calendarLayoutDay=nil;layoutFailure=nil
    }

    private func promptBeforeDraftExit(_ day:String,_ action:@escaping () -> Void)->Bool {
        guard layoutDraft?.day==day || calendarDraft?.day==day || studioDraft?.day==day || stagedLayoutMedia?.day==day else{return false}
        let changed=(studioDraft.map{$0.proposed != $0.source || $0.package != nil} ?? false) ||
            (layoutDraft.map{$0.proposed != $0.source} ?? false) ||
            (calendarDraft.map{$0.proposed != $0.source} ?? false) || stagedLayoutMedia != nil
        if !changed {discardArrangementDraft();return false}
        pendingDraftExit=action;confirmingDraftExit=true
        return true
    }

    // Group selection is an editor mode, not saved layout state. All
    // successful layout commits and explicit layout exits release it.
    private func leaveLayoutGroup() {
        clearDirectGroupInteraction()
        directLayoutGroupSelection=nil;directImportGroup=nil;templateGroupSelected=false
        paperMultiSelection=nil;paperMultiPrevious=nil;paperMultiOrder.removeAll()
        arrangementGesture=nil;multiTransformPreview=nil
        calendarSlotDragID=nil;calendarSlotDragOffset = .zero
        resetTransform();selection=nil
        if editorSession.editorInspector == .pageLayout {editorSession.editorInspector=nil}
    }

    @ViewBuilder private func layoutDraftActions(_ day:String)->some View {
        if layoutDraft?.day == day || calendarDraft?.day == day || stagedLayoutMedia?.day==day {
            HStack {
                Button(MomentL10n.text("Cancel preview"),role:.cancel) {
                    discardArrangementDraft()
                    leaveLayoutGroup()
                }.accessibilityIdentifier("layout-cancel-preview")
                Spacer()
                Button(MomentL10n.text("Apply layout")) {
                    _ = commitEditorProposal(day,applyArrangement:true)
                }.accessibilityIdentifier("layout-apply")
                    .disabled(layoutDraft==nil && calendarDraft==nil)
            }.font(.caption).frame(minHeight:44)
        }
    }

    private func refreshArrangementDraft(_ day:String)->Bool {
        guard capture.route == .paper(day),editing else{return false}
        do {
            let actual=store.displayPage(day)
            if let draft=studioDraft,draft.day==day,actual != draft.source {
                let rebased=try stagedLayoutMedia.map{try store.rebaseLayoutStage($0,day:day)}
                let candidates=Set((rebased?.source ?? actual).studioMediaCandidates.map(\.id))
                let keeping=draft.keeping?.intersection(candidates)
                let proposed:PersonalPage
                if let rebased {proposed=try store.studioStagedProposal(draft.recipe,staged:rebased,keeping:keeping)}
                else {proposed=try store.studioProposal(draft.recipe,source:actual,keeping:keeping,preserveLamplightGrid:draft.preserveGrid)}
                stagedLayoutMedia=rebased
                studioDraft=StudioDraft(day:day,source:actual,proposed:proposed,recipe:draft.recipe,keeping:keeping,
                    package:draft.package,importedBackgroundPreview:draft.importedBackgroundPreview,preserveGrid:draft.preserveGrid)
                layoutFailure=nil
                show(MomentL10n.text("Page changed. Start a new preview."))
                return true
            }
            let rebased:PersonalStore.StagedLayoutMedia?
            if let staged=stagedLayoutMedia {rebased=try store.rebaseLayoutStage(staged,day:day)}
            else {rebased=nil}
            let source=rebased?.source ?? actual
            if let draft=calendarDraft,draft.day==day,source != draft.source {
                guard let paper=source.fixedBounds,let slots=draft.recipe.slots(in:paper) else{throw PersonalStorageError.invalid}
                let keys=Set(slots.map(\.key))
                let ids=Set(source.retainedItems.filter{$0.hasMedia && $0.locked != true}.map(\.id))
                let assignments=draft.assignments.filter{keys.contains($0.key) && ids.contains($0.value)}
                let rebuilding=source.calendarSheet != nil
                let overflow=draft.overflowIDs.intersection(ids).subtracting(assignments.values)
                let proposed=try store.calendarProposal(draft.recipe,source:source,autoFill:draft.autoFill,
                    rebuilding:rebuilding,draftID:draft.draftID,assignments:assignments,overflowIDs:overflow)
                stagedLayoutMedia=rebased
                calendarDraft=CalendarDraft(day:day,source:source,recipe:draft.recipe,autoFill:draft.autoFill,
                    proposed:proposed,rebuilding:rebuilding,draftID:draft.draftID,assignments:assignments,overflowIDs:overflow)
                layoutFailure=nil
                show(MomentL10n.text("Page changed. Start a new preview."))
                return true
            }
            if let draft=layoutDraft,draft.day==day,source != draft.source {
                var options=draft.options
                let ids=Set(source.items.filter{$0.hasMedia && $0.locked != true}.map(\.id))
                if let selected=options.selected {
                    let surviving=selected.intersection(ids)
                    guard !surviving.isEmpty else{throw PersonalStorageError.invalid}
                    options.selected=surviving
                }
                options.selectedOrder=options.selectedOrder?.filter{ids.contains($0)}
                let proposed=try JournalFixedLayout.arrange(source,ratio:source.paperRatio ?? .portrait,options:options)
                stagedLayoutMedia=rebased
                layoutDraft=LayoutDraft(day:day,source:source,proposed:proposed,options:options)
                layoutFailure=nil
                show(MomentL10n.text("Page changed. Start a new preview."))
                return true
            }
        } catch {layoutFailure=error.localizedDescription;show(error.localizedDescription)}
        return false
    }

    @ViewBuilder private func layoutRecovery(_ day:String)->some View {
        if let failure=layoutFailure {
            Text(failure).font(.caption2).foregroundStyle(.secondary)
            HStack {
                Button("Retry"){if !refreshArrangementDraft(day) {_ = commitEditorProposal(day,applyArrangement:true)}}
                Button("Discard",role:.cancel){discardArrangementDraft()}
            }.font(.caption).frame(minHeight:44)
        }
    }

    private func closeEditorInspector(_ day: String) {
        if editorSession.editorInspector == .pageLayout || editorSession.editorInspector == .studio {
            guard flushDirectParameter(day),pendingDirectSave==nil else{return}
            discardArrangementDraft()
            // Template and layout exits share the independent-edit contract.
            // A former template group must not regain selection on close.
            leaveLayoutGroup()
            editorSession.editorInspector=nil
            return
        }
        // A text checkmark means keep edits. A failed save must remain
        // recoverable in the inspector; only explicit Discard can abandon it.
        if editorSession.inspectorFailed {
            if let proposal=editorSession.inspectorProposal,(textInspectorOpen && proposal.isText || editorSession.editorInspector == .stickerErase && proposal.supportsEraser || editorSession.editorInspector == .material || editorSession.editorInspector == .effect && proposal.isSticker) {
                guard commitEditorProposal(day) else{return}
            } else {
                editorSession.discardProposal()
                editorSession.editorInspector=nil
                return
            }
        }
        if commitEditorProposal(day) { editorSession.editorInspector = nil;calendarLayoutDay=nil;textEditCheckpoint=nil }
    }
    // Explicit discard is scoped to the selected text, never a page-wide undo.
    private func discardTextEdit(_ day:String) {
        guard let checkpoint=textEditCheckpoint,checkpoint.day==day,selection==checkpoint.id,
              capture.route == .paper(day),pendingDirectSave==nil,
              let current=store.displayPage(day).items.first(where:{$0.id==checkpoint.id}),current.locked != true else{return}
        do {
            try store.discardTextSession(checkpoint,expected:current)
            if !store.displayPage(day).items.contains(where:{$0.id==checkpoint.id}) {selection=nil}
            editorSession.discardProposal();editorSession.editorInspector=nil;textEditCheckpoint=nil
        } catch {show(error.localizedDescription)}
    }
    private func stageEditorStyle(_ value: PersonalLayer, day: String,expected:PersonalLayer?=nil) {
        let previous = store.displayPage(day).items.first(where: { $0.id == value.id })
            ?? (value.isPrimary ? editorSession.primaryStyleTemplate ?? blankPrimaryNote() : inlineText) ?? value
        guard capture.route == .paper(day),previous.id==value.id else{return}
        if let expected,expected != previous,expected != editorSession.inspectorProposal {return}
        if editorSession.inspectorProposal==nil {
            editorSession.inspectorBaseline=previous;editorSession.inspectorDay=day
        }
        guard editorSession.inspectorDay==day,editorSession.inspectorBaseline==previous else{
            editorSession.inspectorFailed=true;return
        }
        editorSession.inspectorProposal = value.isText ? previous.anchoredLayout(value) : value
        editorSession.inspectorFailed = false
    }

    private func discardEditorInspectorPreview(_ layer: PersonalLayer, day: String, section: EditorV3Section) {
        if layer.isText {
            // Cancel belongs to the same draft even after a failed write.
            // Guard the exact page, layer, and tool against delayed dismissal.
            guard capture.route == .paper(day), selection == layer.id, editorSession.editorInspector == section,
                  editorSession.inspectorDay == day, editorSession.inspectorProposal?.id == layer.id else { return }
        }
        editorSession.discardProposal()
    }

    private func canEditTextInspector(_ id:UUID,day:String,section:EditorV3Section)->Bool {
        scenePhase == .active && editing && capture.route == .paper(day) && selection==id && editorSession.editorInspector==section &&
        inlineText==nil && pendingDirectSave==nil && !editorSession.inspectorFailed
    }
    @discardableResult
    private func commitEditorProposal(_ day: String,applyArrangement:Bool=false) -> Bool {
        flushMediaGesture()
        guard flushDirectParameter(day),pendingDirectSave==nil else{return false}
        // Generic selection, gestures and immediate inspectors must never apply a draft.
        guard applyArrangement || (studioDraft == nil && calendarDraft == nil && layoutDraft == nil && stagedLayoutMedia == nil) else{return false}
        if stagedLayoutMedia != nil && calendarDraft == nil && layoutDraft == nil && studioDraft == nil {return false}
        if let draft=studioDraft {
            guard draft.day==day,store.displayPage(day)==draft.source else {
                if !refreshArrangementDraft(day) {layoutFailure=MomentL10n.text("Page changed. Start a new preview.")}
                return false
            }
            do {
                if draft.proposed != draft.source || draft.package != nil {
                    // Encode before committing; update the saved-template preference only on success.
                    let importedRecipe=try draft.package.map {try JSONEncoder().encode($0.template)}
                    try store.applyStudio(draft.recipe,day:day,keeping:draft.keeping,expected:draft.source,importedPackage:draft.package,preserveLamplightGrid:stagedLayoutMedia == nil && draft.preserveGrid,staged:stagedLayoutMedia,preparedPreview:draft.proposed)
                    if let importedRecipe {UserDefaults.standard.set(importedRecipe,forKey:MomentTemplate.savedKey)}
                    if draft.proposed != draft.source {revealReplay=reduceMotion ? nil:UUID()}
                }
                invalidateArrangementImports();studioDraft=nil;stagedLayoutMedia=nil;clearStudioFill();layoutFailure=nil
                // A committed template is not an active transform group. Release
                // all previous group selection before the first independent tap.
                leaveLayoutGroup()
            } catch {layoutFailure=error.localizedDescription;show(error.localizedDescription);return false}
        }
        if let draft=calendarDraft {
            guard draft.day==day,layoutBaseline(day)==draft.source else {
                if !refreshArrangementDraft(day) {layoutFailure=MomentL10n.text("Page changed. Start a new preview.")}
                return false
            }
            do {
                try store.applyCalendarRecipe(draft.recipe,source:draft.source,day:day,autoFill:draft.autoFill,rebuilding:draft.rebuilding,draftID:draft.draftID,assignments:draft.assignments,overflowIDs:draft.overflowIDs,staged:stagedLayoutMedia)
                invalidateArrangementImports();stagedLayoutMedia=nil;calendarDraft=nil;calendarLayoutDay=nil;layoutFailure=nil
                leaveLayoutGroup();editorSession.editorInspector = .studio
            } catch {layoutFailure=error.localizedDescription;show(error.localizedDescription);return false}
        }
        if let draft=layoutDraft {
            guard draft.day==day,layoutBaseline(day)==draft.source else {
                if !refreshArrangementDraft(day) {layoutFailure=MomentL10n.text("Page changed. Start a new preview.")}
                return false
            }
            do {
                if draft.options.recipe != nil {try store.applyLayoutRecipe(draft.options,source:draft.source,day:day,staged:stagedLayoutMedia)}
                else if (draft.options.photoStyle?.shape ?? .natural) != .natural || !draft.options.individualPhotoShapes.isEmpty || !draft.options.releaseIndividualPhotoShapes.isEmpty {
                    try store.applyStyledAutoLayout(draft.options,source:draft.source,day:day)
                } else {try store.applyAutoLayout(draft.proposed,source:draft.source,day:day,markLayout:true)}
                invalidateArrangementImports();stagedLayoutMedia=nil;layoutDraft=nil;layoutFailure=nil
                leaveLayoutGroup()
            } catch {layoutFailure=error.localizedDescription;show(error.localizedDescription);return false}
        }
        if let draft=pageStyleDraft {
            if pageStyleSaveTask != nil || pageStyleFailure != nil {return false}
            else {
                if draft.hasChanges {
                    guard draft.art==nil else {applyPageStyle(day);return false}
                    do {try store.applyPageStyle(draft,day:day)}
                    catch {pageStyleFailure=error.localizedDescription;show(error.localizedDescription);return false}
                }
                cancelPageStyle()
            }
        }
        guard let next = editorSession.inspectorProposal else { return true }
        return commitEditorStyle(next, day: day)
    }
    @discardableResult
    private func commitEditorStyle(_ value: PersonalLayer, day: String,expected:PersonalLayer?=nil) -> Bool {
        let previous = store.displayPage(day).items.first(where: { $0.id == value.id })
        let baseline = previous ?? (value.isPrimary ? editorSession.primaryStyleTemplate ?? blankPrimaryNote() : inlineText)
        guard capture.route == .paper(day),baseline?.id==value.id else {show("The object is no longer available.");return false}
        if let expected,expected != baseline,expected != editorSession.inspectorProposal {
            show("The object changed. Reopen its tools.");return false
        }
        if let expected=editorSession.inspectorBaseline {
            guard editorSession.inspectorDay==day,baseline==expected else {
                editorSession.inspectorFailed=true;show("The object changed. Discard the old preview and try again.");return false
            }
        }
        let next = value.isText ? (baseline?.anchoredLayout(value) ?? value) : value
        if next.isPrimary && typing && previous == nil {
            editorSession.primaryStyleTemplate = next
            editorSession.discardProposal()
            return true
        }
        do {
            store.closeDraftGroup()
            if inlineText?.id == next.id {
                try store.editIndependentText(next, day: day, index: inlineIndex)
                inlineText = next
                inlineWasNew = false
            } else if previous != nil {
                try store.update(next,day:day,expected:previous)
            } else { throw PersonalStorageError.invalid }
            store.closeDraftGroup()
            editorSession.discardProposal()
            return true
        } catch {
            if editorSession.inspectorBaseline==nil {editorSession.inspectorBaseline=baseline;editorSession.inspectorDay=day}
            editorSession.inspectorProposal = next; editorSession.inspectorFailed = true
            show(error.localizedDescription)
            return false
        }
    }

    private func legacyPaperToolbar(_ day: String, page: PersonalPage) -> some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal) {
            HStack(spacing: 4) {
            if inlineText != nil {
                Button("Done editing text") { _ = finishInline(day) }
                    .font(.callout.weight(.semibold)).frame(minHeight: 44)
            } else if let layer = page.items.first(where: { $0.id == selection }) {
                if layer.isSticker {
                tool("slider.horizontal.3", "Sticker style") { stickerStyle = true }
                tool("rotate.right", "Rotate sticker") {
                    var revised = layer
                    revised.angle = (revised.angle + 15).truncatingRemainder(dividingBy: 360)
                    perform { try store.update(revised, day: day) }
                }
                tool("circle.dashed", layer.displayEdge == .white ? "Remove white edge" : "Add white edge") {
                    var revised = layer
                    revised.whiteEdge = layer.displayEdge != .white
                    revised.edge = revised.whiteEdge ? .white : .original
                    changeSticker(revised, previous: layer, day: day)
                }
                } else {
                    if layer.isText {
                        if layer.locked != true {tool("textformat", "Edit text") {
                            guard commitEditorProposal(day),finishInline(day) else{return}
                            textEditCheckpoint=store.textSessionCheckpoint(layer.id,day:day)
                            editorSession.editorInspector = .style;editorSession.inspectorReveal=UUID()
                        }}
                    } else {
                        tool("slider.horizontal.3", "Photo style") {objectStyleDetent = .large; objectStyle = true}
                    }
                    if layer.isPhoto {
                        tool("photo.on.rectangle", "Replace photo") {
                            beginPaperCapture(day,replacing:layer.id)
                        }
                    }
                }
                tool("trash", "Remove placement") {
                    let index = page.items.firstIndex(where: { $0.id == layer.id }) ?? 0
                    perform {
                        try store.remove(layer.id, day: day)
                        selection = nil
                        show(MomentL10n.text("Removed."), undo: {
                            try store.restoreRemovedLayer(layer, day: day, index: index)
                        })
                    }
                }
                Menu {
                    Button("Duplicate") {
                        perform {
                            let copy = try store.duplicateLayer(layer, day: day)
                            selection = copy.id
                            show(MomentL10n.text("Duplicated."), undo: { try store.remove(copy.id, day: day) })
                        }
                    }
                    Section("Arrange") {
                        let index = page.items.firstIndex(where: { $0.id == layer.id }) ?? 0
                        ForEach([("Bring forward", "chevron.up", 1),
                                 ("Send backward", "chevron.down", -1),
                                 ("Bring to front", "chevron.up.2", page.items.count),
                                 ("Send to back", "chevron.down.2", -page.items.count)], id: \.0) { action in
                            Button {
                                perform {
                                    try store.arrangeLayer(layer.id, day: day, offset: action.2)
                                    show(MomentL10n.text("Order updated."), undo: { try store.replaceItems(page.items, day: day) })
                                }
                            } label: { Label(MomentL10n.text(action.0), systemImage: action.1) }
                            .disabled(action.2 > 0 ? index == page.items.count - 1 : index == 0)
                        }
                    }
                    Button(MomentL10n.text(layer.locked == true ? "Unlock" : "Lock")) {
                        var revised = layer; revised.locked = !(layer.locked ?? false)
                        changeSticker(revised, previous: layer, day: day)
                    }
                    if layer.isSticker { Button("Use in calendar") { perform { try store.representative(day, id: layer.id) } } }
                    if let source = layer.isPhoto ? layer.sticker : layer.sourcePhoto {
                        Button("Open original photo") {
                            if let data = store.bytes(source) { openPhoto(data, day: day) }
                        }
                    }
                    Button("Copy to another page") { transferMoving = false; transferDate = .now; transferBookPage = nil; transferOpen = true }
                    Button("Move to another page") { transferMoving = true; transferDate = .now; transferBookPage = nil; transferOpen = true }
                } label: { MomentIcon("ellipsis", size: 20).frame(width: 44, height: 44) }
                .accessibilityLabel("More sticker actions")
            } else if capture.selectingPlacement {
                Button("Cancel placement") { capture.cancel() }.font(.callout)
                Button("Place in center") {
                    // Explicit center is a paper-coordinate command, not
                    // a hit test against the transient placement prompt.
                    capture.placeInCenter(preferVisibleGeometry:false) { held,destination,original in
                        saveDrop(held.image,original,held.stickerKey,destination,.center,selectAfter:true)
                    }
                }.font(.callout.weight(.semibold)).accessibilityIdentifier("place-sticker-center")
            } else {
                tool("text.cursor", "Write text") {
                    addTextOnPaper(day)
                }
                tool("camera", "Take photo") {
                    beginPaperCapture(day)
                }
                tool("photo", "Add photo") {
                    beginPaperCapture(day,fromLibrary:true)
                }
                tool("square.grid.2x2", "Choose from stickers") { typing = false; showsEditorSources=false; palette = true }
                tool("doc.plaintext", "Paper finish") {
                    paperPreview = store.displayPage(day).finish
                    paperChooser = true
                }
            }
            }.fixedSize(horizontal: true, vertical: false)
            }.scrollIndicators(.hidden).frame(height: 44)
            if inlineText == nil && !capture.selectingPlacement &&
                page.items.contains(where: { $0.id == selection }) {
                tool("checkmark", "Deselect") { selection = nil }
            }
            if !capture.selectingPlacement && inlineText == nil {
                if let source = capture.source {
                    Button { capture.reopenPhoto() } label: {
                        Image(uiImage: source.thumbnail).resizable().scaledToFill()
                            .frame(width: 33, height: 37).clipShape(.rect(cornerRadius: 3))
                            .padding(3).background(.white, in: RoundedRectangle(cornerRadius: 4))
                            .matchedGeometryEffect(id: source.id, in: photoMotion, isSource: capture.route != .photo)
                            .animation(JournalMotion.route(reduced: reduceMotion), value: capture.route)
                    }
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Reopen original photo")
                    .overlay {
                        if capture.returningToSource {
                            RoundedRectangle(cornerRadius: 5).strokeBorder(theme.ink, lineWidth: 1.5)
                                .allowsHitTesting(false)
                        }
                    }
                    .personalRegion(.sourceThumbnail)
                    .disabled(capture.held != nil)
                } else if let source = page.items.reversed().compactMap({ $0.isPhoto ? $0.sticker : $0.sourcePhoto }).first {
                    Button {
                        if let original = store.bytes(source) { openPhoto(original, day: day) }
                    } label: {
                        JournalThumbnail(store: store, key: source, tier: .small, showProgress: false) { image in
                            Image(uiImage: image).resizable().scaledToFill()
                        }.frame(width: 33, height: 37).clipShape(.rect(cornerRadius: 3))
                    }
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Reopen original photo")
                }
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(paperWorkspaceChrome)
        .overlay(alignment: .top) { Rectangle().fill(theme.ink.opacity(0.12)).frame(height: 0.5) }
        .padding(.bottom, 7)
    }

    private func tool(_ image: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { MomentIcon(image, size: 20).frame(width: 44, height: 44) }.accessibilityLabel(MomentL10n.text(label))
    }

    private var photo: some View {
        VStack(spacing: 8) {
            bar(MomentL10n.text("Photo"), backLabel: "Back to journal", backID: "photo-back", back: { capture.closePhoto() }) {
                Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
            }
            if let source = capture.source {
                GeometryReader { proxy in
                    let scale = min(proxy.size.width / source.thumbnail.size.width,
                                    proxy.size.height / source.thumbnail.size.height)
                    let width = source.thumbnail.size.width * scale
                    let height = source.thumbnail.size.height * scale
                    Image(uiImage: source.thumbnail).resizable().scaledToFit()
                        .frame(width: width, height: height)
                        .clipShape(.rect(cornerRadius: 7))
                        .personalRegion(.photo)
                        .matchedGeometryEffect(id: source.id, in: photoMotion, isSource: capture.route == .photo)
                        .animation(JournalMotion.route(reduced: reduceMotion), value: capture.route)
                        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                        .accessibilityLabel("Original photograph")
                        .accessibilityAction(named: Text("Choose a subject")) {
                            if capture.subjectOptions.isEmpty { capture.chooseSubject() }
                            else { subjectMenu = true }
                        }
                }
            }
            if let day = photoBrowseDay, let key = photoBrowseKey {
                let photos = store.displayPage(day).photos
                if photos.count > 1 && photos.contains(key) {
                    AnyView(photoSourceStrip(photos, selected: key))
                }
            }
            Text(MomentL10n.text(capture.matching ? "Finding subjects…" :
                 capture.recognitionFailed ? "Recognition failed. Try Add all again." :
                 capture.detectedSubjectCount == 0 ? "No subjects found." : "Hold & drag to place."))
                .font(.caption2).foregroundStyle(theme.ink.opacity(0.68))
                .frame(minHeight: 18)
                .accessibilityIdentifier("photo-subject-status")
            HStack(spacing: 8) {
                photoDockButton("Choose", icon: "viewfinder", label: "Choose subject", primary: false) {
                    if capture.subjectOptions.isEmpty { capture.chooseSubject() }
                    else { subjectMenu = true }
                }
                .disabled(capture.matching || capture.subjectOptions.isEmpty)
                .opacity(capture.matching || capture.subjectOptions.isEmpty ? 0.42 : 1)
                .accessibilityIdentifier("photo-choose-subject")
                photoDockButton(capture.detectedSubjectCount > 0 ? MomentL10n.format("Add all · %lld", Int64(capture.detectedSubjectCount)) : MomentL10n.text("Add all"),
                                icon: "square.stack", label: "Add all stickers", primary: true) {
                    guard let source = capture.source, let day = capture.origin else { return }
                    startBatch(day: day, sourceID: source.id, count: 1) { _ in source.data }
                }
                .disabled(capture.matching || (capture.detectedSubjectCount == 0 && !capture.recognitionFailed))
                .opacity(capture.matching || (capture.detectedSubjectCount == 0 && !capture.recognitionFailed) ? 0.42 : 1)
                .accessibilityIdentifier("photo-add-all")
                photoDockButton("Keep photo", icon: "photo", label: "Keep photo", primary: false) {
                    guard let source = capture.source, let day = capture.origin else { return }
                    perform {
                        let added = try store.keepPhotos([source.data], day: day)
                        capture.closePhoto()
                        if let item = added.last {
                            selection = item.id
                            revealPaperEnd = UUID()
                            show(MomentL10n.text("Original photo saved."))
                        } else { show(MomentL10n.text("Photo already in this journal.")) }
                    }
                }
                .accessibilityIdentifier("photo-keep")
            }
            .padding(8)
            .background(ivory.opacity(reduceTransparency ? 1 : 0.86), in: RoundedRectangle(cornerRadius: 19))
            .padding(.bottom, 9)
            .disabled(capture.held != nil || batchTask != nil)
        }
        .padding(.horizontal, 12)
        .background {
            ZStack {
                ivory.opacity(reduceTransparency ? 1 : 0.48)
                theme.tint.opacity(reduceTransparency ? 0.13 : 0.18)
            }.ignoresSafeArea()
        }
        .foregroundStyle(theme.ink)
        .tint(theme.ink)
        .allowsHitTesting(capture.held == nil && batchTask == nil)
    }

    private func photoDockButton(_ title: String, icon: String, label: String, primary: Bool,
                                 action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                MomentIcon(icon, size: 21)
                Text(MomentL10n.text(title)).font(.caption2.weight(primary ? .semibold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(primary ? ivory : theme.ink)
            .background(primary ? theme.ink : Color.clear, in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(MomentL10n.text(label))
    }

    private var batchImportProgress: some View {
        ZStack {
            ivory.opacity(paperLayoutImportToken == nil ? 0.6:0.14).ignoresSafeArea()
            VStack(spacing: 14) {
                Text(batchProgress).font(.callout.weight(.semibold))
                if paperLayoutImportToken != nil {Text("\(batchCompleted) / \(batchTotal)").font(.caption.monospacedDigit())}
                ProgressView(value: Double(batchCompleted), total: Double(max(1, batchTotal)))
                    .tint(theme.ink)
                Button("Cancel") { batchTask?.cancel() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("batch-cancel")
            }
            .padding(24).frame(maxWidth: 280)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        }
        .foregroundStyle(theme.ink)
        .accessibilityIdentifier("batch-progress")
    }

    private func startBatch(day: String, sourceID: UUID?, count: Int,
                            libraryTarget:LibraryImportTarget?=nil, dailyDraftID:UUID?=nil,
                            prepared:DailyPreparedPhoto?=nil,
                            metadata: ((Int) -> DailyPhotoMetadata?)? = nil,
                            load: @escaping (Int) async throws -> Data) {
        guard batchTask == nil, count > 0, capture.held == nil, !capture.isTracking,
              pendingDrop == nil, !savingDrop else { return }
        if let dailyDraftID {
            guard capture.route == .home, dailyDraft?.id == dailyDraftID else { return }
            store.endHistory()
        } else if libraryTarget != nil {
            guard capture.route == .home,tab == .library else { return }
            store.endHistory()
        } else if let sourceID {
            guard store.canOpen(day) else { return }
            guard capture.route == .photo, capture.origin == day, capture.source?.id == sourceID else { return }
        } else {
            guard store.canOpen(day),capture.route == .paper(day), commitEditorProposal(day), finishInline(day) else { return }
        }
        let paperRevision:UInt64? = dailyDraftID==nil && libraryTarget==nil ? store.manifestRevision:nil
        let batchEpoch=arrangementEpoch
        // Freeze real source geometry before the review replaces its preview.
        let recordedPhotoIndex=dailyPhotoIndex
        let recordedPhotoFrame=dailySourceFrames[recordedPhotoIndex]
        batchImportMessage = nil
        batchCompleted = 0
        batchTotal = count
        batchProgress = MomentL10n.text("Finding subjects…")
        batchSubjectDecision=nil;batchSubjectRetry=false
        let reviewTitle=dailyDraftID != nil ? studioText("记录","Record"):(libraryTarget != nil ? studioText("收藏","Collect"):studioText("确认使用","Use stickers"))
        withAnimation(JournalMotion.local(reduced:reduceMotion)) {
            batchSubjectReview=JournalLegacySubjectReview(title:reviewTitle,total:count)
        }
        batchTask = Task { @MainActor in
            let workspace = FileManager.default.temporaryDirectory.appendingPathComponent("MomentsBatch-" + UUID().uuidString, isDirectory: true)
            defer {
                try? FileManager.default.removeItem(at: workspace)
                batchSubjectReview=nil;batchSubjectDecision=nil;batchSubjectRetry=false
                batchTask = nil
            }
            do {
                try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
                var sources:[JournalBatchSource]=[]
                var recovery=DailyBatchRecovery()
                var pendingIndices=Array(0..<count)
                while true {
                batchSubjectReview?.ready=false
                for index in pendingIndices {
                    try Task.checkCancellation()
                    recovery.beginRetry(index)
                    batchProgress = MomentL10n.format("Photo %lld of %lld", Int64(index + 1), Int64(count))
                    do {
                        let extracted:JournalBatchSource?
                        if index==0,count==1,let prepared {
                            extracted=prepared.source
                        } else {
                            let data = try await load(index)
                            try Task.checkCancellation()
                            let directory=workspace.appendingPathComponent("photo-\(index)")
                            try? FileManager.default.removeItem(at:directory)
                            extracted=try await JournalSubjectLiftService.extractAll(data, into:directory,filterFragments:dailyDraftID != nil)
                        }
                        try Task.checkCancellation()
                        if var source = extracted {
                            source.metadata = metadata?(index)
                            source.photoIndex=index
                            sources.append(source)
                            let tiles=source.cutouts.enumerated().map {ordinal,url in
                                let preview=(try? Data(contentsOf:url,options:.mappedIfSafe)).flatMap{JournalImportPreview.thumbnail($0,maxPixel:256)}
                                return JournalSubjectReviewTile(id:JournalSubjectReviewID(source:index,ordinal:ordinal),preview:preview,motion:false,original:false)
                            }
                            batchSubjectReview?.tiles.append(contentsOf:tiles)
                            batchSubjectReview?.tiles.sort{$0.id<$1.id}
                            batchSubjectReview?.selection.replace(source:index,count:tiles.count)
                        } else {recovery.foundNoSubject(index)}
                    } catch is CancellationError {throw CancellationError()}
                    catch {
                        recovery.didFail(index)
                    }
                    let done=min(count,(batchSubjectReview?.completed ?? 0)+1)
                    batchCompleted=done
                    batchSubjectReview?.completed=done
                    batchSubjectReview?.unavailable=recovery.empty.count+recovery.failed.count
                }
                try Task.checkCancellation()
                if let dailyDraftID {
                    guard capture.route == .home, dailyDraft?.id == dailyDraftID else { return }
                } else if libraryTarget != nil {
                    guard capture.route == .home,tab == .library else { return }
                } else if let sourceID {
                    guard capture.route == .photo, capture.origin == day, capture.source?.id == sourceID else { return }
                } else { guard capture.route == .paper(day) else { return } }
                batchSubjectReview?.ready=true
                // Keep the original workspace alive until an explicit decision.
                // Cancellation/route changes release it through the task defer.
                while batchSubjectDecision==nil && !batchSubjectRetry {
                    try Task.checkCancellation()
                    try await Task.sleep(for:.milliseconds(40))
                }
                try Task.checkCancellation()
                if batchSubjectRetry && batchSubjectDecision==nil {
                    batchSubjectRetry=false
                    pendingIndices=recovery.retryIndices
                    batchSubjectReview?.completed=count-pendingIndices.count
                    continue
                }
                break
                }
                sources.sort{($0.photoIndex ?? 0)<($1.photoIndex ?? 0)}
                let detectedSources=sources,detectedSourceCount=sources.count
                let existing=dailyDraftID == nil ? Set<UUID>():Set(store.dailyRecords(day).map(\.id))
                var savedReceipt:PersonalStore.BatchReceipt?
                while savedReceipt==nil {
                    try Task.checkCancellation()
                    guard let chosen=batchSubjectDecision,!chosen.isEmpty,scenePhase == .active,
                          !privacyEnabled || unlocked else{return}
                    sources=detectedSources.compactMap {source in
                        guard let index=source.photoIndex else{return nil}
                        return source.selectingSubjects(Set(chosen.filter{$0.source==index}.map(\.ordinal)))
                    }
                    guard !sources.isEmpty else{return}
                    if let dailyDraftID {
                        guard capture.route == .home,dailyDraft?.id==dailyDraftID else{return}
                    } else if let libraryTarget {
                        guard capture.route == .home,tab == .library,validCollectionScope(collectionID)==libraryTarget.scope else{return}
                    } else if let sourceID {
                        guard capture.route == .photo,capture.origin==day,capture.source?.id==sourceID else{return}
                    } else {guard capture.route == .paper(day) else{return}}
                    if dailyDraftID==nil && libraryTarget==nil {
                        guard arrangementEpoch==batchEpoch,paperRevision==store.manifestRevision else{throw PersonalStorageError.unavailable}
                    }
                    batchSubjectReview?.ready=false;batchSubjectReview?.saving=true
                    batchSubjectReview?.saveMessage=nil
                    batchProgress = MomentL10n.text("Adding stickers…")
                    do {
                        if dailyDraftID != nil {
                            savedReceipt=try await store.collectExtractedBatch(sources,day:day,workspace:workspace,
                                collection:nil,recordDaily:true)
                        } else if let libraryTarget {
                            savedReceipt=try await store.collectExtractedBatch(sources,day:day,workspace:workspace,
                                collection:libraryTarget.collection,assignDefault:libraryTarget.assignDefault)
                        } else {
                            store.beginHistory()
                            savedReceipt=try await store.placeExtractedBatch(sources,day:day,workspace:workspace,expectedRevision:paperRevision)
                        }
                    } catch is CancellationError {throw CancellationError()}
                    catch {
                        guard !Task.isCancelled,scenePhase == .active else{throw error}
                        batchSubjectDecision=nil
                        batchSubjectReview?.saving=false;batchSubjectReview?.ready=true
                        batchSubjectReview?.saveMessage=studioText("保存失败，可再次确认重试。","Could not save. Confirm again to retry.")
                        while batchSubjectDecision==nil {
                            try Task.checkCancellation()
                            try await Task.sleep(for:.milliseconds(40))
                        }
                    }
                }
                guard let result=savedReceipt else{return}
                withAnimation(JournalMotion.local(reduced:reduceMotion)) {batchSubjectReview=nil}
                batchSubjectDecision=nil
                if let dailyDraftID {
                    let photoFrame=recordedPhotoFrame,index=recordedPhotoIndex
                    guard let completedDraft=dailyDraft,completedDraft.id==dailyDraftID else {return}
                    let unfinished=completedDraft.retryDraft(indices:recovery.retryIndices)
                    if !reduceMotion,scenePhase == .active,let photoFrame,photoFrame.width>0,photoFrame.height>0 {
                        clearDailyFlights()
                        dailyFlightDay=day
                        dailyFlights=makeDailyFlights(sources:sources,photoIndex:index,sourceFrame:photoFrame,
                            records:store.dailyRecords(day).filter{!existing.contains($0.id)})
                        dailyLandingIDs=Set(dailyFlights.map(\.id))
                        dailyLandingProgress=false
                    }
                    withAnimation(JournalMotion.route(reduced: reduceMotion)) {
                        let recent=store.dailyRibbonRecords(day)
                        if let first=recent.first(where:{!existing.contains($0.id)}) {
                            dailyRibbonAnchor=first.id;dailyRibbonTailDay=nil
                        } else if day != dailyDay {dailyRibbonAnchor=recent.first?.id;dailyRibbonTailDay=nil}
                        dailyDraft = nil; globalCaptureDay = nil; dailyDay = day
                        dailyExpanded = true; tab = .time; dailySelection.removeAll()
                        month = PersonalDay.date(day) ?? .now
                    }
                    if !dailyFlights.isEmpty {
                        let flightEpoch=dailyFlightEpoch
                        // Destination views report their real global geometry.
                        // A bounded wait is presentation-only after durable save.
                        for _ in 0..<20 {
                            let visible=DailyFlightGeometry.visibleTargets(ids:dailyFlights.map(\.id),frames:dailyTargetFrames,viewport:dailyViewport)
                            if visible.count==dailyFlights.count {break}
                            if Task.isCancelled || dailyFlightDay != day || dailyFlightEpoch != flightEpoch {break}
                            do {try await Task.sleep(for:.milliseconds(25))} catch {break}
                        }
                        if !Task.isCancelled,dailyFlightEpoch==flightEpoch,dailyFlightDay==day,dailyDay==day,dailyExpanded,scenePhase == .active {
                            let targets=DailyFlightGeometry.visibleTargets(ids:dailyFlights.map(\.id),frames:dailyTargetFrames,viewport:dailyViewport)
                            dailyFlightTargets=targets
                            // Missing/offscreen targets fade at their source;
                            // never teleport a cutout to a fabricated destination.
                            dailyLandingIDs=Set(targets.keys)
                            if !dailyFlights.isEmpty {
                                await Task.yield()
                                if dailyFlightEpoch==flightEpoch && !Task.isCancelled {
                                    dailyLandingProgress=true
                                    try? await Task.sleep(for:.milliseconds(580+max(0,dailyFlights.count-1)*45))
                                    if dailyFlightEpoch==flightEpoch,!Task.isCancelled {
                                        withAnimation(.easeOut(duration:0.14)) {dailyLandingHandoff=true}
                                        try? await Task.sleep(for:.milliseconds(150))
                                    }
                                }
                            }
                        }
                        if dailyFlightEpoch==flightEpoch {clearDailyFlights()}
                    }
                    batchImportMessage = nil
                    let skipped=recovery.empty.count
                    let failedPhotos=recovery.failed.count
                    let summary=MomentL10n.format("Saved %lld stickers · %lld new",Int64(result.processed),Int64(result.dailyAdded)) +
                        (skipped>0 ? " · "+MomentL10n.format("%lld without subjects",Int64(skipped)):"") +
                        (failedPhotos>0 ? " · "+MomentL10n.format("%lld photos could not be read",Int64(failedPhotos)):"")
                    if let unfinished {
                        show(summary,retry:{reopenDailyRetry(unfinished)})
                    } else {show(summary)}
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    return
                }
                if libraryTarget != nil {
                    let skipped=count-detectedSourceCount
                    show(MomentL10n.format("Saved %lld stickers · %lld new",Int64(result.processed),Int64(result.collected)) +
                         (skipped>0 ? " · " + MomentL10n.format("%lld without subjects",Int64(skipped)) : ""))
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    return
                }
                if sourceID != nil { capture.closePhoto() }
                batchSelection = nil
                batchImportMessage = nil
                editing = true
                finishOrdinaryImport(result.layers,day:day)
                Task { @MainActor in
                    await Task.yield()
                    guard capture.route == .paper(day) else { return }
                    editorSession.inspectorReveal = UUID()
                }
                let skipped = count - detectedSourceCount
                show(MomentL10n.format("Added %lld · %lld new", Int64(result.layers.count), Int64(result.collected)) + (skipped > 0 ? " · " + MomentL10n.format("%lld without subjects", Int64(skipped)) : ""))
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } catch is CancellationError {
                reportBatchMessage("Import cancelled.")
            } catch {
                if dailyDraftID==nil,libraryTarget==nil,sourceID==nil,batchSelection==nil,
                   capture.route == .paper(day),arrangementEpoch==batchEpoch,paperRevision==store.manifestRevision {
                    show(MomentL10n.text("Could not add stickers. Try again."),retry:{
                        guard capture.route == .paper(day),editing,arrangementEpoch==batchEpoch,
                              paperRevision==store.manifestRevision else{return}
                        startBatch(day:day,sourceID:nil,count:count,load:load)
                    })
                } else {reportBatchMessage("Could not add stickers. Try again.")}
            }
        }
    }

    private func clearDailyFlights() {
        dailyFlightEpoch=UUID()
        dailyFlights=[];dailyLandingIDs=[];dailyLandingProgress=false;dailyLandingHandoff=false
        dailyFlightTargets=[:];dailyFlightDay=nil
    }

    private func makeDailyFlights(sources:[JournalBatchSource],photoIndex:Int,sourceFrame:CGRect,
                                  records:[DailyStickerRecord])->[DailySubjectFlight] {
        guard let source=sources.first(where:{$0.photoIndex==photoIndex}),
              let original=try? Data(contentsOf:source.original,options:.mappedIfSafe) else {return []}
        let sourceKey=PersonalStore.digest(original)
        var flights:[DailySubjectFlight]=[],seen=Set<UUID>()
        for (url,bounds) in zip(source.cutouts,source.sourceBounds) {
            guard flights.count<12,DailyFlightGeometry.validSource(bounds,in:sourceFrame),
                  let bytes=try? Data(contentsOf:url,options:.mappedIfSafe),
                  let record=records.first(where:{$0.source==sourceKey && $0.asset==PersonalStore.digest(bytes)}),
                  seen.insert(record.id).inserted,
                  let image=PersonalStore.previewImage(bytes) else {continue}
            let rect=CGRect(x:sourceFrame.minX+bounds.minX*sourceFrame.width,
                y:sourceFrame.minY+bounds.minY*sourceFrame.height,
                width:bounds.width*sourceFrame.width,height:bounds.height*sourceFrame.height)
            flights.append(DailySubjectFlight(id:record.id,image:image,source:rect))
        }
        return flights
    }

    private func reportBatchMessage(_ message: String) {
        // A multi-photo chooser covers the root toast. Keep the error in
        // the actual visible dialog so retry/keep photos remain discoverable.
        if batchSelection != nil || dailyDraft != nil { batchImportMessage = MomentL10n.text(message) }
        else { show(MomentL10n.text(message)) }
    }

    private func photoSourceStrip(_ keys: [String], selected: String) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(keys, id: \.self) { key in
                        Button { switchPhotoSource(key) } label: {
                            JournalThumbnail(store: store, key: key, tier: .small, showProgress: false) { image in
                                Image(uiImage: image).resizable().scaledToFill()
                            }
                            .frame(width: 46, height: 46)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .padding(3)
                            .overlay {
                                if key == selected {
                                    RoundedRectangle(cornerRadius: 11).strokeBorder(theme.ink.opacity(0.85), lineWidth: 1.5)
                                }
                            }
                            .opacity(key == selected ? 1 : 0.75)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Photo \((keys.firstIndex(of: key) ?? 0) + 1) of \(keys.count)")
                        .accessibilityAddTraits(key == selected ? .isSelected : [])
                        .accessibilityIdentifier("photo-source-" + key)
                        .id(key)
                    }
                }.padding(.horizontal, 4)
            }
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo(selected, anchor: .center) }
            .onChange(of: selected) { _, key in proxy.scrollTo(key, anchor: .center) }
        }
        .frame(height: 54)
        .disabled(capture.held != nil || capture.isTracking || savingDrop || pendingDrop != nil)
    }

    private func switchPhotoSource(_ key: String) {
        guard capture.route == .photo, capture.held == nil, !capture.isTracking,
              !savingDrop, pendingDrop == nil, key != photoBrowseKey,
              let destination = capture.origin, let sourceDay = photoBrowseDay,
              store.displayPage(sourceDay).photos.contains(key) else { return }
        guard let data = store.bytes(key), data.count <= 40_000_000,
              let image = PersonalStore.previewImage(data) else {
            show(MomentL10n.text("Could not open this photo."))
            return
        }
        photoBrowseKey = key
        capture.openPhoto(data, thumbnail: image, day: destination)
    }

    private var subjects: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [.init(.adaptive(minimum: 100))], spacing: 14) {
                    ForEach(Array(capture.subjectOptions.enumerated()), id: \.offset) { _, option in
                        Button {
                            subjectMenu = false
                            capture.selectSubject(option.1)
                        } label: {
                            PersonalCutout(image: UIImage(cgImage: option.1))
                                .frame(width: 90, height: 100).padding(9)
                                .background(theme.tint.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
                        }
                        .accessibilityLabel("Subject \(option.0)")
                    }
                }
                .padding()
            }
            .navigationTitle("Choose a subject")
        }
        .presentationDetents([.medium, .large])
    }

    private func bar<Accessory: View>(_ text: String, backLabel: String = "Back",
                                     backID: String = "journal-back", emphasize: Bool = false, back: @escaping () -> Void,
                                     @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(spacing: 10) {
            tool("chevron.left", backLabel, action: back).accessibilityIdentifier(backID)
            Spacer(minLength: 0)
            Group {
                if notebookReaderEnvironment,let turn=readerTurn,capture.route == .paper(turn.source),backID=="journal-back" {
                    NotebookTurningTitle(motion:readerMotion,source:text,destination:store.pageLabel(turn.destination),turn:turn)
                } else {Text(text)}
            }.font(.callout.weight(.semibold)).lineLimit(1)
                .padding(.horizontal, emphasize ? 14 : 0)
                .padding(.vertical, emphasize ? 8 : 0)
                .background(emphasize ? browseTile : Color.clear, in: Capsule())
            Spacer(minLength: 0)
            accessory()
                .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 49)
    }

    private func changeLibraryColumns(_ count:Int,focus:String?,focalY:CGFloat?=nil,fraction:CGFloat?=nil) {
        let next = StickerCollectionDensity.clamp(count)
        guard next != StickerCollectionDensity.clamp(libraryColumns) || focalY != nil else { return }
        libraryColumns=next
        libraryFocus=focus.map{NotebookFocusRequest(key:$0,density:next,focalY:focalY,focalFraction:fraction)}
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private var libraryImportEnabled:Bool {
        !selectingLibrary && !libraryMorphing && !recentOnly && libraryQuery.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
        batchTask == nil && !savingDrop && pendingDrop == nil && capture.route == .home && detail == nil && !capture.isTracking
    }

    private func libraryImportTile(interactive:Bool=true)->some View {
        Button {
            guard libraryImportEnabled,!libraryTouches.blocked else { return }
            librarySearchFocused=false
            guard !camera,!gallery,!cameraPermissionInFlight,!loadingPhoto else { return }
            picker=[];pickerDay=nil;replacementID=nil;globalCaptureDay=nil
            guard newPageImport==nil,importedCollectionReceipt==nil else{return}
            let scope=validCollectionScope(collectionID)
            libraryImportTarget=nil
            beginCreation(.collection,day:PersonalDay.today,scope:scope)
        } label: {
            Color.clear.aspectRatio(1,contentMode:.fit).overlay {
                MomentIcon("plus",size:24).foregroundStyle(libraryInk.opacity(0.8))
                    .frame(width:46,height:46).background(libraryInk.opacity(0.10),in:Circle())
            }
        }.buttonStyle(.plain)
            .disabled(!interactive || !libraryImportEnabled)
            .accessibilityLabel("Import stickers from photos")
            .accessibilityIdentifier("library-import-photos")
    }

    private func libraryScopeKey(_ id:UUID?)->String {
        (id?.uuidString ?? "all")+"|"+libraryQuery+"|"+String(recentOnly)+"|"+String(libraryOldestFirst)
    }

    private func switchLibraryScope(_ id:UUID?) {
        guard id != collectionID,!selectingLibrary,!libraryMorphing,!capture.isTracking else{return}
        libraryScopeAnchors[libraryScopeKey(collectionID)]=libraryAnchor
        let token=UUID()
        libraryScopeTransitionToken=token
        libraryScopeSettling=true
        // A scope replacement is a data transaction, not a layout
        // animation of every outgoing/incoming grid cell. The selection
        // capsule owns its own animation; the swipe owns its presentation.
        withTransaction(Transaction(animation:nil)) {
            collectionID=id
            libraryAnchor=libraryScopeAnchors[libraryScopeKey(id)]
        }
        Task { @MainActor in
            if !reduceMotion {
                try? await Task.sleep(for:.milliseconds(Int(JournalContentTransition.settleDuration*1000)))
            }
            guard token==libraryScopeTransitionToken else{return}
            libraryScopeSettling=false
        }
    }

    private func shiftLibraryScope(_ direction:Int) {
        let scopes:[UUID?]=[nil,StickerLibraryScope.defaultID]+store.collections.map{Optional($0.id)}
        guard let i=scopes.firstIndex(of:validCollectionScope(collectionID)),scopes.indices.contains(i+direction) else{return}
        switchLibraryScope(scopes[i+direction])
    }

    private func libraryGrid(_ items:[PersonalSticker],pick:@escaping(PersonalSticker)->Void)->some View {
        let records=Dictionary(uniqueKeysWithValues:items.map{($0.id,$0)})
        let keys=[StickerLibraryScope.importKey]+items.map(\.id)
        let scope=libraryScopeKey(collectionID)
        return SharedStickerGrid(keys:keys,scope:scope,columns:$libraryColumns,anchor:$libraryAnchor,settling:$libraryMorphing,
            gate:libraryTouches,enabled:detail==nil && capture.route == .home && !libraryScopeSettling,
            bottomContentMargin:selectingLibrary ? 0:82,edgeFade:!reduceTransparency,uniformTiles:true,
            cancelSweep:{if let restored=librarySweep.cancel(){librarySelection=restored}},
             touchBegan:{libraryTouchScope=scope;libraryTouchSelectingSnapshot=selectingLibrary;libraryTouchSelectionSnapshot=librarySelection;libraryTouchOrderSnapshot=librarySelectionOrder},
             pinchBegan:{if libraryTouchScope==libraryScopeKey(collectionID) {selectingLibrary=libraryTouchSelectingSnapshot;librarySelection=libraryTouchSelectionSnapshot;librarySelectionOrder=libraryTouchOrderSnapshot}},
            tile:{key,columns in
                if key == StickerLibraryScope.importKey {libraryImportTile()}
                else if let item=records[key] {
                    stickerTile(item,columns:columns,inTray:false,pick:pick,
                        // Static thumbnail cells should not start a new
                        // animation when recycled or when a scope changes.
                        reveal:.immediate,revealOrder:0)
                        .background {if selectingLibrary {StickerSweepFrame(id:key)}}
                }
            },morphTile:{key,frame in
                if key == StickerLibraryScope.importKey {libraryImportTile(interactive:false)}
                else {
                    CollectionStickerArtwork(store:store,id:key,tier:.small)
                        .padding(5).frame(width:100,height:100)
                        .scaleEffect(max(0.01,frame.width/100))
                        .frame(width:frame.width,height:frame.height)
                        .overlay(alignment:.topTrailing){
                            if librarySelection.contains(key){MomentIcon("checkmark.circle.fill",size:19).padding(3)}
                        }
                }
            },sweep:{
                StickerSweepProbe(controller:librarySweep,selection:libraryOrderedBinding,
                    enabled:selectingLibrary && !libraryMorphing && capture.held==nil)
            })
            .accessibilityIdentifier("sticker-library-grid")
            .offset(x:reduceMotion ? 0:librarySwipeOffset)
            .simultaneousGesture(DragGesture(minimumDistance:24)
                .updating($librarySwipeOffset){value,state,tx in
                    guard !selectingLibrary,!libraryMorphing,!libraryScopeSettling,!libraryTouches.blocked,!capture.isTracking,
                          JournalContentTransition.isHorizontalIntent(value.translation,startX:value.startLocation.x) else{return}
                    tx.animation=nil;state=JournalContentTransition.dragOffset(value.translation,startX:value.startLocation.x)
                }.onEnded{value in
                    guard !selectingLibrary,!libraryMorphing,!libraryScopeSettling,!libraryTouches.blocked,!capture.isTracking else{return}
                    let direction=JournalContentTransition.direction(value.translation,startX:value.startLocation.x)
                    guard direction != 0 else{return}
                    shiftLibraryScope(direction)
                })
            .onPreferenceChange(StickerSweepFrames.self){frames in
                if let changed=librarySweep.updateFrames(frames){setLibrarySelection(changed,ordered:librarySweep.visitOrder)}
            }
    }

    private func stickerGrid(_ items: [PersonalSticker], columns: Int, inTray: Bool,target:Bool=false,
                             pick: @escaping (PersonalSticker) -> Void) -> some View {
        let sweep=inTray ? traySweep:librarySweep
        let trayVisible = palette && !traySystemStickers && !gallery && !camera
        let trayUnobstructed = trayVisible && newPageImport==nil && stickerTarget==nil
        let sweepEnabled = selectingLibrary && (inTray ? trayUnobstructed:!libraryMorphing) && capture.held == nil
        let ordered=Binding(get:{librarySelection},set:{setLibrarySelection($0,ordered:sweep.visitOrder)})
        return ScrollView {
            LazyVGrid(columns: StickerGridMetrics.columns(columns), spacing: StickerGridMetrics.rowGap) {
                if !inTray && !target {
                    libraryImportTile().id(StickerLibraryScope.importKey)
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(key:NotebookThumbnailFrames.self,
                                    value:[StickerLibraryScope.importKey:proxy.frame(in:.named("stickerLibraryViewport"))])
                            }
                        }
                }
                ForEach(Array(items.enumerated()),id:\.element.id) { index,item in
                    stickerTile(item,columns:columns,inTray:inTray,pick:pick,
                        reveal:target || inTray || selectingLibrary || libraryMorphing || libraryTouches.blocked ? .immediate:.reveal,
                        revealOrder:index<columns*3 ? index/columns:0)
                        .allowsHitTesting(!target)
                        .id(item.id)
                        .background {
                            if !target && selectingLibrary {
                                if inTray { StickerSweepNativeFrame(controller:sweep,id:item.id).allowsHitTesting(false) }
                                else { StickerSweepFrame(id:item.id) }
                            }
                        }
                        .background {
                            if !inTray && !target {
                                GeometryReader { proxy in
                                    Color.clear.preference(key: NotebookThumbnailFrames.self,
                                        value: [item.id: proxy.frame(in: .named("stickerLibraryViewport"))])
                                }
                            }
                        }
                }
            }.scrollTargetLayout().padding(.horizontal,StickerGridMetrics.inset).padding(.vertical,13)
                .background {
                    if target { CaptureScrollProbe(tracksLayout:true) { targetListScroll.connect($0) } }
                    else {
                        if !inTray { CaptureScrollProbe(tracksLayout:true) { libraryDensityScroll.connect($0) } }
                        StickerSweepProbe(controller:sweep,selection:ordered,
                            enabled:sweepEnabled,
                             usesNativeFrames:inTray)
                    }
                }
        }
        .coordinateSpace(name:StickerSweepFrame.space)
        .onPreferenceChange(StickerSweepFrames.self) { frames in
            if !target && !inTray,let changed=sweep.updateFrames(frames) { setLibrarySelection(changed,ordered:sweep.visitOrder) }
        }
        .overlay(alignment:.topLeading) {
            if inTray && ProcessInfo.processInfo.environment["MOMENTS_UI_TRAY_DIAGNOSTICS"]=="1" {
                StickerSweepDiagnosticView(log:sweep.diagnostics)
            }
        }
        .background {
            if inTray && !target {
                InteractionTouchProbe(gate:trayTouches,enabled:capture.held==nil,begin:{ _ in
                    if let restored=traySweep.cancel() { setLibrarySelection(restored) }
                })
            }
        }
    }

    private func setLibrarySelection(_ proposed:Set<String>,ordered:[String]=[]) {
        var next=proposed
        if case .paper = capture.route {
            let limit=explicitFillRemaining ?? (templateSelectionID == nil ? JournalFreeStickerImport.limit : Int.max)
            if next.count > limit {
                let retained=librarySelectionOrder.filter{next.contains($0)}
                let candidates=retained+ordered.filter{next.contains($0)}+next.sorted()
                var chosen=Set<String>()
                for key in candidates where chosen.count < limit {chosen.insert(key)}
                next=chosen
            }
        }
        var order=librarySelectionOrder.filter{next.contains($0)}
        for key in ordered where next.contains(key) && !order.contains(key) {order.append(key)}
        librarySelectionOrder=order
        librarySelection=next
    }

    private var libraryOrderedBinding:Binding<Set<String>> {
        Binding(get:{librarySelection},set:{setLibrarySelection($0,ordered:librarySweep.visitOrder)})
    }

    private func orderedLibraryKeys(_ items:[PersonalSticker])->[String] {
        let visible=Set(items.map(\.id))
        let order=librarySelectionOrder.filter{librarySelection.contains($0) && visible.contains($0)}
        return order+items.map(\.id).filter{librarySelection.contains($0) && !order.contains($0)}
    }

    private func stickerTile(_ item:PersonalSticker,columns:Int,inTray:Bool,
                             pick:@escaping(PersonalSticker)->Void,reveal:JournalRevealPhase = .immediate,revealOrder:Int=0) -> some View {
        let tier: JournalPreviewTier = columns <= 3 ? .medium : .small
        return Button {
            guard (inTray ? !trayTouches.blocked : (!libraryTouches.blocked && !libraryMorphing && detail==nil)),
                  !selectingLibrary || !(inTray ? traySweep:librarySweep).suppressTap else { return }
            if selectingLibrary {
                var next=librarySelection
                if next.contains(item.id) {next.remove(item.id)} else {next.insert(item.id)}
                setLibrarySelection(next,ordered:[item.id])
            } else { pick(item) }
        } label: {
            VStack(spacing: 6) {
                StickerGridArtwork(store:store,asset:item.id,tier:tier,selected:librarySelection.contains(item.id),reveal:reveal,revealOrder:revealOrder)
                    .journalScrollReveal(enabled:!reduceMotion && reveal == .reveal)
                if inTray {
                    Text(item.created.formatted(.dateTime.month(.abbreviated).day().locale(PersonalDay.displayLocale)))
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sticker from \(store.pageLabel(item.day))")
        .accessibilityIdentifier("material-\(item.id)")
        .accessibilityAddTraits(librarySelection.contains(item.id) ? .isSelected : [])
        .modifier(ConditionalRegion(region: inTray && !selectingLibrary ? .material(item.id) : nil))
        .highPriorityGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
            if !inTray && capture.route == .home && !libraryTouches.blocked && !libraryMorphing && detail == nil {
                selectingLibrary = true
                setLibrarySelection(librarySelection.union([item.id]),ordered:[item.id])
            }
        }, including: inTray || selectingLibrary ? .none : .all)
    }

    private func stickerDetail(_ sticker: PersonalSticker) -> some View {
        let current = store.dailySticker(sticker.id) ?? sticker
        let inCollection = store.notebook.stickers[sticker.id] != nil
        return StickerPreviewModal(
            image: store.image(current.displayAsset),
            original: sticker.sourcePhoto.flatMap { store.image($0) },
            loadStickerBytes: {store.bytes(store.dailySticker(sticker.id)?.displayAsset ?? current.displayAsset)},
            loadOriginalBytes: { sticker.sourcePhoto.flatMap { store.bytes($0) } },
            loadArtBytes: {store.bytes(current.originalAsset)},
            renderArt: {recipe,edge in
                try await store.renderStickerArt(origin:current.artInput(for:recipe),recipe:recipe,maxEdge:edge)
            },
            saveArt: { data, recipe in
                guard let sourceRecord=store.notebook.stickers[sticker.id],sourceRecord==current else {throw PersonalStorageError.invalid}
                let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                defer {try? FileManager.default.removeItem(at:url)}
                try data.write(to:url,options:.atomic)
                try Task.checkCancellation()
                try store.setCollectionArt([sourceRecord],recipe:recipe,rendered:[sourceRecord.artInput(for:recipe):url])
            },
            restoreArt:{
                guard let record=store.notebook.stickers[sticker.id] else {throw PersonalStorageError.invalid}
                try store.setCollectionArt([record],recipe:nil)
            },
            initialArt:current.currentRecipe,
            receivedAppearance:current.receivedAppearance,
            saveOutline:{try store.saveCollectionOutline(sticker.id,appearance:$0)},
            initialPreferences:current.sharePreferences ?? .init(),
            savePreferences:{try store.saveSharePreferences(sticker.id,preferences:$0)},
            sendWork: { appearance in
                detail=nil;closeLibraryMenu()
                workSend=WorkSendRequest(stickerIDs:[sticker.id],appearances:[sticker.id:appearance])
            },
            name: current.name,
            created: sticker.created,
            initialFraming: current.sourceFraming ?? .initial,
            ink: browseInk, paper: ivory, reduceTransparency: reduceTransparency,
            allowsArt:inCollection,
            saveFraming: { try store.saveStickerSourceFraming(sticker.id, framing: $0) },
            close: {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    detail = nil
                    closeLibraryMenu()
                }
            }
        ) {
            Menu {
                if let pending=current.deferredMotion {
                    Section(pending.failed ? studioText("动态贴纸未完成","Dynamic sticker unfinished"):studioText("正在生成动态贴纸","Creating dynamic sticker")) {
                        if pending.failed {
                            Button(studioText("重试","Retry")) {perform {try store.retryDeferredMotion(pending)}}
                        }
                        Button(studioText("保留静态贴纸","Keep still sticker")) {perform {try store.keepDeferredMotionStill(pending)}}
                    }
                }
                if inCollection {
                    Menu("Move to collection") {
                        Button("Unfiled") { perform { try store.assignCollection([sticker.id], to: nil) } }
                        ForEach(store.collections) { group in
                            Button(group.name) { perform { try store.assignCollection([sticker.id], to: group.id) } }
                        }
                    }
                } else {
                    Button(MomentL10n.text("Restore to collection")) {
                        perform {detail=try store.restoreDailySticker(sticker.id)}
                    }
                }
                Menu(MomentL10n.text("Background")) {
                    ForEach(StickerListBackdrop.allCases) {value in
                        Button(MomentL10n.text(value.rawValue)) {perform {try store.setCollectionBackdrop(sticker.id,backdrop:value)}}
                    }
                }
                Button(MomentL10n.text("Restore default")) {
                    perform {try store.resetCollectionListStyle(sticker.id)}
                    detail=nil
                }
                if inCollection {
                    Button("Rename") {
                        renameValue = store.notebook.stickers[sticker.id]?.name ?? ""
                        renameOpen = true
                    }
                    Button("Place in today") {
                        guard let image=store.collectionImage(sticker.id) else{return}
                        detail=nil;open(PersonalDay.today,edit:true)
                        saveDrop(image,nil,sticker.id,PersonalDay.today,freeStickerPoint(PersonalDay.today),selectAfter:true)
                    }
                    Button("Place in a journal") {
                        guard let image=store.collectionImage(sticker.id) else{return}
                        detail=nil;editing=true
                        capture.useSticker(image,key:sticker.id,day:nil)
                    }
                }
                Button(studioText("贴到手帐","Add to journal")) {
                    detail=nil
                    beginCreation(.reuse,day:PersonalDay.today,reuse:[sticker.id])
                }
                if current.dynamicSticker?.valid == true {
                    Button(studioText("分享动贴","Share moving sticker")) {
                        detail=nil
                        batchStickerShare=BatchStickerShareRequest(keys:[sticker.id])
                    }
                }
                if store.notebook.pages[sticker.day] != nil && store.canOpen(sticker.day) {
                    Button("View source journal") { detail = nil; open(sticker.day) }
                }
                if let key = sticker.sourcePhoto {
                    if current.sourceFraming != nil {
                        Button("Reset photo framing") {
                            perform { try store.saveStickerSourceFraming(sticker.id, framing: .initial) }
                        }
                    }
                    Button("Extract more stickers") {
                        if let data = store.bytes(key) { detail = nil; openPhoto(data, day: store.canOpen(sticker.day) ? sticker.day : PersonalDay.today) }
                    }
                }
                if !store.usageDays(sticker.id).isEmpty {
                    Menu("Used in \(store.usageDays(sticker.id).count) journals") {
                        ForEach(store.usageDays(sticker.id), id: \.self) { day in
                            Button(store.bookName(store.bookRef(day)) + " · " + store.pageLabel(day)) { detail = nil; open(day) }
                        }
                    }
                }
                if inCollection {
                    Button("Remove from collection", role: .destructive) {
                        confirmRemoveSticker = true
                    }
                }

            } label: {
                MomentIcon("ellipsis", size: 22)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Sticker actions")
            .accessibilityIdentifier("sticker-actions")
        }
        .alert("Sticker name", isPresented: $renameOpen) {
            TextField("Name", text: $renameValue)
            Button("Cancel", role: .cancel) {}
            Button("Save") { perform { try store.renameSticker(sticker.id, name: renameValue) } }
        }
        .confirmationDialog("Remove this sticker from the collection?", isPresented: $confirmRemoveSticker,
                            titleVisibility: .visible) {
            Button("Remove sticker", role: .destructive) {
                perform { try store.removeSticker(sticker.id); detail = nil }
            }
        } message: {
            Text("Existing journal placements will stay on their pages.")
        }
    }

    private var panelMotion: Animation? {
        JournalMotion.panel(reduced: reduceMotion)
    }

    private func closePalette() {
        offPaperDrag=nil;offPaperTrayBounds = .null
        clearStudioFill()
        layoutAfterPicker=false
        showsEditorSources=false;showsTrayStickers=false;traySystemStickers=false
        withAnimation(panelMotion) { palette = false }
    }

    // System artwork is only valid for ordinary page placement, never for
    // template slots, layout groups, the personal library or date recording.
    private var canBrowseSystemStickers:Bool {
        guard case .paper=capture.route else{return false}
        return editing && showsEditorSources && showsTrayStickers && templateSelectionID==nil && !layoutAfterPicker
    }

    private func insertSystemDecor(_ value:JournalDecoration,motion:JournalDecorationMotion?,day:String,keepOpen:Bool,fromTray:Bool)->Bool {
        guard editing,capture.route == .paper(day),(!fromTray || canBrowseSystemStickers),
              commitEditorProposal(day) else{return false}
        do {
            let retainTray=fromTray && !librarySelection.isEmpty
            let stay=keepOpen || retainTray
            let object=try store.addDecoration(value,day:day,motion:motion,stagger:stay)
            selection=object.id
            if fromTray {
                // Never implicitly apply or discard a pending personal selection.
                if !stay {closePalette()}
            } else {
                decorInsertedSelection=stay ? object.id:nil
                if !stay {editorSession.editorInspector=nil}
                if motion?.isSystemPreset != true && (!stay || store.displayPage(day).fixedBounds==nil) {revealPaperEnd=UUID()}
            }
            return true
        } catch {show(error.localizedDescription);return false}
    }

    private var stickerPalette: some View {
        NavigationStack {
            let system=canBrowseSystemStickers && traySystemStickers
            VStack(spacing:0) {
                if canBrowseSystemStickers {
                    Picker(studioText("贴纸来源","Sticker source"),selection:$traySystemStickers) {
                        Text(studioText("我的贴纸","My stickers")).tag(false)
                        Text(studioText("系统贴纸","System stickers")).tag(true)
                    }.pickerStyle(.segmented).padding(.horizontal,16).padding(.vertical,6)
                        .accessibilityIdentifier("tray-sticker-source")
                }
                ZStack(alignment:.top) {
                    // Keep the personal picker mounted so its search, scroll
                    // position and ordered multi-selection survive tab changes.
                    collection(inTray: true) { sticker in
                        guard case .paper(let day) = capture.route, let image = store.collectionImage(sticker.id) else { return }
                        palette = false
                        saveDrop(image, nil, sticker.id, day, freeStickerPoint(day), selectAfter: true)
                    }.opacity(system ? 0:1).allowsHitTesting(!system).accessibilityHidden(system)
                    if system,case .paper(let day)=capture.route {
                        ScrollView {
                            VectorKitLibrary(day:PageRef.isCustom(day) ? PersonalDay.today : day,ink:theme.ink,
                                addAnimated:{value,motion,keepOpen in
                                    insertSystemDecor(value,motion:motion,day:day,keepOpen:keepOpen,fromTray:true)
                                }) {value,keepOpen in
                                    insertSystemDecor(value,motion:nil,day:day,keepOpen:keepOpen,fromTray:true)
                                }.padding(.horizontal,12)
                        }.scrollIndicators(.hidden)
                    }
                }
            }
            .navigationTitle(MomentL10n.text("Select stickers"))
            .onAppear {selectingLibrary=true}
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if showsEditorSources && showsTrayStickers && templateSelectionID==nil && !layoutAfterPicker {
                            librarySelection.removeAll()
                            selectingLibrary=false;traySystemStickers=false
                            withAnimation(panelMotion) { showsTrayStickers=false }
                        } else { closePalette() }
                    }
                }
                if !system {
                    ToolbarItem(placement: .primaryAction) {
                        Button {beginTrayCapture(camera:false,intent:.extract)} label:{MomentIcon("plus",size:21)}
                            .accessibilityLabel("Create sticker")
                    }
                }
            }
        }
    }

    private func freeStickerPoint(_ day: String) -> LayerPoint {
        let page = store.displayPage(day)
        let near: LayerPoint
        if let paper = capture.frames[.paper(day)], let view = capture.frames[.viewport] {
            let visible = paper.intersection(view)
            if !visible.isNull && !visible.isEmpty {
                near = PaperBoardGeometry.logicalDrop(LayerPoint(x: (visible.midX-paper.minX)/paper.width,
                                                                  y: (visible.midY-paper.minY)/paper.height),
                                                     canvas: paper, basisFrame: capture.frames[.paperBasis(day)])
            } else { near = .center }
        } else { near = .center }
        return page.freePosition(for: PersonalLayer(sticker: "", at: .center), near: near)
    }

    private var paperChooserView: some View {
        NavigationStack {
            if case .paper(let day) = capture.route {
                VStack(spacing: 16) {
                    ForEach(PaperFinish.allCases, id: \.self) { finish in
                        Button {
                            paperPreview = finish
                        } label: {
                            HStack {
                                JournalPaperSample(day: day, page: store.displayPage(day), theme: theme,
                                                   finish: finish, store: store)
                                    .frame(width: 112, height: 76)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 10)
                                            .strokeBorder(browseInk.opacity(0.07), lineWidth: 0.5)
                                            .allowsHitTesting(false)
                                    }
                                Text(MomentL10n.text(finish.rawValue))
                                Spacer()
                                if (paperPreview ?? store.displayPage(day).finish) == finish { MomentIcon("checkmark", size: 18) }
                            }
                        }.buttonStyle(.plain)
                            .accessibilityIdentifier("paper-\(finish.rawValue)")
                            .accessibilityAddTraits((paperPreview ?? store.displayPage(day).finish) == finish ? .isSelected : [])
                    }
                    Spacer(minLength: 0)
                }.padding().navigationTitle("Paper")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { paperPreview = nil; paperChooser = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Apply") {
                                guard let finish = paperPreview else { return }
                                let previous = store.displayPage(day).finish
                                perform {
                                    if finish != previous { try store.paper(finish, day: day) }
                                    paperPreview = nil
                                    paperChooser = false
                                }
                            }
                        }
                    }
            }
        }.presentationDetents([.medium, .large])
    }

    private var transferView: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    DatePicker("Destination", selection: $transferDate, in: ...Date(), displayedComponents: .date)
                        .datePickerStyle(.graphical)
                    if !store.books.isEmpty {
                        Menu {
                            Button("Diary date") { transferBookPage = nil }
                            ForEach(store.books) { book in
                                Menu(book.name) {
                                    ForEach(store.pageKeys(.custom(book.id)), id: \.self) { key in
                                        Button(store.pageLabel(key)) { transferBookPage = key }
                                    }
                                }
                            }
                        } label: {
                            Label(transferBookPage.map { store.bookName(store.bookRef($0)) + " · " + store.pageLabel($0) } ?? "Diary date", systemImage: "book.closed")
                        }.frame(minHeight: 44)
                    }
                    let target = transferBookPage ?? PersonalDay.key(transferDate)
                    let page = store.displayPage(target)
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            browseDate(target)
                            Text(MomentL10n.text(page.hasContent ? "Existing journal" : "New journal"))
                                .font(.caption).foregroundStyle(.secondary)
                            if case .paper(let day) = capture.route, target == day {
                                Text("Choose another date").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if page.hasContent {
                            JournalCoverPreview(day: target, page: page, theme: theme, store: store)
                                .frame(width: 96, height: 116)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .shadow(color: .black.opacity(0.06), radius: 4, y: 2)
                        } else {
                            RoundedRectangle(cornerRadius: 10).fill(.white)
                                .frame(width: 96, height: 116)
                                .shadow(color: .black.opacity(0.06), radius: 4, y: 2)
                        }
                    }
                    .padding(12)
                    .background(browseTile, in: RoundedRectangle(cornerRadius: 17))
                    .accessibilityIdentifier("transfer-destination-preview")
                }.padding(18)
            }
                .background(ivory.ignoresSafeArea())
                .navigationTitle(transferMoving ? "Move item" : "Copy item")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { transferOpen = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Apply") {
                            guard case .paper(let day) = capture.route, let id = selection else { return }
                            let target = transferBookPage ?? PersonalDay.key(transferDate)
                            perform {
                                let moving = transferMoving
                                try store.transferLayer(id, from: day, to: target, moving: moving)
                                transferOpen = false
                                if moving { selection = nil }
                                // Both pages are covered by the same existing
                                // history snapshot, not two independent writes.
                                if store.historyActive && store.canUndoEdit {
                                    show(moving ? MomentL10n.format("Moved to %@.", store.pageLabel(target)) : MomentL10n.format("Copied to %@.", store.pageLabel(target)),
                                         undo: { try store.undoEdit() })
                                } else {
                                    show(moving ? MomentL10n.format("Moved to %@.", store.pageLabel(target)) : MomentL10n.format("Copied to %@.", store.pageLabel(target)))
                                }
                            }
                        }.disabled({ if case .paper(let day) = capture.route { return day == (transferBookPage ?? PersonalDay.key(transferDate)) }; return true }())
                    }
                }
        }.presentationDetents([.medium, .large])
    }

    private var stickerSettingsPreviewAssets: [String] {
        var seen = Set<String>()
        return (store.dailyRecords(dailyDay).map(\.asset) + store.notebook.stickers.keys.sorted())
            .filter { seen.insert($0).inserted }.prefix(3).map { $0 }
    }

    private func libraryAppearancePreview(_ appearance:HomeAppearance,palette:SpacePalette?=nil) -> some View {
        let columns=StickerCollectionDensity.clamp(libraryColumns)
        let keys=store.notebook.stickers.values.sorted{$0.created>$1.created}.prefix(columns*2).map(\.id)
        let tier:JournalPreviewTier=columns<=3 ? .medium:.small
        let ink=palette?.foreground(for:appearance) ?? appearance.ink
        return VStack(alignment:.leading,spacing:12) {
            Text(studioText("贴纸","Stickers")).font(MomentSpaceTypography.title).foregroundStyle(ink)
            LazyVGrid(columns:StickerGridMetrics.columns(columns),spacing:StickerGridMetrics.rowGap) {
                ForEach(keys,id:\.self){key in
                    StickerGridArtwork(store:store,asset:key,tier:tier,selected:false,reveal:.immediate,revealOrder:0)
                }
            }
        }.padding(16).frame(maxWidth:.infinity,alignment:.topLeading)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func spaceAppearancePreview(_ snapshot:SpaceThemeSnapshot,library:Bool)->AnyView {
        let appearance=library ? snapshot.library.appearance():snapshot.home.appearance()
        let palette=snapshot.palette
        return AnyView(VStack(spacing:6) {
            if library {libraryAppearancePreview(appearance,palette:palette)}
            else {
                HStack {
                    Text(String(format:"%02d",PersonalDay.calendar.component(.month,from:month))).font(.custom("CourierNewPSMT",size:30))
                    Spacer()
                    Text(month.formatted(.dateTime.year())).font(.caption)
                }.foregroundStyle(palette.foreground(for:appearance)).padding(.horizontal,14)
                calendarGrid(month,target:false,preview:appearance,previewPalette:palette).padding(.horizontal,8)
                HStack(spacing:10) {
                    ForEach(stickerSettingsPreviewAssets,id:\.self){key in
                        CollectionStickerArtwork(store:store,id:key,tier:.small,surfaceBackdrop:false)
                            .frame(width:54,height:54)
                    }
                }.frame(maxWidth:.infinity)
            }
            Spacer(minLength:0)
            HStack(spacing:22) {
                MomentIcon("calendar",size:20)
                MomentIcon("plus",size:23)
                MomentIcon("square.grid.2x2",size:20)
            }.foregroundStyle(palette.ink.color).padding(9)
                .background(palette.control.color.opacity(0.76),in:Capsule())
        }.padding(.vertical,10).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
            .background {HomeAppearanceSurface(appearance:appearance,store:store,play:false,library:library)}
            .allowsHitTesting(false).accessibilityHidden(true))
    }

    private var settingsView: AnyView {
        AnyView(NavigationStack {
            Form {
                Section(studioText("外观","Appearance")) {
                    NavigationLink {
                        SpaceThemeGallery(store:store,preview:spaceAppearancePreview)
                    } label:{SpaceThemeSummary(store:store)}
                    .accessibilityIdentifier("settings-themes")
                    NavigationLink {
                        SpaceThemeEditor(store:store,preview:spaceAppearancePreview)
                    } label:{Label(studioText("编辑主题","Customize theme"),systemImage:"slider.horizontal.3")}
                    .accessibilityIdentifier("settings-customize-theme")
                }
                AnyView(Section(studioText("偏好","Preferences")) {
                    NavigationLink {
                        StickerListSettings(store:store,previewAssets:stickerSettingsPreviewAssets)
                    } label:{Label(studioText("贴纸展示","Sticker display"),systemImage:"square.grid.2x2")}
                    .accessibilityIdentifier("settings-sticker-display")
                    NavigationLink {
                        DefaultPaperSettings(store:store,sampleDay:orderedDays.first)
                    } label:{Label(studioText("默认纸张","Default paper"),systemImage:"book")}
                    .accessibilityIdentifier("settings-default-paper")
                    Picker(studioText("手帐浏览","Notebook browsing"),selection:Binding(
                        get:{preferredNotebookPresentation},set:{updateNotebookPresentation($0,showSinglePage:false)})) {
                        Text(studioText("卡片翻页","Card paging")).tag(NotebookBrowsePresentation.cards)
                        Text(studioText("全屏翻页","Full-screen paging")).tag(NotebookBrowsePresentation.fullScreen)
                    }.accessibilityIdentifier("settings-notebook-presentation")
                    Toggle(studioText("空间动效","Spatial motion"),isOn:Binding(
                        get:{homeAppearance.motion},set:{value in perform {try store.setSpatialMotion(value)}}
                    )).accessibilityIdentifier("settings-spatial-motion")
                    TouchRecordingSetting(label: studioText("显示触控位置","Show touches"))
                })
                Section {
                    NavigationLink(MomentsReleaseNotesView.title) { MomentsReleaseNotesView() }
                        .accessibilityIdentifier("settings-release-notes")
                    Button("Receive work") {receiveAfterSettings=true;settings=false}
                        .accessibilityIdentifier("journal-receive-work")
                }
                Section("Language") {
                    Picker("Language", selection: $language) {
                        Text("English").tag("en")
                        Text("Chinese (preview)").tag("zh-Hans")
                        Text("System").tag("system")
                    }
                    .accessibilityIdentifier("app-language")
                }
                Section("Privacy") {
                    Toggle("Lock with device authentication", isOn: Binding(
                        get: { privacyEnabled }, set: { authenticate(enable: $0) }
                    )).disabled(authenticationBusy)
                    if let privacyMessage { Text(privacyMessage).font(.caption).foregroundStyle(.secondary) }
                }
                Section("Storage") {
                    Text("Media: \(ByteCountFormatter.string(fromByteCount: (try? store.mediaUsage()) ?? 0, countStyle: .file))")
                    Button("Clean unused media") { cleanupConfirm = true }
                        .confirmationDialog("Remove unreferenced media?", isPresented: $cleanupConfirm) {
                            Button("Clean", role: .destructive) {
                                do {
                                    let freed = try store.cleanUnusedMedia()
                                    storageMessage = MomentL10n.format("Freed %@.", ByteCountFormatter.string(fromByteCount: freed, countStyle: .file))
                                } catch { storageMessage = error.localizedDescription }
                            }
                        } message: { Text("Photos, stickers, saved journals and recently deleted pages remain intact.") }
                    if let storageMessage { Text(storageMessage).font(.caption).foregroundStyle(.secondary) }
                }
                Section("Recently deleted") {
                    let days = (store.notebook.deletedPages ?? [:]).keys.filter { key in
                        !store.archivedBooks.contains { store.bookRef(key) == .custom($0.id) }
                    }.sorted(by: >)
                    if days.isEmpty && store.archivedBooks.isEmpty { Text("No deleted journals").foregroundStyle(.secondary) }
                    ForEach(store.archivedBooks) { book in
                        Button("Restore " + book.name) { perform { try store.archiveBook(book.id, archived: false) } }
                    }
                    ForEach(days, id: \.self) { day in
                        HStack {
                            Button("Restore " + (PageRef.isCustom(day) ? store.bookName(store.bookRef(day)) + " · " : "") + store.pageLabel(day)) {
                                recoveryMessage = nil
                                if !PageRef.isCustom(day) && store.hasVisibleContent(day) {
                                    restoreDeletedDate = PersonalDay.date(day) ?? .now
                                    restoreDeletedDay = day
                                } else {
                                    do { try store.restorePage(day); recoveryMessage = MomentL10n.text("Journal restored.") }
                                    catch { recoveryMessage = error.localizedDescription }
                                }
                            }
                            Spacer()
                            Button(role: .destructive) { permanentlyDeleteDay = day } label: { MomentIcon("trash", size: 20) }
                                .buttonStyle(.borderless).accessibilityLabel("Permanently delete " + store.pageLabel(day))
                        }
                        if !PageRef.isCustom(day) && store.hasVisibleContent(day) {
                            Text("This date has a journal. Restore to another empty date to keep both.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if let recoveryMessage {
                        Text(recoveryMessage).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Notebook backup") {
                    Button("Export backup") { exportArchive() }
                    Text("Includes all notebooks, pages, drafts, original photos, stickers, collections and recently deleted content.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Import backup") { settings = false; importing = true }
                    DisclosureGroup("Other backup options") {
                        Button("Export legacy JSON") {
                            perform {
                                backupFile = NotebookFile(data: try store.backup())
                                settings = false
                                exporting = true
                            }
                        }
                        Text("For compatibility with older versions. Large notebooks should use Export backup.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: Binding(
                get: { restoreDeletedDay != nil },
                set: { if !$0 { restoreDeletedDay = nil } }
            )) {
                if let day = restoreDeletedDay {
                    recoveryDateSheet(day)
                }
            }
            .confirmationDialog("Permanently delete this journal?", isPresented: Binding(
                get: { permanentlyDeleteDay != nil }, set: { if !$0 { permanentlyDeleteDay = nil } }
            ), presenting: permanentlyDeleteDay) { day in
                Button("Delete permanently", role: .destructive) {
                    do {
                        try store.permanentlyDeletePage(day)
                        permanentlyDeleteDay = nil
                        recoveryMessage = MomentL10n.text("Journal permanently deleted.")
                    }
                    catch { recoveryMessage = error.localizedDescription }
                }
            } message: { _ in
                Text("This journal cannot be restored after permanent deletion. Other journals and collected stickers are not deleted.")
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { settings = false } }
            }
        })
    }

    private func recoveryDateSheet(_ day: String) -> some View {
        let target = PersonalDay.key(restoreDeletedDate)
        let occupied = store.hasVisibleContent(target)
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Restore the journal from " + PersonalDay.label(day) + " to an empty date. Both journals will be kept.")
                        .font(.callout).foregroundStyle(browseInk)
                    DatePicker("Restore to", selection: $restoreDeletedDate, in: ...Date(), displayedComponents: .date)
                        .datePickerStyle(.graphical)
                    Text(MomentL10n.text(occupied ? "This date already has a journal." : "This date is empty."))
                        .font(.caption).foregroundStyle(.secondary)
                    if let recoveryMessage {
                        Text(recoveryMessage).font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(20)
            }
            .background(ivory.ignoresSafeArea())
            .navigationTitle("Restore journal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { restoreDeletedDay = nil; recoveryMessage = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Restore") {
                        do {
                            try store.restorePage(day, to: target)
                            restoreDeletedDay = nil
                            recoveryMessage = MomentL10n.text("Journal restored to ") + PersonalDay.label(target) + "."
                        } catch { recoveryMessage = error.localizedDescription }
                    }
                    .disabled(occupied)
                }
            }
        }.presentationDetents([.large])
    }

    @ViewBuilder private var toast: some View {
        if let notice, capture.held == nil {
            HStack(spacing: 12) {
                Text(notice).font(.caption)
                if let retry {
                    Button("Retry") { self.retry = nil; retry() }.font(.caption.weight(.semibold))
                } else if let undoAction {
                    Button("Undo") {
                        do {
                            if store.historyActive && store.canUndoEdit { try store.undoEdit(); selection = nil }
                            else { try undoAction() }
                            show(MomentL10n.text("Undone."))
                        } catch {
                            show(MomentL10n.text("Could not undo. Try again."), undo: undoAction)
                        }
                    }
                    .font(.caption.weight(.semibold))
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .padding(.bottom, capture.route == .home ? 70 : 64)
            .allowsHitTesting(retry != nil || undoAction != nil)
        }
    }

    @ViewBuilder private var pendingPlacementNotice: some View {
        if savingDrop && savingFeedback {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Saving sticker…").font(.callout)
            }
            .padding(12)
            .background(.regularMaterial, in: Capsule())
            .padding(.bottom, 64)
            .accessibilityIdentifier("saving-placement")
        } else if let pendingDrop, !savingDrop {
            VStack(spacing: 9) {
                Text("Sticker not saved").font(.callout.weight(.semibold))
                Text("Retry to keep your placement, or discard this attempt.")
                    .font(.caption).multilineTextAlignment(.center)
                HStack(spacing: 20) {
                    Button("Discard", role: .destructive) {
                        do {
                            try store.discardPending()
                            self.pendingDrop = nil
                            pendingArt = nil
                            show(MomentL10n.text("Placement discarded."))
                        } catch { show(MomentL10n.text("Could not discard. Try again.")) }
                    }
                    Button("Retry", action: pendingDrop)
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(16)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 16)
            .padding(.bottom, 60)
            .accessibilityIdentifier("pending-placement")
        }
    }

    private func pageTitle(_ day: String) -> String {
        let line = store.displayPage(day).allText.split(separator: "\n").first.map(String.init) ?? ""
        return line.isEmpty ? store.pageLabel(day) : String(line.prefix(55))
    }

    private func openCover(_ day: String) {
        guard capture.route == .home, activeBook == store.bookRef(day), currentCover == day,
              canDismissNotebookBrowser, !notebookPagerMotion.sample.moving else {return}
        // Paging belongs to the notebook. The centered page has one tap target,
        // independent of the selected presentation or draft recovery.
        JournalTrace.event("NotebookEditRequested")
        openedCoverIndex=bookKeys.firstIndex(of:day)
        open(day,edit:true,rememberImmediately:false)
    }

    private func startCoverFlight(_ origin: CoverOrigin, opening: Bool, readerRect: CGRect? = nil, upwardReturn:Bool = false) {
        guard homeMotionEnabled, capture.held == nil, opening || readerRect != nil else { coverFlight = nil; return }
        var flight=preparedCoverFlight(origin,readerRect:readerRect ?? origin.rect,upwardReturn:upwardReturn)
        flight.awaitingPaperFrame=opening
        let id=flight.id
        coverMotion.reset()
        coverMotion.update(offset:opening ? 0:1,inertia:0)
        coverFlight=flight
        Task { @MainActor in
            await Task.yield()
            guard coverFlight?.id==id,!notebookReaderCollapsing else{return}
            if !opening {animateCoverFlight(id,to:0);return}
            startMeasuredOpeningIfReady()
            guard coverFlight?.awaitingPaperFrame==true else{return}
            // Geometry arrives via PersonalFrames. Only a missing destination
            // needs a timeout. Never delay an opening that has a real frame.
            try? await Task.sleep(for:.milliseconds(450))
            guard coverFlight?.id==id,coverFlight?.awaitingPaperFrame==true,
                  !notebookReaderCollapsing else{return}
            coverFlight=nil;coverMotion.reset()
        }
    }

    private func startMeasuredOpeningIfReady() {
        guard var flight=coverFlight,flight.awaitingPaperFrame,!notebookReaderCollapsing,
              capture.route == .paper(flight.origin.day),
              let frame=capture.frames[.paper(flight.origin.day)],
              frame.width>1,frame.height>1 else{return}
        flight.readerRect=frame
        flight.awaitingPaperFrame=false
        coverFlight=flight
        animateCoverFlight(flight.id,to:1)
    }

    private func animateCoverFlight(_ id:UUID,to progress:CGFloat) {
        guard coverFlight?.id==id else{return}
        let duration=0.12+0.18*Double(abs(progress-coverMotion.sample.offset))
        coverMotion.settle(to:progress,duration:duration,motionEnabled:false,traceName:"NotebookPaperFlight") {
            if coverFlight?.id==id {
                coverFlight=nil;notebookReaderCollapsing=false
                coverMotion.reset()
            }
        }
    }

    private func preparedCoverFlight(_ origin:CoverOrigin,readerRect:CGRect,upwardReturn:Bool)->CoverFlight {
        let keys=bookKeys
        var neighbors:[CoverFlightNeighbor]=[]
        if notebookBrowsePresentation == .cards,let index=keys.firstIndex(of:origin.day) {
            for i in max(0,index-2)..<min(keys.count,index+3) where i != index {
                let key=keys[i],page=store.displayPage(key),extent=page.compositionExtent()
                let size=NotebookBrowseGeometry.paperSize(in:origin.viewport.size,extent:CGSize(width:extent.width,height:extent.height))
                neighbors.append(CoverFlightNeighbor(key:key,distance:CGFloat(i-index),page:page,size:size))
            }
        }
        return CoverFlight(origin:origin,page:store.displayPage(origin.day),theme:theme,readerRect:readerRect,upwardReturn:upwardReturn,neighbors:neighbors)
    }

    @ViewBuilder private func notebookFlightNeighbors(_ flight:CoverFlight,progress:CGFloat)->some View {
        ForEach(flight.neighbors,id:\.key) { neighbor in
            let d=neighbor.distance
            NotebookNeighborZoom(distance:d,viewport:flight.origin.viewport,browseSize:neighbor.size,centerBrowseWidth:flight.origin.rect.width,
                                 readerRect:flight.readerRect,progress:progress) {
                NotebookFlightPaper(flightID:flight.id,day:neighbor.key,page:neighbor.page,theme:flight.theme,store:store,
                                    mediaEpoch:store.previewCacheEpoch,playMedia:abs(d)<1.5 && !reduceMotion,
                                    playEffects:abs(d)<2.25 && !reduceMotion).equatable()
                    .environment(\.notebookPlaybackScope,notebookPlaybackScope(neighbor.key))
                    .environment(\.notebookArrivalEligible,false)
            }
            .zIndex(-Double(abs(d)))
        }
    }

    private func notebookReaderOrigin(_ day:String)->CoverOrigin? {
        guard let frame=notebookReaderViewport, bookKeys.contains(day) else{return nil}
        let extent=store.displayPage(day).compositionExtent()
        let rect=NotebookBrowseGeometry.paperRect(in:frame,extent:CGSize(width:extent.width,height:extent.height),pageCount:bookKeys.count,presentation:notebookBrowsePresentation)
        return CoverOrigin(day:day,rect:rect,viewport:frame)
    }

    private func updateNotebookReaderCollapse(_ day:String,value:DragGesture.Value)->Bool {
        guard notebookReaderSession,homeMotionEnabled,bookDensity==1 else{return false}
        if !notebookReaderCollapsing {
            guard readerPageIntent==nil, -value.translation.height>abs(value.translation.width)*1.4 else{return false}
            if let flight=coverFlight,flight.origin.day==day {
                guard !flight.awaitingPaperFrame else{return false}
                // Retain actual destination and source; changing geometry
                // here would jump on the first touch after interruption.
                coverMotion.interrupt()
                coverDragBase=NotebookBrowseGeometry.regrabBase(presentation:coverMotion.sample.offset,translation:value.translation.height,travel:270)
            } else {
                guard let origin=notebookReaderOrigin(day),let rect=capture.frames[.paper(day)],rect.width>1,rect.height>1 else{return false}
                coverMotion.reset();coverMotion.update(offset:1,inertia:0)
                coverDragBase=1
                coverFlight=preparedCoverFlight(origin,readerRect:rect,upwardReturn:true)
            }
            readerPageIntent=false;notebookReaderCollapsing=true
        }
        coverMotion.update(offset:NotebookBrowseGeometry.returnProgress(base:coverDragBase,translation:value.translation.height),inertia:0)
        return true
    }

    private func cancelNotebookReaderCollapse() {
        notebookReaderCollapsing=false
        resetReaderTurn()
        if let flight=coverFlight {animateCoverFlight(flight.id,to:1)}
    }

    private func open(_ day: String, edit: Bool = true, rememberImmediately:Bool=true, fromImmersiveHome:Bool=false) {
        guard store.canOpen(day) else { show(MomentL10n.text("This page is unavailable.")); return }
        resetReaderTurn()
        let continuingNotebookReader = !edit && notebookReaderSession && activeBook == store.bookRef(day)
        // A read-to-read turn has no capture or editor transaction to end.
        // Switch the measured route once, without publishing an intermediate
        // home route. Draft recovery always follows the full path below.
        if continuingNotebookReader,case .paper = capture.route,!editing,capture.held==nil,
           capture.source==nil,capture.origin==nil,!capture.selectingPlacement,!returnToSearch,
           store.notebook.drafts[day]==nil {
            currentCover=day;coverOrigin=nil;paperViewDay=day
            paperZoom=1;boardReserve=nil
            capture.route = .paper(day)
            return
        }
        notebookReaderSession = continuingNotebookReader
        if !continuingNotebookReader { notebookReaderViewport = nil }
        libraryImportTarget=nil;globalCaptureDay = nil
        if capture.route == .home && tab == .time && activeBook == nil { calendarScrollMemory.remember() }
        if !fromImmersiveHome && !returnToSearch && (activeBook != nil || (PageRef.isCustom(day) && tab == .time)) {
            activeBook = store.bookRef(day); currentCover = day
            if rememberImmediately && !continuingNotebookReader {perform { try store.rememberPage(day) }}
        }
        coverOrigin = nil
        coverFlight = nil
        photoBrowseDay = nil; photoBrowseKey = nil
        store.endHistory()
        capture.reset()
        immersivePaperOrigin = fromImmersiveHome ? day : nil
        paperViewDay = day
        paperZoom = 1
        boardReserve = nil
        capture.route = .paper(day)
        editing = edit || store.notebook.drafts[day] != nil
        selection = nil
        if editing { store.beginHistory() }
    }

    private func rememberDraftReturn(_ key:String) {
        draftReturn=DraftReturn(key:key,tab:tab,book:activeBook,cover:currentCover,
            density:bookDensity,homeOrigin:homeNotebookOrigin,playback:notebookPlaybackContinuity,daily:dailyExpanded,dailyIDs:dailySelection)
    }

    private func restoreDraftReturn(_ origin:DraftReturn) {
        var book=origin.book
        if case .custom(let id)?=book,!store.books.contains(where:{$0.id==id}) {book=nil}
        let keys=book.map{store.pageKeys($0)} ?? []
        let saved=origin.cover.flatMap{keys.contains($0) ? $0:nil}
        let key=saved ?? book.flatMap{store.lastPage($0)} ?? keys.first
        tab=origin.tab;activeBook=book;currentCover=key;bookDensity=origin.density
        homeNotebookOrigin=book==nil ? nil:origin.homeOrigin
        notebookPlaybackContinuity=origin.playback
        notebookFrameCache.values=[:]
        if let key,let index=keys.firstIndex(of:key) {notebookPagerMotion.primeInitialPage(index:index)}
        bookFocusRequest=key.map{NotebookFocusRequest(key:$0,density:origin.density)}
        dailyExpanded=origin.daily;dailySelection=origin.dailyIDs
    }

    private func leavePaper(_ day: String) {
        guard capture.route == .paper(day) else{return}
        if notebookReaderSession && capture.held == nil {
            if editing { finishPaper(day) } else { leaveNotebookReader(day) }
            return
        }
        guard !promptBeforeDraftExit(day,{leavePaper(day)}) else{return}
        if editorSession.cropOriginal != nil && !commitEditorCrop(day) {return}
        guard commitEditorProposal(day), finishInline(day) else { return }
        returnToPaperOrigin(day)
    }

    // A drag can expose two pages. Only the committed route owns the bookmark.
    private func rememberActiveBookPage(_ day:String) {
        guard capture.route == .paper(day), currentCover == day, !returnToSearch,
              activeBook == store.bookRef(day) else {return}
        perform {try store.rememberPage(day)}
    }

    // A new page can be absent from the pager until its first successful save.
    // Seed the same position for the first frame and the subsequent focus request.
    private func restoreNotebookFocus(_ key:String?, keys:[String]) {
        currentCover = key
        if let key,let index=keys.firstIndex(of:key) { notebookPagerMotion.primeInitialPage(index:index) }
        bookFocusRequest = key.map { NotebookFocusRequest(key:$0,density:bookDensity) }
        notebookFrameCache.values = [:]
    }

    // Back and Done have resolved pending edits and draft prompts already.
    // Do not run them twice or persist navigation for a cancelled draft.
    @inline(never)
    private func returnToPaperOrigin(_ day:String) {
        guard capture.route == .paper(day) else{return}
        perform {
            try store.finish(day)
            let cancelled=store.isCreationDraft(day)
            store.cancelCreationDraft(day)
            if cancelled,let origin=draftReturn,origin.key==day {restoreDraftReturn(origin)}
            if draftReturn?.key==day {draftReturn=nil}
            if !cancelled,activeBook == store.bookRef(day) {
                let keys=bookKeys
                // Erasing the final object can remove a dated page while
                // the pager is unmounted. Return to its nearest neighbour.
                let key=keys.contains(day) ? day:keys.isEmpty ? nil:keys[min(openedCoverIndex ?? 0,keys.count-1)]
                restoreNotebookFocus(key,keys:keys)
                if let key {perform {try store.rememberPage(key)}}
            }
            stopPaperImports()
            store.endHistory()
            let origin = coverOrigin
            let readerRect = capture.frames[.paper(day)]
            coverOrigin = nil
            if let origin, origin.day == day, activeBook != nil, !reduceMotion, store.canOpen(day) {
                currentCover = day
                capture.reset()
                editing = false
                startCoverFlight(origin, opening: false,readerRect:readerRect)
            } else {
                coverFlight = nil
                withAnimation(JournalMotion.route(reduced: reduceMotion)) {
                    capture.reset()
                    editing = false
                }
            }
        }
    }

    private func leaveNotebookReader(_ day: String) {
        guard capture.route == .paper(day), activeBook != nil else { return }
        let interactiveFlight=notebookReaderCollapsing ? coverFlight:nil
        let origin=notebookReaderOrigin(day)
        let readerRect=capture.frames[.paper(day)]
        resetReaderTurn()
        let keys=bookKeys
        let valid = keys.contains(day) ? day : keys.first
        if let valid { perform { try store.rememberPage(valid) } }
        restoreNotebookFocus(valid,keys:keys)
        notebookReaderSession = false; notebookReaderViewport = nil; coverOrigin = nil
        notebookReaderCollapsing=false
        capture.reset()
        if let flight=interactiveFlight { animateCoverFlight(flight.id,to:0) }
        else if let origin { startCoverFlight(origin,opening:false,readerRect:readerRect,upwardReturn:true) }
    }

    private func beginNotebookReaderEdit(_ day: String) {
        guard notebookReaderSession, capture.route == .paper(day), !editing, !paperTouches.blocked,
              !paperPinching, capture.held == nil, !readerDragActive, !readerTurnSettling,
              displayedPaperZoom <= 1.001,!notebookReaderCollapsing else { return }
        if let flight=coverFlight {
            guard flight.origin.day==day,coverMotion.sample.offset>=0.55 else{return}
            // A visible pencil can take over the last part of an opening.
            // Cancel its completion before switching interaction ownership.
            coverMotion.reset();coverFlight=nil
        }
        JournalTrace.event("NotebookEditRequested")
        store.beginHistory()
        editing = true
    }

    private func stopPaperImports() {
        photoReadTask?.cancel();livePhotoImportTask?.cancel();batchTask?.cancel()
        livePhotoImportSession=nil
        invalidateArrangementImports()
    }

    @inline(never)
    private func finishPaper(_ day: String) {
        guard capture.route == .paper(day),editing,pendingDraftExit==nil else{return}
        guard !promptBeforeDraftExit(day,{finishPaper(day)}) else{return}
        if editorSession.cropOriginal != nil && !commitEditorCrop(day) {return}
        // Pending text/style edits must validate before allocating an empty
        // page or notebook. A successful edit may itself commit the seed.
        guard commitEditorProposal(day),finishInline(day),capture.route == .paper(day) else{return}
        if store.isCreationDraft(day) {
            do {try store.saveCreationDraft(day)}
            catch {show(error.localizedDescription,retry:{finishPaper(day)});return}
        }
        // Both dated and independent pages return to the originating pager.
        // A daily entry opened outside a notebook retains its own Done route.
        if activeBook == store.bookRef(day), !returnToSearch, !notebookReaderSession {
            returnToPaperOrigin(day)
            return
        }
        perform {
            try store.finish(day)
            // Done can keep the same paper route in reading mode. Cancel imports
            // before ending history so a late result cannot mutate the saved page.
            stopPaperImports()
            store.endHistory()
            withAnimation(JournalMotion.local(reduced: reduceMotion)) {
                editing = false
                selection = nil
                typing = false
                if !store.page(day).hasContent && !PageRef.isCustom(day) { capture.reset() }
            }
            // Done may beat the reader's delayed bookmark write.
            rememberActiveBookPage(day)
            // Successful ordinary editing is intentionally silent.
        }
    }

    /// Media creation starts with the same native photo picker. Intent owns
    /// destination; showing or cancelling a picker never writes a page.
    private func beginGlobalCapture() {beginCreation(.global,day:PersonalDay.today)}

    private func beginDailyCapture(_ day:String) {
        if day>PersonalDay.today {beginDailyStickerCapture(day)}
        else {beginCreation(.date,day:day)}
    }

    private func beginMonthCreation(_ date:Date) {
        let (period,records)=store.monthSources(JournalCreationMonth(date:date,calendar:PersonalDay.calendar))
        beginCreation(.monthExport,day:PersonalDay.today,dailyRecords:records,month:period)
    }

    private func beginDailyWork() {
        let records=store.dailyRecords(dailyDay).filter{dailySelection.isEmpty || dailySelection.contains($0.id)}
        guard !records.isEmpty,dailySelection.isEmpty || Set(records.map(\.id))==dailySelection else {
            show(PersonalStorageError.invalid.localizedDescription);return
        }
        beginCreation(.dailyWork,day:dailyDay,dailyRecords:records)
    }

    // Sheet identity remains reserved between setting its binding to nil
    // and consuming the result in onDismiss, including a cancelled sheet.
    @State private var closingCreation=false
    private var canBeginCreation:Bool {
        !closingCreation && newPageImport==nil && importedPageReceipt==nil &&
        importedCollectionReceipt==nil && importedDailyReceipt==nil && dailyJournalAfterCreation==nil
    }

    private func beginCreation(_ entry:JournalCreationEntry,day:String,preferred:NotebookRef?=nil,scope:UUID?=nil,reuse:[String]=[],
                               dailyRecords:[DailyStickerRecord]=[],month:JournalCreationMonth?=nil,initialPet:PetLifeTemplate?=nil) {
        guard capture.route == .home,canBeginCreation,
              !camera,!gallery,!cameraPermissionInFlight,!loadingPhoto,batchTask==nil,dailyDraft==nil,
              PersonalDay.date(day) != nil,day<=PersonalDay.today || entry == .dailyWork else{return}
        closeLibraryMenu();librarySearchFocused=false
        libraryImportTarget=nil;replacementID=nil;picker=[];pickerDay=nil;globalCaptureDay=nil
        batchImportMessage=nil
        newPageImport=JournalImportRequest(day:day,preferred:preferred,collectionScope:scope,creation:entry,reuseIDs:reuse,dailyRecords:dailyRecords,month:month,initialPet:initialPet,immersiveGlass:immersivePetDemo && activeBook == nil)
    }

    private func beginDailyStickerCapture(_ day:String) {
        guard capture.route == .home,activeBook==nil,canBeginCreation,
              !camera,!gallery,!cameraPermissionInFlight,!loadingPhoto,batchTask==nil,dailyDraft==nil,
              PersonalDay.date(day) != nil else{return}
        newPageImport=JournalImportRequest(day:day,preferred:nil,creation:.dailyRecord)
    }

    private func newPageImportView(_ request:JournalImportRequest)->some View {
        JournalNewPageImportFlow(store:store,request:request,commit:{ref,book,media in
            guard newPageImport?.id==request.id,capture.route == .home,
                  scenePhase == .active,(!privacyEnabled || unlocked),importedPageReceipt==nil else{
                throw PersonalStorageError.invalid
            }
            if request.recordsDaily {
                guard tab == .time,activeBook==nil,importedDailyReceipt==nil else{throw PersonalStorageError.invalid}
                importedDailyReceipt=DailyCaptureDraft(day:request.day,preparedData:media.map(\.still),preparedMetadata:media.map(\.importMetadata))
            } else if request.collectsStickers {
                guard tab == .library,validCollectionScope(collectionID)==request.collectionScope,
                      validCollectionScope(request.collectionScope)==request.collectionScope,
                      importedCollectionReceipt==nil else{throw PersonalStorageError.invalid}
                importedCollectionReceipt=ImportedCollectionReceipt(target:LibraryImportTarget(scope:request.collectionScope),data:media.map(\.still))
            } else {
                let result=try store.createImportedPage(media,in:ref,day:request.day,newBook:book)
                importedPageReceipt=JournalImportedPage(key:result.key,layers:result.layers)
            }
        },close:{
            guard newPageImport?.id==request.id else{return}
            // Consume the receipt exactly once, in the sheet's onDismiss.
            // Do not mount a paper and a notebook while the picker or camera
            // still owns the presentation and all of its preview resources.
            if let key=importedPageReceipt?.key,let book=activeBook,
               store.bookRef(key)==book,store.pageKeys(book).contains(key) {
                // Center the committed page under the dismissing sheet.
                enterBook(book,preferredPage:key)
            }
            closingCreation=true;newPageImport=nil
        },requiresNotebook:request.creation==nil && !request.collectsStickers && !request.recordsDaily,
           mixed:true,limit:(request.creation == .collection || request.creation == .dailyRecord || request.collectsStickers || request.recordsDaily) ? 30:12,
           photosOnly:request.collectsStickers || request.recordsDaily,
           onCreation:{submission in try commitCreation(submission,request:request)},
           onOpenDailyJournal:request.creation == .date ? {
               guard newPageImport?.id==request.id,capture.route == .home,scenePhase == .active,
                     !privacyEnabled || unlocked else{return}
               dailyJournalAfterCreation=request.day;closingCreation=true;newPageImport=nil
           }:nil).tint(spacePalette?.accent.color ?? theme.ink)
    }

    private func commitCreation(_ submission:JournalCreationSubmission,request:JournalImportRequest)throws->[String] {
        guard newPageImport?.id==request.id,capture.route == .home,scenePhase == .active,
              !privacyEnabled || unlocked,importedPageReceipt==nil else{throw PersonalStorageError.invalid}
        switch submission.purpose {
        case .daily:
            guard tab == .time,activeBook==nil else{throw PersonalStorageError.invalid}
            let added=try store.recordCreationStickers(submission.extracted,day:request.day,metadata:submission.dailyMetadata)
            // The active selection may have moved during permission or
            // camera presentation. Always reveal the actual committed day.
            if added>0 || dailyDay != request.day || dailyRibbonAnchor==nil {
                dailyRibbonAnchor=store.dailyRibbonRecords(request.day).first?.id
                dailyRibbonTailDay=nil
            }
            dailyDay=request.day
            if let date=PersonalDay.date(request.day),!displayedCalendarDay(request.day) {month=date}
            show(added>0 ? studioText("已记录","Recorded"):studioText("这些贴纸已记录在当日","These stickers are already recorded for this day."))
        case .collect,.readySticker:
            guard request.collectionScope==nil || validCollectionScope(request.collectionScope)==request.collectionScope else {
                throw PersonalStorageError.invalid
            }
            let target=LibraryImportTarget(scope:request.collectionScope)
            let ids=try store.collectCreationStickers(submission.extracted,scope:target.collection,day:request.day,assignDefault:target.assignDefault)
            if request.creation == .collection {
                show(studioText("已收藏 \(ids.count) 张贴纸","Collected \(ids.count) stickers"))
            }
            return ids
        case .free,.collage,.template,.extract:
            try store.validateCreationIntent(submission)
            let automatic=submission.purpose == .collage
            let hasContent = !submission.originals.isEmpty || !submission.stickers.isEmpty || !submission.extracted.isEmpty || !submission.dailyRecords.isEmpty || submission.month?.journalMarks.isEmpty == false
            guard (submission.page == nil) == (submission.baseline == nil) else{throw PersonalStorageError.invalid}
            if let key=submission.page,let baseline=submission.baseline {
                guard submission.newBook==nil,store.canOpen(key),store.bookRef(key)==submission.notebook,
                      store.displayPage(key)==baseline else{throw PersonalStorageError.invalid}
                let prepared=submission.originals.map{JournalLayoutPreparedMedia.photo($0)}+submission.extracted
                if hasContent {
                    let added=try store.appendCreationMedia(prepared,stickerIDs:submission.stickers,day:key,
                        expected:baseline,automatic:automatic,template:submission.template,collect:submission.alsoCollect,mediaOrder:submission.mediaOrder,layoutChoice:submission.layoutChoice,
                        dailyRecords:submission.dailyRecords,month:submission.month)
                    importedPageReceipt=JournalImportedPage(key:key,layers:added,previewedTrayCount:submission.previewedTrayCount)
                } else {
                    guard store.canOpen(key),store.displayPage(key)==baseline else{throw PersonalStorageError.invalid}
                    // Blank opens the original page. A template on existing
                    // content is an editor preview, never a silent manifest write.
                    importedPageReceipt=JournalImportedPage(key:key,layers:[],pendingTemplate:submission.template,expectedPage:baseline)
                }
            } else if hasContent {
                let result=try store.createImportedPage(submission.originals,in:submission.notebook,day:request.day,
                    newBook:submission.newBook,automatic:automatic,template:submission.template,
                    stickerIDs:submission.stickers,extracted:submission.extracted,collect:submission.alsoCollect,mediaOrder:submission.mediaOrder,layoutChoice:submission.layoutChoice,
                    dailyRecords:submission.dailyRecords,month:submission.month)
                importedPageReceipt=JournalImportedPage(key:result.key,layers:result.layers,previewedTrayCount:submission.previewedTrayCount)
            } else {
                let key=try store.beginCreationDraft(in:submission.notebook,day:request.day,
                    newBook:submission.newBook,template:submission.template)
                importedPageReceipt=JournalImportedPage(key:key,layers:[])
            }
        }
        return []
    }

    private func finishNewPageImport() {
        guard newPageImport==nil else{return}
        closingCreation=false
        if let day=dailyJournalAfterCreation {
            dailyJournalAfterCreation=nil
            guard capture.route == .home,store.canOpen(day) else{return}
            open(day);return
        }
        if let draft=importedDailyReceipt {
            importedDailyReceipt=nil
            guard capture.route == .home,tab == .time,activeBook==nil else{return}
            dailyPhotoIndex=0;dailySourceFrames=[:];globalCaptureDay=draft.day;dailyDraft=draft
            return
        }
        if let receipt=importedCollectionReceipt {
            importedCollectionReceipt=nil
            guard capture.route == .home,tab == .library,validCollectionScope(collectionID)==receipt.target.scope else{return}
            startBatch(day:PersonalDay.today,sourceID:nil,count:receipt.data.count,libraryTarget:receipt.target) {index in receipt.data[index]}
            return
        }
        openImportedPage()
    }

    @inline(never)
    private func openImportedPage() {
        guard let receipt=importedPageReceipt else{return}
        guard capture.route == .home,store.canOpen(receipt.key) else {
            // Do not strand the store's only draft if the route changed
            // while the sheet was dismissing. Never delete a committed page.
            if capture.route != .paper(receipt.key) {store.cancelCreationDraft(receipt.key)}
            importedPageReceipt=nil
            return
        }
        if store.isCreationDraft(receipt.key) {rememberDraftReturn(receipt.key)}
        dailyExpanded=false;dailySelection.removeAll()
        selectingLibrary=false;librarySelection.removeAll()
        let ref=store.bookRef(receipt.key)
        // A fresh draft has no persisted cover. Avoid priming the pager with
        // a previous page and publishing a second focus request on entry.
        enterBook(ref,preferredPage:receipt.key)
        open(receipt.key)
    }

    private func reopenDailyRetry(_ draft:DailyCaptureDraft) {
        guard capture.route == .home,activeBook==nil,batchTask==nil,dailyDraft==nil,!camera,!gallery else {
            show(MomentL10n.text("Return to the daily collection to retry."),retry:{reopenDailyRetry(draft)})
            return
        }
        dailyPhotoIndex=0;dailySourceFrames=[:]
        dailyDay=draft.day;globalCaptureDay=draft.day
        dailyDraft=draft;batchImportMessage=nil
        notice=nil;retry=nil
    }

    private func recordDailyDraft(_ draft: DailyCaptureDraft,prepared:DailyPreparedPhoto?=nil) {
        guard scenePhase == .active,dailyDraft?.id==draft.id else {return}
        startBatch(day: draft.day, sourceID: nil, count: draft.count, dailyDraftID: draft.id,prepared:prepared,
                   metadata: { draft.metadata(at: $0) }) { index in
            try await draft.data(at: index)
        }
    }

    /// Serialize full-screen camera dismissal before presenting PhotosPicker
    /// or the source preview. The same preview/drag/commit pipeline is used
    /// for global capture and editor-local camera actions.
    private func finishCameraPresentation() {
        let choice=cameraChoice,context=cameraContext
        cameraChoice=nil;cameraContext=nil
        guard let context,context==activeCameraContext,let choice else {
            globalCaptureDay=nil;libraryImportTarget=nil;replacementID=nil;layoutExternalImportDay=nil;layoutImportEpoch=nil;clearStudioFill();return
        }
        if let epoch=layoutImportEpoch,epoch != arrangementEpoch {layoutImportEpoch=nil;layoutExternalImportDay=nil;return}
        switch choice {
        case .gallery:
            // The same dismiss-then-picker sequence applies to all destinations.
            Task { @MainActor in
                await Task.yield()
                guard activeCameraContext==context,!camera,!gallery else {return}
                gallery=true
            }
        case .photo(let shot):
            if case .paper(let day,nil)=context,let epoch=layoutImportEpoch {
                defer {layoutImportEpoch=nil;layoutExternalImportDay=nil}
                guard arrangementImportIsCurrent(epoch,day:day) else{return}
                if let movie=shot.movie {
                    acceptLayoutPhotos([PickedPaperBackground(still:shot.still,movie:movie)],day:day,cameraAspect:shot.aspect)
                } else {
                    perform {
                        let still=try shot.aspect.staticData(shot.still)
                        acceptLayoutPhotos([PickedPaperBackground(still:still,movie:nil)],day:day)
                    }
                }
                return
            }
            if let movie=shot.movie {
                let picked=PickedPaperBackground(still:shot.still,movie:movie)
                switch context {
                case .paper(let day,let replacement):
                    guard capture.route == .paper(day) else{return}
                    perform {
                        if let replacement {
                            try store.replacePhoto(shot.still,objectID:replacement,day:day,movie:movie)
                            selection=replacement;replacementID=nil
                        } else {
                            let items=try store.keepLivePhotos([picked],day:day,cameraAspect:shot.aspect)
                            selection=items.first?.id
                        }
                    }
                case .daily(let day):
                    guard capture.route == .home,PersonalDay.date(day) != nil else{return}
                    dynamicStickerDay=day
                    dynamicStickerDestination = .daily(day)
                    dynamicStickerSources=[picked]
                    dailyDay=day;dailyExpanded=true;tab = .time
                    month=PersonalDay.date(day) ?? .now
                    globalCaptureDay=nil;pickerDay=nil
                    dynamicStickerOpen=true
                case .library(let scope):
                    guard capture.route == .home,tab == .library,
                          let target=libraryImportTarget,target.scope==scope else {
                        show("Collection changed. Capture the Live Photo again.");return
                    }
                    dynamicStickerDay=PersonalDay.today
                    dynamicStickerDestination = .library(collection:target.collection,assignDefault:target.assignDefault)
                    dynamicStickerSources=[picked]
                    libraryImportTarget=nil
                    dynamicStickerOpen=true
                }
                return
            }
            let data:Data
            do {data=try shot.aspect.staticData(shot.still)}
            catch {show("Could not prepare captured photo.");return}
            let metadata=DailyPhotoMetadata.camera(at:shot.capturedAt,zone:.current)
            switch context {
            case .daily(let day):
                dailyPhotoIndex=0;dailySourceFrames=[:]
                dailyDraft = DailyCaptureDraft(day: day, cameraData: data, capturedAt: metadata.capturedAt,cameraMetadata:metadata)
            case .paper(let day,let replacement):
                if let replacement {
                    perform {try store.replacePhoto(data,objectID:replacement,day:day);selection=replacement}
                    replacementID=nil
                } else {openPhoto(data,day:day)}
            case .library:
                guard let target=libraryImportTarget else {return}
                libraryImportTarget=nil
                startBatch(day:PersonalDay.today,sourceID:nil,count:1,libraryTarget:target) { _ in data }
            }
        }
    }

    /// All editor entry points freeze the same destination before requesting
    /// permission or opening the album. Replacements must never insert a layer.
    private func beginPaperCapture(_ day:String,replacing:UUID?=nil,fromLibrary:Bool=false,intent:EditorPhotoImportIntent = .choose,layoutDraftOnly:Bool=false) {
        guard capture.route == .paper(day),!camera,!gallery,!cameraPermissionInFlight,
              !loadingPhoto,batchTask==nil,editorSession.cropOriginal==nil,
              (layoutDraftOnly || commitEditorProposal(day)),finishInline(day) else {return}
        if let replacing, !store.displayPage(day).items.contains(where:{$0.id==replacing && ($0.isPhoto || ($0.isSticker && $0.studioSlotIndex != nil)) && $0.locked != true}) {return}
        if !layoutDraftOnly {clearStudioFill();directImportGroup=nil}
        layoutExternalImportDay=layoutDraftOnly ? day:nil
        layoutImportEpoch=layoutDraftOnly ? arrangementEpoch:nil
        libraryImportTarget=nil;globalCaptureDay=nil;picker=[]
        pickerDay=day;replacementID=replacing;typing=false
        editorPhotoImportIntent=replacing == nil ? intent:.choose
        // Fill/Replace is an album-first operation. The shared picker also
        // exposes its camera action; only explicit additive camera entries
        // may bypass the album.
        if fromLibrary || replacing != nil {
            cameraContext=nil;pickerDay=nil;replacementID=nil
            beginLivePhotoImport(replacing:replacing,layoutDraftOnly:layoutDraftOnly,mixed:true,
                                 photosOnly:replacing != nil,extract:intent == .extract && replacing==nil)
        } else {takePhoto()}
    }

    private func takePhoto() {
        guard !camera,!gallery,!cameraPermissionInFlight,let context=activeCameraContext else {return}
        cameraChoice=nil;cameraContext=context
        guard AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.back) != nil else {
            show(MomentL10n.text("Camera unavailable. Choose a photo from your library."))
            cameraContext=nil;gallery = true
            return
        }
        cameraPermissionInFlight=true
        Task { @MainActor in
            defer { cameraPermissionInFlight=false }
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            guard cameraContext==context,activeCameraContext==context else {cameraContext=nil;return}
            if allowed { camera = true }
            else { cameraContext=nil;show(MomentL10n.text("Camera access is off. Choose a photo instead.")); gallery = true }
        }
    }

    /// Both picker callbacks converge after the remote sheet is dismissed.
    /// Keep the capture-first daily route distinct from explicit paper import.
    private func consumePickerSelection() {
        guard !gallery,!picker.isEmpty,!loadingPhoto,batchTask==nil else{return}
        let items=picker;picker=[]
        if let target=libraryImportTarget {
            libraryImportTarget=nil
            guard capture.route == .home,tab == .library else {return}
            startBatch(day:PersonalDay.today,sourceID:nil,count:items.count,libraryTarget:target) { index in
                guard let data=try await JournalImportDeadline.run({try await items[index].loadTransferable(type:Data.self)}) else {throw PersonalStorageError.invalid}
                return data
            }
            return
        }
        guard let day=pickerDay else {return}
        if capture.route == .home,globalCaptureDay==day {
            guard store.canOpen(day) else {globalCaptureDay=nil;replacementID=nil;return}
            dailyPhotoIndex=0;dailySourceFrames=[:]
            dailyDraft=DailyCaptureDraft(day:day,items:items)
            return
        }
        guard capture.route == .paper(day) else {replacementID=nil;return}
        if let epoch=layoutImportEpoch {
            guard arrangementImportIsCurrent(epoch,day:day) else{layoutImportEpoch=nil;layoutExternalImportDay=nil;return}
            readLayoutPhotos(items,day:day);return
        }
        let intent=editorPhotoImportIntent;editorPhotoImportIntent = .choose
        if intent == .extract,replacementID == nil,items.count>1 {
            startBatch(day:day,sourceID:nil,count:items.count){index in
                guard let data=try await JournalImportDeadline.run({try await items[index].loadTransferable(type:Data.self)}) else{throw PersonalStorageError.invalid}
                return data
            }
        } else {importPhotos(items,day:day,keepRaw:intent != .extract && replacementID==nil)}
    }

    private func importPhotos(_ items:[PhotosPickerItem],day:String,keepRaw:Bool=false,
                              positions:[Int]?=nil,prior:PersonalStore.OrderedLayoutImport = .init(),
                              openSinglePhoto:Bool?=nil) {
        guard editing,!loadingPhoto,batchTask==nil,capture.route == .paper(day),livePhotoImportTask==nil else{return}
        if positions==nil && replacementID==nil && items.count>1 && !keepRaw {
            batchImportMessage=nil;batchSelection=JournalPhotoSelection(day:day,items:items);picker=[]
            return
        }
        let replacement=replacementID
        // The original intent survives a failed provider and ordered retry.
        // Retrying a single subject-picking photo must not auto-place it.
        let opensSinglePhoto=openSinglePhoto ?? (replacement==nil && items.count==1 && positions==nil && !keepRaw)
        let baseline=store.displayPage(day),epoch=arrangementEpoch
        let indices=positions ?? Array(items.indices)
        guard indices.count==items.count else{return}
        loadingPhoto=true;importTotal=items.count+prior.entries.count;importDone=prior.entries.count
        photoReadTask=Task { @MainActor in
            defer {loadingPhoto=false;picker=[];replacementID=nil;photoReadTask=nil}
            var ordered=prior
            var failed:[PhotosPickerItem]=[],failedPositions:[Int]=[]
            for (index,item) in zip(indices,items) {
                guard !Task.isCancelled,editing,capture.route == .paper(day),arrangementEpoch==epoch else{return}
                defer {importDone+=1}
                if let data=try? await JournalImportDeadline.run({try await item.loadTransferable(type:Data.self)}),
                   data.count<=min(128_000_000-ordered.byteCount,40_000_000),
                   PersonalStore.previewImage(data) != nil,ordered.insert(.init(still:data,movie:nil),at:index) {continue}
                failed.append(item);failedPositions.append(index)
            }
            guard !Task.isCancelled,paperImportContextIsCurrent(day),arrangementEpoch==epoch,store.displayPage(day)==baseline else{return}
            let retained=ordered,loaded=ordered.ordered
            @MainActor func commitLoaded() {
                guard paperImportContextIsCurrent(day),arrangementEpoch==epoch,store.displayPage(day)==baseline,
                      let first=loaded.first?.still else{return}
                do {
                    if let replacement {try store.replacePhoto(first,objectID:replacement,day:day)}
                    else if opensSinglePhoto {openPhoto(first,day:day)}
                    else {
                        let added=try store.keepMediaBatch(loaded,day:day,automatic:false,natural:true)
                        finishOrdinaryImport(added,day:day)
                        if added.count==1 {revealPaperEnd=UUID()}
                    }
                } catch {show(error.localizedDescription,retry:{commitLoaded()})}
            }
            if failed.isEmpty {commitLoaded();return}
            // Retain successful bytes at their original selection indices. Retry
            // only failed inputs; don't save a suffix that would reorder them.
            let missing=failed,missingPositions=failedPositions
            let retry:()->Void = {
                guard capture.route == .paper(day),editing,!loadingPhoto,livePhotoImportTask==nil,
                      arrangementEpoch==epoch,store.displayPage(day)==baseline else{return}
                replacementID=replacement
                importPhotos(missing,day:day,keepRaw:keepRaw,positions:missingPositions,prior:retained,openSinglePhoto:opensSinglePhoto)
            }
            let useLoaded:(()->Void)? = loaded.isEmpty ? nil:{commitLoaded()}
            pendingOrderedImport=PendingOrderedImport(retry:retry,useLoaded:useLoaded,loaded:loaded.count,total:loaded.count+missing.count)
            orderedImportChoice=true
        }
    }

    private func openPhoto(_ data: Data, day: String) {
        guard editorSession.cropOriginal == nil, commitEditorProposal(day), finishInline(day) else { return }
        let span = JournalTrace.begin("PhotoPreviewDecode")
        defer { JournalTrace.end(span) }
        guard data.count <= 40_000_000, let image = PersonalStore.previewImage(data) else {
            show(MomentL10n.text("Could not open this photo."))
            return
        }
        store.beginHistory()
        editing = true
        typing = false
        let key = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        photoBrowseDay = day
        photoBrowseKey = key
        capture.openPhoto(data, thumbnail: image, day: day)
    }

    private func recoverPendingDrop() {
        guard pendingDrop == nil, let pending = store.pendingPlacement else { return }
        open(pending.day, edit: true)
        pendingDrop = {
            do {
                let receipt = try store.commitPending(pending)
                completeDrop(receipt, select: true)
            } catch { UINotificationFeedbackGenerator().notificationOccurred(.error) }
        }
    }

    private func completeDrop(_ receipt: PersonalStore.Placement, select: Bool) {
        pendingDrop = nil
        if let art = pendingArt, art.id == receipt.layer.id {
            store.cachePaperImage(art.image, key: receipt.layer.sticker)
        }
        pendingArt = nil
        // Commit may complete after a target transition. Never select an
        // object on a different page; on the actual target keep editing and
        // reveal the newly durable layer instead of leaving it offscreen.
        if capture.route == .paper(receipt.day) {
            editing=true
            if select {
                selection=receipt.layer.id
                editorSession.inspectorReveal=UUID()
            }
        }
        if !reduceMotion {
            let id = receipt.layer.id
            landingID = id
            landingScale = 1.025
            Task { @MainActor in
                await Task.yield()
                guard landingID == id else { return }
                withAnimation(JournalMotion.route(reduced: reduceMotion)) { landingScale = 1 }
            }
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        show(MomentL10n.format("Placed on %@.", store.pageLabel(receipt.day)), undo: {
            try store.undo(receipt)
            if selection == receipt.layer.id { selection = nil }
        })
    }

    private func saveCollectedSticker(_ image:UIImage,original:Data?,key:String?,origin:String?,collection:UUID?) {
        guard !savingDrop,pendingDrop==nil else { return }
        savingDrop=true
        Task { @MainActor in
            defer { savingDrop=false }
            do {
                _=try await store.collectSticker(bitmap:image.cgImage,original:original,key:key,
                    day:origin ?? PersonalDay.today,collection:collection == StickerLibraryScope.defaultID ? nil : collection,
                    assignDefault:collection == StickerLibraryScope.defaultID)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                show(MomentL10n.text("Saved to stickers."))
            } catch {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                show(error.localizedDescription,retry:{
                    saveCollectedSticker(image,original:original,key:key,origin:origin,collection:collection)
                })
            }
        }
    }

    /// Reusing a saved sticker has no asynchronous pixel staging. Commit the
    /// pending sidecar and manifest in the button event, then expose selection.
    /// New cutouts still use the existing background encoding/recovery flow.
    private func commitExplicitCenter(_ held:PersonalCapture.Held,destination day:String,original:Data?) {
        guard !savingDrop,pendingDrop==nil else {return}
        guard let key=held.stickerKey else {
            saveDrop(held.image,original,nil,day,.center,selectAfter:true)
            return
        }
        editing=true
        store.beginHistory()
        let id=UUID()
        pendingArt=PendingArt(id:id,day:day,point:.center,image:held.image)
        func commit() {
            do {
                let pending=try store.preparePending(id:id,data:nil,original:nil,key:key,day:day,point:.center)
                let receipt=try store.commitPending(pending)
                completeDrop(receipt,select:true)
            } catch PersonalStorageError.paperOverflow {
                do {try store.discardPending();pendingArt=nil;pendingDrop=nil;show(PersonalStorageError.paperOverflow.localizedDescription)}
                catch {pendingDrop=commit;show(error.localizedDescription)}
            } catch {
                notice=nil;retry=nil;undoAction=nil
                pendingDrop=commit
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
        }
        commit()
    }

    private func saveDrop(_ image: UIImage, _ original: Data?, _ key: String?, _ day: String, _ point: LayerPoint, selectAfter: Bool = false) {
        guard !savingDrop, pendingDrop == nil else { return }
        store.beginHistory()
        let id = UUID()
        pendingArt = PendingArt(id: id, day: day, point: point, image: image)
        func save() {
            guard !savingDrop else { return }
            savingDrop = true
            savingFeedback = false
            pendingDrop = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(150))
                if savingDrop && pendingArt?.id == id { savingFeedback = true }
            }
            Task { @MainActor in
                let span = JournalTrace.begin("DropToDurableCommit")
                defer { JournalTrace.end(span); savingDrop = false; savingFeedback = false }
                do {
                    let value = try await store.preparePendingAsync(id: id, bitmap: image.cgImage, original: original,
                                                                     key: key, day: day, point: point)
                    let receipt = try store.commitPending(value)
                    completeDrop(receipt,select:selectAfter)
                } catch PersonalStorageError.paperOverflow {
                    do {try store.discardPending();pendingArt=nil;pendingDrop=nil;show(PersonalStorageError.paperOverflow.localizedDescription)}
                    catch {pendingDrop=save;show(error.localizedDescription)}
                } catch {
                    notice = nil
                    retry = nil
                    undoAction = nil
                    pendingDrop = save
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                }
            }
        }
        save()
    }

    private func show(_ message: String, undo: (() throws -> Void)? = nil, retry: (() -> Void)? = nil) {
        let token = UUID()
        toastToken = token
        notice = message
        self.retry = retry
        undoAction = undo
        guard retry == nil else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(4.5))
            guard toastToken == token else { return }
            notice = nil
            undoAction = nil
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() }
        catch { show(error.localizedDescription) }
    }

    private func exportArchive() {
        guard !archiveBusy else { return }
        do {
            let (snapshot, mediaDirectory) = try store.archiveSnapshot()
            settings = false
            archiveLabel = MomentL10n.text("Exporting notebook…"); archiveProgress = 0; archiveBusy = true
            archiveTask = Task { @MainActor in
                let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MomentsExport-" + UUID().uuidString, isDirectory: true)
                let url = directory.appendingPathComponent("Moments-backup-" + PersonalDay.today + ".momentsarchive")
                defer { archiveBusy = false; archiveTask = nil }
                do {
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    let worker = Task.detached(priority: .utility) {
                        try PersonalArchive.export(snapshot, mediaDirectory: mediaDirectory, to: url) { value in
                            Task { @MainActor in if archiveBusy { archiveProgress = value } }
                        }
                    }
                    try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
                    try Task.checkCancellation()
                    sharedFile = JournalSharedFile(url: url)
                } catch {
                    try? FileManager.default.removeItem(at: directory)
                    if error is CancellationError { show(MomentL10n.text("Backup export canceled.")) }
                    else { show(MomentL10n.text("Could not export backup."), retry: { exportArchive() }) }
                }
            }
        } catch { storageMessage = error.localizedDescription }
    }

    private func restore(_ url: URL) {
        guard !archiveBusy else { return }
        confirmRestore = nil
        archiveLabel = MomentL10n.text("Validating backup…"); archiveProgress = 0; archiveBusy = true
        let mediaDirectory = store.root.appendingPathComponent("Media", isDirectory: true)
        archiveTask = Task { @MainActor in
            let granted = url.startAccessingSecurityScopedResource()
            defer {
                if granted { url.stopAccessingSecurityScopedResource() }
                archiveBusy = false; archiveTask = nil
            }
            do {
                let worker = Task.detached(priority: .utility) {
                    try PersonalArchive.read(url, stagingIn: mediaDirectory) { value in
                        Task { @MainActor in if archiveBusy { archiveProgress = value } }
                    }
                }
                let imported = try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
                try Task.checkCancellation()
                switch imported {
                case .archive(let notebook): try store.commitArchive(notebook)
                case .legacy(let data): try store.restore(data)
                }
                capture.reset(); editing = false
                photoBrowseDay = nil; photoBrowseKey = nil
                librarySelection.removeAll(); selectingLibrary = false
                collectionID = nil; trayCollectionID = nil
                libraryQuery = ""; trayQuery = ""; recentOnly = false; trayRecentOnly = false
                librarySearchVisible = false; traySearchVisible = false
                librarySearchFocused = false; traySearchFocused = false
                libraryAnchor = nil; trayAnchor = nil; currentCover = nil
                searchText = ""; searchAnchor = nil; returnToSearch = false
                calendarScrollMemory.forget()
                activeBook = nil
                show(MomentL10n.text("Notebook restored."))
            } catch {
                if error is CancellationError { show(MomentL10n.text("Restore canceled. Existing journals were kept.")) }
                else { show(MomentL10n.text("Could not restore backup. Existing journals were kept.")) }
            }
        }
    }

}

/// A single sample per physical drag, with no document write or root update.
@MainActor
final class EditorObjectDragPresentation: ObservableObject {
    struct Sample: Equatable {
        var translation:CGSize = .zero
        var alignment = PaperAlignment.Result()
    }
    @Published private(set) var sample = Sample()
    var translation:CGSize {sample.translation}
    var alignment:PaperAlignment.Result {sample.alignment}
    func update(translation:CGSize,alignment:PaperAlignment.Result) {
        guard translation.width.isFinite,translation.height.isFinite else{return}
        let next=Sample(translation:translation,alignment:alignment)
        if next != sample {sample=next}
    }
    func reset() {update(translation:.zero,alignment:.init())}
}

@MainActor
private struct EditorObjectDragPosition: ViewModifier {
    let presentation:EditorObjectDragPresentation
    let enabled:Bool
    let center:CGPoint
    @State private var translation:CGSize = .zero
    func body(content:Content)->some View {
        // Keep the exact same subtree when an unselected item becomes
        // selected during the first drag sample. Swapping conditional
        // wrappers here could cancel its in-flight gesture recognizer.
        let shift=enabled ? translation:.zero
        let updates:AnyPublisher<CGSize,Never> = enabled
            ? presentation.$sample.map(\.translation).removeDuplicates().eraseToAnyPublisher()
            : Just(CGSize.zero).eraseToAnyPublisher()
        content.position(center).offset(shift)
            .onReceive(updates) {next in
                if translation != next {translation=next}
            }
            .onChange(of:enabled,initial:true) {_,active in
                let next=active ? presentation.translation:.zero
                if translation != next {translation=next}
            }
    }
}

@MainActor
private struct EditorObjectDragHandles<Content:View>:View {
    @ObservedObject var presentation:EditorObjectDragPresentation
    let center:CGPoint
    @ViewBuilder let content:(CGPoint)->Content
    var body:some View {
        content(CGPoint(x:center.x+presentation.translation.width,y:center.y+presentation.translation.height))
    }
}

@MainActor
private struct EditorObjectAlignmentGuides:View {
    @ObservedObject var presentation:EditorObjectDragPresentation
    let size:CGSize
    let ink:Color
    var body:some View {
        ZStack {
            if let x=presentation.alignment.x?.guide {
                Rectangle().fill(ink.opacity(0.35)).frame(width:1,height:size.height)
                    .position(x:x,y:size.height/2)
            }
            if let y=presentation.alignment.y?.guide {
                Rectangle().fill(ink.opacity(0.35)).frame(width:size.width,height:1)
                    .position(x:size.width/2,y:y)
            }
        }.frame(width:size.width,height:size.height)
    }
}

@MainActor
private struct HeldStickerOverlay: View {
    let image: UIImage
    @ObservedObject var presentation: CaptureHeldPresentation
    var body: some View {
        if let rect = presentation.snapshot.rect {
            PersonalCutout(image: image)
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
                .transaction { $0.animation = nil }
        }
    }
}

@MainActor
private struct HeldPaperBoundary: View {
    @ObservedObject var presentation: CaptureHeldPresentation
    let ink: Color
    let reduced: Bool
    var body: some View {
        let ready = presentation.snapshot.ready
        RoundedRectangle(cornerRadius: 10)
            .strokeBorder(ink.opacity(ready ? 0.42 : 0.12), lineWidth: ready ? 1.5 : 1)
            .animation(JournalMotion.local(reduced: reduced), value: ready)
    }
}

private struct ConditionalRegion: ViewModifier {
    let region: PersonalRegion?
    func body(content: Content) -> some View {
        if let region { content.personalRegion(region) }
        else { content }
    }
}

private struct HoverProgress: View {
    let tint: Color
    let duration: Double
    let reduceMotion: Bool
    @State private var active = false

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(tint.opacity(0.16))
                Capsule().fill(tint).frame(width: active ? geometry.size.width : 1)
            }
        }
        .frame(height: 2).padding(.horizontal, 5).padding(.bottom, 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(reduceMotion ? nil : .linear(duration: duration)) { active = !reduceMotion }
        }
    }
}

private struct StickerStyleEditor: View {
    @State var layer: PersonalLayer
    var paperBounds:CGRect?=nil
    @State private var saveFailed = false
    let image: UIImage
    let apply: (PersonalLayer) -> Bool
    let cancel: () -> Void
    var preview: (PersonalLayer) -> Void = { _ in }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    JournalObjectStylePreview(layer: layer, image: image)
                    Text("Edge").font(.headline)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 5), spacing: 5) {
                        ForEach(StickerEdge.allCases) { edge in
                            Button {
                                layer.edge = edge
                                layer.whiteEdge = edge == .white
                                layer.outlinePattern = nil; layer.outlineGap = nil; layer.customEdge = nil
                            } label: {
                                VStack(spacing: 4) {
                                    PersonalCutout(image: image, edge: edge, width: 2, hasShadow: false)
                                        .frame(width: 36, height: 44)
                                    Text(MomentL10n.text(edge.rawValue)).font(.caption2).lineLimit(2)
                                }
                                .frame(maxWidth: .infinity, minHeight: 76)
                                .background(layer.displayEdge == edge ? Color.secondary.opacity(0.17) : Color.secondary.opacity(0.05),
                                            in: RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(layer.displayEdge == edge ? .isSelected : [])
                            .accessibilityIdentifier("edge-\(edge.rawValue)")
                        }
                    }
                    Text("Edge width · \(Int(layer.displayEdgeWidth))")
                    Slider(value: Binding(get: { layer.displayEdgeWidth }, set: { layer.edgeWidth = $0 }), in: 1...6, step: 1)
                        .disabled(layer.displayEdge == .original)
                        .accessibilityLabel("Edge width")
                    Toggle("Shadow", isOn: Binding(get: { layer.displayShadow }, set: { layer.shadow = $0 }))
                    if layer.supportsFreeStickerSizing {
                        Text("Size · \(Int((layer.stickerLongestEdge/340*100).rounded()))%")
                        Slider(value:Binding(get:{layer.stickerLongestEdge},set:{layer=JournalFreeStickerImport.resized(layer,to:$0,paper:paperBounds)}),
                               in:min(layer.stickerLongestEdge,JournalFreeStickerImport.sizeRange(paper:paperBounds).lowerBound)...max(layer.stickerLongestEdge,JournalFreeStickerImport.sizeRange(paper:paperBounds).upperBound))
                            .accessibilityLabel("Sticker size")
                    } else {
                        Text("Size · \(Int(layer.displayScale * 100))%")
                        Slider(value: Binding(get: { layer.displayScale }, set: { layer.scale = $0 }), in: 0.25...2.5)
                            .accessibilityLabel("Sticker size")
                    }
                    Text("Rotation · \(Int(layer.rotationControlAngle))°")
                    Slider(value: Binding(get: { layer.rotationControlAngle }, set: { layer.angle = $0 }), in: -360...360)
                        .accessibilityLabel("Sticker rotation")
                    Button("Reset style") {
                        layer.edge = .white; layer.whiteEdge = true
                        layer.edgeWidth = 2; layer.shadow = true
                    }
                }.padding(20)
            }
            .journalStylePanel()
            .navigationTitle("Sticker style")
            .onChange(of: layer) { _, value in preview(value) }
            .alert("Could not save style", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            } message: { Text("Your changes are still here. Try Apply again or Cancel.") }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) }
                ToolbarItem(placement: .confirmationAction) { Button("Apply") { if !apply(layer) { saveFailed = true } } }
            }
        }
    }
}

// A non-generic, lazy view node: no destination generic type leaks into
// its parent, and its builder runs during its own SwiftUI body evaluation.
// Keep state and route ownership in PersonalRoot; this is not a new store.
@MainActor
private struct StartupDeferredView: View {
    let content: @MainActor () -> AnyView
    var body: some View {
        let _ = EditorStackProbe.check("deferred view")
        content()
    }
}

// UI tests on a simulator usually get a much larger main stack than the
// iPhone. In tests only, enforce an absolute budget against the 54.1
// device's ~1 MiB stack, including SwiftUI's current caller depth.
// This is supplementary to the actual arm64 binary audit, not device proof.
private enum EditorStackProbe {
    #if targetEnvironment(simulator)
    private static let enabled = ProcessInfo.processInfo.environment["MOMENTS_UI_RUN"] != nil
    #endif
    @inline(never)
    static func check(_ stage: String) {
        #if targetEnvironment(simulator)
        guard enabled, pthread_main_np() != 0 else { return }
        let thread = pthread_self()
        let top = UInt(bitPattern: pthread_get_stackaddr_np(thread))
        let size = UInt(pthread_get_stacksize_np(thread))
        var marker = UInt(0)
        let address = withUnsafePointer(to: &marker) { UInt(bitPattern: $0) }
        precondition(address <= top && top - address <= size, "Stack probe outside main stack")
        let used = top - address
        precondition(used < 768 * 1024,
            "Device-equivalent main stack budget exceeded at \(stage): \(used) bytes")
        #endif
    }
}

private extension View {
    /// Break nested ModifiedContent metadata without changing view state ownership.
    func momentsTypeBoundary() -> AnyView { AnyView(self) }

    // Each modifier stores a concrete AnyView for both its base and its
    // destination. Erasing only after a group leaves the nested destination
    // types in Swift metadata and can overflow the smaller iPhone startup stack.
    func startupBoundSheet<Destination: View>(
        isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Destination
    ) -> AnyView {
        AnyView(AnyView(self).sheet(isPresented: isPresented, onDismiss: onDismiss) {
            AnyView(content())
        })
    }

    func startupBoundSheet<Item: Identifiable, Destination: View>(
        item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Destination
    ) -> AnyView {
        AnyView(AnyView(self).sheet(item: item, onDismiss: onDismiss) { value in
            AnyView(content(value))
        })
    }

    func startupBoundCover<Destination: View>(
        isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Destination
    ) -> AnyView {
        AnyView(AnyView(self).fullScreenCover(isPresented: isPresented, onDismiss: onDismiss) {
            AnyView(content())
        })
    }
}
