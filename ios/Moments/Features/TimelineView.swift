import SwiftUI

struct TimelineView: View {
    private struct DayGroup: Identifiable {
        let date: Date
        let moments: [Moment]
        var id: Date { date }
    }

    @EnvironmentObject private var store: MomentsStore

    private var groupedMoments: [DayGroup] {
        let calendar = Calendar.current
        let groups = Dictionary(grouping: store.moments) { moment in
            calendar.startOfDay(for: moment.occurredAt)
        }
        return groups.keys
            .sorted(by: >)
            .map { DayGroup(date: $0, moments: groups[$0] ?? []) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                header

                if store.moments.isEmpty {
                    emptyState
                } else {
                    ForEach(groupedMoments) { group in
                        VStack(alignment: .leading, spacing: 12) {
                            dayHeader(group.date)

                            ForEach(group.moments) { moment in
                                MomentCard(moment: moment)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 120)
        }
        .background(MomentsDesign.page)
        .navigationBarHidden(true)
        .refreshable {
            await store.reloadMoments()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Date.now.formatted(.dateTime.month(.wide).year()))
                .font(MomentsDesign.editorialTitle(34))
                .foregroundStyle(MomentsDesign.ink)

            Text("A quiet archive of ordinary days.")
                .font(.system(size: 15, design: .serif))
                .foregroundStyle(MomentsDesign.secondaryInk)
        }
        .padding(.bottom, 6)
    }

    private var emptyState: some View {
        PaperCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Nothing here yet")
                    .font(MomentsDesign.editorialTitle(24))
                Text("Add one small thing from today — a sentence is enough.")
                    .font(.system(size: 16, design: .serif))
                    .foregroundStyle(MomentsDesign.secondaryInk)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func dayHeader(_ date: Date) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(date.formatted(.dateTime.day()))
                .font(MomentsDesign.editorialTitle(34))
            VStack(alignment: .leading, spacing: 0) {
                Text(date.formatted(.dateTime.weekday(.wide)).uppercased())
                Text(date.formatted(.dateTime.month(.abbreviated)).uppercased())
            }
            .font(.system(size: 11, weight: .semibold))
            .tracking(1.2)
            .foregroundStyle(MomentsDesign.secondaryInk)
        }
        .foregroundStyle(MomentsDesign.ink)
    }
}

private struct MomentCard: View {
    @EnvironmentObject private var store: MomentsStore
    let moment: Moment

    var body: some View {
        PaperCard {
            VStack(alignment: .leading, spacing: 14) {
                if let media = moment.media.first {
                    MomentRemotePhoto(media: media, height: 240)
                        .accessibilityIdentifier("moment.media.\(moment.id)")
                }

                Text(moment.text)
                    .font(.system(size: 18, weight: .regular, design: .serif))
                    .foregroundStyle(MomentsDesign.ink)
                    .lineSpacing(5)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 10) {
                    if let mood = moment.mood {
                        Text("\(mood.emoji) \(mood.title)")
                    }
                    Spacer()
                    Text(moment.occurredAt.formatted(.dateTime.hour().minute()))
                    if let authorName = moment.authorName {
                        Text("· \(authorName)")
                    }
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(MomentsDesign.secondaryInk)
            }
        }
        .contextMenu {
            Button(role: .destructive) {
                Task { await store.deleteMoment(moment) }
            } label: {
                Label("Delete Moment", systemImage: "trash")
            }
        }
    }
}

struct MomentRemotePhoto: View {
    let media: MomentMedia
    var height: CGFloat = 220

    var body: some View {
        Group {
            if let url = media.downloadURL {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case let .success(image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure:
                        placeholder(systemName: "exclamationmark.triangle")
                    default:
                        ZStack {
                            Color.black.opacity(0.04)
                            ProgressView()
                        }
                    }
                }
            } else {
                placeholder(systemName: "photo")
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Moment photograph")
    }

    private func placeholder(systemName: String) -> some View {
        ZStack {
            Color.black.opacity(0.06)
            Image(systemName: systemName)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(MomentsDesign.secondaryInk)
        }
    }
}
