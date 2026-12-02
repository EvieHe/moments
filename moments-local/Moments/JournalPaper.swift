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
    var transparent = false
    @GestureState private var translation: CGSize = .zero
    @GestureState private var moving: UUID? = nil

    var body: some View {
        let ratio = width / JournalAutoPlacement.width
        ZStack(alignment: .topLeading) {
            if !transparent {
                Color(red: 1, green: 0.988, blue: 0.96)
                    .onTapGesture { select?(nil) }
            }
            ForEach(page.elements) { element in
                let offset = moving == element.id ? translation : .zero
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
                    .gesture(DragGesture(minimumDistance: 4)
                        .updating($moving) { _, value, _ in value = element.id }
                        .updating($translation) { value, state, _ in state = value.translation }
                        .onEnded { value in
                            move?(element.id, CGSize(width: value.translation.width / ratio,
                                                     height: value.translation.height / ratio))
                        }, including: move != nil && selected == element.id && element.kind == .sticker ? .all : .subviews)
                    .gesture(holdToMove(element.id, ratio: ratio),
                             including: move != nil && selected != element.id && element.kind == .sticker ? .all : .subviews)
                    .allowsHitTesting(select != nil && (!transparent || element.kind == .sticker))
                    .transition(animateInsertion ? .opacity : .identity)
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
        .clipped()
    }

    private func holdToMove(_ id: UUID, ratio: CGFloat) -> some Gesture {
        LongPressGesture(minimumDuration: 0.30)
            .sequenced(before: DragGesture(minimumDistance: 0))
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

    @ViewBuilder
    private func layer(_ element: JournalElement) -> some View {
        if element.kind == .text {
            Text(element.text ?? "").font(Paper.body(18 * width / 360))
                .foregroundStyle(Paper.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if let key = element.mediaKey, let url = media.url(forKey: key),
                  let image = UIImage(contentsOfFile: url.path) {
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
    @State private var reading = false
    @State private var failed = false

    var body: some View {
        Group {
            if let page {
                Button {
                    if capture?.openHomeTarget(day) != true { reading = true }
                } label: {
                    Color.clear.aspectRatio(0.75, contentMode: .fit)
                        .overlay {
                            GeometryReader { proxy in
                                JournalPaper(page: page, width: proxy.size.width,
                                             media: store.journalMedia, preview: true)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
                }
                .buttonStyle(.plain)
                .journalCaptureRegion(.dayPreview(day))
                .overlay {
                    if capture?.hoveredDay == day {
                        RoundedRectangle(cornerRadius: 6).strokeBorder(Paper.accent, lineWidth: 2)
                            .allowsHitTesting(false)
                    }
                }
                .accessibilityLabel("阅读手帐 \(day)")
            } else if failed {
                Button("手帐读取失败，重试", action: reload)
            }
        }
        .task(id: store.journalRevision) { reload() }
        .sheet(isPresented: $reading) {
            if let page {
                JournalReading(page: page)
            }
        }
    }

    private func reload() {
        do {
            page = try store.journal { repo, _ in try repo.page(day: day) }
            failed = false
        } catch {
            failed = true
        }
    }
}


struct JournalReading: View {
    @Environment(\.dismiss) private var dismiss
    let page: JournalPage

    var body: some View {
        NavigationStack {
            JournalCaptureWorkspace(hasHome: false) { capture in
                ScrollView {
                    JournalDropPaper(capture: capture, day: page.day)
                        .padding(16)
                }
                .watercolorPage()
            }
            .navigationTitle(page.day)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("关闭") { dismiss() } }
            }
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
    var text: Binding<String>?
    var textFocus: FocusState<Bool>.Binding?
    @State private var selected: UUID?
    @State private var page: JournalPage?
    @State private var draft: JournalDraft?

    var body: some View {
        let current = page?.day == day ? page : nil
        let document = current ?? JournalPage(id: UUID(), owner: store.deviceID, day: day,
            originZone: TimeZone.current.identifier, revision: 0)
        VStack(alignment: .trailing, spacing: 12) {
            paper(document)
            if let draft, draft.page.day == day, !draft.page.elements.isEmpty {
                Button("完成手帐") { publish(draft) }
                    .disabled(capture.isCarrying || capture.saving)
            }
        }
        .task(id: day) { reload() }
        .onChange(of: store.journalRevision) { _, _ in reload() }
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
                            transparent: text != nil)
                    }
                    .journalCaptureRegion(.paper(day))
                }
            }
            .background(Color(red: 1, green: 0.988, blue: 0.96))
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func reload() {
        do {
            (page, draft) = try store.journal { repo, _ in
                let draft = try repo.draft(day: day)
                let page = try draft?.page ?? repo.page(day: day)
                return (page, draft)
            }
            if let selected, page?.elements.contains(where: { $0.id == selected }) != true {
                self.selected = nil
            }
        } catch {
            store.message = "手帐读取失败，请重新打开。"
        }
    }

    private func publish(_ draft: JournalDraft) {
        do {
            _ = try store.journal { repo, _ in
                try repo.commitDraft(day: day, session: draft.session, operation: UUID())
            }
            store.journalChanged()
            NotebookFeedback.success()
        } catch {
            reload()
            store.message = "手帐未完成，请重试。"
        }
    }

    private func move(_ id: UUID, by delta: CGSize, on page: JournalPage) {
        do {
            try store.journal { repo, _ in
                try repo.moveSticker(id, by: delta, on: page, draftSession: draft?.session)
            }
            selected = id
            store.journalChanged()
        } catch {
            reload()
            store.message = "贴纸位置未保存，请重试。"
        }
    }
}
