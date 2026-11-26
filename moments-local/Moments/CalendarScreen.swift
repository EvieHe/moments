import SwiftUI

struct CalendarScreen: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selectedDay: Date
    @Binding var focusedEntry: MemoryEntry?
    @Binding var showingNearby: Bool
    @State private var month = Calendar.current.notebookMonthStart(.now)
    @State private var monthDirection = 1
    @Namespace private var selectionNamespace

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: 7)
    private let weekdays = ["日", "一", "二", "三", "四", "五", "六"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                monthTitle
                weekdayRow
                monthGrid
                    .id(Calendar.current.notebookDayKey(month))
                    .transition(monthTransition)
                    .simultaneousGesture(monthSwipe)
                selectedDayMemories
                    .id(Calendar.current.notebookDayKey(selectedDay))
                    .transition(.opacity.combined(with: .offset(y: 10)))
            }
            .padding(.horizontal, 24)
            .padding(.top, 23)
            .padding(.bottom, 22)
        }
        .scrollIndicators(.hidden)
        .background(Paper.background)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: selectedDay)
    }

    private var header: some View {
        HStack {
            Text("Moments")
                .font(Paper.display(27))
                .foregroundStyle(Paper.ink)
            Spacer()
            Button {
                NotebookFeedback.softImpact()
                showingNearby = true
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 19, weight: .ultraLight))
                    .foregroundStyle(Paper.ink)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(PaperPressStyle())
            .accessibilityLabel("靠近同步")
        }
        .padding(.bottom, 18)
    }

    private var monthTitle: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 3) {
                Text(month.formatted(.dateTime.year()) + "  /  " + String(format: "%02d", Calendar.current.component(.month, from: month)))
                    .font(.system(size: 12, weight: .light, design: .serif))
                    .tracking(2)
                    .foregroundStyle(Paper.quiet)
                Text(month.formatted(.dateTime.month(.wide).locale(Locale(identifier: "zh_CN"))))
                    .font(Paper.display(47))
                    .foregroundStyle(Paper.ink)
            }
            Spacer()
            HStack(spacing: 5) {
                monthButton("chevron.left", by: -1)
                monthButton("chevron.right", by: 1)
            }
            .padding(.bottom, 8)
        }
    }

    private func monthButton(_ symbol: String, by amount: Int) -> some View {
        Button {
            changeMonth(by: amount)
        } label: {
            PlainIcon(name: symbol, size: 13)
        }
        .buttonStyle(PaperPressStyle())
    }

    private var weekdayRow: some View {
        HStack(spacing: 7) {
            ForEach(weekdays, id: \.self) { name in
                Text(name)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Paper.quiet)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var monthGrid: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(Array(calendarDays.enumerated()), id: \.offset) { _, day in
                if let day {
                    dayView(day)
                } else {
                    Color.clear.aspectRatio(0.84, contentMode: .fit)
                }
            }
        }
        .padding(.top, -10)
    }

    private func dayView(_ date: Date) -> some View {
        let todayEntries = store.entries(on: date)
        let selected = Calendar.current.isDate(date, inSameDayAs: selectedDay)
        let checked = store.isChecked(date)
        return Button {
            guard !selected else { return }
            NotebookFeedback.selection()
            withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82)) {
                selectedDay = date
            }
        } label: {
            VStack(spacing: 5) {
                ZStack(alignment: .bottom) {
                    if let firstPhoto = todayEntries.first(where: { !$0.photos.isEmpty })?.photos.first {
                        LocalPhoto(filename: firstPhoto, corner: 100)
                            .frame(maxWidth: .infinity)
                            .aspectRatio(1, contentMode: .fit)
                            .clipShape(Circle())
                            .overlay {
                                Circle().strokeBorder(Paper.canvas.opacity(0.88), lineWidth: 1)
                            }
                    } else {
                        Circle()
                            .fill(selected ? Paper.ink : .clear)
                            .aspectRatio(1, contentMode: .fit)
                            .overlay {
                                Text(date.formatted(.dateTime.day()))
                                    .font(Paper.display(16))
                                    .foregroundStyle(selected ? Paper.canvas : Paper.ink)
                            }
                    }
                    if selected {
                        Circle()
                            .strokeBorder(Paper.accent, lineWidth: 2)
                            .padding(-3)
                            .matchedGeometryEffect(id: "selectedDayRing", in: selectionNamespace)
                            .allowsHitTesting(false)
                    }
                    if !todayEntries.isEmpty && todayEntries.contains(where: { !$0.photos.isEmpty }) {
                        Text(date.formatted(.dateTime.day()))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Paper.ink)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Paper.canvas.opacity(0.94), in: Capsule())
                            .offset(y: 4)
                    }
                }
                HStack(spacing: 3) {
                    Circle()
                        .fill(checked ? Paper.accent : (todayEntries.isEmpty ? .clear : Paper.quiet.opacity(0.65)))
                        .frame(width: 4, height: 4)
                    if store.partnerChecked(date) {
                        Circle()
                            .strokeBorder(Paper.accent, lineWidth: 1)
                            .frame(width: 4, height: 4)
                    }
                }
            }
        }
        .buttonStyle(PaperPressStyle(scale: 0.93))
        .accessibilityLabel(Calendar.current.notebookDayKey(date) + (checked ? " 已打卡" : ""))
    }

    private var selectedDayMemories: some View {
        let dayEntries = store.entries(on: selectedDay)
        return VStack(alignment: .leading, spacing: 18) {
            Hairline()
            HStack(alignment: .firstTextBaseline) {
                Text(selectedDay.formatted(.dateTime.day()))
                    .font(Paper.display(56))
                    .foregroundStyle(Paper.ink)
                VStack(alignment: .leading, spacing: 5) {
                    Text(selectedDay.formatted(.dateTime.month(.wide).weekday(.wide).locale(Locale(identifier: "zh_CN"))))
                        .font(.system(size: 13))
                        .foregroundStyle(Paper.quiet)
                }
                Spacer()
                Button {
                    do {
                        try store.toggleCheckIn(for: selectedDay)
                        if store.isChecked(selectedDay) {
                            NotebookFeedback.success()
                        } else {
                            NotebookFeedback.selection()
                        }
                    } catch { store.message = error.localizedDescription }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: store.isChecked(selectedDay) ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 18, weight: .ultraLight))
                        Text(store.isChecked(selectedDay) ? "已打卡" : "打卡")
                            .font(.system(size: 13))
                    }
                    .foregroundStyle(store.isChecked(selectedDay) ? Paper.accent : Paper.ink)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 10)
                    .background(Paper.canvas, in: Capsule())
                    .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(PaperPressStyle(scale: 0.94))
                .accessibilityLabel(store.isChecked(selectedDay) ? "取消打卡" : "打卡")
            }
            if dayEntries.isEmpty {
                Text("这一天，还没有写下什么。")
                    .font(Paper.display(17))
                    .foregroundStyle(Paper.quiet)
                    .padding(.vertical, 25)
            } else {
                ForEach(dayEntries) { entry in
                    Button { focusedEntry = entry } label: {
                        MemoryExcerpt(entry: entry)
                    }
                    .buttonStyle(PaperPressStyle())
                    if entry.id != dayEntries.last?.id { Hairline() }
                }
            }
        }
        .padding(.top, 12)
    }

    private var monthTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: CGFloat(monthDirection * 22))),
            removal: .opacity.combined(with: .offset(x: CGFloat(-monthDirection * 22)))
        )
    }

    private var monthSwipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                guard abs(dx) > 64, abs(dx) > abs(dy) * 1.5 else { return }
                changeMonth(by: dx < 0 ? 1 : -1)
            }
    }

    private func changeMonth(by amount: Int) {
        guard let next = Calendar.current.date(byAdding: .month, value: amount, to: month) else { return }
        monthDirection = amount >= 0 ? 1 : -1
        NotebookFeedback.selection()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.26)) {
            month = next
            selectedDay = next
        }
    }

    private var calendarDays: [Date?] {
        let cal = Calendar.current
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        let leading = (cal.component(.weekday, from: month) - 1 + 7) % 7
        var days = [Date?](repeating: nil, count: leading)
        for d in range { days.append(cal.date(byAdding: .day, value: d - 1, to: month)) }
        return days
    }
}
