import SwiftUI
import PhotosUI
import UIKit

struct EntryEditor: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var textFocused: Bool

    let entry: MemoryEntry?
    let fulfillingWishID: UUID?
    @State private var text: String
    @State private var date: Date
    @State private var mood: NotebookMood?
    @State private var keptPhotos: [String]
    @State private var newPhotos: [Data] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isImporting = false

    init(entry: MemoryEntry?, initialDate: Date, fulfillingWishID: UUID? = nil) {
        self.entry = entry
        self.fulfillingWishID = fulfillingWishID
        _text = State(initialValue: entry?.text ?? "")
        _date = State(initialValue: entry?.date ?? initialDate)
        _mood = State(initialValue: entry?.mood)
        _keptPhotos = State(initialValue: entry?.photos ?? [])
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text(entry == nil ? "写下此刻" : "编辑回忆")
                        .font(Paper.display(32))
                        .foregroundStyle(Paper.ink)
                        .padding(.top, 14)

                    Hairline()
                    DatePicker("日期", selection: $date, displayedComponents: .date)
                        .font(Paper.display(16))
                        .tint(Paper.accent)

                    photoPicker

                    ZStack(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("这一刻……")
                                .font(Paper.display(18))
                                .foregroundStyle(Paper.quiet.opacity(0.75))
                                .padding(.top, 11)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                        TextEditor(text: $text)
                            .focused($textFocused)
                            .font(Paper.display(20))
                            .foregroundStyle(Paper.ink)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 220)
                            .accessibilityIdentifier("editor.text")
                    }
                    .padding(10)
                    .watercolorSurface(radius: 15)

                    Hairline()

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 18) {
                            ForEach(NotebookMood.allCases) { item in
                                Button {
                                    NotebookFeedback.selection()
                                    textFocused = false
                                    withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82)) {
                                        mood = mood == item ? nil : item
                                    }
                                } label: {
                                    VStack(spacing: 6) {
                                        Text(item.symbol)
                                            .font(Paper.display(25))
                                        Text(item.label)
                                            .font(.system(size: 11))
                                    }
                                    .foregroundStyle(mood == item ? Paper.accent : Paper.quiet)
                                    .frame(width: 46, height: 54)
                                    .watercolorSelection(mood == item, radius: 12)
                                    .scaleEffect(mood == item && !reduceMotion ? 1.12 : 1)
                                }
                                .buttonStyle(PaperPressStyle(scale: 0.93))
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 35)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .watercolorPage()
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                        .foregroundStyle(Paper.quiet)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        do {
                            try store.save(text: text, date: date, mood: mood,
                                           keepingPhotos: keptPhotos, newPhotos: newPhotos,
                                           editing: entry, fulfilling: fulfillingWishID)
                            NotebookFeedback.success()
                            dismiss()
                        } catch { store.message = error.localizedDescription }
                    }
                    .foregroundStyle(Paper.accent)
                    .fontWeight(.semibold)
                    .disabled(isImporting || (text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                              && keptPhotos.isEmpty && newPhotos.isEmpty))
                    .accessibilityIdentifier("editor.save")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { textFocused = false }
                        .foregroundStyle(Paper.accent)
                }
            }
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                await importPhotos(items)
                pickerItems = []
            }
        }
    }

    private var photoPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !keptPhotos.isEmpty || !newPhotos.isEmpty {
                selectedPhotoStrip
            }
            PhotosPicker(selection: $pickerItems,
                         maxSelectionCount: max(1, 5 - keptPhotos.count - newPhotos.count),
                         matching: .images) {
                HStack(spacing: 10) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 18, weight: .ultraLight))
                    Text("添加照片")
                        .font(Paper.display(16))
                    if isImporting { ProgressView().padding(.leading, 6) }
                    Spacer()
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .light))
                }
                .foregroundStyle(Paper.ink)
                .padding(18)
                .watercolorSurface(radius: 12)
            }
            .buttonStyle(.plain)
            .disabled(isImporting || keptPhotos.count + newPhotos.count >= 5)
        }
    }

    private var selectedPhotoStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(keptPhotos, id: \.self) { name in
                    photoThumb {
                        LocalPhoto(filename: name, corner: 4)
                            .frame(width: 135, height: 156)
                            .clipped()
                    } onRemove: {
                        removeKeptPhoto(name)
                    }
                }
                ForEach(newPhotos.indices, id: \.self) { index in
                    photoThumb {
                        Group {
                            if let image = UIImage(data: newPhotos[index]) {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: 135, height: 156)
                        .clipped()
                    } onRemove: {
                        removeNewPhoto(index)
                    }
                }
            }
        }
    }

    private func removeKeptPhoto(_ name: String) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            keptPhotos.removeAll { $0 == name }
        }
        NotebookFeedback.selection()
    }

    private func removeNewPhoto(_ index: Int) {
        guard newPhotos.indices.contains(index) else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            newPhotos.remove(at: index)
        }
        NotebookFeedback.selection()
    }

    private func photoThumb<Content: View>(@ViewBuilder content: () -> Content,
                                           onRemove: @escaping () -> Void) -> some View {
        content()
            .overlay(alignment: .topTrailing) {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Paper.ink)
                        .frame(width: 29, height: 29)
                        .background(Paper.canvas.opacity(0.92), in: Circle())
                }
                .padding(7)
            }
    }

    @MainActor
    private func importPhotos(_ items: [PhotosPickerItem]) async {
        isImporting = true
        defer { isImporting = false }
        for item in items.prefix(max(0, 5 - keptPhotos.count - newPhotos.count)) {
            do {
                guard let raw = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: raw),
                      let data = Self.downsampleJPEG(image) else { continue }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                    newPhotos.append(data)
                }
                NotebookFeedback.selection()
            } catch {
                store.message = "照片读取失败，请重新选择。"
            }
        }
    }

    private static func downsampleJPEG(_ image: UIImage) -> Data? {
        let maxSide: CGFloat = 1800
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let targetSize = CGSize(width: max(1, image.size.width * scale),
                                height: max(1, image.size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: 0.83)
    }
}
