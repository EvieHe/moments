import SwiftUI

// An isolated interaction study. Does not write anything to NotebookStore.
struct CarouselMoment: Identifiable {
    let id: Int
    let title: String
    let note: String
    let date: String
    let photoURL: String
    let tones: [Color]

    static let samples: [CarouselMoment] = [
        .init(id: 1, title: "光落下来的时候", note: "那些普通的下午，也闪闪发光。", date: "03 / 14", photoURL: "https://images.unsplash.com/photo-1490750967868-88aa4486c946?w=1000&fit=crop&q=80", tones: [.brown, .gray]),
        .init(id: 2, title: "海风有它的形状", note: "心事交给海，日子留给我们。", date: "03 / 12", photoURL: "https://images.unsplash.com/photo-1518837695005-2083093ee35b?w=1000&fit=crop&q=80", tones: [.cyan, .indigo]),
        .init(id: 3, title: "山的另一边", note: "在路上，遇见柔软的自己。", date: "03 / 08", photoURL: "https://images.unsplash.com/photo-1500534623283-312aade485b7?w=1000&fit=crop&q=80", tones: [.green, .brown]),
        .init(id: 4, title: "城市在下雨", note: "有些时刻，适合慢慢走。", date: "02 / 27", photoURL: "https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?w=1000&fit=crop&q=80", tones: [.gray, .teal]),
        .init(id: 5, title: "黄昏收集者", note: "把今天的温柔，装进口袋。", date: "02 / 21", photoURL: "https://images.unsplash.com/photo-1470252649378-9c29740c9fa8?w=1000&fit=crop&q=80", tones: [.orange, .brown])
    ]
}

struct CarouselPreviewScreen: View {
    let onEnterMoments: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var current = 0
    @State private var autoplay = true
    @State private var isDragging = false
    @State private var dragOffset: CGFloat = 0
    @State private var lastInteraction = Date.distantPast
    @State private var openedMoment: CarouselMoment?

    private let moments = CarouselMoment.samples

    private var mayAdvanceAutomatically: Bool {
        autoplay && !reduceMotion && !voiceOver && scenePhase == .active && openedMoment == nil
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Paper.background.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 0) {
                    header.padding(.horizontal, 24)
                    Spacer(minLength: 12)

                    Text("珍藏的片刻")
                        .font(Paper.display(39))
                        .foregroundStyle(Paper.ink)
                        .padding(.horizontal, 26)
                    HStack(spacing: 10) {
                        Rectangle().fill(Paper.accent).frame(width: 25, height: 1)
                        Text("A COLLECTION OF MOMENTS")
                            .font(Paper.latin(10))
                            .tracking(2.3)
                            .foregroundStyle(Paper.quiet)
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, 10)

                    Spacer(minLength: 8)
                    carouselStage.frame(height: min(geometry.size.height * 0.62, 475))
                    controlStrip.padding(.horizontal, 30).padding(.top, 16)
                    Spacer(minLength: 12)

                    HStack {
                        Text("只留下值得记住的。")
                            .font(Paper.display(14))
                        Spacer()
                        Text("MOMENTS / STUDY 01")
                            .font(Paper.latin(9))
                            .tracking(1.2)
                    }
                    .foregroundStyle(Paper.quiet)
                    .padding(.horizontal, 26)
                    .padding(.bottom, 16)
                }
                .padding(.top, 8)
            }
        }
        .sheet(item: $openedMoment) { moment in
            CarouselMomentDetail(moment: moment)
                .presentationDragIndicator(.visible)
        }
        .task(id: mayAdvanceAutomatically) {
            guard mayAdvanceAutomatically else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(5.2)) }
                catch { return }
                guard !Task.isCancelled else { return }
                if !isDragging && Date().timeIntervalSince(lastInteraction) > 7 {
                    advance(1, manual: false)
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text("moments")
                .font(Paper.latin(35))
                .italic()
                .tracking(-2)
                .foregroundStyle(Paper.ink)
            Circle().fill(Paper.accent)
                .frame(width: 5, height: 5)
                .offset(x: -7, y: 10)
            Spacer()
            Button {
                NotebookFeedback.selection()
                onEnterMoments()
            } label: {
                HStack(spacing: 7) {
                    Text("进入 App")
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 10, weight: .light))
                }
                .font(.system(size: 12))
                .foregroundStyle(Paper.ink)
                .padding(12)
            }
            .buttonStyle(PaperPressStyle())
            .accessibilityLabel("进入 Moments 主应用")
        }
    }

    private var carouselStage: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width * 0.73, 310)
            let height = min(geometry.size.height - 24, 445)
            let spread = min(geometry.size.width * 0.355, 144)

            ZStack {
                ForEach(moments.indices, id: \.self) { index in
                    let offset = relativeOffset(index)
                    Button {
                        if offset == 0 {
                            lastInteraction = .now
                            NotebookFeedback.softImpact()
                            openedMoment = moments[index]
                        } else {
                            advance(offset, manual: true)
                        }
                    } label: {
                        CarouselMomentCard(
                            moment: moments[index],
                            width: width,
                            height: height,
                            isFront: offset == 0
                        )
                    }
                    .buttonStyle(PaperPressStyle(scale: 0.991))
                    .scaleEffect(scale(for: offset))
                    .rotation3DEffect(
                        .degrees(Double(-offset) * 11),
                        axis: (x: 0, y: 1, z: 0),
                        perspective: 0.65
                    )
                    .rotationEffect(.degrees(Double(offset) * 2.5))
                    .offset(
                        x: CGFloat(offset) * spread + dragOffset * (offset == 0 ? 0.30 : 0.16),
                        y: CGFloat(abs(offset)) * 13
                    )
                    .opacity(abs(offset) == 2 ? 0.65 : 1)
                    .zIndex(Double(3 - abs(offset)))
                    .accessibilityLabel(moments[index].date + "，" + moments[index].title)
                    .accessibilityHint(offset == 0 ? "查看回忆" : "移至中央")
                    .accessibilityHidden(abs(offset) > 1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .highPriorityGesture(swipeGesture)
        }
    }

    private func scale(for offset: Int) -> CGFloat {
        if offset == 0 { return 1 }
        return abs(offset) == 1 ? 0.84 : 0.68
    }

    private func relativeOffset(_ index: Int) -> Int {
        let count = moments.count
        let distance = (index - current + count) % count
        return distance > count / 2 ? distance - count : distance
    }

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 18)
            .onChanged { value in
                isDragging = true
                dragOffset = min(max(value.translation.width, -100), 100)
            }
            .onEnded { value in
                isDragging = false
                let predicted = value.predictedEndTranslation.width
                let travel = abs(value.translation.width) > 55 ? value.translation.width : predicted
                if abs(travel) > 84 {
                    advance(travel < 0 ? 1 : -1, manual: true)
                }
                withAnimation(reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.83)) {
                    dragOffset = 0
                }
            }
    }

    private var controlStrip: some View {
        HStack(spacing: 18) {
            HStack(spacing: 8) {
                ForEach(moments.indices, id: \.self) { index in
                    Button {
                        let distance = relativeOffset(index)
                        if distance != 0 { advance(distance, manual: true) }
                    } label: {
                        Capsule()
                            .fill(index == current ? Paper.accent : Paper.line)
                            .frame(width: index == current ? 26 : 6, height: 5)
                            .frame(height: 34)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("第 \(index + 1) 张")
                    .accessibilityAddTraits(index == current ? .isSelected : [])
                }
            }
            Spacer(minLength: 12)
            Text(String(format: "%02d", current + 1) + " / " + String(format: "%02d", moments.count))
                .font(Paper.latin(14))
                .foregroundStyle(Paper.quiet)
                .monospacedDigit()
            Button {
                lastInteraction = .now
                autoplay.toggle()
                NotebookFeedback.selection()
            } label: {
                Image(systemName: autoplay && !reduceMotion ? "pause" : "play")
                    .font(.system(size: 13))
                    .foregroundStyle(Paper.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PaperPressStyle())
            .accessibilityLabel(autoplay && !reduceMotion ? "暂停自动轮播" : "开启自动轮播")
            .disabled(reduceMotion)
        }
    }

    private func advance(_ count: Int, manual: Bool) {
        if manual {
            lastInteraction = .now
            NotebookFeedback.selection()
        }
        withAnimation(reduceMotion ? nil : .spring(response: 0.68, dampingFraction: 0.86)) {
            current = (current + count % moments.count + moments.count) % moments.count
        }
    }
}

private struct CarouselMomentCard: View {
    let moment: CarouselMoment
    let width: CGFloat
    let height: CGFloat
    let isFront: Bool

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            CarouselMomentPhoto(moment: moment)
                .frame(width: width, height: height)
                .clipped()

            LinearGradient(
                colors: [.black.opacity(0.05), .clear, .black.opacity(0.76)],
                startPoint: .top, endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(String(format: "M / %02d", moment.id))
                        .font(Paper.latin(11)).tracking(2.2)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12, weight: .ultraLight))
                }
                .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text(moment.date)
                    .font(Paper.latin(14)).tracking(2.4)
                    .padding(.bottom, 10)
                Text(moment.title)
                    .font(Paper.display(28))
                    .lineLimit(2)
                    .minimumScaleFactor(0.84)
                if isFront {
                    Text(moment.note)
                        .font(Paper.display(13))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(2)
                        .padding(.top, 10)
                }
            }
            .foregroundStyle(.white)
            .padding(22)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(.white.opacity(isFront ? 0.36 : 0.16), lineWidth: 0.7)
        }
        .shadow(
            color: Paper.ink.opacity(isFront ? 0.23 : 0.12),
            radius: isFront ? 22 : 13,
            y: isFront ? 15 : 9
        )
    }
}

private struct CarouselMomentPhoto: View {
    let moment: CarouselMoment

    var body: some View {
        GeometryReader { geometry in
            AsyncImage(
                url: URL(string: moment.photoURL),
                transaction: Transaction(animation: .easeInOut(duration: 0.3))
            ) { phase in
                if let image = phase.image {
                    image.resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                } else {
                    LinearGradient(
                        colors: moment.tones,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(width: geometry.size.width, height: geometry.size.height)
                }
            }
        }
    }
}

private struct CarouselMomentDetail: View {
    let moment: CarouselMoment
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    CarouselMomentPhoto(moment: moment)
                        .frame(height: 355)
                        .frame(maxWidth: .infinity)
                        .clipped()
                    VStack(alignment: .leading, spacing: 13) {
                        Text(moment.date)
                            .font(Paper.latin(13)).tracking(2)
                            .foregroundStyle(Paper.accent)
                        Text(moment.title)
                            .font(Paper.display(34))
                            .foregroundStyle(Paper.ink)
                        Text(moment.note)
                            .font(Paper.display(19))
                            .foregroundStyle(Paper.quiet)
                            .lineSpacing(8)
                    }
                    .padding(.horizontal, 24)
                }
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .background(Paper.background)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(Paper.ink)
                }
            }
        }
    }
}
