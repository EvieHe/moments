import SwiftUI

/// The existing month's photographic cover, now able to rotate through actual memories.
/// No separate entry screen, demo feed, networking, or data mutations.
struct MemoryCoverCarousel: View {
    let entries: [MemoryEntry]
    @Binding var focusedEntry: MemoryEntry?

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var active = 0
    @State private var paused = false
    @State private var dragging = false
    @State private var dragX: CGFloat = 0
    @State private var lastManualAction = Date.distantPast

    private var autoEnabled: Bool {
        entries.count > 1 && !paused && !reduceMotion && !voiceOver
            && scenePhase == .active && focusedEntry == nil
    }

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geometry in
                let width = min(geometry.size.width * 0.72, 292)
                let spread = min(geometry.size.width * 0.33, 123)

                ZStack {
                    ForEach(entries.indices, id: \.self) { index in
                        let distance = relativeDistance(index)
                        Button {
                            lastManualAction = .now
                            if distance == 0 {
                                NotebookFeedback.softImpact()
                                focusedEntry = entries[index]
                            } else {
                                change(by: distance, userInitiated: true)
                            }
                        } label: {
                            coverCard(entries[index], isPrimary: distance == 0)
                                .frame(width: width, height: 266)
                        }
                        .buttonStyle(PaperPressStyle(scale: 0.986))
                        .scaleEffect(distance == 0 ? 1 : (abs(distance) == 1 ? 0.83 : 0.70))
                        .rotation3DEffect(
                            .degrees(Double(-distance) * 10),
                            axis: (x: 0, y: 1, z: 0),
                            perspective: 0.6
                        )
                        .rotationEffect(.degrees(Double(distance) * 2))
                        .offset(
                            x: CGFloat(distance) * spread + dragX * (distance == 0 ? 0.26 : 0.12),
                            y: CGFloat(abs(distance)) * 8
                        )
                        .opacity(abs(distance) > 1 ? 0.62 : 1)
                        .zIndex(Double(3 - abs(distance)))
                        .accessibilityLabel(entries[index].date.formatted(.dateTime.month().day()) + "，查看回忆")
                        .accessibilityHidden(distance != 0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .simultaneousGesture(horizontalSwipe)
            }
            .frame(height: 288)
            .clipped()

            if entries.count > 1 {
                HStack(spacing: 8) {
                    Spacer()
                    ForEach(entries.indices, id: \.self) { index in
                    Button {
                        let distance = relativeDistance(index)
                        if distance != 0 { change(by: distance, userInitiated: true) }
                    } label: {
                        Capsule()
                            .fill(index == active ? Paper.accent : Paper.line)
                            .frame(width: index == active ? 21 : 5, height: 4)
                            .frame(height: 24)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("第 \(index + 1) 段回忆")
                    .accessibilityAddTraits(index == active ? .isSelected : [])
                }
                Spacer()
                Button {
                    paused.toggle()
                    lastManualAction = .now
                    NotebookFeedback.selection()
                } label: {
                    Image(systemName: paused || reduceMotion ? "play" : "pause")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Paper.quiet)
                        .frame(width: 42, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PaperPressStyle())
                .disabled(reduceMotion || voiceOver)
                .accessibilityLabel(paused ? "继续自动轮播" : "暂停自动轮播")
                }
                .padding(.horizontal, 8)
            }
        }
        .task(id: autoEnabled) {
            guard autoEnabled else { return }
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(5.6))
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                if !dragging && Date().timeIntervalSince(lastManualAction) > 8 {
                    change(by: 1, userInitiated: false)
                }
            }
        }
    }

    private func coverCard(_ entry: MemoryEntry, isPrimary: Bool) -> some View {
        ZStack(alignment: .bottomLeading) {
            if let first = entry.photos.first {
                LocalPhoto(filename: first, corner: 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                LinearGradient(
                    colors: [.clear, .black.opacity(0.03), .black.opacity(0.68)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                // Photo-less memories are first-class cards, not blank black covers.
                Paper.canvas
                Circle()
                    .strokeBorder(Paper.line.opacity(0.55), lineWidth: 0.8)
                    .frame(width: 210, height: 210)
                    .offset(x: 128, y: -88)
                Circle()
                    .strokeBorder(Paper.line.opacity(0.35), lineWidth: 0.7)
                    .frame(width: 145, height: 145)
                    .offset(x: 126, y: -88)
            }

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("MOMENTS")
                        .font(Paper.latin(10))
                        .tracking(2)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12, weight: .ultraLight))
                }
                Spacer()
                Text(entry.date.formatted(.dateTime.month(.abbreviated).day().locale(Locale(identifier: "en_US"))))
                    .font(Paper.latin(13))
                    .tracking(1)
                    .padding(.bottom, 7)

                let excerpt = entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
                Text(excerpt.isEmpty ? "这一刻。" : excerpt)
                    .font(Paper.display(21))
                    .lineLimit(isPrimary ? 2 : 1)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(entry.photos.isEmpty ? Paper.ink : Color.white)
            .padding(19)
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(entry.photos.isEmpty ? Paper.line :
                                  Color.white.opacity(isPrimary ? 0.22 : 0.12),
                                  lineWidth: 0.6)
        }
        .shadow(
            color: Paper.ink.opacity(isPrimary ? 0.18 : 0.07),
            radius: isPrimary ? 16 : 10,
            y: isPrimary ? 10 : 5
        )
    }

    private func relativeDistance(_ index: Int) -> Int {
        let count = entries.count
        let distance = (index - active + count) % count
        return distance > count / 2 ? distance - count : distance
    }

    private var horizontalSwipe: some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) * 1.4 else { return }
                dragging = true
                dragX = min(max(value.translation.width, -90), 90)
            }
            .onEnded { value in
                dragging = false
                let x = value.translation.width
                let y = value.translation.height
                if abs(x) > 55 && abs(x) > abs(y) * 1.4 {
                    change(by: x < 0 ? 1 : -1, userInitiated: true)
                }
                withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86)) {
                    dragX = 0
                }
            }
    }

    private func change(by amount: Int, userInitiated: Bool) {
        if userInitiated {
            lastManualAction = .now
            NotebookFeedback.selection()
        }
        withAnimation(reduceMotion ? nil : .spring(response: 0.63, dampingFraction: 0.88)) {
            active = (active + amount % entries.count + entries.count) % entries.count
        }
    }
}
