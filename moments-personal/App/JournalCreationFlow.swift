import SwiftUI

enum JournalCreationEntry {
    case global, journal, date, dailyRecord, collection, reuse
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
    var alsoCollect = false
    var dailyMetadata:[DailyPhotoMetadata?]=[]
    // A permutation of originals, prepared subjects (source/ordinal), then collection stickers.
    var mediaOrder:[Int]?=nil
}

@MainActor
struct JournalCreationStickerSelection: View {
    @ObservedObject var store: PersonalStore
    @Binding var ids: [String]
    let limit: Int
    let allowedIDs: Set<String>?
    let confirm: () -> Void
    let makeSticker: () -> Void
    var useTemplate: (() -> Void)? = nil
    @State private var query = ""
    @State private var collection: UUID?
    @State private var sweep = StickerSweepController()
    @State private var selected: Set<String> = []
    @Environment(\.scenePhase) private var scenePhase

    private var records: [PersonalSticker] {
        store.notebook.stickers.values.filter {
            (allowedIDs?.contains($0.id) ?? true) &&
            (collection == nil || $0.collectionID == collection) &&
            (query.isEmpty || ($0.name ?? "").localizedCaseInsensitiveContains(query))
        }.sorted { StickerLibraryScope.ordered($0, $1, oldestFirst: false) }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                TextField(studioText("搜索贴纸", "Search stickers"), text: $query)
                    .textFieldStyle(.roundedBorder)
                Menu {
                    Button(studioText("全部贴纸", "All stickers")) { collection = nil }
                    ForEach(store.collections) { item in
                        Button(item.name) { collection = item.id }
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease").frame(width: 44, height: 44)
                }
                .accessibilityLabel(studioText("筛选收藏夹", "Filter collections"))
            }.padding(.horizontal, 16)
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
                                if selected.contains(record.id) { selected.remove(record.id) }
                                else if selected.count < limit { selected.insert(record.id) }
                            } label: {
                                CollectionStickerArtwork(store: store, id: record.id, tier: .small)
                                    .frame(height: 78)
                                    .frame(maxWidth: .infinity)
                                    .overlay(alignment: .topTrailing) {
                                        if selected.contains(record.id) {
                                            Image(systemName: "checkmark.circle.fill").padding(4)
                                        }
                                    }
                                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(record.name ?? MomentL10n.text("Sticker"))
                            .accessibilityAddTraits(selected.contains(record.id) ? .isSelected : [])
                            .background { StickerSweepFrame(id: record.id) }
                        }
                    }
                    .background { StickerSweepProbe(controller:sweep,selection:$selected,enabled:true) }
                    .padding(16)
                }
                .coordinateSpace(name: StickerSweepFrame.space)
                .onPreferenceChange(StickerSweepFrames.self) { frames in
                    if let adjusted = sweep.updateFrames(frames) { selected = adjusted }
                }
            }
            HStack(spacing:8) {
                Button(action: confirm) {
                    Text(studioText("开始创作", "Start creating"))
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
            }.disabled(ids.isEmpty || ids.count > limit)
            Text("\(ids.count) / \(limit)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.bottom, 12)
        .padding(.horizontal, 12)
        .onAppear { selected = Set(ids) }
        .onChange(of: selected) { _, next in
            if next.count > limit {
                selected = Set(ids)
                return
            }
            let retained = ids.filter(next.contains)
            let previouslySelected = Set(retained)
            ids = retained + records.map(\.id).filter { next.contains($0) && !previouslySelected.contains($0) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active, let restored = sweep.cancel() { selected = restored }
        }
        .onDisappear { sweep.abandon() }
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
