import Combine
import SwiftUI
import UIKit

struct CapturePhoto: Identifiable {
    let id = UUID()
    let data: Data
    let image: UIImage
}

enum JournalCaptureRegion: Hashable {
    case photo, photoViewport, editorTop, homeViewport, editorViewport, paperViewport
    case thumbnail(String), composerPaper(String), paper(String), date(String), cover(String), dayPreview(String)
}

struct JournalHoverRing: View {
    let capture: JournalCapture?
    let region: JournalCaptureRegion
    let radius: CGFloat
    var body: some View {
        if let capture {
            JournalObservedHoverRing(capture: capture, region: region, radius: radius)
        }
    }
}

private struct JournalObservedHoverRing: View {
    let capture: JournalCapture
    let region: JournalCaptureRegion
    let radius: CGFloat
    @State private var startedAt: Date?

    var body: some View {
        let outline = RoundedRectangle(cornerRadius: radius)
        Color.clear
            .overlay {
                if let startedAt {
                    TimelineView(.animation) { tick in
                        let progress = min(1, max(0, tick.date.timeIntervalSince(startedAt)))
                        outline.fill(Paper.accent.opacity(0.08))
                            .overlay {
                                outline.trim(from: 0, to: CGFloat(progress))
                                    .stroke(Paper.accent, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                            }
                    }
                }
            }
            .onReceive(capture.$highlightedRegion.removeDuplicates()) { active in
                startedAt = active == region ? capture.hoverStart : nil
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct JournalCaptureFrames: PreferenceKey {
    static let defaultValue: [JournalCaptureRegion: CGRect] = [:]

    static func reduce(value: inout [JournalCaptureRegion: CGRect], nextValue: () -> [JournalCaptureRegion: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct JournalCaptureKey: EnvironmentKey {
    static let defaultValue: JournalCapture? = nil
}

extension EnvironmentValues {
    var journalCapture: JournalCapture? {
        get { self[JournalCaptureKey.self] }
        set { self[JournalCaptureKey.self] = newValue }
    }
}

extension View {
    func journalCaptureRegion(_ region: JournalCaptureRegion) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear.preference(key: JournalCaptureFrames.self,
                    value: [region: proxy.frame(in: .named("journalCapture"))])
            }
        }
    }
}

@MainActor
final class JournalCapture: ObservableObject {
    enum Route: Equatable { case origin, photo, home, paper(String) }

    private struct HeldSticker {
        let image: UIImage
        let size: CGSize
        let centerOffset: CGSize
    }

    private struct Placement {
        let day: String
        let point: CGPoint
        let rect: CGRect
    }

    private struct Destination {
        let id: UUID
        let day: String
        let point: CGPoint
        let page: JournalPage?
        let draft: JournalDraft?
    }

    @Published private(set) var route: Route = .origin
    @Published private(set) var source: CapturePhoto?
    @Published private(set) var finger: CGPoint = .zero
    @Published private var held: HeldSticker?
    @Published private var pendingGhost: (day: String, rect: CGRect, image: UIImage)?
    @Published private(set) var saving = false
    @Published private(set) var notice: String?
    @Published private(set) var undoOperation: UUID?
    @Published private(set) var retry: JournalQuickDrop?
    private var retryStaging: (() -> Void)?
    private var saveOriginal: (() -> Void)?

    var canRetry: Bool { retry != nil || retryStaging != nil }
    var canSaveOriginal: Bool { saveOriginal != nil }

    var isCarrying: Bool { held != nil }
    var hidesOrigin: Bool {
        switch route {
        case .home, .paper: return true
        case .photo, .origin: return false
        }
    }
    var isBrowsing: Bool { route == .home && isCarrying }

    private var frames: [JournalCaptureRegion: CGRect] = [:]
    private var hostBounds = CGRect.zero
    private var store: NotebookStore?
    private let analyzer = JournalSubjectLiftService()
    private var analysis: Result<JournalLiftResult, Error>?
    private var waitingForSubject: CGPoint?
    private var tracking = false
    private var pickup = CGPoint.zero
    @Published private(set) var drawerProgress: CGFloat = 0
    private var drawerStartY: CGFloat?
    private var drawerTopY: CGFloat?
    private(set) var thumbnailFrame: CGRect?
    private(set) var hoverStart = Date.distantPast
    @Published private(set) var highlightedRegion: JournalCaptureRegion?
    private var editorEntry: CGPoint?
    private var paperEntry: CGPoint?
    private var originDay = ""
    private var photoReturnRoute: Route = .origin
    private var hasEditor = false
    private var hasHome = false
    private var reduceMotion = false
    private weak var homeScroll: UIScrollView?
    private weak var editorScroll: UIScrollView?
    private weak var paperScroll: UIScrollView?
    private var edgeScrollTask: Task<Void, Never>?
    private var hoverTask: Task<Void, Never>?
    private var hoverTarget: JournalCaptureRegion?
    private var noticeTask: Task<Void, Never>?
    private var layoutReadyAt = TimeInterval.zero

    func configure(store: NotebookStore, hasHome: Bool, reduceMotion: Bool) {
        self.store = store
        self.hasHome = hasHome
        self.reduceMotion = reduceMotion
    }

    func showPhoto(_ photo: CapturePhoto, day: String, fromEditor: Bool, thumbnail: String, save: (() -> Void)? = nil) {
        guard !saving, !canRetry else { return }
        cancelDrag(restoreOrigin: false)
        photoReturnRoute = .origin
        source = photo
        thumbnailFrame = frames[.thumbnail(thumbnail)]
        originDay = day
        hasEditor = fromEditor
        analysis = nil
        retry = nil
        retryStaging = nil
        pendingGhost = nil
        saveOriginal = save
        show(nil)
        setRoute(.photo)
        analyzer.analyze(photo.data) { [weak self] result in
            guard let self, self.source?.id == photo.id else { return }
            self.analysis = result
            if let point = self.waitingForSubject, self.tracking {
                self.waitingForSubject = nil
                self.lift(at: point)
            }
        }
    }

    func reopenSource(from day: String) {
        guard source != nil, !isCarrying, !saving, !canRetry else { return }
        thumbnailFrame = frames[.thumbnail("destination-source")]
        photoReturnRoute = .paper(day)
        setRoute(.photo)
    }

    func closePhoto() {
        guard !saving else { return }
        cancelDrag(restoreOrigin: false)
        if photoReturnRoute == .origin {
            source = nil
            analysis = nil
        }
        show(nil)
        setRoute(photoReturnRoute)
        photoReturnRoute = .origin
    }

    func saveSource() {
        guard !saving, !tracking else { return }
        saveOriginal?()
    }

    func leaveDestination() {
        guard !saving else { return }
        if isCarrying && hasHome {
            setRoute(.home)
        } else if !isCarrying {
            discardPendingSave()
            setRoute(.origin)
        }
    }

    func updateFrames(_ frames: [JournalCaptureRegion: CGRect], bounds: CGRect? = nil) {
        self.frames = frames
        if let bounds { hostBounds = bounds }
        if isBrowsing { updateHover(at: finger) }
    }

    func canBegin(at point: CGPoint) -> Bool {
        route == .photo && !saving && !tracking && frames[.photo]?.contains(point) == true
            && frames[.photoViewport]?.contains(point) == true
    }

    func registerScroller(_ scroll: UIScrollView, for surface: JournalCaptureRegion) {
        switch surface {
        case .homeViewport: homeScroll = scroll
        case .editorViewport: editorScroll = scroll
        case .paperViewport: paperScroll = scroll
        default: break
        }
    }

    private func startEdgeScrolling() {
        edgeScrollTask?.cancel()
        edgeScrollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                guard !Task.isCancelled, let self, self.isCarrying else { return }
                self.scrollAtEdge()
            }
        }
    }

    private func scrollAtEdge() {
        guard isLayoutReady else { return }
        let scroller: UIScrollView?
        let surface: JournalCaptureRegion
        switch route {
        case .home: (scroller, surface) = (homeScroll, .homeViewport)
        case .origin: (scroller, surface) = (editorScroll, .editorViewport)
        case .paper: (scroller, surface) = (paperScroll, .paperViewport)
        case .photo: return
        }

        guard let scroller, let frame = frames[surface]?.intersection(hostBounds),
              frame.contains(finger) else { return }
        let band: CGFloat = 38
        let above = finger.y - frame.minY
        let below = frame.maxY - finger.y
        let speed = below < band ? (band - below) / 7 : above < band ? -(band - above) / 7 : 0
        guard speed != 0 else { return }
        let offset = scroller.contentOffset
        let inset = scroller.adjustedContentInset
        let top = -inset.top
        let bottom = max(top, scroller.contentSize.height - scroller.bounds.height + inset.bottom)
        let next = min(bottom, max(top, offset.y + speed))
        if next != offset.y {
            scroller.setContentOffset(CGPoint(x: offset.x, y: next), animated: false)
        }
    }

    func touch(_ state: UIGestureRecognizer.State, at point: CGPoint) {
        switch state {
        case .began:
            guard canBegin(at: point), let photo = frames[.photo], !photo.isEmpty else { return }
            tracking = true
            pickup = point
            finger = point
            let normalized = CGPoint(x: (point.x - photo.minX) / photo.width,
                                     y: (point.y - photo.minY) / photo.height)
            if analysis == nil {
                waitingForSubject = normalized
                show("正在识别照片主体")
            } else {
                lift(at: normalized)
            }
        case .changed:
            guard tracking else { return }
            finger = point
            advance(at: point)
        case .ended:
            guard tracking else { return }
            finger = point
            let sticker = held
            let destination = placement(at: point)
            cancelDrag(restoreOrigin: destination == nil)
            if let sticker, let destination { save(sticker, at: destination) }
        case .cancelled, .failed:
            cancelDrag()
        default: break
        }
    }

    func cancelDrag(restoreOrigin: Bool = true) {
        guard tracking || held != nil else { return }
        tracking = false
        edgeScrollTask?.cancel()
        edgeScrollTask = nil
        waitingForSubject = nil
        held = nil
        drawerStartY = nil
        drawerProgress = 0
        editorEntry = nil
        paperEntry = nil
        stopHover()
        if notice == "正在识别照片主体" { show(nil) }
        if restoreOrigin {
            switch route {
            case .home: setRoute(.origin)
            case .origin, .photo, .paper: break
            }
        }
    }

    private func lift(at normalized: CGPoint) {
        guard case .success(let result) = analysis,
              let subject = result.subject(x: normalized.x, y: normalized.y),
              let cutout = result.cutouts[subject],
              let size = JournalAutoPlacement.size(aspect: CGFloat(cutout.width) / CGFloat(cutout.height))
        else {
            show("没有找到可提取的主体", temporary: true)
            return
        }

        let relative = result.positionInCutout(subject, at: normalized)
        held = HeldSticker(image: UIImage(cgImage: cutout), size: size,
            centerOffset: CGSize(width: (0.5 - relative.x) * size.width,
                                 height: (0.5 - relative.y) * size.height))
        show(nil)
        NotebookFeedback.softImpact()
        startEdgeScrolling()
        advance(at: finger)
    }

    private func advance(at point: CGPoint) {
        guard held != nil else { return }
        switch route {
        case .photo:
            guard let photo = frames[.photo], let viewport = frames[.photoViewport],
                  crossesPhotoEdge(point, frame: photo.intersection(viewport)) else { return }
            if case .paper(let day) = photoReturnRoute {
                photoReturnRoute = .origin
                openDay(day)
            } else if hasEditor {
                drawerTopY = frames[.editorTop]?.midY
                drawerStartY = nil
                editorEntry = point
                setRoute(.origin)
            } else if hasHome {
                setRoute(.home)
            } else {
                openDay(originDay)
            }
        case .origin:
            guard hasHome, editorEntry != nil, let top = drawerTopY else { return }
            // Arm the edge only after the finger has been inside the revealed editor.
            if point.y >= top + 14 { drawerStartY = top + 14 }
            guard let start = drawerStartY else { return }
            let progress = min(1, max(0, (start - point.y) / 24))
            if progress != drawerProgress { drawerProgress = progress }
            if progress >= 1 { setRoute(.home) }
        case .home:
            updateHover(at: point)
        case .paper:
            break
        }
    }

    private func crossesPhotoEdge(_ point: CGPoint, frame: CGRect) -> Bool {
        let dx = point.x - pickup.x
        let dy = point.y - pickup.y
        return (dx <= -24 && point.x <= frame.minX + 18)
            || (dx >= 24 && point.x >= frame.maxX - 18)
            || (dy <= -24 && point.y <= frame.minY + 18)
            || (dy >= 24 && point.y >= frame.maxY - 18)
    }

    private func setRoute(_ route: Route) {
        guard route != self.route else { return }
        if self.route == .photo { saveOriginal = nil }
        stopHover()
        layoutReadyAt = ProcessInfo.processInfo.systemUptime + (reduceMotion ? 0.04 : 0.22)
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.20)) { self.route = route }
        if route == .home {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(230))
                guard let self, self.isBrowsing else { return }
                self.updateHover(at: self.finger)
            }
        }
    }

    private var isLayoutReady: Bool {
        ProcessInfo.processInfo.systemUptime >= layoutReadyAt
    }

    @discardableResult
    func openHomeTarget(_ day: String) -> Bool {
        guard isBrowsing else { return false }
        openDay(day)
        return true
    }

    private func openDay(_ day: String) {
        guard day <= JournalDay.key(.now) else {
            show("请选择今天或之前的手帐", temporary: true)
            return
        }
        paperEntry = finger
        setRoute(.paper(day))
        NotebookFeedback.selection()
    }

    private func homeTarget(at point: CGPoint) -> (JournalCaptureRegion, String)? {
        guard frames[.homeViewport]?.intersection(hostBounds).contains(point) == true else { return nil }
        return frames.compactMap { region, frame -> (JournalCaptureRegion, String, CGFloat)? in
            let day: String
            switch region {
            case .date(let value), .cover(let value), .dayPreview(let value): day = value
            default: return nil
            }
            guard day <= JournalDay.key(.now), frame.contains(point) else { return nil }
            return (region, day, hypot(frame.midX - point.x, frame.midY - point.y))
        }.min { $0.2 < $1.2 }.map { ($0.0, $0.1) }
    }

    private func updateHover(at point: CGPoint) {
        guard isLayoutReady else { return }
        let target = homeTarget(at: point)
        guard target?.0 != hoverTarget else { return }
        stopHover()
        guard let (region, day) = target else { return }
        hoverTarget = region
        hoverStart = Date()
        highlightedRegion = region
        hoverTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, self.isBrowsing,
                  self.homeTarget(at: self.finger)?.0 == region else { return }
            self.openDay(day)
        }
    }

    private func stopHover() {
        hoverTask?.cancel()
        hoverTask = nil
        hoverTarget = nil
        if highlightedRegion != nil { highlightedRegion = nil }
    }

    private func placement(at touch: CGPoint) -> Placement? {
        guard drawerProgress == 0 || route != .origin, let held else { return nil }
        let day: String
        switch route {
        case .origin where hasEditor && editorEntry != nil:
            day = originDay
        case .paper(let target):
            guard let paperEntry, hypot(touch.x - paperEntry.x, touch.y - paperEntry.y) >= 8 else { return nil }
            day = target
        default:
            return nil
        }

        guard day <= JournalDay.key(.now), let frame = frames[route == .origin ? .composerPaper(day) : .paper(day)], frame.width > 0,
              let viewport = frames[route == .origin ? .editorViewport : .paperViewport],
              viewport.intersection(hostBounds).contains(touch),
              frame.contains(touch) else { return nil }
        let scale = frame.width / JournalAutoPlacement.width
        let logical = CGPoint(x: (touch.x - frame.minX) / scale,
                              y: (touch.y - frame.minY) / scale)
        let bounds = CGRect(x: 0, y: 0, width: JournalAutoPlacement.width, height: frame.height / scale)
        let center = CGPoint(x: min(bounds.maxX - 0.01, max(0, logical.x + held.centerOffset.width)),
                             y: min(bounds.maxY - 0.01, max(0, logical.y + held.centerOffset.height)))
        guard let rect = JournalAutoPlacement.preciseRect(at: center, size: held.size, pageHeight: bounds.height)
        else { return nil }
        return Placement(day: day, point: center, rect: rect)
    }

    func ghost(for day: String) -> (CGRect, UIImage)? {
        if let pendingGhost, pendingGhost.day == day { return (pendingGhost.rect, pendingGhost.image) }
        guard let held, let placement = placement(at: finger), placement.day == day else { return nil }
        return (placement.rect, held.image)
    }

    @ViewBuilder
    func floatingSticker() -> some View {
        if let held, placement(at: finger) == nil {
            Image(uiImage: held.image)
                .resizable().scaledToFit()
                .frame(width: held.size.width, height: held.size.height)
                .shadow(color: .black.opacity(0.20), radius: 8, y: 4)
                .position(x: finger.x + held.centerOffset.width,
                          y: finger.y + held.centerOffset.height)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func save(_ sticker: HeldSticker, at placement: Placement) {
        guard let store, let source, !saving else { return }
        let destination: Destination
        do {
            destination = try store.journal { repo, _ in
                let draft = try repo.draft(day: placement.day)
                let page = try draft?.page ?? repo.page(day: placement.day)
                return Destination(id: UUID(), day: placement.day, point: placement.point, page: page, draft: draft)
            }
        } catch {
            show("无法读取手帐，请重新放置", temporary: true)
            return
        }

        pendingGhost = (placement.day, placement.rect, sticker.image)
        stage(sticker.image, for: destination, sourceID: source.id)
    }

    private func stage(_ image: UIImage, for destination: Destination, sourceID: UUID) {
        guard let store, !saving else { return }
        saving = true
        retryStaging = nil
        show(nil)
        let media = store.journalMedia
        Task { @MainActor in
            do {
                let asset = try await Task.detached(priority: .userInitiated) {
                    guard let png = image.pngData() else { throw JournalDataError.invalid }
                    return try media.stage(png, kind: .sticker)
                }.value
                commit(JournalQuickDrop(id: destination.id, day: destination.day, media: asset,
                    point: destination.point, expectedRevision: destination.page?.revision ?? 0,
                    sourceSession: sourceID, expectedPageID: destination.page?.id,
                    draftSession: destination.draft?.session))
            } catch {
                saving = false
                retryStaging = { [weak self] in self?.stage(image, for: destination, sourceID: sourceID) }
                show("贴纸保存失败")
            }
        }
    }

    func discardPendingSave() {
        guard canRetry, !saving else { return }
        retry = nil
        retryStaging = nil
        pendingGhost = nil
        show(nil)
    }

    func retrySave() {
        guard !saving else { return }
        if let retry { commit(retry) }
        else { retryStaging?() }
    }

    private func commit(_ request: JournalQuickDrop) {
        guard let store else { return }
        defer { saving = false }
        retry = nil
        do {
            let receipt = try store.journal { repo, _ in try repo.drop(request) }
            pendingGhost = nil
            store.journalChanged(preferredDay: receipt.inDraft == true ? nil : receipt.day)
            NotebookFeedback.success()
            show(receipt.inDraft == true ? "已贴入草稿" : nil,
                 undo: receipt.operation, temporary: true)
        } catch JournalDataError.conflict {
            pendingGhost = nil
            show("手帐已更新，请重新长按放置", temporary: true)
        } catch JournalDataError.draftExists {
            pendingGhost = nil
            show("手帐已更新，请重新长按放置", temporary: true)
        } catch JournalDataError.noSpace {
            pendingGhost = nil
            show("这页已贴满", temporary: true)
        } catch {
            retry = request
            show("贴纸保存失败")
        }
    }

    func undo() {
        guard let operation = undoOperation, let store else { return }
        do {
            _ = try store.journal { repo, _ in try repo.undoDrop(operation) }
            store.journalChanged()
            show("已撤销", temporary: true)
        } catch {
            show("无法撤销已改动的贴纸", temporary: true)
        }
    }

    private func show(_ message: String?, undo: UUID? = nil, temporary: Bool = false) {
        noticeTask?.cancel()
        notice = message
        undoOperation = undo
        if temporary {
            noticeTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(4))
                if !Task.isCancelled { self?.show(nil) }
            }
        }
    }
}

@MainActor
struct JournalCaptureWorkspace<Content: View>: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var capture = JournalCapture()
    let hasHome: Bool
    let content: (JournalCapture) -> Content
    @State private var zoom: CGFloat = 1
    @GestureState private var magnification: CGFloat = 1

    init(hasHome: Bool, @ViewBuilder content: @escaping (JournalCapture) -> Content) {
        self.hasHome = hasHome
        self.content = content
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                content(capture)
                    .environment(\.journalCapture, capture)

                if case .paper(let day) = capture.route {
                    destination(day)
                        .transition(.opacity)
                }
                if let photo = capture.source {
                    photoPreview(photo)
                        .allowsHitTesting(capture.route == .photo)
                        .accessibilityHidden(capture.route != .photo)
                }

                capture.floatingSticker()
                    .zIndex(2)
            }
            .overlay(alignment: .bottom) {
                if capture.notice != nil || capture.undoOperation != nil {
                    HStack(spacing: 12) {
                        if let notice = capture.notice { Text(notice) }
                        if capture.undoOperation != nil {
                            Button("撤销") { capture.undo() }
                        } else if capture.canRetry, !capture.saving {
                            Button("重试") { capture.retrySave() }
                            Button("取消") { capture.discardPendingSave() }
                        }
                    }
                    .font(Paper.body(14))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 8)
                }
            }
            .background {
                CaptureTouchHost(canBegin: capture.canBegin, touch: capture.touch)
            }
            .coordinateSpace(name: "journalCapture")
            .onPreferenceChange(JournalCaptureFrames.self) {
                capture.updateFrames($0, bounds: CGRect(origin: .zero, size: proxy.size))
            }
            .onAppear { capture.configure(store: store, hasHome: hasHome, reduceMotion: reduceMotion) }
            .onChange(of: capture.source?.id) { _, _ in zoom = 1 }
            .onChange(of: reduceMotion) { _, value in
                capture.configure(store: store, hasHome: hasHome, reduceMotion: value)
            }
            .onChange(of: scenePhase) { _, value in
                if value != .active { capture.cancelDrag() }
            }
        }
    }

    private func photoPreview(_ photo: CapturePhoto) -> some View {
        VStack(spacing: 0) {
            HStack {
                Button("返回") { capture.closePhoto() }
                    .frame(minWidth: 44, minHeight: 44)
                Spacer()
                if capture.canSaveOriginal {
                    Button("保存") { capture.saveSource() }
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            .disabled(capture.isCarrying)
            .opacity(capture.route == .photo ? 1 : 0)
            .padding(.horizontal, 16)

            GeometryReader { proxy in
                let aspect = photo.image.size.width / photo.image.size.height
                let width = min(proxy.size.width, proxy.size.height * aspect) * min(4, max(1, zoom * magnification))
                let target = capture.thumbnailFrame ?? .zero
                let returning = capture.route != .photo && !reduceMotion && !target.isEmpty
                let viewport = proxy.frame(in: .named("journalCapture"))
                Image(uiImage: photo.image)
                    .resizable().scaledToFill()
                    .frame(width: returning ? target.width : width, height: returning ? target.height : width / aspect)
                    .clipped()
                    .journalCaptureRegion(.photo)
                    .accessibilityLabel("照片，长按主体并拖动可制作贴纸")
                    .position(x: returning ? target.midX - viewport.minX : proxy.size.width / 2,
                              y: returning ? target.midY - viewport.minY : proxy.size.height / 2)
                    .opacity(capture.route == .photo ? 1 : 0)
                    .gesture(MagnifyGesture()
                        .updating($magnification) { value, scale, _ in
                            if !capture.isCarrying { scale = value.magnification }
                        }
                        .onEnded {
                            if !capture.isCarrying { zoom = min(4, max(1, zoom * $0.magnification)) }
                        })
                    .onTapGesture(count: 2) {
                        if !capture.isCarrying { zoom = zoom > 1 ? 1 : 2 }
                    }
            }
            .clipped()
            .journalCaptureRegion(.photoViewport)
        }
        .foregroundStyle(.white)
        .background(Color.black.opacity(capture.route == .photo ? 1 : 0).ignoresSafeArea())
    }

    private func destination(_ day: String) -> some View {
        VStack(spacing: 0) {
            HStack {
                Button("返回") { capture.leaveDestination() }
                    .frame(minWidth: 44, minHeight: 44)
                    .disabled(capture.saving || (capture.isCarrying && !hasHome))
                Spacer()
                Text(day).font(Paper.display(20))
                Spacer()
                if let photo = capture.source {
                    Button { capture.reopenSource(from: day) } label: {
                        Image(uiImage: photo.image)
                            .resizable().scaledToFill()
                            .frame(width: 32, height: 28)
                            .clipped()
                            .padding(2)
                            .background(.white, in: RoundedRectangle(cornerRadius: 3))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .journalCaptureRegion(.thumbnail("destination-source"))
                    .disabled(capture.isCarrying || capture.saving || capture.canRetry)
                    .accessibilityLabel("返回原照片")
                } else {
                    Color.clear.frame(width: 44, height: 1)
                }
            }
            .padding(.horizontal, 16)
            ScrollView {
                JournalDropPaper(capture: capture, day: day)
                    .padding(16)
                    .background(CaptureScrollProbe { capture.registerScroller($0, for: .paperViewport) })
            }
            .journalCaptureRegion(.paperViewport)
        }
        .watercolorPage()
        .id(day)
    }
}
