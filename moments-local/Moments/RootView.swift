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
    @State private var editingEntry: MemoryEntry?
    @State private var showingSettings = false
    @State private var showingNearby = false
    @State private var focusedEntry: MemoryEntry?
    @State private var focusedJournalDay: String?

    var body: some View {
        JournalCaptureWorkspace(hasHome: true) { capture in
            GeometryReader { proxy in
                ZStack(alignment: .bottom) {
                    home(browsingForDrop: capture.isBrowsing)
                        .allowsHitTesting(capture.route == .home || (capture.route == .origin && focusedEntry == nil && focusedJournalDay == nil && !editorOpen))
                        .accessibilityHidden(capture.route != .home && (editorOpen || focusedEntry != nil || focusedJournalDay != nil || capture.route != .origin))

                    if let entry = focusedEntry {
                        EntryDetail(entryID: entry.id, onClose: { focusedEntry = nil },
                                    onEdit: { editingEntry = $0 })
                            .opacity(capture.hidesOrigin ? 0 : 1)
                            .allowsHitTesting(capture.route == .origin && !editorOpen)
                            .accessibilityHidden(capture.route != .origin || editorOpen)
                    }

                    if let day = focusedJournalDay {
                        JournalReading(day: day, capture: capture, onClose: closeJournal)
                            .id(day)
                            .transition(.opacity)
                    }

                    if editorOpen {
                        Color.black.opacity(0.22)
                            .ignoresSafeArea()
                            .allowsHitTesting(false)
                            .opacity(capture.hidesOrigin ? 0 : 1)

                        EntryEditor(entry: editingEntry, initialDate: .now, onClose: endRecord)
                            .frame(height: proxy.size.height * 0.88)
                            .clipShape(RoundedRectangle(cornerRadius: 22))
                            .overlay(alignment: .top) {
                                Color.clear.frame(height: 22)
                                    .journalCaptureRegion(.editorTop)
                                    .allowsHitTesting(false)
                            }
                            .offset(y: capture.hidesOrigin ? proxy.size.height : (reduceMotion ? 0 : proxy.size.height * 0.32 * capture.drawerProgress))
                            .opacity(capture.hidesOrigin ? 0 : 1)
                            .allowsHitTesting(capture.route == .origin && !capture.isCarrying)
                            .accessibilityHidden(capture.route != .origin)
                            .transition(.move(edge: .bottom))
                    }
                }
            }
            .onChange(of: capture.route) { _, route in
                if route == .home { page = .time }
            }
        }
        .onChange(of: store.journalRevision) { _, _ in
            if let day = store.journalPreferredDay, let date = JournalDay.localDate(day) {
                selectedDay = date
            }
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

    private func openJournal(_ day: String) {
        if let date = JournalDay.localDate(day) { selectedDay = date }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.20)) {
            focusedJournalDay = day
        }
    }

    private func closeJournal() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.20)) {
            focusedJournalDay = nil
        }
    }

    private var editorOpen: Bool { creating || editingEntry != nil }

    private func beginRecord() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { creating = true }
    }

    private func endRecord() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
            creating = false
            editingEntry = nil
        }
    }

    private func home(browsingForDrop: Bool) -> some View {
        ZStack(alignment: .bottom) {
            WatercolorBackdrop().ignoresSafeArea()
            Group {
                switch page {
                case .time:
                    CalendarScreen(selectedDay: $selectedDay,
                                   focusedEntry: $focusedEntry,
                                   showingNearby: $showingNearby,
                                   showingSettings: $showingSettings,
                                   showingJournal: focusedJournalDay != nil,
                                   browsingForDrop: browsingForDrop,
                                   onOpenJournal: openJournal,
                                   onCreateMemory: { beginRecord() })
                case .wishes:
                    WishListView(showingSettings: $showingSettings)
                case .gifts:
                    GiftHomeView(showingSettings: $showingSettings,
                                 showingNearby: $showingNearby)
                }
            }
            .id(page)
            .transition(.opacity.combined(with: .offset(y: 8)))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // Reserve 48pt add + 7pt gap + 63pt navigation + 14pt margin.
                Color.clear.frame(height: 132)
            }

            navigation
                .allowsHitTesting(!browsingForDrop)
                .accessibilityHidden(browsingForDrop)
        }
    }

    private var navigation: some View {
        VStack(spacing: 7) {
            Button {
                NotebookFeedback.softImpact()
                beginRecord()
            } label: {
                ZStack {
                    WatercolorArt(name: "add-paint")
                    Image(systemName: "plus")
                        .font(.system(size: 23, weight: .light))
                        .foregroundStyle(Paper.paintInk)
                }
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
                .shadow(color: Paper.ink.opacity(0.10), radius: 5, y: 2)
            }
            .buttonStyle(PaperPressStyle(scale: 0.92))
            .accessibilityLabel("记录一段回忆")
            .accessibilityIdentifier("app.addMemory")

            HStack(spacing: 2) {
                tabButton("时光", target: .time)
                tabButton("约会", target: .wishes)
                tabButton("礼物", target: .gifts)
            }
            .padding(.horizontal, 5)
            .frame(height: 63)
            .watercolorSurface(radius: 25)
            .shadow(color: Paper.ink.opacity(0.09), radius: 14, y: 6)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 14)
    }

    private func tabButton(_ label: String, target: MomentsPage) -> some View {
        Button {
            guard page != target else { return }
            NotebookFeedback.selection()
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.23)) {
                page = target
            }
        } label: {
            VStack(spacing: 2) {
                WatercolorArt(name: target == .time ? MomentsArt.time :
                                    (target == .wishes ? MomentsArt.cafe : MomentsArt.gift))
                    .frame(width: 39, height: 33)
                Text(label)
                    .font(Paper.body(11, weight: page == target ? .medium : .regular))
            }
            .foregroundStyle(page == target ? Paper.ink : Paper.quiet)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .watercolorSelection(page == target, radius: 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(PaperPressStyle())
        .accessibilityAddTraits(page == target ? .isSelected : [])
        .accessibilityIdentifier("tab." + target.rawValue)
    }
}
