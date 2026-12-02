import SwiftUI
import PhotosUI
import UIKit
import AVFoundation

struct EntryEditor: View {
    @Environment(\.journalCapture) private var capture
    @Environment(\.dismiss) private var dismiss
    let entry: MemoryEntry?
    let initialDate: Date
    var fulfillingWishID: UUID? = nil
    var onClose: (() -> Void)? = nil

    var body: some View {
        if let capture {
            form(capture)
        } else {
            JournalCaptureWorkspace(hasHome: false) { capture in
                form(capture)
            }
        }
    }

    private func form(_ capture: JournalCapture) -> some View {
        EntryEditorForm(entry: entry, initialDate: initialDate, fulfillingWishID: fulfillingWishID,
                        capture: capture, close: onClose ?? { dismiss() })
    }
}

private struct EntryEditorForm: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var textFocused: Bool

    let entry: MemoryEntry?
    let fulfillingWishID: UUID?
    @ObservedObject var capture: JournalCapture
    let close: () -> Void
    @State private var text: String
    @State private var date: Date
    @State private var mood: NotebookMood?
    @State private var keptPhotos: [String]
    @State private var newPhotos: [Data] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isImporting = false

    @State private var camera = false
    @State private var confirmClose = false

    private var hasRecordContent: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !keptPhotos.isEmpty || !newPhotos.isEmpty
    }

    private var hasUnsavedRecord: Bool {
        if let entry {
            return text != entry.text || mood != entry.mood || keptPhotos != entry.photos
                || !newPhotos.isEmpty || !Calendar.current.isDate(date, inSameDayAs: entry.date)
        }
        return hasRecordContent
    }

    init(entry: MemoryEntry?, initialDate: Date, fulfillingWishID: UUID?,
         capture: JournalCapture, close: @escaping () -> Void) {
        self.entry = entry
        self.fulfillingWishID = fulfillingWishID
        self.capture = capture
        self.close = close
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

                    JournalDropPaper(capture: capture, day: JournalDay.key(date),
                                     text: $text, textFocus: $textFocused)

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
                                            .font(Paper.body(11))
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
                .background(CaptureScrollProbe { capture.registerScroller($0, for: .editorViewport) })
            }
            .journalCaptureRegion(.editorViewport)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .watercolorPage()
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(hasUnsavedRecord ? "取消" : "关闭") {
                        if hasUnsavedRecord { confirmClose = true }
                        else { close() }
                    }
                    .disabled(capture.saving || capture.canRetry)
                    .foregroundStyle(Paper.quiet)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        if saveRecord() { close() }
                    }
                    .foregroundStyle(Paper.accent)
                    .fontWeight(.semibold)
                    .disabled(capture.saving || capture.canRetry || isImporting || !hasRecordContent)
                    .accessibilityIdentifier("editor.save")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { textFocused = false }
                        .foregroundStyle(Paper.accent)
                }
            }
        }
        .interactiveDismissDisabled(hasUnsavedRecord || capture.saving || capture.canRetry)
        .confirmationDialog("关闭这次记录？", isPresented: $confirmClose, titleVisibility: .visible) {
            Button("放弃未保存的记录", role: .destructive) { close() }
        } message: {
            Text("已经贴进手帐的贴纸会保留。")
        }
        .fullScreenCover(isPresented: $camera) {
            RecordCamera { image in
                camera = false
                if let image, let data = Self.downsampleJPEG(image),
                   keptPhotos.count + newPhotos.count < 5 {
                    newPhotos.append(data)
                }
            }
            .ignoresSafeArea()
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                await importPhotos(items)
                pickerItems = []
            }
        }
    }

    private func saveRecord() -> Bool {
        do {
            try store.save(text: text, date: date, mood: mood, keepingPhotos: keptPhotos,
                           newPhotos: newPhotos, editing: entry, fulfilling: fulfillingWishID)
            NotebookFeedback.success()
            return true
        } catch {
            store.message = error.localizedDescription
            return false
        }
    }

    private func showPhoto(_ data: Data?, thumbnail: String) {
        guard let data, let image = UIImage(data: data) else {
            store.message = "无法读取这张照片。"
            return
        }
        textFocused = false
        capture.showPhoto(CapturePhoto(data: data, image: image), day: JournalDay.key(date), fromEditor: true, thumbnail: thumbnail) {
            guard saveRecord() else { return }
            capture.closePhoto()
            close()
        }
    }

    private func takePhoto() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            store.message = "当前设备无法拍照，可从相册选择。"
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            camera = true
        case .notDetermined:
            Task { @MainActor in
                if await AVCaptureDevice.requestAccess(for: .video) { camera = true }
                else { store.message = "可以在系统设置允许相机访问，或从相册选择。" }
            }
        default:
            store.message = "可以在系统设置允许相机访问，或从相册选择。"
        }
    }

    private var photoPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !keptPhotos.isEmpty || !newPhotos.isEmpty {
                selectedPhotoStrip
            }
            HStack(spacing: 12) {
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
                Button(action: takePhoto) {
                    Image(systemName: "camera")
                        .frame(width: 52, height: 52)
                        .watercolorSurface(radius: 12)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("拍照")
            }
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
                    } onOpen: {
                        showPhoto(try? Data(contentsOf: store.photoURL(name)), thumbnail: "editor-" + name)
                    } onRemove: {
                        removeKeptPhoto(name)
                    }
                    .journalCaptureRegion(.thumbnail("editor-" + name))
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
                    } onOpen: {
                        if newPhotos.indices.contains(index) { showPhoto(newPhotos[index], thumbnail: "import-\(index)") }
                    } onRemove: {
                        removeNewPhoto(index)
                    }
                    .journalCaptureRegion(.thumbnail("import-\(index)"))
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
                                           onOpen: @escaping () -> Void,
                                           onRemove: @escaping () -> Void) -> some View {
        Button(action: onOpen, label: content)
            .buttonStyle(.plain)
            .accessibilityLabel("查看照片")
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

private struct RecordCamera: UIViewControllerRepresentable {
    let finish: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let finish: (UIImage?) -> Void

        init(finish: @escaping (UIImage?) -> Void) { self.finish = finish }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            finish(info[.originalImage] as? UIImage)
        }
    }
}
