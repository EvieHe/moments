import SwiftUI

/// Presentation rules used by the homepage and its regression tests.
/// Full text and the saved mood are never discarded while preparing a cover.
enum MemoryCoverPresentation {
    static func excerpt(for entry: MemoryEntry) -> String {
        let text = entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text
    }

    static func moodLabel(for entry: MemoryEntry) -> String? {
        entry.mood.map { "\($0.symbol) \($0.label)" }
    }

    static func spokenSummary(for entry: MemoryEntry) -> String {
        let date = entry.date.formatted(.dateTime.year().month().day())
        let mood = entry.mood.map { "，心情\($0.label)" } ?? ""
        let description = entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return description.isEmpty ? "\(date)\(mood)，照片" : "\(date)\(mood)，\(description)"
    }
}

/// A tactile cover carousel for actual memories: swipe turns the page, a
/// deliberate tap opens a record. Its photo, captions and rounded shape all
/// share one explicit geometry, so scaled-to-fill photos cannot enlarge the card.
struct CoverCarousel<Card: View>: View {
    let count: Int
    let presentingDetail: Bool
    let label: (Int) -> String
    let open: (Int) -> Void
    @ViewBuilder let card: (Int, CGFloat, CGFloat, Bool) -> Card

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var active = 0
    @State private var paused = false
    @State private var dragging = false
    @State private var dragX: CGFloat = 0
    @State private var lastManualAction = Date.distantPast
    @State private var lastSwipeAt = Date.distantPast

    private var cardHeight: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 405 : 332
    }

    private var autoEnabled: Bool {
        count > 1 && !paused && !dragging && !reduceMotion && !voiceOver
            && scenePhase == .active && !presentingDetail
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geometry in
                // The dimensions are proposed by the available iPhone width,
                // never by an unconstrained scaledToFill UIImage.
                let cardWidth = min(geometry.size.width * 0.83, 318)
                let spread = min(geometry.size.width * 0.34, 122)

                ZStack {
                    ForEach(0..<count, id: \.self) { index in
                        let distance = relativeDistance(index)
                        card(index, cardWidth, cardHeight, distance == 0)
                            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .onTapGesture {
                                // A swipe is never an instruction to open a detail.
                                guard !dragging,
                                      Date().timeIntervalSince(lastSwipeAt) > 0.4 else { return }
                                lastManualAction = .now
                                if distance == 0 {
                                    NotebookFeedback.softImpact()
                                    open(index)
                                } else {
                                    change(by: distance, userInitiated: true)
                                }
                            }
                            .scaleEffect(distance == 0 ? 1 : (abs(distance) == 1 ? 0.83 : 0.7))
                            .rotation3DEffect(
                                .degrees(Double(-distance) * 9),
                                axis: (x: 0, y: 1, z: 0),
                                perspective: 0.55
                            )
                            .rotationEffect(.degrees(Double(distance) * 1.8))
                            .offset(
                                x: CGFloat(distance) * spread
                                   + dragX * (distance == 0 ? 0.27 : 0.12),
                                y: CGFloat(abs(distance)) * 8
                            )
                            .opacity(abs(distance) > 1 ? 0.4 : 1)
                            .zIndex(Double(3 - abs(distance)))
                            .allowsHitTesting(abs(distance) <= 1)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(label(index))
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction {
                                if distance == 0 {
                                    open(index)
                                } else {
                                    change(by: distance, userInitiated: true)
                                }
                            }
                            .accessibilityHidden(distance != 0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .simultaneousGesture(horizontalSwipe)
            }
            // Leave room for the card's shadow and rotation. The PHOTO is
            // clipped to its rounded card, not this outer carousel viewport.
            .frame(height: cardHeight + 35)

            if count > 1 {
                HStack(spacing: 8) {
                    Spacer()
                    ForEach(0..<count, id: \.self) { index in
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
                do { try await Task.sleep(for: .seconds(5.6)) }
                catch { return }
                guard !Task.isCancelled else { return }
                if !dragging && Date().timeIntervalSince(lastManualAction) > 8 {
                    change(by: 1, userInitiated: false)
                }
            }
        }
        .onChange(of: count) { _ in
            if active >= count { active = max(count - 1, 0) }
        }
    }

    private func relativeDistance(_ index: Int) -> Int {
        guard count > 0 else { return 0 }
        let distance = (index - active + count) % count
        return distance > count / 2 ? distance - count : distance
    }

    private var horizontalSwipe: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { value in
                let x = value.translation.width
                let y = value.translation.height
                guard abs(x) > abs(y) * 1.4 else { return }
                dragging = true
                dragX = min(max(x, -95), 95)
            }
            .onEnded { value in
                let x = value.translation.width
                let y = value.translation.height
                let horizontal = abs(x) > 14 && abs(x) > abs(y) * 1.4
                // Prevent a Button-like accidental detail opening on touch-up,
                // including a short swipe below the page-turn threshold.
                if horizontal { lastSwipeAt = .now }
                dragging = false
                if horizontal && abs(x) > 52 {
                    change(by: x < 0 ? 1 : -1, userInitiated: true)
                }
                withAnimation(reduceMotion ? nil :
                              .spring(response: 0.36, dampingFraction: 0.86)) {
                    dragX = 0
                }
            }
    }

    private func change(by amount: Int, userInitiated: Bool) {
        guard count > 0 else { return }
        if userInitiated {
            lastManualAction = .now
            NotebookFeedback.selection()
        }
        withAnimation(reduceMotion ? nil :
                      .spring(response: 0.63, dampingFraction: 0.88)) {
            active = (active + amount % count + count) % count
        }
    }
}

struct MemoryCoverCarousel: View {
    let entries: [MemoryEntry]
    @Binding var focusedEntry: MemoryEntry?

    var body: some View {
        CoverCarousel(count: entries.count, presentingDetail: focusedEntry != nil,
                      label: { MemoryCoverPresentation.spokenSummary(for: entries[$0]) },
                      open: { focusedEntry = entries[$0] }) { index, width, height, primary in
            coverCard(entries[index], width: width, height: height, isPrimary: primary)
        }
    }

    /// All layers use the same finite width / height. The outer rounded mask is
    /// applied after sizing, so the image cannot cut off the title, date or mood.
    private func coverCard(_ entry: MemoryEntry, width: CGFloat,
                           height: CGFloat, isPrimary: Bool) -> some View {
        let hasPhoto = !entry.photos.isEmpty
        let foreground = hasPhoto ? Color.white : Paper.ink
        let excerpt = MemoryCoverPresentation.excerpt(for: entry)
        let inset: CGFloat = 7
        let photoWidth = max(1, width - inset * 2)
        let photoHeight = max(1, height - inset * 2)

        return ZStack {
            // The mat uses the approved pigment texture. It occupies the old
            // card bounds; the photograph is inset, not the carousel itself.
            WatercolorSurface(radius: 16, tone: .cream)
            if let filename = entry.photos.first {
                LocalPhoto(filename: filename, corner: 0)
                    .frame(width: photoWidth, height: photoHeight)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .frame(width: width, height: height)
        .overlay {
            if hasPhoto {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.3), location: 0),
                        .init(color: .clear, location: 0.35),
                        .init(color: .black.opacity(0.15), location: 0.56),
                        .init(color: .black.opacity(0.82), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: photoWidth, height: photoHeight)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            } else {
                WatercolorArt(name: "a19-pink-blossoms")
                    .frame(width: min(width * 0.30, 100), height: min(height * 0.29, 90))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(14)
            }
        }
        .overlay(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(entry.date.formatted(
                        .dateTime.month(.abbreviated).day()
                            .locale(Locale(identifier: "en_US"))))
                        .font(Paper.latin(13))
                        .tracking(0.7)
                    Spacer(minLength: 0)
                    if let moodLabel = MemoryCoverPresentation.moodLabel(for: entry) {
                        Text(moodLabel)
                            .font(Paper.display(13))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
                if !excerpt.isEmpty {
                    Text(excerpt)
                        .font(Paper.body(isPrimary ? 21 : 19))
                        .lineSpacing(4)
                        .lineLimit(isPrimary ? 4 : 3)
                        .truncationMode(.tail)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 20)
            .padding(.bottom, 22)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            WatercolorBorder(radius: 16)
        }
        .overlay {
            if hasPhoto {
                WatercolorEdge(radius: 10)
                    .stroke(Paper.paintBorder.opacity(0.62), lineWidth: 0.85)
                    .frame(width: photoWidth, height: photoHeight)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .shadow(color: Paper.ink.opacity(isPrimary ? 0.14 : 0.06),
                radius: isPrimary ? 14 : 8, y: isPrimary ? 8 : 4)
    }
}
