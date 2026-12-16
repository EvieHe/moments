import Foundation
import SwiftUI

struct CalendarView: View {
    @EnvironmentObject private var store: MomentsStore
    @State private var visibleMonth = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: .now)) ?? .now
    @State private var selectedDate: Date?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
    private let weekdaySymbols = Calendar.current.veryShortWeekdaySymbols

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                monthHeader
                weekdayHeader
                monthGrid
                selectedDaySection
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 120)
        }
        .background(MomentsDesign.page)
        .navigationBarHidden(true)
        .accessibilityIdentifier("calendar.screen")
    }

    private var monthHeader: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(visibleMonth.formatted(.dateTime.month(.wide)))
                    .font(MomentsDesign.editorialTitle(34))
                Text(visibleMonth.formatted(.dateTime.year()))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(MomentsDesign.secondaryInk)
            }

            Spacer()

            HStack(spacing: 8) {
                monthButton(systemName: "chevron.left", delta: -1)
                monthButton(systemName: "chevron.right", delta: 1)
            }
        }
        .foregroundStyle(MomentsDesign.ink)
    }

    private var weekdayHeader: some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1)
                    .foregroundStyle(MomentsDesign.secondaryInk)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var monthGrid: some View {
        let days = calendarCells(for: visibleMonth)
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, date in
                if let date {
                    dayCell(date)
                } else {
                    Color.clear
                        .aspectRatio(0.86, contentMode: .fit)
                }
            }
        }
    }

    private var selectedDaySection: some View {
        Group {
            if let selectedDate {
                let dayMoments = moments(on: selectedDate)
                VStack(alignment: .leading, spacing: 12) {
                    Text(selectedDate.formatted(.dateTime.month(.wide).day().weekday(.wide)))
                        .font(MomentsDesign.editorialTitle(22))
                    if dayMoments.isEmpty {
                        Text("No moments recorded on this day.")
                            .font(.system(size: 15, design: .serif))
                            .foregroundStyle(MomentsDesign.secondaryInk)
                    } else {
                        ForEach(dayMoments) { moment in
                            PaperCard {
                                VStack(alignment: .leading, spacing: 8) {
                                    if let media = moment.media.first {
                                        MomentRemotePhoto(media: media, height: 170)
                                            .accessibilityIdentifier("calendar.moment.media")
                                    }
                                    Text(moment.text)
                                        .font(.system(size: 16, design: .serif))
                                    HStack {
                                        if let mood = moment.mood { Text(mood.emoji) }
                                        Text(moment.occurredAt.formatted(.dateTime.hour().minute()))
                                    }
                                    .font(.caption)
                                    .foregroundStyle(MomentsDesign.secondaryInk)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
                .padding(.top, 10)
            }
        }
    }

    private func dayCell(_ date: Date) -> some View {
        let hasMoment = !moments(on: date).isEmpty
        let isSelected = selectedDate.map { Calendar.current.isDate($0, inSameDayAs: date) } ?? false

        return Button {
            selectedDate = date
        } label: {
            VStack(spacing: 5) {
                Text(date.formatted(.dateTime.day()))
                    .font(.system(size: 15, weight: isSelected ? .semibold : .regular, design: .serif))
                Circle()
                    .fill(hasMoment ? MomentsDesign.ink : Color.clear)
                    .frame(width: 4, height: 4)
            }
            .foregroundStyle(isSelected ? MomentsDesign.paper : MomentsDesign.ink)
            .frame(maxWidth: .infinity)
            .aspectRatio(0.86, contentMode: .fit)
            .background(isSelected ? MomentsDesign.ink : MomentsDesign.paper.opacity(hasMoment ? 1 : 0.55))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("calendar.day.\(dayKey(date))")
        .accessibilityValue(hasMoment ? "has-moment" : "empty")
    }

    private func monthButton(systemName: String, delta: Int) -> some View {
        Button {
            if let month = Calendar.current.date(byAdding: .month, value: delta, to: visibleMonth) {
                visibleMonth = month
                selectedDate = nil
            }
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 38, height: 38)
                .background(MomentsDesign.paper)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private func moments(on date: Date) -> [Moment] {
        store.moments.filter { Calendar.current.isDate($0.occurredAt, inSameDayAs: date) }
    }

    private func dayKey(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            parts.year ?? 0,
            parts.month ?? 0,
            parts.day ?? 0
        )
    }

    private func calendarCells(for month: Date) -> [Date?] {
        let calendar = Calendar.current
        guard let range = calendar.range(of: .day, in: .month, for: month),
              let firstDay = calendar.date(from: calendar.dateComponents([.year, .month], from: month)) else {
            return []
        }

        let weekday = calendar.component(.weekday, from: firstDay)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        var cells = Array<Date?>(repeating: nil, count: leading)
        for day in range {
            cells.append(calendar.date(byAdding: .day, value: day - 1, to: firstDay))
        }
        return cells
    }
}
