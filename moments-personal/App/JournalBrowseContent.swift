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
            guard let item, result.count < 3, item.hasMedia,
                  seen.insert(item.sticker).inserted else { return }
            result.append(item)
        }
        add(calendarMark(page))
        // A real photo and a cutout convey different parts of the memory.
        // Prefer variety, then keep the actual document's stable order.
        add(page.items.first { $0.isPhoto && !seen.contains($0.sticker) })
        for item in page.items where item.hasMedia { add(item) }
        return result
    }

    static func startsMonth(_ day: String, previous: String?) -> Bool {
        guard let previous else { return true }
        return day.prefix(7) != previous.prefix(7)
    }

    /// Only Timeline uses these heights; calendar marks and banners stay fixed.
    static func editorialHeight(_ items: [PersonalLayer]) -> CGFloat {
        guard !items.isEmpty else { return 0 }
        if let photo = items.first(where: \.isPhoto) {
            if items.count > 1 { return 150 }
            let aspect = max(0.25, min(4, photo.logicalAspect))
            return min(192, max(96, 188 / aspect))
        }
        return items.count == 1 ? 86 : 110
    }

    static func bannerMedia(_ page: PersonalPage) -> [PersonalLayer] {
        var seen = Set<String>()
        let preferred = [calendarMark(page)].compactMap { $0 } + page.items.filter { $0.isSticker }
        let stickers = preferred.filter { $0.isSticker && seen.insert($0.sticker).inserted }
        if !stickers.isEmpty { return Array(stickers.prefix(4)) }
        return timelineMedia(page)
    }

    static func coverSize(_ viewport: CGSize) -> CGSize {
        CGSize(width: max(1, viewport.width - 40), height: max(1, viewport.height - 16))
    }

    // Browse is a different projection from the actual paper: card edges are
    // intentionally suppressed here, never rewritten on the saved layer.
    static func browseEdge(_ item: PersonalLayer) -> StickerEdge {
        item.displayEdge == .card ? .white : item.displayEdge
    }

    /// A long narrow journal gets a readable first viewport; broad freeform
    /// compositions still fit as a whole. This projection never rewrites items.
    static func coverPreviewBoard(_ page: PersonalPage, available: CGSize) -> PaperBoardGeometry {
        let full = coverBoard(page, available: available)
        guard page.paperRatio == nil,!page.items.isEmpty, available.width > 0, available.height > 0 else { return full }
        let widthUnit = min(1, available.width / max(1, full.extent.width))
        guard full.unit < 0.65, widthUnit >= 0.65, full.unit < widthUnit * 0.72 else { return full }
        let occupied = PaperBoardGeometry.fitted(page.items)
        let height = available.height / widthUnit
        let top = max(full.extent.minY, min(occupied.minY, full.extent.maxY - height))
        let crop = CGRect(x: full.extent.minX, y: top, width: full.extent.width, height: height)
        return PaperBoardGeometry(extent: crop, unit: widthUnit)
    }

    static func coverBoard(_ page: PersonalPage, available: CGSize) -> PaperBoardGeometry {
        let extent = page.boardExtent()
        let unit = min(1, max(0.000001, min(available.width / max(1, extent.width),
                                          available.height / max(1, extent.height))))
        return PaperBoardGeometry(extent: extent, unit: unit)
    }
}

struct CalendarWeekRules: View {
    let ink: Color
    var body: some View {
        Canvas { context, size in
            var lines = Path()
            for row in 0...6 {
                let y = CGFloat(row) * size.height / 6
                lines.move(to: CGPoint(x: 0, y: y))
                lines.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(lines, with: .color(ink.opacity(0.38)), lineWidth: 0.85)
        }
    }
}

@MainActor
struct JournalDayMark: View {
    let page: PersonalPage
    let theme: PaperTheme
    let store: PersonalStore
    let draft: Bool
    var enlarged = false

    var body: some View {
        ZStack {
            if let item = JournalBrowseContent.calendarMark(page) {
                JournalThumbnail(store: store, key: item.sticker, tier: .small, showProgress: false) { image in
                    if item.isSticker {
                        PersonalCutout(image: image, whiteEdge: item.whiteEdge, edge: JournalBrowseContent.browseEdge(item),
                                       width: min(1.4, item.displayEdgeWidth), hasShadow: false)
                            .compositingGroup()
                            .shadow(color: .black.opacity(enlarged ? 0.12 : 0), radius: 1.25, x: 0, y: 1)
                    } else {
                        Image(uiImage: image).resizable().scaledToFit()
                    }
                }.frame(maxWidth: enlarged ? .infinity : 38, maxHeight: enlarged ? .infinity : 34)
            } else if draft {
                Circle().strokeBorder(theme.ink, lineWidth: 1).frame(width: 6, height: 6)
            } else {
                Circle().fill(theme.ink).frame(width: 4, height: 4)
            }
        }
        .frame(maxWidth: enlarged ? .infinity : 40, maxHeight: enlarged ? .infinity : 37)
        .frame(width: enlarged ? nil : 40, height: enlarged ? nil : 37)
        .overlay(alignment: .bottomTrailing) {
            if draft && JournalBrowseContent.calendarMark(page) != nil {
                Circle().strokeBorder(theme.ink, lineWidth: 0.8).frame(width: 5, height: 5)
            }
        }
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
        GeometryReader { geometry in
            let factor = min(geometry.size.width / 112, geometry.size.height / 88)
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(Array(media.enumerated()), id: \.element.id) { index, item in
                    let base = slot(index, count: media.count)
                    let slot = CGRect(x: base.minX * factor, y: base.minY * factor,
                                      width: base.width * factor, height: base.height * factor)
                    JournalThumbnail(store: store, key: item.sticker, tier: .medium, showProgress: false) { image in
                        if item.isSticker {
                            PersonalCutout(image: image, edge: JournalBrowseContent.browseEdge(item),
                                           width: min(1.5, item.displayEdgeWidth), hasShadow: false)
                        } else {
                            Image(uiImage: image).resizable().scaledToFit()
                        }
                    }
                    .frame(width: slot.width, height: slot.height)
                    .position(x: slot.midX, y: slot.midY)
                }
            }
            .frame(width: 112 * factor, height: 88 * factor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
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

@MainActor
struct JournalStickerStrip: View {
    let items: [PersonalLayer]
    let store: PersonalStore
    var contactShadow = false
    var stacked = false
    var body: some View {
        GeometryReader { geometry in
            let count = max(1, items.count)
            let width = min(geometry.size.height * 1.12, geometry.size.width / (1 + CGFloat(count - 1) * 0.78))
            let columns = stacked ? min(2,count):count
            let rows = stacked ? (count+columns-1)/columns:1
            let tile = stacked ? min(geometry.size.width*0.52,geometry.size.height/CGFloat(rows)*1.35):width
            ZStack {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    JournalThumbnail(store: store, key: item.sticker, tier: .medium, showProgress: false) { image in
                        if item.isSticker {
                            PersonalCutout(image: image, edge: JournalBrowseContent.browseEdge(item),
                                           width: min(1.4, item.displayEdgeWidth), hasShadow: false)
                                    .compositingGroup()
                                    .shadow(color: .black.opacity(contactShadow ? 0.10 : 0), radius: 1.5, x: 0, y: 1)
                        } else {
                            Image(uiImage: image).resizable().scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                        }
                    }
                    .frame(width:tile,height:stacked ? tile:geometry.size.height*0.87)
                    .rotationEffect(.degrees(index.isMultiple(of: 2) ? -4 : 5))
                    .offset(x:stacked ? (CGFloat(index%columns)-CGFloat(min(columns,count-(index/columns)*columns)-1)/2)*tile*0.64 : (CGFloat(index)-CGFloat(count-1)/2)*width*0.78,
                            y:stacked ? (CGFloat(index/columns)-CGFloat(rows-1)/2)*tile*0.60:0)
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
        }.accessibilityHidden(true)
    }
}

@MainActor
struct JournalEditorialArt: View {
    let items: [PersonalLayer]
    let store: PersonalStore
    var body: some View {
        GeometryReader { geometry in
            if let photo = items.first(where: { $0.isPhoto }) {
                let rest = items.filter { $0.id != photo.id }
                HStack(spacing: 10) {
                    JournalThumbnail(store: store, key: photo.sticker, tier: .medium, showProgress: false) { image in
                        Image(uiImage: image).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .frame(width: rest.isEmpty ? geometry.size.width : geometry.size.width * 0.59,
                           height: geometry.size.height, alignment: .leading)
                    if !rest.isEmpty {
                        VStack(spacing: -8) {
                            ForEach(rest) { item in
                                JournalThumbnail(store: store, key: item.sticker, tier: .medium, showProgress: false) { image in
                                    if item.isSticker {
                                        PersonalCutout(image: image, edge: JournalBrowseContent.browseEdge(item), width: min(1.4, item.displayEdgeWidth), hasShadow: false)
                                    } else { Image(uiImage: image).resizable().scaledToFit() }
                                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
                    }
                }
            } else if let item = items.first, items.count == 1 {
                JournalThumbnail(store: store, key: item.sticker, tier: .medium, showProgress: false) { image in
                    PersonalCutout(image: image, edge: JournalBrowseContent.browseEdge(item),
                                   width: min(1.4, item.displayEdgeWidth), hasShadow: false)
                }
                .frame(width: min(geometry.size.width, 116), height: geometry.size.height)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                JournalStickerStrip(items: items, store: store)
            }
        }.accessibilityHidden(true)
    }
}
