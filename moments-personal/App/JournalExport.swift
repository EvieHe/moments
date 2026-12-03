import SwiftUI
import UIKit

struct JournalSharedFile: Identifiable {
    let url: URL
    var id: URL { url }
}

struct JournalShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            let folder = url.deletingLastPathComponent()
            if folder.lastPathComponent.hasPrefix("MomentsExport-") {
                try? FileManager.default.removeItem(at: folder)
            }
        }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct JournalMonthPicker: View {
    @Binding var date: Date
    private var calendar: Calendar { PersonalDay.calendar }
    private var year: Int { calendar.component(.year, from: date) }
    private var month: Int { calendar.component(.month, from: date) }
    private var thisYear: Int { calendar.component(.year, from: .now) }

    var body: some View {
        HStack {
            Picker("Month", selection: Binding(get: { month }, set: { set(year: year, month: $0) })) {
                ForEach(1...12, id: \.self) { value in
                    Text(calendar.monthSymbols[value-1]).tag(value)
                }
            }.pickerStyle(.wheel)
            Picker("Year", selection: Binding(get: { year }, set: { set(year: $0, month: month) })) {
                ForEach(min(1900, year)...thisYear, id: \.self) { Text(String($0)).tag($0) }
            }.pickerStyle(.wheel)
        }
    }
    private func set(year: Int, month: Int) {
        if let value = calendar.date(from: DateComponents(year: year, month: month, day: 1)) {
            date = min(value, .now)
        }
    }
}

private struct JournalExportPaper: View {
    let day: String
    let page: PersonalPage
    let theme: PaperTheme
    let images: [String: UIImage]
    var body: some View {
        let extent = PaperBoardGeometry.extent(page.items)
        let board = PaperBoardGeometry(extent: extent, unit: 340 / max(1, extent.width))
        VStack(alignment: .leading, spacing: 12) {
            Text(day == PersonalDay.today ? "TODAY" : PersonalDay.label(day).uppercased())
                .font(.caption2.weight(.semibold)).tracking(2).foregroundStyle(theme.ink)
            InkTitle(text: PersonalDay.date(day)?.formatted(.dateTime.weekday(.wide).locale(PersonalDay.displayLocale)) ?? day, finish: page.finish)
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(page.items) { item in
                    let image = images[item.sticker]
                    let aspect = image.map { Double($0.size.width / max(1, $0.size.height)) } ?? 1
                    let size = item.logicalSize(aspect: aspect)
                    PaperObjectArt(layer: item, image: image, unit: board.unit)
                        .frame(width: size.width * board.unit, height: size.height * board.unit, alignment: .top)
                        .rotationEffect(.degrees(item.angle))
                        .position(board.local(item.at))
                }
            }.frame(width: board.size.width, height: board.size.height)
        }
        .padding(.horizontal, 25).padding(.top, 16).padding(.bottom, 40)
        .frame(width: 390, alignment: .leading)
        .background { PersonalPaper(theme: theme, finish: page.finish) }
    }
}

@MainActor
enum JournalExport {
    static func make(day: String, page: PersonalPage, theme: PaperTheme, images: [String: UIImage], pdf: Bool) throws -> URL {
        let renderer = ImageRenderer(content: JournalExportPaper(day: day, page: page, theme: theme, images: images))
        let extent = PaperBoardGeometry.extent(page.items)
        let height = extent.height * 340 / max(1, extent.width)
        renderer.scale = min(2, 12000 / max(1, height + 150))
        guard let image = renderer.uiImage else { throw PersonalStorageError.invalid }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("MomentsExport-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(day + (pdf ? ".pdf" : ".png"))
        if pdf {
            let width: CGFloat = 390
            let total = image.size.height * width / max(1, image.size.width)
            let height: CGFloat = min(842, max(1, total))
            let document = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: width, height: height))
            try document.writePDF(to: url) { context in
                var y: CGFloat = 0
                while y < total {
                    context.beginPage()
                    image.draw(in: CGRect(x: 0, y: -y, width: width, height: total))
                    y += height
                }
            }
        } else {
            guard let data = image.pngData() else { throw PersonalStorageError.invalid }
            try data.write(to: url, options: .atomic)
        }
        return url
    }
}
