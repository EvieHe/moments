import SwiftUI
import UIKit

struct JournalPaper: View {
    let page: JournalPage
    let width: CGFloat
    let media: JournalMediaStore
    var preview = false
    var selected: UUID?
    var ghost: (CGRect, UIImage)?
    var animateInsertion = false
    var select: ((UUID?) -> Void)?
    var move: ((UUID, CGSize) -> Void)?
    var remove: ((UUID) -> Void)?
    var transparent = false
    @Namespace private var paperCoordinates
    @GestureState private var translation: CGSize = .zero
    @GestureState private var moving: UUID? = nil

    var body: some View {
        let ratio = width / JournalAutoPlacement.width
        ZStack(alignment: .topLeading) {
            if !transparent {
                Color(red: 1, green: 0.988, blue: 0.96)
                    .onTapGesture { select?(nil) }
                    .allowsHitTesting(select != nil)
            }
            ForEach(page.elements) { element in
                let offset = moving == element.id ? boundedTranslation(translation, for: element, ratio: ratio) : .zero
                layer(element)
                    .frame(width: element.rect.width * ratio, height: element.rect.height * ratio)
                    .overlay {
                        if selected == element.id || moving == element.id {
                            RoundedRectangle(cornerRadius: 3).strokeBorder(Paper.accent, lineWidth: 1)
                        }
                    }
                    .scaleEffect(element.scale)
                    .rotationEffect(.radians(Double(element.rotation)))
                    .position(x: element.rect.midX * ratio + offset.width,
                              y: element.rect.midY * ratio + offset.height)
                    .onTapGesture { select?(element.id) }
                    .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .named(paperCoordinates))
                        .updating($moving) { _, value, _ in value = element.id }
                        .updating($translation) { value, state, _ in state = value.translation }
                        .onEnded { value in
                            move?(element.id, CGSize(width: value.translation.width / ratio,
                                                     height: value.translation.height / ratio))
                        }, including: move != nil && selected == element.id && element.kind == .sticker ? .all : .subviews)
                    .gesture(holdToMove(element.id, ratio: ratio),
                             including: move != nil && selected != element.id && element.kind == .sticker ? .all : .subviews)
                    .allowsHitTesting(select != nil && element.kind == .sticker)
                    .accessibilityLabel(element.kind == .sticker ? Text("贴纸") : Text(element.text ?? "照片"))
                    .accessibilityActions {
                        if let select, element.kind == .sticker {
                            Button("选中贴纸") { select(element.id) }
                        }
                    }
                    .transition(animateInsertion ? .opacity : .identity)
            }
            if let remove, moving == nil, let selected,
               let element = page.elements.first(where: { $0.id == selected && $0.kind == .sticker }) {
                Button(role: .destructive) { remove(selected) } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Paper.paintInk)
                        .frame(width: 28, height: 28)
                        .background(.regularMaterial, in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("删除选中的贴纸")
                .accessibilityIdentifier("journal.sticker.delete")
                .position(x: min(max(22, element.occupied.maxX * ratio), width - 22),
                          y: max(22, element.occupied.minY * ratio - 12))
            }
            if let (rect, image) = ghost {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(width: rect.width * ratio, height: rect.height * ratio)
                    .opacity(0.55)
                    .position(x: rect.midX * ratio, y: rect.midY * ratio)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: width, height: (preview ? JournalAutoPlacement.segment : page.height) * ratio)
        .coordinateSpace(name: paperCoordinates)
        .clipped()
    }

    private func boundedTranslation(_ delta: CGSize, for element: JournalElement, ratio: CGFloat) -> CGSize {
        CGSize(width: min((JournalAutoPlacement.width - element.rect.maxX) * ratio,
                          max(-element.rect.minX * ratio, delta.width)),
               height: min((page.height - element.rect.maxY) * ratio,
                           max(-element.rect.minY * ratio, delta.height)))
    }

    private func holdToMove(_ id: UUID, ratio: CGFloat) -> some Gesture {
        LongPressGesture(minimumDuration: 0.30)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(paperCoordinates)))
            .updating($moving) { value, moving, _ in
                if case .second(true, _) = value { moving = id }
            }
            .updating($translation) { value, offset, _ in
                if case .second(true, let drag?) = value { offset = drag.translation }
            }
            .onEnded { value in
                guard case .second(true, let drag) = value else { return }
                select?(id)
                if let drag, drag.translation != .zero {
                    move?(id, CGSize(width: drag.translation.width / ratio,
                                     height: drag.translation.height / ratio))
                }
            }
    }

    // Journal media paths include the content hash. Keep recurring paper and
    // cover renders from touching the same image files on every drag sample.
    private static let layerImages: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()

    private func image(for key: String) -> UIImage? {
        guard let url = media.url(forKey: key) else { return nil }
        if let cached = Self.layerImages.object(forKey: url as NSURL) { return cached }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        if let bitmap = image.cgImage {
            Self.layerImages.setObject(image, forKey: url as NSURL, cost: bitmap.bytesPerRow * bitmap.height)
        }
        return image
    }

    @ViewBuilder
    private func layer(_ element: JournalElement) -> some View {
        if element.kind == .text {
            Text(element.text ?? "").font(Paper.body(18 * width / 360))
                .foregroundStyle(Paper.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if let key = element.mediaKey, let image = image(for: key) {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            Image(systemName: "photo").foregroundStyle(Paper.quiet)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Paper.canvas)
                .accessibilityLabel("照片不可用")
        }
    }
}

struct CalendarJournal: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.journalCapture) private var capture
    let day: String
    @State private var page: JournalPage?
    let onOpen: (String) -> Void
    @State private var failed = false
    @State private var hasDraft = false

    var body: some View {
        Group {
            if let page {
                Button {
                    onOpen(day)
                } label: {
                    Color.clear.aspectRatio(0.75, contentMode: .fit)
                        .overlay {
                            GeometryReader { proxy in
                                JournalPaper(page: page, width: proxy.size.width,
                                             media: store.journalMedia, preview: true)
                            }
                            .allowsHitTesting(false)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .journalCaptureRegion(.dayPreview(day))
                .overlay {
                    JournalHoverRing(capture: capture, region: .dayPreview(day), radius: 6)
                }
                .accessibilityLabel(hasDraft ? "继续编辑手帐 \(day)" : "阅读手帐 \(day)")
            } else if hasDraft {
                Button("继续编辑手帐") { onOpen(day) }
                    .journalCaptureRegion(.dayPreview(day))
                    .overlay {
                        JournalHoverRing(capture: capture, region: .dayPreview(day), radius: 6)
                    }
            } else if failed {
                Button("手帐读取失败，重试", action: reload)
            }
        }
        .task(id: store.journalRevision) { reload() }
    }

    private func reload() {
        do {
            (page, hasDraft) = try store.journal { repo, _ in
                (try repo.page(day: day), try repo.draft(day: day) != nil)
            }
            failed = false
        } catch {
            page = nil
            hasDraft = false
            failed = true
        }
    }
}


struct JournalReading: View {
    let day: String
    let capture: JournalCapture
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                JournalDropPaper(capture: capture, day: day, showsEmptyState: true)
                    .padding(16)
            }
            .watercolorPage()
            .navigationTitle(day)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭", action: onClose)
                }
            }
            .accessibilityIdentifier("journal.reading")
        }
    }
}

/// The composer and the opened hand journal use the same logical paper and
/// drop mapping. Only the composer supplies a text editor beneath the layers.
@MainActor
struct JournalDropPaper: View {
    @EnvironmentObject private var store: NotebookStore
    @ObservedObject var capture: JournalCapture
    let day: String
    var showsEmptyState = false
    var text: Binding<String>?
    var textFocus: FocusState<Bool>.Binding?
    @State private var selected: UUID?
    @State private var page: JournalPage?
    @State private var draft: JournalDraft?
    @State private var hasPublishedPage = false
    @State private var loaded = false
    private enum DestructiveEdit {
        case lastSticker(UUID, JournalPage)
        case removePublished(JournalDraft)
        case discardEmptyDraft(JournalDraft)

        var title: String {
            switch self {
            case .lastSticker: return "删除最后一张贴纸？"
            case .removePublished: return "移除这一天的手帐页？"
            case .discardEmptyDraft: return "放弃空草稿？"
            }
        }
    }

    @State private var destructiveEdit: DestructiveEdit?
    @State private var confirmingEdit = false

    var body: some View {
        let current = page?.day == day ? page : nil
        let document = current ?? JournalPage(id: UUID(), owner: store.deviceID, day: day,
            originZone: TimeZone.current.identifier, revision: 0)
        VStack(alignment: .trailing, spacing: 12) {
            if showsEmptyState, loaded, document.elements.isEmpty {
                Text("这一天的手帐还没有内容")
                    .font(Paper.body(16))
                    .foregroundStyle(Paper.quiet)
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else {
                paper(document)
            }
            if let draft, draft.page.day == day {
                let canRemovePublished = hasPublishedPage && draft.wishID == nil
                Button(draft.page.elements.isEmpty && !canRemovePublished ? "放弃空草稿" : "完成手帐") {
                    if draft.page.elements.isEmpty {
                        confirm(canRemovePublished ? .removePublished(draft) : .discardEmptyDraft(draft))
                    } else {
                        publish(draft)
                    }
                }
                .disabled(capture.isCarrying || capture.saving)
            }
        }
        .task(id: day) { reload() }
        .onChange(of: store.journalRevision) { _, _ in reload() }
        .confirmationDialog(destructiveEdit?.title ?? "", isPresented: $confirmingEdit,
                            titleVisibility: .visible, presenting: destructiveEdit) { edit in
            switch edit {
            case .lastSticker(let id, let displayed):
                Button("删除贴纸与手帐页", role: .destructive) { remove(id, on: displayed) }
            case .removePublished(let draft):
                Button("移除手帐页", role: .destructive) { publish(draft, removeEmptyPage: true) }
            case .discardEmptyDraft(let draft):
                Button("放弃草稿", role: .destructive) { discard(draft) }
            }
        }
    }

    private func confirm(_ edit: DestructiveEdit) {
        destructiveEdit = edit
        confirmingEdit = true
    }

    private func paper(_ document: JournalPage) -> some View {
        Color.clear
            .aspectRatio(JournalAutoPlacement.width / document.height, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    ZStack(alignment: .topLeading) {
                        if let text, let textFocus {
                            TextEditor(text: text)
                                .focused(textFocus)
                                .font(Paper.body(20))
                                .foregroundStyle(Paper.ink)
                                .scrollContentBackground(.hidden)
                                .padding(12)
                                .accessibilityLabel("这一刻")
                                .accessibilityIdentifier("editor.text")
                                .simultaneousGesture(TapGesture().onEnded { selected = nil })
                            if text.wrappedValue.isEmpty {
                                Text("这一刻……")
                                    .font(Paper.display(18))
                                    .foregroundStyle(Paper.quiet)
                                    .padding(.top, 20)
                                    .padding(.leading, 18)
                                    .allowsHitTesting(false)
                            }
                        }
                        JournalPaper(page: document, width: proxy.size.width, media: store.journalMedia,
                            selected: selected, ghost: capture.ghost(for: day),
                            select: capture.isCarrying ? nil : { selected = $0 },
                            move: capture.isCarrying || capture.saving ? nil : { id, delta in
                                move(id, by: delta, on: document)
                            },
                            remove: capture.isCarrying || capture.saving ? nil : { id in
                                if draft == nil && document.elements.count == 1 {
                                    confirm(.lastSticker(id, document))
                                } else {
                                    remove(id, on: document)
                                }
                            },
                            transparent: text != nil)
                    }
                    .journalCaptureRegion(text == nil ? .paper(day) : .composerPaper(day))
                }
            }
            .background(Color(red: 1, green: 0.988, blue: 0.96))
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func reload() {
        do {
            (page, draft, hasPublishedPage) = try store.journal { repo, _ in
                let published = try repo.page(day: day)
                let draft = try repo.draft(day: day)
                return (draft?.page ?? published, draft, published != nil)
            }
            loaded = true
            if let selected, page?.elements.contains(where: { $0.id == selected }) != true {
                self.selected = nil
            }
        } catch {
            store.message = "手帐读取失败，请重新打开。"
        }
    }

    private func publish(_ draft: JournalDraft, removeEmptyPage: Bool = false) {
        do {
            _ = try store.journal { repo, _ in
                try repo.commitDraft(day: day, session: draft.session, operation: UUID(), removeEmptyPage: removeEmptyPage)
            }
            store.journalChanged()
            NotebookFeedback.success()
        } catch {
            reload()
            store.message = "手帐未完成，请重试。"
        }
    }

    private func discard(_ draft: JournalDraft) {
        do {
            try store.journal { repo, _ in try repo.discardDraft(day: day, session: draft.session) }
            store.journalChanged()
        } catch {
            reload()
            store.message = "草稿未移除，请重试。"
        }
    }

    private func remove(_ id: UUID, on document: JournalPage) {
        do {
            try store.journal { repo, _ in
                try repo.removeSticker(id, on: document, draftSession: draft?.session)
            }
            selected = nil
            store.journalChanged()
            NotebookFeedback.selection()
        } catch {
            reload()
            store.message = "贴纸未删除，请重试。"
        }
    }

    private func move(_ id: UUID, by delta: CGSize, on page: JournalPage) {
        do {
            try store.journal { repo, _ in
                try repo.moveSticker(id, by: delta, on: page, draftSession: draft?.session)
            }
            selected = id
            reload()
            store.journalChanged()
        } catch {
            reload()
            store.message = "贴纸位置未保存，请重试。"
        }
    }
}
