import SwiftUI

enum JournalCreationEntry {
    case global, journal, date, collection, reuse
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
    var extracts: Bool { self == .extract || self == .collect || self == .readySticker }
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
    var alsoCollect = false
}

@MainActor
struct JournalCreationStickerSelection: View {
    @ObservedObject var store: PersonalStore
    @Binding var ids: [String]
    let limit: Int
    let allowedIDs: Set<String>?
    let confirm: () -> Void
    let makeSticker: () -> Void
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
            Button(action: confirm) {
                Text(studioText("开始创作", "Start creating"))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(ids.isEmpty || ids.count > limit)
            .accessibilityIdentifier("creation-use-stickers")
            Text(MomentL10n.format("%lld selected", Int64(ids.count))).font(.caption).foregroundStyle(.secondary)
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
