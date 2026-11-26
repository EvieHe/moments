import SwiftUI

private enum NotebookPage: String {
    case calendar, memories
}

struct NotebookRoot: View {
    @EnvironmentObject private var store: NotebookStore
    @State private var page: NotebookPage = .calendar
    @State private var selectedDay = Date()
    @State private var creating = false
    @State private var showingSettings = false
    @State private var focusedEntry: MemoryEntry?

    var body: some View {
        ZStack(alignment: .bottom) {
            Paper.background.ignoresSafeArea()
            Group {
                switch page {
                case .calendar:
                    CalendarScreen(selectedDay: $selectedDay, focusedEntry: $focusedEntry)
                case .memories:
                    MemoryTimeline(focusedEntry: $focusedEntry)
                }
            }
            .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 84) }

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
        HStack(alignment: .center, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { page = .calendar }
            } label: {
                Label("日历", systemImage: page == .calendar ? "calendar" : "calendar")
                    .font(.system(size: 14, weight: page == .calendar ? .medium : .regular))
                    .foregroundStyle(page == .calendar ? Paper.ink : Paper.quiet)
                    .frame(maxWidth: .infinity)
            }

            Button { creating = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .ultraLight))
                    .foregroundStyle(Paper.canvas)
                    .frame(width: 56, height: 56)
                    .background(Paper.ink, in: Circle())
            }
            .accessibilityLabel("新建记录")
            .offset(y: -12)
            .frame(maxWidth: .infinity)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { page = .memories }
            } label: {
                Label("时光", systemImage: "text.book.closed")
                    .font(.system(size: 14, weight: page == .memories ? .medium : .regular))
                    .foregroundStyle(page == .memories ? Paper.ink : Paper.quiet)
                    .frame(maxWidth: .infinity)
            }
        }
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, 12)
        .padding(.top, 15)
        .frame(height: 76, alignment: .top)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20)
                .fill(Paper.canvas)
                .shadow(color: Paper.ink.opacity(0.045), radius: 18, y: -4)
                .ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .topTrailing) {
            Button { showingSettings = true } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 19, weight: .light))
                    .foregroundStyle(Paper.quiet)
                    .frame(width: 42, height: 42)
            }
            .accessibilityLabel("设置与备份")
            .offset(x: -7, y: -65)
        }
    }
}
