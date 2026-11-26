import SwiftUI

struct MemoryExcerpt: View {
    let entry: MemoryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            if !entry.photos.isEmpty { photoLayout }
            if !entry.text.isEmpty {
                Text(entry.text)
                    .font(Paper.display(17))
                    .foregroundStyle(Paper.ink)
                    .lineSpacing(6)
                    .multilineTextAlignment(.leading)
                    .lineLimit(5)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 10) {
                if let mood = entry.mood {
                    Text(mood.symbol)
                        .font(Paper.display(19))
                }
                Text(entry.date.formatted(.dateTime.hour().minute()))
                    .font(.system(size: 11, weight: .light, design: .serif))
                    .tracking(1)
            }
            .foregroundStyle(Paper.quiet)
        }
    }

    @ViewBuilder
    private var photoLayout: some View {
        if entry.photos.count == 1, let first = entry.photos.first {
            LocalPhoto(filename: first, corner: 4)
                .frame(height: 245)
                .clipped()
        } else if entry.photos.count == 2 {
            HStack(spacing: 7) {
                ForEach(entry.photos, id: \.self) { name in
                    LocalPhoto(filename: name, corner: 4)
                        .frame(maxWidth: .infinity)
                        .frame(height: 210)
                        .clipped()
                }
            }
        } else if let first = entry.photos.first {
            HStack(spacing: 7) {
                LocalPhoto(filename: first, corner: 4)
                    .frame(maxWidth: .infinity)
                    .frame(height: 270)
                    .clipped()
                VStack(spacing: 7) {
                    ForEach(Array(entry.photos.dropFirst().prefix(2)), id: \.self) { name in
                        LocalPhoto(filename: name, corner: 4)
                            .frame(width: 112, height: 131)
                            .clipped()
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

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                HStack {
                    Text("时光")
                        .font(Paper.display(43))
                        .foregroundStyle(Paper.ink)
                    Spacer()
                    Button {
                        NotebookFeedback.softImpact()
                        showingNearby = true
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 19, weight: .ultraLight))
                            .foregroundStyle(Paper.ink)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(PaperPressStyle())
                    .accessibilityLabel("靠近同步")
                }
                .padding(.top, 30)
                .padding(.bottom, 12)

                if store.entries.isEmpty {
                    Text("日子会慢慢写满。")
                        .font(Paper.display(19))
                        .foregroundStyle(Paper.quiet)
                        .padding(.top, 60)
                }
                ForEach(Array(store.entries.enumerated()), id: \.element.id) { index, entry in
                    Button {
                        NotebookFeedback.softImpact()
                        focusedEntry = entry
                    } label: {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack(alignment: .firstTextBaseline, spacing: 11) {
                                Text(entry.date.formatted(.dateTime.day()))
                                    .font(Paper.display(36))
                                Text(entry.date.formatted(.dateTime.year().month(.wide).locale(Locale(identifier: "zh_CN"))))
                                    .font(.system(size: 12))
                                    .foregroundStyle(Paper.quiet)
                                Spacer()
                            }
                            .foregroundStyle(Paper.ink)
                            MemoryExcerpt(entry: entry)
                        }
                    }
                    .buttonStyle(PaperPressStyle(scale: 0.985))
                    .pageReveal(delay: min(Double(index) * 0.035, 0.18))
                    Hairline()
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(Paper.background)
    }
}

struct EntryDetail: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.dismiss) private var dismiss
    let entryID: UUID
    @State private var isEditing = false
    @State private var confirmDelete = false
    @State private var preview: PhotoSelection?

    private var entry: MemoryEntry? { store.entries.first(where: { $0.id == entryID }) }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let entry {
                    VStack(alignment: .leading, spacing: 22) {
                        Text(entry.date.formatted(.dateTime.year().month(.wide).day().locale(Locale(identifier: "zh_CN"))))
                            .font(Paper.display(30))
                            .foregroundStyle(Paper.ink)
                        Hairline()
                        if let mood = entry.mood {
                            Text(mood.symbol + "  " + mood.label)
                                .font(Paper.display(17))
                                .foregroundStyle(Paper.quiet)
                        }
                        ForEach(entry.photos, id: \.self) { name in
                            Button {
                                NotebookFeedback.softImpact()
                                preview = PhotoSelection(filename: name)
                            } label: {
                                LocalPhoto(filename: name, corner: 3)
                                    .frame(height: 310)
                                    .frame(maxWidth: .infinity)
                                    .clipped()
                            }
                            .buttonStyle(PaperPressStyle(scale: 0.99))
                            .accessibilityLabel("查看照片")
                            .pageReveal()
                        }
                        Text(entry.text)
                            .font(Paper.display(18))
                            .foregroundStyle(Paper.ink)
                            .lineSpacing(8)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(25)
                }
            }
            .scrollIndicators(.hidden)
            .background(Paper.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .tint(Paper.ink)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if let entry, store.canEdit(entry) {
                        Button("编辑") { isEditing = true }
                            .tint(Paper.ink)
                    }
                    Menu {
                        if let entry, store.canEdit(entry) {
                            Button("删除记录", role: .destructive) { confirmDelete = true }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundStyle(Paper.ink)
                    }
                }
            }
            .fullScreenCover(item: $preview) { item in
                PhotoLightbox(filename: item.filename)
            }
            .sheet(isPresented: $isEditing) {
                if let entry {
                    EntryEditor(entry: entry, initialDate: entry.date)
                }
            }
            .confirmationDialog("删除这段回忆？", isPresented: $confirmDelete) {
                Button("删除", role: .destructive) {
                    if let entry {
                        do { try store.delete(entry); dismiss() }
                        catch { store.message = error.localizedDescription }
                    }
                }
            }
        }
    }
}
