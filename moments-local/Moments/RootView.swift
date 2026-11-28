import SwiftUI

private enum NotebookPage: String {
    case calendar, memories
}

struct NotebookRoot: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: NotebookPage = .calendar
    @State private var selectedDay = Date()
    @State private var creating = false
    @State private var showingSettings = false
    @State private var showingNearby = false
    @State private var focusedEntry: MemoryEntry?

    var body: some View {
        ZStack(alignment: .bottom) {
            Paper.background.ignoresSafeArea()
            Group {
                switch page {
                case .calendar:
                    CalendarScreen(selectedDay: $selectedDay,
                                   focusedEntry: $focusedEntry,
                                   showingNearby: $showingNearby,
                                   showingSettings: $showingSettings)
                        .transition(.opacity.combined(with: .offset(y: 8)))
                case .memories:
                    MemoryTimeline(focusedEntry: $focusedEntry,
                                   showingNearby: $showingNearby,
                                   showingSettings: $showingSettings)
                        .transition(.opacity.combined(with: .offset(y: 8)))
                }
            }
            .id(page)
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: 93)
            }

            navigation
        }
        .sheet(isPresented: $creating) {
            EntryEditor(entry: nil, initialDate: selectedDay)
        }
        .sheet(item: $focusedEntry) { entry in
            EntryDetail(entryID: entry.id)
        }
        .sheet(isPresented: $showingSettings) {
            NotebookSettings()
        }
        .sheet(isPresented: $showingNearby) {
            NearbySyncView()
        }
        .alert("提示", isPresented: Binding(
            get: { store.message != nil },
            set: { if !$0 { store.message = nil } }
        )) {
            Button("好", role: .cancel) { store.message = nil }
        } message: {
            Text(store.message ?? "")
        }
    }

    private var navigation: some View {
        HStack(spacing: 8) {
            tabButton("日历", symbol: "calendar", page: .calendar)

            Button {
                NotebookFeedback.softImpact()
                creating = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .ultraLight))
                    .foregroundStyle(Paper.canvas)
                    .frame(width: 53, height: 53)
                    .background(Paper.ink, in: Circle())
            }
            .accessibilityLabel("新建记录")
            .buttonStyle(PaperPressStyle(scale: 0.91))
            .frame(maxWidth: .infinity)

            tabButton("时光", symbol: "book.closed", page: .memories)
        }
        .padding(.horizontal, 13)
        .frame(height: 69)
        .background(Paper.canvas, in: Capsule())
        .overlay {
            Capsule().strokeBorder(Paper.line.opacity(0.64), lineWidth: 0.6)
        }
        .shadow(color: Paper.ink.opacity(0.10), radius: 22, y: 9)
        .padding(.horizontal, 32)
        .padding(.bottom, 14)
    }

    private func tabButton(_ label: String, symbol: String, page target: NotebookPage) -> some View {
        Button { selectPage(target) } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .ultraLight))
                Text(label)
                    .font(.system(size: 11, weight: page == target ? .medium : .regular))
            }
            .foregroundStyle(page == target ? Paper.ink : Paper.quiet)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(PaperPressStyle())
        .accessibilityAddTraits(page == target ? .isSelected : [])
    }

    private func selectPage(_ next: NotebookPage) {
        guard page != next else { return }
        NotebookFeedback.selection()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.23)) {
            page = next
        }
    }
}
