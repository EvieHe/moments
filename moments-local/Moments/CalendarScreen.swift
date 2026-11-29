import SwiftUI

struct CalendarScreen: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Binding var selectedDay: Date
    @Binding var focusedEntry: MemoryEntry?
    @Binding var showingNearby: Bool
    @Binding var showingSettings: Bool

    @State private var month = Calendar.current.notebookMonthStart(.now)
    @State private var monthDirection = 1
    @State private var pointFeedback: String?
    @Namespace private var selectionNamespace

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)
    private let weekdays = ["日", "一", "二", "三", "四", "五", "六"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                EditorialHeader(showingNearby: $showingNearby, showingSettings: $showingSettings)
                    .padding(.bottom, 24)
                cover
                    .padding(.bottom, 32)
                monthTitle
                    .padding(.bottom, 24)
                if let pointFeedback {
                    Text(pointFeedback)
                        .font(Paper.latin(14))
                        .foregroundStyle(Paper.accent)
                        .transition(.opacity)
                        .accessibilityAddTraits(.updatesFrequently)
                }
                weekdayRow
                    .padding(.bottom, 10)
                monthGrid
                    .id(Calendar.current.notebookDayKey(month))
                    .transition(monthTransition)
                    .simultaneousGesture(monthSwipe)
                selectedDayMemories
                    .id(Calendar.current.notebookDayKey(selectedDay))
                    .transition(.opacity.combined(with: .offset(y: 8)))
                    .padding(.top, 30)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(Paper.background)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: selectedDay)
    }

    private var photoEntries: [MemoryEntry] {
        Array(store.entries(in: month).filter { !$0.photos.isEmpty }.prefix(5))
    }

    @ViewBuilder
    private var cover: some View {
        if photoEntries.count >= 2 {
            MemoryCoverCarousel(entries: photoEntries, focusedEntry: $focusedEntry)
                .id(Calendar.current.notebookDayKey(month))
        } else if let entry = photoEntries.first,
                  let filename = entry.photos.first {
            Button {
                NotebookFeedback.softImpact()
                focusedEntry = entry
            } label: {
                ZStack(alignment: .bottomLeading) {
                    LocalPhoto(filename: filename, corner: 2)
                        .frame(height: 249)
                        .frame(maxWidth: .infinity)
                        .clipped()
                    LinearGradient(colors: [.clear, .black.opacity(0.55)],
                                   startPoint: .center, endPoint: .bottom)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.date.formatted(.dateTime.month(.abbreviated).locale(Locale(identifier: "en_US"))).uppercased())
                            .font(.system(size: 10, weight: .medium, design: .serif))
                            .tracking(3)
                        Text(entry.date.formatted(.dateTime.day()))
                            .font(Paper.latin(70))
                            .tracking(-3)
                    }
                    .foregroundStyle(.white)
                    .padding(.leading, 22)
                    .padding(.bottom, 15)
                }
                .frame(height: 249)
                .clipped()
            }
            .buttonStyle(PaperPressStyle(scale: 0.995))
            .accessibilityLabel("查看本月回忆")
        } else {
            ZStack(alignment: .leading) {
                Paper.canvas
                Circle()
                    .strokeBorder(Paper.line.opacity(0.8), lineWidth: 0.65)
                    .frame(width: 270, height: 270)
                    .offset(x: 166, y: -79)
                Circle()
                    .strokeBorder(Paper.line.opacity(0.48), lineWidth: 0.65)
                    .frame(width: 201, height: 201)
                    .offset(x: 188, y: -74)
                VStack(alignment: .leading, spacing: 0) {
                    Text(selectedDay.formatted(.dateTime.day()))
                        .font(Paper.latin(132))
                        .tracking(-7)
                        .foregroundStyle(Paper.ink)
                        .minimumScaleFactor(0.7)
                    Text(selectedDay.formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "en_US"))).uppercased())
                        .font(.system(size: 10, weight: .regular, design: .serif))
                        .tracking(3.8)
                        .foregroundStyle(Paper.accent)
                        .padding(.leading, 8)
                        .offset(y: -8)
                }
                .padding(.leading, 23)
            }
            .frame(height: 249)
            .clipped()
            .overlay(alignment: .bottomTrailing) {
                Text(month.formatted(.dateTime.year()))
                    .font(Paper.latin(15))
                    .foregroundStyle(Paper.quiet)
                    .padding(23)
            }
        }
    }

    private var monthTitle: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(month.formatted(.dateTime.month(.wide).locale(Locale(identifier: "en_US"))))
                .font(Paper.latin(45))
                .tracking(-2)
                .foregroundStyle(Paper.ink)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(month.formatted(.dateTime.year()))
                .font(Paper.latin(13))
                .foregroundStyle(Paper.quiet)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                monthButton("arrow.left", by: -1)
                monthButton("arrow.right", by: 1)
            }
        }
    }

    private func monthButton(_ symbol: String, by amount: Int) -> some View {
        Button { changeMonth(by: amount) } label: {
            PlainIcon(name: symbol, size: 15)
        }
        .buttonStyle(PaperPressStyle())
        .accessibilityLabel(amount < 0 ? "上个月" : "下个月")
    }

    private var weekdayRow: some View {
        HStack(spacing: 5) {
            ForEach(Array(weekdays.enumerated()), id: \.offset) { _, name in
                Text(name)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(Paper.quiet)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var monthGrid: some View {
        LazyVGrid(columns: columns, spacing: 5) {
            ForEach(Array(calendarDays.enumerated()), id: \.offset) { _, date in
                if let date {
                    dayView(date)
                } else {
                    Color.clear.frame(height: 57)
                }
            }
        }
    }

    private func dayView(_ date: Date) -> some View {
        let dayEntries = store.entries(on: date)
        let selected = Calendar.current.isDate(date, inSameDayAs: selectedDay)
        let checked = store.isChecked(date)
        let photo = dayEntries.first(where: { !$0.photos.isEmpty })?.photos.first

        return Button {
            guard !selected else { return }
            NotebookFeedback.selection()
            withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.83)) {
                selectedDay = date
            }
        } label: {
            VStack(spacing: 6) {
                ZStack(alignment: .bottom) {
                    if let photo {
                        LocalPhoto(filename: photo, corner: 100)
                            .frame(width: 41, height: 41)
                            .clipShape(Circle())
                    } else {
                        Circle()
                            .fill(selected ? Paper.ink : .clear)
                            .frame(width: 41, height: 41)
                            .overlay {
                                Text(date.formatted(.dateTime.day()))
                                    .font(Paper.latin(16))
                                    .foregroundStyle(selected ? Paper.canvas : Paper.ink)
                            }
                    }

                    if Calendar.current.isDateInToday(date) && !selected {
                        Circle()
                            .strokeBorder(Paper.accent, lineWidth: checked ? 2 : 1)
                            .frame(width: 45, height: 45)
                            .allowsHitTesting(false)
                    }

                    if selected {
                        Circle()
                            .strokeBorder(Paper.accent, lineWidth: 1.5)
                            .frame(width: 46, height: 46)
                            .matchedGeometryEffect(id: "selectedDay", in: selectionNamespace)
                            .allowsHitTesting(false)
                    }

                    if photo != nil {
                        Text(date.formatted(.dateTime.day()))
                            .font(.system(size: 10, weight: .medium, design: .serif))
                            .foregroundStyle(Paper.ink)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Paper.canvas.opacity(0.95), in: Capsule())
                            .offset(y: 3)
                    }
                }
                HStack(spacing: 4) {
                    Circle()
                        .fill(checked ? Paper.accent : (dayEntries.isEmpty ? .clear : Paper.line))
                        .frame(width: 4, height: 4)
                    if store.partnerChecked(date) {
                        Circle()
                            .strokeBorder(Paper.accent, lineWidth: 1)
                            .frame(width: 4, height: 4)
                    }
                }
                .frame(height: 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 57)
            .contentShape(Rectangle())
        }
        .buttonStyle(PaperPressStyle(scale: 0.95))
        .onLongPressGesture(minimumDuration: 0.65, maximumDistance: 18) {
            guard Calendar.current.isDateInToday(date), !store.isChecked(date) else { return }
            checkInToday()
        }
        .accessibilityLabel(Calendar.current.notebookDayKey(date) + (checked ? " 已打卡" : ""))
        .accessibilityAction(named: Text("今日打卡")) {
            guard Calendar.current.isDateInToday(date) else { return }
            checkInToday()
        }
    }

    private func checkInToday() {
        guard !store.isChecked(.now) else { return }
        let before = store.pointBalance
        do {
            try store.toggleCheckIn(for: .now)
            NotebookFeedback.success()
            let earned = store.pointBalance - before
            if earned > 0 {
                withAnimation(reduceMotion ? nil : .easeIn(duration: 0.18)) {
                    pointFeedback = "+\(earned) 积分"
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.6))
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                        pointFeedback = nil
                    }
                }
            }
        } catch { store.message = error.localizedDescription }
    }

    private var selectedDayMemories: some View {
        let dayEntries = store.entries(on: selectedDay)
        return VStack(alignment: .leading, spacing: 22) {
            Hairline()
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(selectedDay.formatted(.dateTime.day()))
                    .font(Paper.latin(68))
                    .tracking(-3)
                    .foregroundStyle(Paper.ink)
                Text(selectedDay.formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "en_US"))))
                    .font(Paper.latin(15))
                    .foregroundStyle(Paper.quiet)
                Spacer(minLength: 4)
                if Calendar.current.isDateInToday(selectedDay) {
                    if voiceOverEnabled && !store.isChecked(selectedDay) {
                        Button("今日打卡") { checkInToday() }
                            .foregroundStyle(Paper.accent)
                            .accessibilityIdentifier("calendar.accessibleCheckIn")
                    } else {
                        Image(systemName: store.isChecked(selectedDay)
                              ? "checkmark.circle.fill" : "circle.dotted")
                            .foregroundStyle(Paper.accent)
                            .accessibilityLabel(store.isChecked(selectedDay) ? "今天已打卡" : "今天可长按打卡")
                    }
                }
            }

            if dayEntries.isEmpty {
                Text("尚未记录")
                    .font(Paper.display(16))
                    .foregroundStyle(Paper.quiet)
                    .padding(.vertical, 20)
            } else {
                ForEach(dayEntries) { entry in
                    Button {
                        NotebookFeedback.softImpact()
                        focusedEntry = entry
                    } label: {
                        MemoryExcerpt(entry: entry)
                    }
                    .buttonStyle(PaperPressStyle(scale: 0.99))
                    if entry.id != dayEntries.last?.id { Hairline() }
                }
            }
        }
    }

    private var monthTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: CGFloat(monthDirection * 20))),
            removal: .opacity.combined(with: .offset(x: CGFloat(-monthDirection * 20)))
        )
    }

    private var monthSwipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                guard abs(dx) > 60, abs(dx) > abs(dy) * 1.5 else { return }
                changeMonth(by: dx < 0 ? 1 : -1)
            }
    }

    private func changeMonth(by amount: Int) {
        guard let next = Calendar.current.date(byAdding: .month, value: amount, to: month) else { return }
        monthDirection = amount >= 0 ? 1 : -1
        NotebookFeedback.selection()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.27)) {
            month = next
            selectedDay = next
        }
    }

    private var calendarDays: [Date?] {
        let calendar = Calendar.current
        guard let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let leading = (calendar.component(.weekday, from: month) - 1 + 7) % 7
        var days = [Date?](repeating: nil, count: leading)
        for day in range {
            days.append(calendar.date(byAdding: .day, value: day - 1, to: month))
        }
        return days
    }
}
