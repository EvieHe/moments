import SwiftUI
import UIKit

struct MemoryExcerpt: View {
    let entry: MemoryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !entry.photos.isEmpty {
                photoLayout
            }

            if !entry.text.isEmpty {
                Text(entry.text)
                    .font(Paper.body(19))
                    .foregroundStyle(Paper.ink)
                    .lineSpacing(7)
                    .multilineTextAlignment(.leading)
                    .lineLimit(5)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 9) {
                if let mood = entry.mood {
                    Text(mood.symbol)
                        .font(Paper.display(18))
                    Text(mood.label)
                        .font(Paper.body(12))
                }
                Spacer(minLength: 6)
                Text(entry.date.formatted(.dateTime.hour().minute()))
                    .font(Paper.latin(12))
                    .tracking(0.5)
            }
            .foregroundStyle(Paper.quiet)
        }
    }

    @ViewBuilder
    private var photoLayout: some View {
        if entry.photos.count == 1, let photo = entry.photos.first {
            LocalPhoto(filename: photo)
                .frame(height: 285)
                .frame(maxWidth: .infinity)
                .clipped()
        } else if entry.photos.count == 2 {
            HStack(alignment: .bottom, spacing: 7) {
                LocalPhoto(filename: entry.photos[0])
                    .frame(maxWidth: .infinity)
                    .frame(height: 264)
                    .clipped()
                LocalPhoto(filename: entry.photos[1])
                    .frame(width: 116, height: 197)
                    .clipped()
            }
        } else if let first = entry.photos.first {
            HStack(spacing: 7) {
                LocalPhoto(filename: first)
                    .frame(maxWidth: .infinity)
                    .frame(height: 278)
                    .clipped()
                VStack(spacing: 7) {
                    ForEach(Array(entry.photos.dropFirst().prefix(2).enumerated()), id: \.offset) { index, filename in
                        LocalPhoto(filename: filename)
                            .frame(width: 106, height: 135)
                            .clipped()
                            .overlay {
                                if entry.photos.count > 3 && index == 1 {
                                    Rectangle()
                                        .fill(.black.opacity(0.42))
                                        .overlay {
                                            Text("+\(entry.photos.count - 3)")
                                                .font(Paper.latin(33))
                                                .foregroundStyle(.white)
                                        }
                                }
                            }
                    }
                }
            }
        }
    }
}

struct MemoryTimeline: View {
    @EnvironmentObject private var store: NotebookStore
    @Binding var focusedEntry: MemoryEntry?
    @Binding var showingNearby: Bool
    @Binding var showingSettings: Bool

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                EditorialHeader(showingNearby: $showingNearby, showingSettings: $showingSettings)
                    .padding(.bottom, 25)

                HStack(alignment: .lastTextBaseline) {
                    Text("时光")
                        .font(Paper.display(31))
                        .foregroundStyle(Paper.ink)
                    Spacer()
                    Text(String(format: "%02d", store.entries.count))
                        .font(Paper.latin(18))
                        .foregroundStyle(Paper.accent)
                }
                .padding(.bottom, 35)

                if store.entries.isEmpty {
                    Hairline()
                    Text("从第一段回忆开始。")
                        .font(Paper.display(18))
                        .foregroundStyle(Paper.quiet)
                        .padding(.vertical, 50)
                }

                ForEach(Array(store.entries.enumerated()), id: \.element.id) { index, entry in
                    Button {
                        NotebookFeedback.softImpact()
                        focusedEntry = entry
                    } label: {
                        VStack(alignment: .leading, spacing: 19) {
                            Hairline()
                            HStack(alignment: .firstTextBaseline, spacing: 14) {
                                Text(entry.date.formatted(.dateTime.day()))
                                    .font(Paper.latin(50))
                                    .tracking(-2)
                                    .foregroundStyle(Paper.ink)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(entry.date.formatted(.dateTime.month(.wide).locale(Locale(identifier: "en_US"))))
                                        .font(Paper.latin(17))
                                    Text(entry.date.formatted(.dateTime.year()))
                                        .font(Paper.latin(12))
                                        .foregroundStyle(Paper.quiet)
                                }
                                .foregroundStyle(Paper.ink)
                                Spacer()
                            }
                            MemoryExcerpt(entry: entry)
                        }
                        .padding(.bottom, 38)
                    }
                    .buttonStyle(PaperPressStyle(scale: 0.988))
                    .pageReveal(delay: min(Double(index) * 0.03, 0.15))
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .watercolorPage()
    }
}

struct EntryDetail: View {
    @Environment(\.journalCapture) private var capture
    @Environment(\.dismiss) private var dismiss
    let entryID: UUID
    var onClose: (() -> Void)? = nil
    var onEdit: ((MemoryEntry) -> Void)? = nil

    var body: some View {
        if let capture {
            detail(capture)
        } else {
            JournalCaptureWorkspace(hasHome: false) { capture in
                detail(capture)
            }
        }
    }

    private func detail(_ capture: JournalCapture) -> some View {
        EntryDetailContent(entryID: entryID, capture: capture, close: onClose ?? { dismiss() }, onEdit: onEdit)
    }
}

private struct EntryDetailContent: View {
    @EnvironmentObject private var store: NotebookStore
    @EnvironmentObject private var exchange: SecureNearbyCoordinator
    let entryID: UUID
    let capture: JournalCapture
    let close: () -> Void
    let onEdit: ((MemoryEntry) -> Void)?
    @State private var isEditing = false
    @State private var confirmDelete = false
    @State private var showingPair = false

    private var entry: MemoryEntry? {
        store.entries.first(where: { $0.id == entryID })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let entry {
                    VStack(alignment: .leading, spacing: 22) {
                        HStack(alignment: .lastTextBaseline, spacing: 12) {
                            Text(entry.date.formatted(.dateTime.day()))
                                .font(Paper.latin(86))
                                .tracking(-4)
                                .foregroundStyle(Paper.ink)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.date.formatted(.dateTime.month(.wide).locale(Locale(identifier: "en_US"))))
                                    .font(Paper.latin(22))
                                Text(entry.date.formatted(.dateTime.year()))
                                    .font(Paper.latin(13))
                                    .foregroundStyle(Paper.quiet)
                            }
                            .foregroundStyle(Paper.ink)
                        }
                        .padding(.top, 12)

                        Hairline()

                        ForEach(entry.photos, id: \.self) { name in
                            Button {
                                NotebookFeedback.softImpact()
                                guard let data = try? Data(contentsOf: store.photoURL(name), options: .mappedIfSafe),
                                      let image = UIImage(data: data) else {
                                    store.message = "无法读取这张照片。"
                                    return
                                }
                                capture.showPhoto(CapturePhoto(data: data, image: image),
                                                  day: JournalDay.key(entry.date), fromEditor: false, thumbnail: "detail-" + name)
                            } label: {
                                LocalPhoto(filename: name)
                                    .frame(height: 352)
                                    .frame(maxWidth: .infinity)
                                    .clipped()
                            }
                            .buttonStyle(PaperPressStyle(scale: 0.99))
                            .journalCaptureRegion(.thumbnail("detail-" + name))
                            .accessibilityLabel("查看照片")
                            .pageReveal()
                        }

                        if let mood = entry.mood {
                            Text(mood.symbol + "  " + mood.label)
                                .font(Paper.display(16))
                                .foregroundStyle(Paper.accent)
                        }

                        Text(entry.text)
                            .font(Paper.body(20))
                            .foregroundStyle(Paper.ink)
                            .lineSpacing(9)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 42)
                }
            }
            .scrollIndicators(.hidden)
            .watercolorPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { close() } label: {
                        Image(systemName: "xmark")
                    }
                    .tint(Paper.ink)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if let entry, store.canEdit(entry) {
                        Button("编辑") {
                            if let onEdit { onEdit(entry) }
                            else { isEditing = true }
                        }
                            .tint(Paper.ink)
                    }
                    if let entry, store.canEdit(entry) {
                        Button("分享") {
                            guard exchange.isPaired else { showingPair = true; return }
                            do { try exchange.shareMemory(entryID) }
                            catch { store.message = error.localizedDescription }
                        }
                        .tint(Paper.accent)
                        Menu {
                            Button("删除记录", role: .destructive) {
                                confirmDelete = true
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .foregroundStyle(Paper.ink)
                        }
                    }
                }
            }
            .sheet(isPresented: $showingPair) { NearbyPairingView() }
            .sheet(isPresented: $isEditing) {
                if let entry {
                    EntryEditor(entry: entry, initialDate: entry.date)
                        .environment(\.journalCapture, nil)
                }
            }
            .confirmationDialog("删除这段回忆？", isPresented: $confirmDelete) {
                Button("删除", role: .destructive) {
                    if let entry {
                        do {
                            try store.delete(entry)
                            close()
                        } catch {
                            store.message = error.localizedDescription
                        }
                    }
                }
            }
        }
    }
}
