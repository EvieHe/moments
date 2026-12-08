import SwiftUI

/// Collection management only. Existing stickers are reassigned, not copied or
/// deleted; journal placements keep their original media keys.
@MainActor
struct CollectionAddSheet: View {
    @ObservedObject var store: PersonalStore
    let group: StickerCollection
    let onDone: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var sweep=StickerSweepController()
    @State private var touches=InteractionTouchGate()
    @State private var selected: Set<String> = []
    @State private var confirmMove = false
    @State private var error: String?
    private let ink = Color(red: 55.0/255, green: 53.0/255, blue: 49.0/255)
    private let ivory = Color(red: 254.0/255, green: 253.0/255, blue: 250.0/255)

    private var candidates: [PersonalSticker] {
        store.notebook.stickers.values.filter { $0.collectionID != group.id }
            .sorted { StickerLibraryScope.ordered($0,$1,oldestFirst:false) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                if candidates.isEmpty {
                    Text("No more stickers").font(.callout).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 18) {
                            ForEach(candidates) { item in
                                Button {
                                    guard !touches.blocked,!sweep.suppressTap else { return }
                                    if selected.contains(item.id) { selected.remove(item.id) }
                                    else { selected.insert(item.id) }
                                } label: {
                                    VStack(spacing: 4) {
                                        Color.clear.aspectRatio(1, contentMode: .fit)
                                            .overlay {
                                                JournalThumbnail(store: store, key: item.id, tier: .small) { image in
                                                    PersonalCutout(image: image, edge: .white, width: 1.4, hasShadow: false).padding(5)
                                                }
                                            }
                                            .overlay(alignment: .topTrailing) {
                                                if selected.contains(item.id) {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .font(.system(size: 20, weight: .semibold))
                                                        .foregroundStyle(ink).padding(3)
                                                }
                                            }
                                        if let id = item.collectionID, let name = store.collections.first(where: { $0.id == id })?.name {
                                            Text(name).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(item.name ?? "Sticker")
                                .accessibilityAddTraits(selected.contains(item.id) ? .isSelected : [])
                                .accessibilityIdentifier("collection-add-item-" + item.id)
                                .background { StickerSweepFrame(id:item.id) }
                            }
                        }.padding(18)
                            .background { StickerSweepProbe(controller:sweep,selection:$selected,enabled:true) }
                    }.scrollIndicators(.hidden)
                        .coordinateSpace(name:StickerSweepFrame.space)
                        .onPreferenceChange(StickerSweepFrames.self) { frames in
                            if let changed=sweep.updateFrames(frames) { selected=changed }
                        }
                        .background {
                            InteractionTouchProbe(gate:touches,begin:{ _ in
                                if let restored=sweep.cancel() { selected=restored }
                            })
                        }
                        .onDisappear { sweep.abandon() }
                }
                if let error { Text(error).font(.footnote).foregroundStyle(.secondary).padding(.horizontal) }
                Button {
                    if candidates.contains(where: { selected.contains($0.id) && $0.collectionID != nil }) {
                        confirmMove = true
                    } else { apply() }
                } label: {
                    Text("Add (\(selected.count))")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(ink.opacity(selected.isEmpty ? 0.35 : 1), in: RoundedRectangle(cornerRadius: 17))
                }
                .buttonStyle(.plain).disabled(selected.isEmpty)
                .accessibilityIdentifier("collection-add-confirm")
                .padding(.horizontal, 24).padding(.bottom, 12)
            }
            .background(ivory.ignoresSafeArea())
            .navigationTitle(group.name)
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of:scenePhase) { _,phase in
                if phase != .active,let restored=sweep.cancel() { selected=restored }
            }
            .onChange(of:candidates.map(\.id)) { _,keys in
                sweep.abandon();selected.formIntersection(Set(keys))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button(selected == Set(candidates.map(\.id)) && !candidates.isEmpty ? "Deselect all" : "Select all") {
                        let keys=Set(candidates.map(\.id))
                        selected = selected==keys ? [] : keys
                    }.accessibilityIdentifier("collection-select-all").disabled(candidates.isEmpty)
                }
            }
            .confirmationDialog("Move stickers to \(group.name)?", isPresented: $confirmMove, titleVisibility: .visible) {
                Button("Move and add") { apply() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Stickers already in another collection will move here. Your journals stay unchanged.")
            }
        }
    }

    private func apply() {
        do {
            let keys = selected.intersection(Set(candidates.map(\.id)))
            guard !keys.isEmpty else { return }
            try store.assignCollection(keys, to: group.id)
            onDone()
        } catch { self.error = error.localizedDescription }
    }
}
