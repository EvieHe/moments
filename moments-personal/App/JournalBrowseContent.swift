import SwiftUI
import UIKit

/// A journal is a date's composition, never a synonym for a library sticker.
/// The calendar is an index; the timeline is a compact editorial selection;
/// a cover fits the actual authored composition. None of these write data.
enum JournalBrowseContent {
    static func calendarMark(_ page: PersonalPage) -> PersonalLayer? {
        page.layers.first { $0.id == page.representative } ??
            page.layers.first ?? page.items.first(where: \.isPhoto)
    }

    static func timelineMedia(_ page: PersonalPage) -> [PersonalLayer] {
        var result: [PersonalLayer] = []
        var seen = Set<String>()
        func add(_ item: PersonalLayer?) {
            guard let item, result.count < 3, !item.isText,
                  seen.insert(item.sticker).inserted else { return }
            result.append(item)
        }
        add(calendarMark(page))
        // A real photo and a cutout convey different parts of the memory.
        // Prefer variety, then keep the actual document's stable order.
        add(page.items.first { $0.isPhoto && !seen.contains($0.sticker) })
        for item in page.items where !item.isText { add(item) }
        return result
    }

    static func coverBoard(_ page: PersonalPage, available: CGSize) -> PaperBoardGeometry {
        let extent = PaperBoardGeometry.extent(page.items)
        let unit = min(1, max(0.000001, min(available.width / max(1, extent.width),
                                          available.height / max(1, extent.height))))
        return PaperBoardGeometry(extent: extent, unit: unit)
    }
}

@MainActor
struct JournalDayMark: View {
    let page: PersonalPage
    let theme: PaperTheme
    let store: PersonalStore
    let draft: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.white.opacity(0.6))
            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(theme.ink.opacity(draft ? 0.65 : 0.23),
                              style: StrokeStyle(lineWidth: 0.7, dash: draft ? [2, 2] : []))
            if let item = JournalBrowseContent.calendarMark(page) {
                JournalThumbnail(store: store, key: item.sticker, tier: .small, showProgress: false) { image in
                    if item.isSticker {
                        PersonalCutout(image: image, whiteEdge: item.whiteEdge, edge: item.displayEdge,
                                       width: min(1.4, item.displayEdgeWidth), hasShadow: false)
                    } else {
                        Image(uiImage: image).resizable().scaledToFit()
                    }
                }.frame(width: 19, height: 17)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Capsule().fill(theme.ink.opacity(0.55)).frame(width: 12, height: 1)
                    Capsule().fill(theme.ink.opacity(0.35)).frame(width: 9, height: 1)
                    Capsule().fill(theme.ink.opacity(0.35)).frame(width: 11, height: 1)
                }
            }
        }
        .frame(width: 24, height: 22)
        .accessibilityHidden(true)
    }
}

@MainActor
struct JournalMomentArt: View {
    let page: PersonalPage
    let theme: PaperTheme
    let store: PersonalStore

    var body: some View {
        let media = JournalBrowseContent.timelineMedia(page)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 5)
                .fill(Color.white.opacity(0.6))
                .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(theme.ink.opacity(0.15), lineWidth: 0.7) }
                .shadow(color: .black.opacity(0.035), radius: 2, y: 1)
            if media.isEmpty {
                // A text-only journal is still a journal; no fake photograph.
                VStack(alignment: .leading, spacing: 5) {
                    ForEach([45.0, 54.0, 36.0], id: \.self) { width in
                        Capsule().fill(theme.ink.opacity(0.24)).frame(width: width, height: 1.5)
                    }
                }.position(x: 56, y: 43)
            } else {
                ForEach(Array(media.enumerated()), id: \.element.id) { index, item in
                    let slot = slot(index, count: media.count)
                    JournalThumbnail(store: store, key: item.sticker, tier: .medium, showProgress: false) { image in
                        let aspect = Double(image.size.width / max(1, image.size.height))
                        let logical = item.logicalSize(aspect: aspect)
                        let unit = min(slot.width / max(1, logical.width), slot.height / max(1, logical.height))
                        PaperObjectArt(layer: item, image: image, unit: unit)
                            .frame(width: logical.width * unit, height: logical.height * unit)
                    }
                    .frame(width: slot.width, height: slot.height)
                    .rotationEffect(.degrees(media.count == 1 ? 0 : index == 0 ? -5 : index == 1 ? 5 : -3))
                    .position(x: slot.midX, y: slot.midY)
                }
            }
        }
        .frame(width: 112, height: 88)
        .accessibilityHidden(true)
    }

    private func slot(_ index: Int, count: Int) -> CGRect {
        if count == 1 { return CGRect(x: 17, y: 10, width: 78, height: 68) }
        if count == 2 {
            return index == 0 ? CGRect(x: 6, y: 11, width: 56, height: 62) :
                                CGRect(x: 55, y: 25, width: 51, height: 54)
        }
        switch index {
        case 0: return CGRect(x: 5, y: 13, width: 57, height: 62)
        case 1: return CGRect(x: 61, y: 5, width: 46, height: 43)
        default: return CGRect(x: 60, y: 43, width: 46, height: 40)
        }
    }
}
