import SwiftUI

enum JournalCreationEntry {
    case global, journal, date, dailyRecord, collection, reuse, monthExport, dailyWork
}

enum JournalCreationPurpose: String, CaseIterable, Identifiable {
    case free, collage, template, collect, extract, readySticker, daily
    var id: String { rawValue }
    var title: String {
        switch self {
        case .free: studioText("自由手帐", "Free journal")
        case .collage: studioText("拼图", "Collage")
        case .template: studioText("模板", "Template")
        case .collect: studioText("提取并收藏", "Extract & collect")
        case .extract: studioText("提取并创作", "Extract & create")
        case .readySticker: studioText("导入现成贴纸", "Import ready stickers")
        case .daily: studioText("记录生活小物", "Record a little thing")
        }
    }
    var icon: String {
        switch self {
        case .free: "rectangle.on.rectangle"
        case .collage: "square.grid.2x2"
        case .template: "book.closed"
        case .collect: "tray.and.arrow.down"
        case .extract: "scissors"
        case .readySticker: "sparkles.rectangle.stack"
        case .daily: "calendar"
        }
    }
    var extracts: Bool { self == .extract || self == .collect || self == .readySticker || self == .daily }
}

/// Maps selected media to the canonical store input without collapsing several
/// extracted subjects from the same source. Equal keys retain ordinal order.
enum JournalCreationSelectionOrder {
    /// Selection events are applied synchronously in physical visit order.
    /// An already legal selection is never truncated by a later limit change.
    static func applying(_ proposed:Set<String>,to current:[String],visits:[String],fallback:[String],limit:Int)->[String] {
        var result=current.filter(proposed.contains)
        var seen=Set(result)
        for id in visits+fallback where proposed.contains(id) && !seen.contains(id) {
            guard result.count<limit else{break}
            result.append(id);seen.insert(id)
        }
        return result
    }
    static func permutation<Key:Hashable>(preferred:[Key],canonical:[Key])->[Int] {
        var rank:[Key:Int]=[:]
        for key in preferred where rank[key]==nil {rank[key]=rank.count}
        for key in canonical where rank[key]==nil {rank[key]=rank.count}
        return canonical.indices.sorted { lhs,rhs in
            let a=rank[canonical[lhs]] ?? Int.max,b=rank[canonical[rhs]] ?? Int.max
            return a == b ? lhs < rhs : a < b
        }
    }
}

/// A month is captured from the browsing calendar, not from the current clock
/// or a template's previously saved period. Its records are read-only inputs.
struct JournalCreationMonth:Equatable {
    let year:Int
    let month:Int
    let timeZoneID:String
    // Legacy journal marks and daily records are distinct. Keep the original
    // page layer for validation, never turn it into a new daily event.
    var journalMarks:[String:PersonalLayer]=[:]
    var journalDays:[String] {journalMarks.keys.sorted()}

    init(date:Date,calendar:Calendar) {
        let components=calendar.dateComponents([.year,.month],from:date)
        year=components.year ?? 1;month=components.month ?? 1
        timeZoneID=calendar.timeZone.identifier
    }

    var calendar:Calendar {
        var value=Calendar(identifier:.gregorian)
        value.timeZone=TimeZone(identifier:timeZoneID) ?? .current
        return value
    }
    var first:Date? {calendar.date(from:DateComponents(year:year,month:month,day:1,hour:12))}
    var days:[String] {
        guard let first,let range=calendar.range(of:.day,in:.month,for:first) else{return []}
        return range.map{String(format:"%04d-%02d-%02d",year,month,$0)}
    }
    func recipe(_ candidate:MomentTemplate)->MomentTemplate? {
        guard first != nil else{return nil}
        var next=candidate
        if var definition=next.calendarDefinition {
            guard definition.printStyle != .nine,definition.kind == .quiet || definition.kind == .blue else{return nil}
            definition.year=year;definition.month=month;definition.day=1;definition.timeZoneID=timeZoneID
            next.calendarDefinition=definition
        } else if next.kind != .lamp {return nil}
        next.year=year;next.month=month
        return next.valid ? next:nil
    }
    func slotIndices(recipe:MomentTemplate,paper:CGRect)->[String:Int]? {
        guard self.recipe(recipe)==recipe else{return nil}
        let keys:[String]
        if let definition=recipe.calendarDefinition {
            guard let slots=definition.slots(in:paper) else{return nil}
            keys=slots.map(\.key)
        } else {keys=days}
        guard keys.count==recipe.capacity,Set(keys).count==keys.count else{return nil}
        return Dictionary(uniqueKeysWithValues:keys.enumerated().map{($0.element,$0.offset)})
    }
    func slotIndex(day:String,recipe:MomentTemplate,paper:CGRect)->Int? {
        slotIndices(recipe:recipe,paper:paper)?[day]
    }
}

/// Slot positions reference the immutable ordered input, not a thumbnail
/// or an asset digest. Existing template members keep their own identity.
struct JournalCreationTemplateSlotPlan:Equatable {
    var incoming:[Int:Int]=[:]
    var previous:[UUID:Int]=[:]
    func assignments(for layers:[PersonalLayer])->[UUID:Int] {
        var result=previous
        for (offset,slot) in incoming where layers.indices.contains(offset) {result[layers[offset].id]=slot}
        return result
    }
}

/// Keep the physical order of selected subjects around an incomplete
/// clock. A template on an existing page keeps its occupied/locked slots.
enum JournalTemplateSelection {
    static func slots(_ available:[Int],for recipe:MomentTemplate,count:Int)->[Int] {
        guard recipe.petLife == .hours || recipe.petLife == .busyDay,
              count>0,count<available.count else{return available}
        if available.count==recipe.capacity {
            return (0..<count).map{available[$0*available.count/count]}
        }
        // Fill the largest remaining arc without moving an occupied hour.
        let capacity=recipe.capacity
        var occupied=Set(0..<capacity).subtracting(available)
        var remaining=available,chosen:[Int]=[]
        for _ in 0..<count {
            var best=0,distance = -1
            for (index,slot) in remaining.enumerated() {
                let nearest=occupied.map{min(abs($0-slot),capacity-abs($0-slot))}.min() ?? capacity
                if nearest>distance {best=index;distance=nearest}
            }
            let slot=remaining.remove(at:best)
            occupied.insert(slot);chosen.append(slot)
        }
        return chosen.sorted()
    }

    // Entries are in media order, even when an earlier swap changed slot order.
    static func positions(_ available:[Int],for recipe:MomentTemplate,existing:[PersonalLayer],
                          sameTemplate:Bool,additional:Int=0)->[Int] {
        let count=min(available.count,existing.count+additional)
        guard count>0 else{return []}
        var free=available
        var kept=[Int?](repeating:nil,count:count)
        if sameTemplate {
            for (index,layer) in existing.prefix(count).enumerated() {
                if let slot=layer.studioSlotIndex,let i=free.firstIndex(of:slot) {
                    kept[index]=free.remove(at:i)
                }
            }
        }
        let needed=kept.filter{$0==nil}.count
        var replacements=slots(free,for:recipe,count:needed).makeIterator()
        return kept.compactMap { $0 ?? replacements.next() }
    }

    static func priority(_ recipe:MomentTemplate,count:Int,stickersOnly:Bool)->Int {
        priority(recipe,subjects:Array(repeating:stickersOnly,count:max(0,count)))
    }

    // Earlier choices keep their order. Score actual occupied slots, with
    // capacity before fit. A template that fits cannot lose to overflow.
    static func priority(_ recipe:MomentTemplate,subjects:[Bool],availableCount:Int?=nil,positions:[Int]?=nil)->Int {
        let capacity=availableCount ?? recipe.capacity
        let count=subjects.count
        if recipe.hasTypedSlots {
            let plan=recipe.routes(subjects,available:Array(0..<recipe.capacity))
            let missed=max(count-plan.count,count-capacity)
            return (missed>0 ? 100000:0)+max(0,missed)*512+abs(capacity-count)*256
        }
        let selected=positions ?? slots(Array(0..<capacity),for:recipe,count:count)
        let pet=recipe.petLife != nil && recipe.petLife != .issue
        var penalty=0
        for (slot,subject) in zip(selected,subjects) {
            let spec=recipe.slots.indices.contains(slot) ? recipe.slots[slot]:nil
            let cutout=spec?.role == .sticker || pet || spec?.stickerFilter != nil || spec?.whiteEdge == true
            let framed=spec?.role == .photo || spec?.crop != nil || spec?.contour != nil || spec?.shape != nil ||
                recipe.cafeLife != nil || recipe.winterLife != nil || recipe.petLife == .issue
            if cutout {penalty += subject ? 0:2}
            else if framed {penalty += subject ? 2:0}
            else {penalty += 1}
        }
        return (capacity<count ? 100000:0)+abs(capacity-count)*256+penalty
    }

    static func fillProgress(selected:Int,capacity:Int)->String {
        // Selection happens before any write. Keep the real count even
        // when the user changes to a smaller template after selecting.
        if selected>capacity {
            let extra=selected-capacity
            return studioText("入页 \(capacity) · 素材区 \(extra)","\(capacity) on page · \(extra) in tray")
        }
        return studioText("已选 ","Selected ") + "\(selected) / \(capacity)"
    }
}

/// The original mixed-photo limit is independent of the sticker-only limit.
enum JournalCreationCapacity {
    static func photoLimit(stickers:Int,templateCapacity:Int?=nil)->Int {
        max(0,min(100,templateCapacity ?? 12)-stickers)
    }
    static func stickerLimit(photos:Int,templateCapacity:Int?=nil)->Int {
        max(0,min(100,templateCapacity ?? (photos>0 ? 12:JournalFreeStickerImport.limit))-photos)
    }
    static func canSelectStyle(photos:Int,stickers:Int)->Bool {
        photos>=0 && stickers>=0 && photos+stickers>0 &&
        photos+stickers<=(photos>0 ? 12:JournalFreeStickerImport.limit)
    }
}

/// Ordered reference versions are frozen at selection time. The normalized
/// layers are comparison values, not durable layer identities.
struct JournalCreationReferenceSnapshot:Equatable {
    let stickerIDs:[String]
    let dailyIDs:[UUID]
    let layers:[PersonalLayer]

    init(stickerIDs:[String],dailyIDs:[UUID],layers:[PersonalLayer]) {
        self.stickerIDs=stickerIDs;self.dailyIDs=dailyIDs
        let identity=UUID(uuidString:"00000000-0000-0000-0000-000000000000")!
        self.layers=layers.map { original in
            var layer=original;layer.id=identity;return layer
        }
    }

    func matches(stickers:[String],records:[DailyStickerRecord])->Bool {
        stickerIDs==stickers && dailyIDs==records.map(\.id)
    }
    func placementLayers()->[PersonalLayer] {
        layers.map { original in var layer=original;layer.id=UUID();return layer }
    }
}

struct JournalCreationSubmission {
    let purpose: JournalCreationPurpose
    let notebook: NotebookRef
    var newBook: JournalBook?
    var page: String?
    var baseline: PersonalPage?
    var originals: [PickedPaperBackground] = []
    var stickers: [String] = []
    var extracted: [JournalLayoutPreparedMedia] = []
    var template: MomentTemplate?
    var layoutChoice:JournalDirectLayout.Choice?=nil
    var dailyRecords:[DailyStickerRecord]=[]
    var month:JournalCreationMonth?=nil
    var referenceSnapshot:JournalCreationReferenceSnapshot?=nil
    var expectedPaperRatio:JournalPaperRatio?=nil
    var expectedSlots:JournalCreationTemplateSlotPlan?=nil
    var previewedTrayCount:Int?=nil
    var alsoCollect = false
    var dailyMetadata:[DailyPhotoMetadata?]=[]
    // A permutation of originals, prepared subjects (source/ordinal), then collection stickers.
    var mediaOrder:[Int]?=nil
}

@MainActor
struct JournalCreationStickerSelection: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceStickerTransparency
    @Environment(\.colorScheme) private var stickerScheme
    @ObservedObject var store: PersonalStore
    @Binding var ids: [String]
    let limit: Int
    let allowedIDs: Set<String>?
    let confirm: () -> Void
    let makeSticker: () -> Void
    var useTemplate: (() -> Void)? = nil
    var confirmTitle:String?=nil
    var canConfirmWithOtherMedia=false
    var confirmEnabled=true
    var selectionSummary:String?=nil
    @State private var collection: UUID?
    @State private var sweep = StickerSweepController()
    @State private var sweepBaseline:[String]?
    @Environment(\.scenePhase) private var scenePhase

    private var selected:Set<String> {Set(ids)}
    private var orderedSelection:Binding<Set<String>> {
        Binding(get:{Set(ids)},set:{applySelection($0,fromSweep:true)})
    }
    private func applySelection(_ proposed:Set<String>,fromSweep:Bool=false) {
        // UIKit's binding setter runs before finish() clears visitOrder;
        // onChange of a Set can be coalesced after the gesture ends.
        if fromSweep && sweep.active {
            if sweep.visitOrder.count==1 || sweepBaseline==nil {sweepBaseline=ids}
        } else {
            if fromSweep,let baseline=sweepBaseline,Set(baseline)==proposed {
                ids=baseline;sweepBaseline=nil;return
            }
            sweepBaseline=nil
        }
        ids=JournalCreationSelectionOrder.applying(proposed,to:ids,
            visits:fromSweep ? sweep.visitOrder:[],fallback:proposed.subtracting(Set(ids)).sorted(),limit:limit)
    }

    private var records: [PersonalSticker] {
        let filter=store.collections.first(where:{$0.id==collection})?.id
        return store.notebook.stickers.values.filter {
            (allowedIDs?.contains($0.id) ?? true) && (filter==nil || $0.collectionID==filter)
        }.sorted { StickerLibraryScope.ordered($0, $1, oldestFirst: false) }
    }

    private func category(_ name:String,id:UUID?)->some View {
        let active=collection==id
        return Button {
            guard !sweep.active else{return}
            collection=id
        } label:{
            Text(name).font(.subheadline.weight(active ? .semibold:.regular))
                .foregroundStyle(MomentGlassChrome.foreground(selected:active,darkSurface:stickerScheme == .dark))
                .lineLimit(1).padding(.horizontal,14).frame(minHeight:34)
                .background {
                    MomentGlassCapsule(active:active,tint:store.notebook.spacePalette?.accent.color ?? store.notebook.theme.tint,
                        control:store.notebook.spacePalette?.control.color ?? Color(uiColor:.systemBackground),
                        reducedTransparency:reduceStickerTransparency,darkSurface:stickerScheme == .dark)
                }
                .frame(minHeight:44).contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
    }

    var body: some View {
        let records=self.records
        return VStack(spacing: 10) {
            if !store.collections.isEmpty && allowedIDs==nil {
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack(spacing:8) {
                        category(studioText("全部贴纸","All stickers"),id:nil)
                        ForEach(store.collections) {item in category(item.name,id:item.id)}
                    }.padding(.horizontal,12)
                }
                .onChange(of:store.collections.map(\.id)) {_,ids in
                    if let collection,!ids.contains(collection) {self.collection=nil}
                }
            }
            if records.isEmpty {
                ContentUnavailableView(studioText("没有符合条件的贴纸", "No matching stickers"), systemImage: "square.stack")
                Button(studioText("制作贴纸", "Make stickers"), action: makeSticker).frame(minHeight: 44)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 70))], spacing: 12) {
                        ForEach(records) { record in
                            Button {
                                guard !sweep.suppressTap else { return }
                                var next=selected
                                if next.contains(record.id) {next.remove(record.id)}
                                else if next.count<limit {next.insert(record.id)}
                                applySelection(next)
                            } label: {
                                CollectionStickerArtwork(store:store,id:record.id,tier:.small,surfaceBackdrop:false)
                                    .frame(height: 78)
                                    .frame(maxWidth: .infinity)
                                    .overlay(alignment: .topTrailing) {
                                        if selected.contains(record.id) {
                                            Image(systemName: "checkmark.circle.fill").padding(4)
                                        }
                                    }
                                    .background {
                            RoundedRectangle(cornerRadius:12,style:.continuous)
                                .fill(reduceStickerTransparency ? Color(uiColor:.secondarySystemBackground):Color.white.opacity(0.12))
                                .overlay(RoundedRectangle(cornerRadius:12,style:.continuous)
                                    .strokeBorder(Color.white.opacity(0.22),lineWidth:0.5))
                                .allowsHitTesting(false)
                        }
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(record.name ?? MomentL10n.text("Sticker"))
                            .accessibilityIdentifier("creation-sticker-"+record.id)
                            .accessibilityAddTraits(selected.contains(record.id) ? .isSelected : [])
                            .background { StickerSweepFrame(id: record.id) }
                        }
                    }
                    .background { StickerSweepProbe(controller:sweep,selection:orderedSelection,enabled:true) }
                    .padding(16)
                }
                .coordinateSpace(name: StickerSweepFrame.space)
                .onPreferenceChange(StickerSweepFrames.self) { frames in
                    if let adjusted=sweep.updateFrames(frames) {applySelection(adjusted,fromSweep:true)}
                }
            }
            HStack(spacing:8) {
                Button(action: confirm) {
                    Text(confirmTitle ?? studioText("开始创作", "Start creating"))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("creation-use-stickers")
                if let useTemplate {
                    Button(action:useTemplate) {
                        Text(studioText("使用模板","Use template"))
                            .frame(maxWidth:.infinity,minHeight:44)
                    }.buttonStyle(.bordered).accessibilityIdentifier("creation-stickers-template")
                }
            }.disabled(!confirmEnabled || (ids.isEmpty && !canConfirmWithOtherMedia) || ids.count > limit)
            Text(selectionSummary ?? "\(ids.count) / \(limit)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.bottom, 12)
        .padding(.horizontal, 12)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active,let restored=sweep.cancel() {applySelection(restored,fromSweep:true)}
        }
        .onDisappear {sweep.abandon();sweepBaseline=nil}
    }
}

/// Preview and commit use the same placement solver and the same selection.
@MainActor
struct JournalNaturalCompositionPicker: View {
    let page: PersonalPage
    let ids: Set<UUID>
    let choose: (JournalNaturalLayout.Composition) -> Void
    @State private var expanded = false
    @State private var candidates: [JournalNaturalLayout.Composition: [CGRect]] = [:]
    @State private var solved = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private struct Input: Equatable {
        let page: PersonalPage
        let ids: Set<UUID>
        let expanded: Bool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(JournalMotion.local(reduced: reduceMotion)) { expanded.toggle() }
            } label: {
                Label(studioText("自由", "Free"), systemImage: "rectangle.on.rectangle")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("layout-natural-compositions")
            .accessibilityAddTraits(expanded ? .isSelected : [])
            if expanded {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(JournalNaturalLayout.Composition.allCases) { option in
                            candidate(option)
                        }
                    }
                }.scrollIndicators(.hidden)
            }
        }
        .task(id: Input(page: page, ids: ids, expanded: expanded)) {
            guard expanded else { return }
            candidates = [:]
            solved = false
            await Task.yield()
            var found: [JournalNaturalLayout.Composition: [CGRect]] = [:]
            for option in JournalNaturalLayout.Composition.allCases {
                guard !Task.isCancelled else { return }
                if let proposed = try? JournalNaturalLayout.reflow(page, ids: ids, composition: option) {
                    found[option] = proposed.items.filter { ids.contains($0.id) }.map { PaperBoardGeometry.occupied([$0]) }
                }
                await Task.yield()
            }
            guard !Task.isCancelled else { return }
            candidates = found
            solved = true
        }
    }

    private func candidate(_ option: JournalNaturalLayout.Composition) -> some View {
        let frames = candidates[option]
        return Button { choose(option) } label: {
            VStack(spacing: 4) {
                if let frames {
                    geometryPreview(frames)
                } else if solved {
                    Image(systemName: "rectangle.slash")
                        .frame(width: 64, height: 55)
                        .accessibilityHidden(true)
                } else {
                    ProgressView().frame(width: 64, height: 55)
                }
                Text(option.title).font(.caption).fixedSize(horizontal: false, vertical: true)
            }
            .padding(6)
            .frame(minWidth: 76, minHeight: 44)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .disabled(frames == nil)
        .accessibilityHint(solved && frames == nil ? studioText("选中的素材无法放入当前空区。", "The selection does not fit the available space.") : "")
        .accessibilityIdentifier("layout-natural-" + option.id)
    }

    private func geometryPreview(_ frames: [CGRect]) -> some View {
        let paper = page.fixedBounds ?? page.boardExtent()
        return Canvas { context, size in
            let scale = min(size.width / max(1, paper.width), size.height / max(1, paper.height))
            let x = (size.width - paper.width * scale) / 2
            let y = (size.height - paper.height * scale) / 2
            let bounds = CGRect(x: x, y: y, width: paper.width * scale, height: paper.height * scale)
            context.stroke(Path(roundedRect: bounds, cornerRadius: 3), with: .color(Color.primary.opacity(0.24)))
            for frame in frames {
                let rect = CGRect(x: x + (frame.minX - paper.minX) * scale, y: y + (frame.minY - paper.minY) * scale,
                                  width: frame.width * scale, height: frame.height * scale)
                context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(Color.accentColor.opacity(0.64)))
            }
        }.frame(width: 64, height: 55).accessibilityHidden(true)
    }
}

extension JournalCreationSubmission {
    /// Use the picker permutation for both preview and the final transaction.
    var orderedStudioTypes:[Bool] {
        var values=Array(repeating:false,count:originals.count)
        for item in extracted {
            if case .sticker=item {values.append(true)} else {values.append(false)}
        }
        values += Array(repeating:true,count:stickers.count+dailyRecords.count+(month?.journalMarks.count ?? 0))
        guard let mediaOrder else{return values}
        return mediaOrder.compactMap{values.indices.contains($0) ? values[$0]:nil}
    }
    var liftableStudioInputs:Set<Int> {
        let order=mediaOrder ?? Array(orderedStudioTypes.indices)
        return Set(order.indices.filter{originals.indices.contains(order[$0])})
    }
}
