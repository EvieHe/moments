import SwiftUI
import UIKit

enum JournalLayoutTemplate: String, CaseIterable, Identifiable {
    case everyday = "Everyday"
    case photos = "Photo story"
    case collage = "Free collage"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .everyday: "doc.plaintext"
        case .photos: "photo.on.rectangle"
        case .collage: "square.grid.2x2"
        }
    }
}

/// No asset mutations or new persistent fields. The result is a normal
/// PersonalPage, with the original object IDs and stacking order.
enum JournalAutoLayout {
    static func preview(_ page:PersonalPage,template:JournalLayoutTemplate,variant:Int=0) throws -> PersonalPage {
        func columns(_ base:Int)->Int {
            guard base>1 else {return 1}
            let choices=[base,max(1,base-1),min(4,base+1)]
            return choices[max(0,variant)%choices.count]
        }
        let movable = page.items.filter { $0.locked != true }
        guard !movable.isEmpty else { return page }
        let fixed = page.items.filter { $0.locked == true }
        let occupied = PaperBoardGeometry.occupied(fixed)
        var bottom: CGFloat = occupied.isNull ? 0 : max(0, occupied.maxY)
        var placements: [UUID: PersonalLayer] = [:]
        func arrange(_ input: [PersonalLayer], columns: Int) throws {
            guard !input.isEmpty else { return }
            // A rotated long note may not fit even at the minimum scale.
            // Fail visibly instead of cropping, losing text or moving locked art.
            var row: [PersonalLayer] = []
            let cell = Double(JournalBatchLayout.cellWidth(columns: columns))
            func flush() throws {
                guard !row.isEmpty else { return }
                let sizes = row.map { $0.rotatedSize($0.logicalSize()) }
                let frames = JournalBatchLayout.frames(sizes: sizes, columns: columns, after: bottom)
                for (index, frame) in frames.enumerated() {
                    var layer = row[index]
                    let x = Double(frame.midX / 340), y = Double(frame.midY / 340)
                    guard frame.minX >= 15.99, frame.maxX <= 324.01, frame.maxY <= 340_000,
                          PaperBoardGeometry.limit.contains(x), PaperBoardGeometry.limit.contains(y) else {
                        throw PersonalStorageError.invalid
                    }
                    layer.at = LayerPoint(x: x, y: y)
                    placements[layer.id] = layer
                    bottom = max(bottom, frame.maxY)
                }
                row.removeAll(keepingCapacity: true)
            }
            for original in input {
                var layer = original
                let size = layer.rotatedSize(layer.logicalSize())
                guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
                    throw PersonalStorageError.invalid
                }
                if Double(size.width) > cell + 0.00001 {
                    layer.scale = max(0.25, layer.displayScale * cell / Double(size.width))
                }
                if Double(layer.rotatedSize(layer.logicalSize()).width) > cell + 0.01 {
                    // Wide artwork gets its own row instead of being clipped.
                    try flush()
                    guard columns > 1 else { throw PersonalStorageError.invalid }
                    try arrange([original], columns: 1)
                } else {
                    row.append(layer)
                }
            }
            try flush()
        }
        let notes = movable.filter(\.isText)
        let photos = movable.filter(\.isPhoto)
        let stickers = movable.filter(\.isSticker)
        let decoration = movable.filter(\.isDecoration)
        switch template {
        case .everyday:
            try arrange(notes, columns: 1)
            try arrange(photos,columns:columns(2))
            try arrange(stickers,columns:columns(3))
            try arrange(decoration,columns:columns(2))
        case .photos:
            try arrange(Array(photos.prefix(1)), columns: 1)
            try arrange(Array(photos.dropFirst()),columns:columns(2))
            try arrange(notes, columns: 1)
            try arrange(stickers,columns:columns(3))
            try arrange(decoration,columns:columns(2))
        case .collage:
            // Keep the author's content sequence, not a hard slot template.
            var group: [PersonalLayer] = []
            var groupColumns=1
            for item in movable {
                let next=item.isText ? 1:columns(2)
                if next != groupColumns {
                    try arrange(group,columns:groupColumns)
                    group.removeAll()
                    groupColumns=next
                }
                group.append(item)
            }
            try arrange(group,columns:groupColumns)
        }
        guard placements.count == movable.count else { throw PersonalStorageError.invalid }
        var result = page
        result.items = page.items.map { placements[$0.id] ?? $0 }
        if let ratio=page.paperRatio {return try JournalFixedLayout.fit(result,ratio:ratio)}
        return result
    }
}

struct JournalLayoutRequest: Identifiable {
    let id = UUID()
    let day: String
    let source: PersonalPage
}

@MainActor
struct JournalLayoutReview: View {
    let request: JournalLayoutRequest
    @ObservedObject var store: PersonalStore
    let theme: PaperTheme
    let apply: (PersonalPage) throws -> Void
    let applyArt: (PersonalPage,Set<UUID>,StickerArtRecipe?,[String:URL]) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var template: JournalLayoutTemplate = .everyday
    @State private var proposed: PersonalPage?
    @State private var variant=0
    @State private var error: String?
    @State private var artRequest: CanvasStickerArtRequest?
    @State private var artDraft:CanvasStickerArtDraft?
    @State private var saving=false
    @State private var renderedCount=0
    @State private var renderTotal=0
    @State private var saveTask:Task<Void,Never>?

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button("Cancel") { if saving {saveTask?.cancel()} else {dismiss()} }.frame(minHeight: 44)
                Spacer()
                Text("Preview layout").font(.headline)
                Spacer()
                Button("Apply") {
                    guard let proposed else { return }
                    if let artDraft {
                        saving=true;error=nil;renderedCount=0
                        renderTotal=artDraft.recipe == nil ? 0 : Set(proposed.items.filter{artDraft.selected.contains($0.id)}.map{$0.artOriginal ?? $0.sticker}).count
                        saveTask=Task {
                            do {
                                try await commitCanvasStickerArt(store:store,source:proposed,selected:artDraft.selected,recipe:artDraft.recipe,
                                    apply:{try applyArt(proposed,artDraft.selected,artDraft.recipe,$0)},progress:{renderedCount=$0})
                                saving=false;dismiss()
                            } catch {
                                saving=false
                                if !Task.isCancelled {self.error=error.localizedDescription}
                            }
                        }
                    } else {
                        do { try apply(proposed); dismiss() }
                        catch { self.error = error.localizedDescription }
                    }
                }.frame(minHeight: 44).disabled(proposed == nil || saving)
                    .accessibilityIdentifier("apply-auto-layout")
            }.padding(.horizontal, 20)
            HStack(spacing: 8) {
                ForEach(JournalLayoutTemplate.allCases) { choice in
                    Button {template=choice;variant=0} label: {
                        VStack(spacing: 5) {
                            MomentIcon(choice.icon, size: 23)
                            Text(MomentL10n.text(choice.rawValue)).font(.caption)
                        }.frame(maxWidth: .infinity, minHeight: 58)
                            .background(theme.tint.opacity(template == choice ? 0.8 : 0.15),
                                        in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain)
                        .accessibilityAddTraits(template == choice ? .isSelected : [])
                        .accessibilityIdentifier("layout-template-" + choice.rawValue)
                }
            }.padding(.horizontal, 20).disabled(saving)
            Button(MomentL10n.text("Rearrange")) {
                for offset in 1...2 {
                    let next=(variant+offset)%3
                    if let candidate=try? JournalAutoLayout.preview(request.source,template:template,variant:next),candidate != proposed {
                        proposed=candidate;variant=next;error=nil;return
                    }
                }
                error=MomentL10n.text("No other layout fits this content.")
            }.buttonStyle(.plain).font(.caption).disabled(saving || proposed==nil)
                .accessibilityIdentifier("layout-rearrange")
            if let proposed {
                if proposed.items.contains(where:{$0.isSticker && $0.locked != true}) {
                    Button {
                        let ids=Set(proposed.items.filter{$0.isSticker && $0.locked != true}.map(\.id))
                        let selection=artDraft?.selected ?? ids
                        artRequest=CanvasStickerArtRequest(day:request.day,source:proposed,initial:selection,allowed:ids,
                            initialRecipe:artDraft == nil ? .init():artDraft?.recipe)
                    } label: {
                        Label(MomentL10n.text("Art"),systemImage:"paintbrush.pointed").frame(minHeight:44)
                    }.buttonStyle(.plain).disabled(saving).accessibilityIdentifier("layout-art-open")
                }
                ScrollView {
                    let extent = proposed.boardExtent()
                    let board = PaperBoardGeometry(extent: extent, unit: 290 / max(1, extent.width))
                    JournalStaticCanvas(page: artDraft?.preview(on:proposed) ?? proposed, board: board,
                        visibleHeight: board.size.height, images:artDraft?.images ?? [:],store: store)
                        .padding(16)
                        .background {if let color=proposed.paperColor {color.color} else {PersonalPaper(theme:theme,finish:proposed.finish)}}
                        .frame(maxWidth: .infinity)
                }.scrollIndicators(.hidden)
                    .accessibilityIdentifier("auto-layout-preview")
            } else {
                Spacer()
            }
            if saving {
                HStack {
                    ProgressView()
                    Text("\(renderedCount) / \(renderTotal)").monospacedDigit()
                }.font(.caption).accessibilityIdentifier("layout-art-saving")
            }
            if let error { Text(error).font(.caption).foregroundStyle(.secondary).padding(.horizontal) }
            if request.source.items.contains(where: { $0.locked == true }) {
                Text("Locked objects stay in place.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(theme.ink)
        .padding(.vertical, 12)
        .background(Color(red: 0.997, green: 0.991, blue: 0.979).ignoresSafeArea())
        .sheet(item:$artRequest) { art in
            CanvasStickerArtReview(request:art,store:store,theme:theme,
                configure:{artDraft=$0}) {_,_,_ in throw PersonalStorageError.invalid}
        }
        .interactiveDismissDisabled(saving)
        .onDisappear {saveTask?.cancel()}
        .task(id: template) {
            do {
                proposed=try JournalAutoLayout.preview(request.source,template:template,variant:variant)
                error = nil
            } catch {
                proposed = nil
                self.error = error.localizedDescription
            }
        }
    }
}
