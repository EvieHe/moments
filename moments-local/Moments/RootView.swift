import SwiftUI

private enum MomentsPage: String {
    case time, wishes, gifts
}

struct NotebookRoot: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: MomentsPage = .time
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
                case .time:
                    CalendarScreen(selectedDay: $selectedDay,
                                   focusedEntry: $focusedEntry,
                                   showingNearby: $showingNearby,
                                   showingSettings: $showingSettings)
                case .wishes:
                    WishListView(showingSettings: $showingSettings)
                case .gifts:
                    GiftHomeView(showingSettings: $showingSettings,
                                 showingNearby: $showingNearby)
                }
            }
            .id(page)
            .transition(.opacity.combined(with: .offset(y: 8)))
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: 94)
            }

            navigation
        }
        .sheet(isPresented: $creating) {
            EntryEditor(entry: nil, initialDate: .now) // Global + always records today; calendar-specific entry retains its date.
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
        HStack(spacing: 2) {
            tabButton("时光", symbol: "calendar", target: .time)
            tabButton("约会", symbol: "heart", target: .wishes)
            // The gift section is independent of daily points.
            tabButton("礼物", symbol: "gift", target: .gifts)
        }
        .padding(.horizontal, 9)
        .frame(height: 65)
        .background(Paper.canvas, in: Capsule())
        .overlay {
            Capsule().strokeBorder(Paper.line.opacity(0.68), lineWidth: 0.7)
        }
        .shadow(color: Paper.ink.opacity(0.09), radius: 20, y: 8)
        .overlay(alignment: .top) {
            Button {
                NotebookFeedback.softImpact()
                creating = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .ultraLight))
                    .foregroundStyle(Paper.canvas)
                    .frame(width: 54, height: 54)
                    .background(Paper.ink, in: Circle())
                    .shadow(color: Paper.ink.opacity(0.15), radius: 12, y: 4)
            }
            .buttonStyle(PaperPressStyle(scale: 0.92))
            .offset(y: -48)
            .accessibilityLabel("记录一段回忆")
            .accessibilityIdentifier("app.addMemory")
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 14)
    }

    private func tabButton(_ label: String, symbol: String, target: MomentsPage) -> some View {
        Button {
            guard page != target else { return }
            NotebookFeedback.selection()
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.23)) {
                page = target
            }
        } label: {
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
        .accessibilityIdentifier("tab." + target.rawValue)
    }
}
