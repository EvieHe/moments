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
    @GestureState private var translation: CGSize = .zero
    @GestureState private var moving: UUID? = nil

    var body: some View {
        let ratio = width / JournalAutoPlacement.width
        ZStack(alignment: .topLeading) {
            Color(red: 1, green: 0.988, blue: 0.96)
                .onTapGesture { select?(nil) }
            ForEach(page.elements) { element in
                let offset = moving == element.id ? translation : .zero
                layer(element)
                    .frame(width: element.rect.width * ratio, height: element.rect.height * ratio)
                    .overlay {
                        if selected == element.id {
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
                        }, including: move != nil && selected == element.id ? .all : .none)
                    .allowsHitTesting(select != nil)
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
    let day: String
    @State private var page: JournalPage?
    @State private var reading = false
    @State private var failed = false

    var body: some View {
        Group {
            if let page {
                Button { reading = true } label: {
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
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.dismiss) private var dismiss
    let page: JournalPage

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ScrollView {
                    JournalPaper(page: page, width: max(1, proxy.size.width - 32),
                                 media: store.journalMedia)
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
