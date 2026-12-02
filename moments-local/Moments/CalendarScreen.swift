import SwiftUI

struct CalendarScreen: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.journalCapture) private var capture
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Binding var selectedDay: Date
    @State private var journals: [JournalPage] = []
    @State private var focusedJournal: JournalPage?
    private var journalDays: Set<String> { Set(journals.map(\.day)) }
    @Binding var focusedEntry: MemoryEntry?
    @Binding var showingNearby: Bool
    @Binding var showingSettings: Bool
    var onCreateMemory: () -> Void = {}

    @State private var month = Calendar.current.notebookMonthStart(.now)
    @State private var monthDirection = 1
    @State private var pointFeedback: String?
    @State private var capsuleOrder: [UUID] = []
    @GestureState private var pressingToday = false
    @Namespace private var selectionNamespace

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)
    private let weekdays = ["日", "一", "二", "三", "四", "五", "六"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                EditorialHeader(showingNearby: $showingNearby, showingSettings: $showingSettings)
                    .allowsHitTesting(capture?.isBrowsing != true)
                    .padding(.bottom, 24)
                cover
                    .padding(.bottom, 32)
                VStack(alignment: .leading, spacing: 0) {
                    monthTitle
                        .padding(.bottom, 18)
                    if let pointFeedback {
                        Text(pointFeedback)
                            .font(Paper.body(14, weight: .medium))
                            .foregroundStyle(Paper.paintInk)
                            .padding(.vertical, 5)
                            .transition(.opacity)
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                    weekdayRow
                        .padding(.bottom, 10)
                    monthGrid
                        .id(Calendar.current.notebookDayKey(month))
                        .transition(monthTransition)
                        .simultaneousGesture(monthSwipe)
                }
                // Open journal layout: let the existing ivory paper show through.
                .padding(.vertical, 12)
                selectedDayMemories
                    .id(Calendar.current.notebookDayKey(selectedDay))
                    .transition(.opacity.combined(with: .offset(y: 8)))
                    .padding(.top, 30)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
            .background(CaptureScrollProbe { capture?.registerScroller($0, for: .homeViewport) })
        }
        .journalCaptureRegion(.homeViewport)
        .scrollIndicators(.hidden)
        .watercolorPage()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: selectedDay)
        .task(id: store.journalRevision) {
            do {
                let updated = try store.journal { repo, _ in try repo.pages() }
                let existingIDs = Set(journals.map(\.id))
                let current = Dictionary(uniqueKeysWithValues: updated.map { ($0.id, $0) })
                journals = journals.compactMap { current[$0.id] } + updated.filter { !existingIDs.contains($0.id) }.shuffled()
            } catch {
                store.message = "首页手帐读取失败，仍可在日历中按日期重试。"
            }
        }
        .sheet(item: $focusedJournal) { JournalReading(page: $0) }
        .onChange(of: selectedDay) { _, day in
            if !Calendar.current.isDate(month, equalTo: day, toGranularity: .month) {
                month = Calendar.current.notebookMonthStart(day)
            }
        }
        .onAppear { capsuleOrder = TimeCapsuleSelection.shuffledIDs(from: store.entries) }
        .onChange(of: store.entries.map(\.id)) { _ in
            capsuleOrder = TimeCapsuleSelection.shuffledIDs(from: store.entries)
        }
    }

    private var timeCapsule: [MemoryEntry] {
        TimeCapsuleSelection.select(from: store.entries, orderedIDs: capsuleOrder)
    }

    @ViewBuilder
    private var cover: some View {
        // Time is the emotional first screen, not another view of the selected
        // calendar month. Old memories and photo-less entries belong here too.
        if !journals.isEmpty {
            CoverCarousel(count: min(8, journals.count), presentingDetail: focusedJournal != nil,
                          label: { "手帐 \(journals[$0].day)" },
                          open: { index in
                              let journal = journals[index]
                              if capture?.openHomeTarget(journal.day) == true { return }
                              if let date = JournalDay.localDate(journal.day) { selectedDay = date }
                              focusedJournal = journal
                          }) { index, width, height, primary in
                VStack(spacing: 5) {
                    JournalPaper(page: journals[index], width: min(width - 16, (height - 43) * 0.75),
                                 media: store.journalMedia, preview: true)
                        .accessibilityHidden(true)
                    Text(journals[index].day).font(Paper.latin(13)).foregroundStyle(Paper.quiet)
                }
                .frame(width: width, height: height)
                .watercolorSurface(radius: 16, tone: .cream)
                .shadow(color: Paper.ink.opacity(primary ? 0.14 : 0.06), radius: primary ? 12 : 6, y: 4)
                .journalCaptureRegion(.cover(journals[index].day))
                .overlay {
                    if capture?.hoveredDay == journals[index].day {
                        RoundedRectangle(cornerRadius: 16).strokeBorder(Paper.accent, lineWidth: 2)
                            .allowsHitTesting(false)
                    }
                }
            }
        } else if !timeCapsule.isEmpty {
            MemoryCoverCarousel(entries: timeCapsule, focusedEntry: $focusedEntry)
                .allowsHitTesting(capture?.isBrowsing != true)
                .id(timeCapsule.map(\.id))
        } else {
            VStack(spacing: 12) {
                WatercolorArt(name: "a06-couple-leaning")
                    .frame(width: 155, height: 126)
                Text("还没有回忆")
                    .font(Paper.display(21))
                    .foregroundStyle(Paper.ink)
                Button("记录第一刻") { onCreateMemory() }
                    .disabled(capture?.isBrowsing == true)
                    .font(Paper.display(16))
                    .padding(.horizontal, 20)
                    .frame(minHeight: 44)
                    .watercolorPrimary()
                    .buttonStyle(PaperPressStyle())
                    .accessibilityIdentifier("time.firstMemory")
            }
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 249)
            .watercolorSurface(radius: 17, tone: .cream)
        }
    }

    private var monthTitle: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(month.formatted(.dateTime.month(.wide).locale(Locale(identifier: "en_US"))))
                .font(Paper.latin(40))
                .italic()
                .tracking(-0.8)
                .foregroundStyle(Paper.ink)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(month.formatted(.dateTime.year()))
                .font(Paper.latin(13))
                .foregroundStyle(Paper.quiet)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                monthButton(by: -1)
                monthButton(by: 1)
            }
        }
    }

    private func monthButton(by amount: Int) -> some View {
        Button { changeMonth(by: amount) } label: {
            WatercolorArt(name: amount < 0 ? "month-prev" : "month-next")
                .frame(width: 15, height: 21)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PaperPressStyle())
        .accessibilityLabel(amount < 0 ? "上个月" : "下个月")
        .accessibilityIdentifier(amount < 0 ? "calendar.previousMonth" : "calendar.nextMonth")
    }

    private var weekdayRow: some View {
        HStack(spacing: 5) {
            ForEach(Array(weekdays.enumerated()), id: \.offset) { _, name in
                Text(name)
                    .font(Paper.body(12, weight: .medium))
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

    @ViewBuilder
    private func dayView(_ date: Date) -> some View {
        let dayEntries = store.entries(on: date)
        let selected = Calendar.current.isDate(date, inSameDayAs: selectedDay)
        let checked = store.isChecked(date)
        let photo = dayEntries.first(where: { !$0.photos.isEmpty })?.photos.first

        let today = Calendar.current.isDateInToday(date)
        // Explicit numeric component: Chinese Date.FormatStyle adds the suffix 日.
        let dayNumber = String(Calendar.current.component(.day, from: date))

        let cell = VStack(spacing: 3) {
                GeometryReader { proxy in
                    let diameter = max(1, min(proxy.size.width, 44))
                    let inside = max(1, diameter - 5)
                    ZStack(alignment: .bottom) {
                        ZStack {
                            if selected || today || checked {
                                CalendarPaintWash(selected: selected)
                            }
                            if let photo {
                                LocalPhoto(filename: photo, corner: 100)
                                    .frame(width: inside, height: inside)
                                    .clipShape(CalendarPaintShape())
                                    .overlay {
                                        CalendarPaintShape()
                                            .stroke(Paper.canvas, lineWidth: 0.7)
                                            .allowsHitTesting(false)
                                    }
                            } else {
                                Text(dayNumber)
                                    .font(Paper.latin(19))
                                    .foregroundStyle(selected ? Paper.paintInk : Paper.ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.65)
                            }
                        }
                        .frame(width: inside, height: inside)
                        .frame(width: diameter, height: diameter)

                        if today && !selected {
                            CalendarInkRing(selected: false)
                                .frame(width: diameter, height: diameter)
                        }
                        if selected {
                            CalendarInkRing(selected: true)
                                .frame(width: diameter, height: diameter)
                                .matchedGeometryEffect(id: "selectedDay", in: selectionNamespace)
                        }
                        if photo != nil {
                            Text(dayNumber)
                                .font(Paper.body(10, weight: .medium))
                                .foregroundStyle(Paper.ink)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Paper.canvas.opacity(0.96), in: Capsule())
                                .offset(y: 2)
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
                .frame(height: 44)

                HStack(spacing: 4) {
                    if checked {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(Paper.accent)
                    } else if !dayEntries.isEmpty || journalDays.contains(JournalDay.key(date)) {
                        CalendarPaintShape()
                            .fill(Paper.paintBorder)
                            .frame(width: 5, height: 5)
                    }
                    if store.partnerChecked(date) {
                        CalendarPaintShape()
                            .stroke(Paper.accent, lineWidth: 0.9)
                            .frame(width: 6, height: 6)
                    }
                }
                .frame(height: 10)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 57)
            .contentShape(Rectangle())
            .journalCaptureRegion(.date(JournalDay.key(date)))
            .overlay {
                if capture?.hoveredDay == JournalDay.key(date) {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(Paper.accent, lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }

        if today && capture?.isBrowsing != true {
            // Avoid a Button recognizer competing with a second long-press
            // recognizer on the same cell. A stationary hold wins; a short tap
            // selects. Moving beyond the limit cancels the hold so month
            // swipes and vertical scrolling still work.
            cell
                .scaleEffect(pressingToday && !reduceMotion ? 0.95 : 1)
                .opacity(pressingToday ? 0.78 : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: pressingToday)
                .gesture(
                    LongPressGesture(minimumDuration: 0.55, maximumDistance: 16)
                        .updating($pressingToday) { value, state, _ in
                            state = value
                        }
                        .exclusively(before: TapGesture())
                        .onEnded { result in
                            switch result {
                            case .first(let completed):
                                guard completed else { return }
                                selectDay(date)
                                checkInToday()
                            case .second:
                                selectDay(date)
                            }
                        }
                )
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(Calendar.current.notebookDayKey(date) + (checked ? " 已打卡" : ""))
                .accessibilityHint(checked ? "查看今日记录" : "长按打卡")
                .accessibilityAction { selectDay(date) }
                .accessibilityAction(named: Text("今日打卡")) { checkInToday() }
                .accessibilityIdentifier("calendar.today")
        } else {
            Button { selectDay(date) } label: { cell }
                .buttonStyle(PaperPressStyle(scale: 0.95))
                .accessibilityLabel(Calendar.current.notebookDayKey(date) + (checked ? " 已打卡" : ""))
                .accessibilityIdentifier("calendar.day." + Calendar.current.notebookDayKey(date))
        }
    }

    private func selectDay(_ date: Date) {
        if capture?.openHomeTarget(JournalDay.key(date)) == true { return }
        guard !Calendar.current.isDate(date, inSameDayAs: selectedDay) else { return }
        NotebookFeedback.selection()
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.83)) {
            selectedDay = date
        }
    }

    private func checkInToday() {
        let before = store.pointBalance
        do {
            guard try store.checkInIfNeeded(for: .now) else { return }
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
                Text(String(Calendar.current.component(.day, from: selectedDay)))
                    .font(Paper.latin(68))
                    .tracking(-1.5)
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
                              ? "checkmark" : "circle.dotted")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Paper.paintInk)
                            .frame(width: 29, height: 29)
                            .background { CalendarPaintWash(selected: store.isChecked(selectedDay)) }
                            .overlay { CalendarInkRing(selected: store.isChecked(selectedDay)) }
                            .accessibilityLabel(store.isChecked(selectedDay) ? "今天已打卡" : "今天可长按打卡")
                    }
                }
            }

            CalendarJournal(day: JournalDay.key(selectedDay))

            if dayEntries.isEmpty && !journalDays.contains(JournalDay.key(selectedDay)) {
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
