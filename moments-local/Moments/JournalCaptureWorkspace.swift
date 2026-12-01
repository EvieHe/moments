import SwiftUI
import UIKit

struct CapturePhoto: Identifiable {
    let id = UUID()
    let data: Data
    let image: UIImage
}

private enum CaptureRegion: Hashable {
    case photo, candidate, list, row(String), newDate, canvas, canvasViewport
}

private struct CaptureFrames: PreferenceKey {
    static let defaultValue: [CaptureRegion: CGRect] = [:]
    static func reduce(value: inout [CaptureRegion: CGRect], nextValue: () -> [CaptureRegion: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, current in current })
    }
}

private extension View {
    func captureRegion(_ region: CaptureRegion) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear.preference(key: CaptureFrames.self,
                    value: [region: proxy.frame(in: .named("capture"))])
            }
        }
    }
}

struct JournalCaptureWorkspace: View {
    private enum Screen: Equatable { case photo, list, canvas(String) }
    private struct Candidate {
        let image: UIImage
        let size: CGSize
    }
    private struct Destination {
        let day: String?
        let point: CGPoint?
        let page: JournalPage?
    }

    @EnvironmentObject private var store: NotebookStore
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let source: CapturePhoto
    let saveSource: (() -> Bool)?
    let close: () -> Void

    @State private var screen = Screen.photo
    @State private var frames: [CaptureRegion: CGRect] = [:]
    @State private var sourceZoom: CGFloat = 1
    @State private var heldZoom: CGFloat = 1
    @Namespace private var sourceTransition
    @State private var analyzer = JournalSubjectLiftService()
    @State private var analysis: Result<JournalLiftResult, Error>?
    @State private var candidate: Candidate?
    @State private var pages: [JournalPage] = []
    @State private var drafts: [String: JournalDraft] = [:]
    @State private var pendingDrafts: Set<String> = []
    @State private var days: [String] = []
    @State private var visibleCount = 24
    @State private var listPosition: String?
    @State private var recent: String?
    @State private var selections: [String: UUID] = [:]
    @State private var canvasOffsets: [String: CGFloat] = [:]
    @State private var focusOnOpen: UUID?
    @State private var undo: [String: [JournalPage]] = [:]
    @State private var redo: [String: [JournalPage]] = [:]

    @State private var tracking = false
    @State private var start = CGPoint.zero
    @State private var anchor = CGPoint.zero
    @State private var lastTouch = CGPoint.zero
    @State private var hit: CaptureRegion?
    @State private var hover: Task<Void, Never>?
    @State private var readyAt = Date.distantPast
    @State private var openingRow: CGRect?
    @State private var openingViewport: CGRect?
    @State private var openingDay: String?
    @State private var openingPage: JournalPage?
    @State private var ghost: CGRect?
    @State private var ghostPoint: CGPoint?
    @State private var dates = false
    @State private var chosenDate = Date.now
    @State private var locateDate = false
    @State private var saving = false
    @State private var retry: JournalQuickDrop?
    @State private var notice: String?
    @State private var undoOperation: UUID?
    @State private var noticeToken = UUID()
    @State private var confirmCandidateExit = false
    @State private var confirmEmptyPage = false
    @State private var alert: String?
    @State private var pendingSubject: CGPoint?
    @State private var inFlightID: UUID?
    @State private var settledSticker: UIImage?
    @State private var settledScale: CGFloat = 1
    @State private var settledOpacity: Double = 1
    @State private var settledAnchor: CGPoint = .zero

    private var today: String { JournalDay.key(.now) }
    private var activePage: JournalPage? {
        if let openingPage { return openingPage }
        guard case .canvas(let day) = screen else { return nil }
        return page(on: day)
    }

    var body: some View {
        GeometryReader { proxy in
            let content = workspace(size: proxy.size)
                .coordinateSpace(name: "capture")
                .onPreferenceChange(CaptureFrames.self) { frames = $0 }
            if store.journalAcceptanceEnabled {
                CaptureTouchHost(content: content, canBegin: canBegin, touch: touch,
                                 scroll: scrollVelocity)
            } else {
                content
            }
        }
        .task {
            guard store.journalAcceptanceEnabled else { return }
            analyzer.analyze(source.data) { result in
                analysis = result
                if let point = pendingSubject {
                    pendingSubject = nil
                    lift(at: point, continuing: tracking)
                }
            }
        }
        .onChange(of: phase) { _, value in
            if value != .active {
                cancelTouch()
                if case .canvas(let day) = screen { _ = flushDraft(day) }
            }
        }
        .sheet(isPresented: $dates) {
            NavigationStack {
                DatePicker("手帐日期", selection: $chosenDate, in: ...Date.now, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .padding(20)
                    .navigationTitle(locateDate ? "查找日期" : "选择日期")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("取消") { dates = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("确定") {
                                dates = false
                                let day = JournalDay.key(chosenDate)
                                if locateDate {
                                    if let index = days.firstIndex(of: day) {
                                        visibleCount = max(visibleCount, index + 1)
                                        listPosition = day
                                    } else { show("这一天还没有手帐") }
                                } else { choose(day) }
                            }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
        .alert("保留待放置的贴纸？", isPresented: $confirmCandidateExit) {
            Button("继续放置", role: .cancel) {}
            Button("丢弃贴纸", role: .destructive) {
                candidate = nil
                retry = nil
                returnToPhoto()
            }
        } message: {
            Text("这张贴纸还没有保存。")
        }
        .confirmationDialog("清空这一天的手帐？", isPresented: $confirmEmptyPage, titleVisibility: .visible) {
            Button("清空手帐", role: .destructive) {
                if case .canvas(let day) = screen { finish(day, allowEmptyPage: true) }
            }
            Button("继续编辑", role: .cancel) {}
        } message: {
            Text("收藏的贴纸仍可使用。")
        }
        .alert("操作未完成", isPresented: Binding(get: { alert != nil }, set: { if !$0 { alert = nil } })) {
            Button("好", role: .cancel) { alert = nil }
        } message: { Text(alert ?? "") }
        .statusBarHidden(screen == .photo)
    }

    private func workspace(size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            (screen == .photo ? Color.black : Paper.canvas).ignoresSafeArea()
            VStack(spacing: 0) {
                header
                if screen == .photo {
                    photo
                } else if let page = activePage {
                    canvas(page, width: max(1, size.width - 32))
                } else if case .canvas(let day) = screen {
                    canvas(blankPage(day), width: max(1, size.width - 32))
                } else {
                    list
                }
            }
            if (tracking || saving), let candidate {
                Image(uiImage: candidate.image)
                    .resizable().scaledToFit()
                    .frame(width: hit == nil ? 112 : 101, height: hit == nil ? 112 : 101)
                    .shadow(color: .black.opacity(0.22), radius: 8, y: 4)
                    .position(anchor)
                    .opacity(ghost == nil ? 1 : 0.35)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            if let settledSticker {
                Image(uiImage: settledSticker).resizable().scaledToFit()
                    .frame(width: 104, height: 104)
                    .scaleEffect(settledScale)
                    .opacity(settledOpacity)
                    .position(settledAnchor)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            if let notice {
                HStack(spacing: 12) {
                    Text(notice).font(Paper.body(14))
                    if let op = undoOperation { Button("撤销") { undoDrop(op) } }
                    if let retry, !saving {
                        Button("重试") { commit(retry) }
                    } else if case .canvas(let day) = screen, pendingDrafts.contains(day) {
                        Button("重试") {
                            if flushDraft(day) { show("草稿已保存", temporary: true) }
                        }
                    }
                }
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(.regularMaterial, in: Capsule())
                .padding(12)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 4) {
            icon("chevron.left", label: screen == .photo ? "返回原记录" : "返回") {
                switch screen {
                case .photo: pendingSubject = nil; close()
                case .list: requestReturnToPhoto()
                case .canvas(let day):
                    if flushDraft(day) {
                        focusOnOpen = nil
                        showList()
                    }
                }
            }
            Spacer()
            if screen == .photo {
                if store.journalAcceptanceEnabled {
                    icon("book.closed", label: "手帐") {
                        if let recent { open(recent) } else { showList() }
                    }
                }
                if let saveSource {
                    Button("保存") {
                        if !saveSource() { alert = "原记录保存失败，请重试。" }
                    }
                    .frame(minWidth: 44, minHeight: 44)
                }
            } else {
                if let page = activePage {
                    Text(page.day).font(Paper.display(18))
                } else {
                    Text("手帐").font(Paper.display(22))
                }
                Spacer()
                if case .canvas(let day) = screen, let draft = drafts[day] {
                    Button("完成") {
                        if draft.page.elements.isEmpty { confirmEmptyPage = true }
                        else { finish(day) }
                    }
                    .frame(minWidth: 44, minHeight: 44)
                }
                if screen == .list {
                    icon("calendar", label: "查找日期") { chooseDate(locate: true) }
                    icon("plus", label: "新建手帐") { chooseDate(locate: false) }
                        .captureRegion(.newDate)
                }
                Button(action: requestReturnToPhoto) {
                    Image(uiImage: source.image)
                        .resizable().scaledToFit()
                        .frame(maxWidth: 52, maxHeight: 53)
                        .padding(3)
                        .background(.white)
                        .shadow(color: .black.opacity(0.17), radius: 3, y: 2)
                        .matchedGeometryEffect(id: source.id, in: sourceTransition)
                        .frame(width: 62, height: 60)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("返回原照片")
            }
        }
        .foregroundStyle(screen == .photo ? Color.white : Paper.ink)
        .padding(.horizontal, 12)
        .frame(minHeight: 60)
        .disabled(tracking || saving)
    }

    private var photo: some View {
        GeometryReader { proxy in
            let aspect = source.image.size.width / source.image.size.height
            let width = min(proxy.size.width, proxy.size.height * aspect)
            Image(uiImage: source.image)
                .resizable().scaledToFit()
                .frame(width: width * sourceZoom, height: width / aspect * sourceZoom)
                .captureRegion(.photo)
                .matchedGeometryEffect(id: source.id, in: sourceTransition)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                .gesture(MagnificationGesture()
                    .onChanged { sourceZoom = min(4, max(1, heldZoom * $0)) }
                    .onEnded { _ in heldZoom = sourceZoom })
                .onTapGesture(count: 2) {
                    sourceZoom = sourceZoom > 1 ? 1 : 2
                    heldZoom = sourceZoom
                }
                .accessibilityActions {
                    if store.journalAcceptanceEnabled {
                        Button("提取照片主体") {
                            lift(at: CGPoint(x: 0.5, y: 0.5), continuing: false, accessible: true)
                        }
                    }
                }
                .clipped()
        }
        .clipped()
    }

    private var list: some View {
        VStack(spacing: 4) {
            if let candidate {
                HStack {
                    Image(uiImage: candidate.image).resizable().scaledToFit()
                        .frame(width: 72, height: 66)
                        .opacity(tracking || saving ? 0 : 1)
                        .captureRegion(.candidate)
                        .accessibilityLabel("待放置贴纸")
                    Spacer()
                    icon("bookmark", label: "收藏贴纸") { place(Destination(day: nil, point: nil, page: nil)) }
                    icon("xmark", label: "丢弃待放置贴纸") { self.candidate = nil; retry = nil; notice = nil }
                }
                .padding(.horizontal, 25)
                .disabled(saving)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(days.prefix(visibleCount), id: \.self) { day in
                        Button { choose(day) } label: {
                            HStack(spacing: 15) {
                                if let page = page(on: day) {
                                    JournalPaper(page: page, width: 48, media: store.journalMedia, preview: true)
                                        .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                                        .accessibilityHidden(true)
                                } else {
                                    Image(systemName: "book.closed").frame(width: 48, height: 64)
                                }
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(day == today ? "今天" : day).font(Paper.display(19))
                                    if drafts[day] != nil {
                                        Text("继续编辑").font(Paper.body(12)).foregroundStyle(Paper.quiet)
                                    } else if recent == day && day != today {
                                        Text("最近").font(Paper.body(12)).foregroundStyle(Paper.quiet)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 12))
                            }
                            .foregroundStyle(Paper.ink)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background {
                                if hit == .row(day) {
                                    RoundedRectangle(cornerRadius: 8).fill(Paper.accent.opacity(0.13))
                                }
                            }
                            .scaleEffect(hit == .row(day) && !reduceMotion ? 1.035 : 1)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: hit)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .captureRegion(.row(day))
                        .id(day)
                        Hairline()
                    }
                    if visibleCount < days.count {
                        Button("更多手帐") { visibleCount += 24 }.frame(minHeight: 44)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 18)
            }
            .scrollPosition(id: $listPosition)
            .captureRegion(.list)
        }
    }

    private func canvas(_ page: JournalPage, width: CGFloat) -> some View {
        VStack(spacing: 4) {
            ScrollView {
                JournalPaper(page: page, width: width, media: store.journalMedia,
                    selected: selections[page.day],
                    ghost: ghost.flatMap { rect in candidate.map { (rect, $0.image) } },
                    select: tracking ? nil : { selections[page.day] = $0 },
                    move: tracking ? nil : { id, delta in moveLayer(id, delta: delta, on: page) })
                    .captureRegion(.canvas)
                    .background {
                        CaptureScrollPosition(initial: focusOnOpen.flatMap { id in
                            page.elements.first(where: { $0.id == id }).map { max(0, ($0.rect.minY - 30) * width / 360) }
                        } ?? canvasOffsets[page.day, default: 0], focus: focusOnOpen) { offset in
                            if openingPage == nil { canvasOffsets[page.day] = offset }
                        }
                    }
                    .padding(16)
            }
            .captureRegion(.canvasViewport)
            if !tracking {
                HStack {
                    icon("arrow.uturn.backward", label: "撤销编辑") { history(page, backward: true) }
                        .disabled(undo[page.day, default: []].isEmpty)
                    icon("arrow.uturn.forward", label: "重做编辑") { history(page, backward: false) }
                        .disabled(redo[page.day, default: []].isEmpty)
                    Spacer()
                    if let id = selections[page.day] {
                        icon("rotate.right", label: "旋转贴纸") {
                            edit(page) { p in
                                if let index = p.elements.firstIndex(where: { $0.id == id }) {
                                    p.elements[index].rotation =
                                        (p.elements[index].rotation + .pi / 12).truncatingRemainder(dividingBy: 2 * .pi)
                                }
                            }
                        }
                        Menu {
                            Button("放大") { resizeLayer(id, factor: 1.15, on: page) }
                            Button("缩小") { resizeLayer(id, factor: 1 / 1.15, on: page) }
                            Button("移到最前") { orderLayer(id, front: true, on: page) }
                            Button("移到最后") { orderLayer(id, front: false, on: page) }
                        } label: {
                            Image(systemName: "ellipsis").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("更多图层操作")
                        icon("trash", label: "删除图层") {
                            edit(page) { $0.elements.removeAll { $0.id == id } }
                            selections[page.day] = nil
                        }
                    }
                }
                .padding(.horizontal, 14)
            }
        }
        .disabled(saving)
        .id(page.day)
    }

    private func icon(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func chooseDate(locate: Bool) {
        locateDate = locate
        chosenDate = .now
        dates = true
    }

    private func page(on day: String) -> JournalPage? {
        drafts[day]?.page ?? pages.first { $0.day == day }
    }

    private func blankPage(_ day: String) -> JournalPage {
        JournalPage(id: UUID(), owner: store.deviceID, day: day,
                    originZone: TimeZone.current.identifier, revision: 0)
    }

    private func reload() throws {
        let values = try store.journal { repo, _ in (try repo.pages(), try repo.drafts()) }
        pages = values.0
        drafts = Dictionary(uniqueKeysWithValues: values.1.map { ($0.page.day, $0) })
        var seen = Set<String>()
        days = ([today] + (recent.map { [$0] } ?? []) + pages.map(\.day) + values.1.map { $0.page.day })
            .filter { seen.insert($0).inserted }
    }

    private func showList() {
        do {
            try reload()
            change(.list)
        } catch { alert = "手帐列表读取失败，请重试。" }
    }

    private func open(_ day: String) {
        do {
            try reload()
            change(.canvas(day))
        } catch { alert = "手帐读取失败，请重试。" }
    }

    private func change(_ screen: Screen) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.26)) { self.screen = screen }
    }

    private func requestReturnToPhoto() {
        if candidate != nil { confirmCandidateExit = true }
        else { returnToPhoto() }
    }

    private func returnToPhoto() {
        if case .canvas(let day) = screen {
            guard flushDraft(day) else { return }
            recent = day
            focusOnOpen = nil
        }
        change(.photo)
    }

    private func canBegin(_ point: CGPoint) -> Bool {
        guard !saving, !tracking else { return false }
        switch screen {
        case .photo: return frames[.photo]?.contains(point) == true
        case .list: return candidate != nil && frames[.candidate]?.contains(point) == true
        case .canvas: return false
        }
    }

    private func touch(_ state: UIGestureRecognizer.State, _ point: CGPoint) {
        switch state {
        case .began:
            tracking = true
            dropSession = JournalDropSession()
            start = point
            anchor = point
            lastTouch = point
            if screen == .photo, let frame = frames[.photo], !frame.isEmpty {
                let normalized = CGPoint(x: (point.x - frame.minX) / frame.width,
                                         y: (point.y - frame.minY) / frame.height)
                if analysis == nil {
                    pendingSubject = normalized
                    show("正在识别主体")
                } else {
                    lift(at: normalized, continuing: true)
                }
            } else {
                readyAt = .distantPast
            }
        case .changed:
            guard tracking else { return }
            update(displayAnchor(for: point), moved: point != lastTouch)
            lastTouch = point
        case .ended:
            guard tracking else { return }
            release(at: displayAnchor(for: point))
        case .cancelled, .failed:
            cancelTouch()
        default: break
        }
    }

    private func lift(at point: CGPoint, continuing: Bool, accessible: Bool = false) {
        guard screen == .photo, !saving else { return }
        guard case .success(let result) = analysis,
              let index = result.subject(x: point.x, y: point.y) ?? (accessible ? result.cutouts.keys.min() : nil),
              let cutout = result.cutouts[index],
              let size = JournalAutoPlacement.size(aspect: CGFloat(cutout.width) / CGFloat(cutout.height)) else {
            cancelTouch()
            show(analysis == nil ? "正在识别主体，请稍后再试" : "没有找到可提取的主体")
            return
        }
        do { try reload() }
        catch {
            cancelTouch()
            alert = "手帐列表读取失败，请重试。"
            return
        }
        candidate = Candidate(image: UIImage(cgImage: cutout), size: size)
        retry = nil
        notice = nil
        undoOperation = nil
        start = lastTouch
        anchor = lastTouch
        tracking = continuing
        readyAt = Date.now.addingTimeInterval(reduceMotion ? 0 : 0.26)
        change(.list)
        NotebookFeedback.softImpact()
    }

    private func row(at point: CGPoint) -> CaptureRegion? {
        if frames[.newDate]?.contains(point) == true { return .newDate }
        guard frames[.list]?.contains(point) == true else { return nil }
        for day in days.prefix(visibleCount) {
            if frames[.row(day)]?.contains(point) == true { return .row(day) }
        }
        return nil
    }

    private func displayAnchor(for touch: CGPoint) -> CGPoint {
        let viewport: CGRect?
        if openingPage == nil { viewport = frames[.list] }
        else if Date.now < readyAt { viewport = openingViewport }
        else { viewport = frames[.canvasViewport] }
        guard let viewport, viewport.contains(touch) else { return touch }
        let distanceToEdge = min(touch.y - viewport.minY, viewport.maxY - touch.y)
        return CGPoint(x: touch.x, y: touch.y - min(24, distanceToEdge / 2))
    }

    private func update(_ point: CGPoint, moved: Bool) {
        anchor = point
        guard candidate != nil else { return }

        if let page = openingPage {
            if Date.now < readyAt {
                if openingRow?.contains(point) != true { resetOpening(at: point) }
                return
            }
            if dropSession?.phase == .opening { dropSession?.opened() }
            if moved || ghost != nil,
               let candidate, let rect = canvasRect(at: point, page: page, size: candidate.size) {
                ghost = rect
                ghostPoint = logicalPoint(point)
                dropSession?.move(to: point, over: nil, at: ProcessInfo.processInfo.systemUptime, canvas: ghostPoint)
            } else if ghost != nil {
                ghost = nil
                ghostPoint = nil
            }
            return
        }

        guard Date.now >= readyAt, hypot(point.x - start.x, point.y - start.y) > 8,
              moved || hit != nil else { return }
        let target = row(at: point)
        dropSession?.move(to: point, over: dropTarget(target), at: ProcessInfo.processInfo.systemUptime)
        let didChange = target != hit
        let dwellOrigin = dwellPoint ?? point
        guard didChange || hypot(point.x - dwellOrigin.x, point.y - dwellOrigin.y) > JournalDropSession.tolerance else { return }
        hover?.cancel()
        hit = target
        dwellPoint = point
        if didChange && target != nil { NotebookFeedback.selection() }
        guard let target else { return }
        hover = Task { @MainActor in
            try? await Task.sleep(for: .seconds(JournalDropSession.dwell))
            guard !Task.isCancelled, tracking, hit == target, row(at: anchor) == target,
                  dropSession?.tick(at: ProcessInfo.processInfo.systemUptime) != nil else { return }
            switch target {
            case .row(let day):
                openingDay = day
                openingViewport = frames[.list]
                openingRow = frames[target]?.intersection(frames[.list] ?? .null)
                openingPage = page(on: day) ?? blankPage(day)
                readyAt = .now.addingTimeInterval(reduceMotion ? 0 : 0.26)
                change(.canvas(day))
            case .newDate:
                NotebookFeedback.selection()
            default: break
            }
        }
    }

    @State private var dwellPoint: CGPoint?
    @State private var dropSession: JournalDropSession?

    private func logicalPoint(_ point: CGPoint) -> CGPoint? {
        guard let frame = frames[.canvas], frame.width > 0,
              frames[.canvasViewport]?.contains(point) == true, frame.contains(point) else { return nil }
        return CGPoint(x: (point.x - frame.minX) * 360 / frame.width,
                       y: (point.y - frame.minY) * 360 / frame.width)
    }

    private func canvasRect(at point: CGPoint, page: JournalPage, size: CGSize) -> CGRect? {
        guard let logical = logicalPoint(point) else { return nil }
        return JournalAutoPlacement.preciseRect(at: logical, size: size, pageHeight: page.height)
    }

    private func dropTarget(_ region: CaptureRegion?) -> JournalDropTarget? {
        switch region {
        case .row(let day): return .page(day)
        case .newDate: return .newDate
        default: return nil
        }
    }

    private func resetOpening(at point: CGPoint) {
        clearTouch()
        tracking = true
        dropSession = JournalDropSession()
        start = point
        readyAt = .now.addingTimeInterval(reduceMotion ? 0 : 0.26)
        change(.list)
    }

    private func release(at point: CGPoint) {
        let expandedPage = openingPage
        let transitioning = Date.now < readyAt
        let releaseTarget: JournalDropTarget?
        if let day = openingDay {
            releaseTarget = transitioning && openingRow?.contains(point) == true ? .page(day) : nil
        } else {
            releaseTarget = !transitioning && row(at: point) == hit ? dropTarget(hit) : nil
        }
        let rect = expandedPage.flatMap { page in
            candidate.flatMap { canvasRect(at: point, page: page, size: $0.size) }
        }
        let placement = rect != nil && rect == ghost ? ghostPoint : nil
        let intent = dropSession?.release(over: releaseTarget, canvas: placement)
        clearTouch()

        guard candidate != nil else { return }
        switch intent {
        case .automatic(let day):
            place(Destination(day: day, point: nil, page: nil))
        case .precise(let day, let point):
            place(Destination(day: day, point: point, page: expandedPage))
        case .chooseDate:
            chooseDate(locate: false)
        default:
            if expandedPage != nil { change(.list) }
        }
    }

    private func clearTouch() {
        hover?.cancel()
        hover = nil
        tracking = false
        hit = nil
        dwellPoint = nil
        dropSession = nil
        openingDay = nil
        openingPage = nil
        openingRow = nil
        openingViewport = nil
        ghost = nil
        ghostPoint = nil
    }

    private func cancelTouch() {
        let wasOpening = openingDay != nil
        pendingSubject = nil
        clearTouch()
        if wasOpening { change(.list) }
    }

    private func scrollVelocity() -> (CGRect, CGFloat)? {
        guard tracking, candidate != nil, Date.now >= readyAt,
              let viewport = frames[openingPage == nil ? .list : .canvasViewport],
              viewport.contains(anchor) else { return nil }
        let band: CGFloat = 36
        let top = anchor.y - viewport.minY
        let bottom = viewport.maxY - anchor.y
        if top < band { return (viewport, -max(1, (band - top) / 5)) }
        if bottom < band { return (viewport, max(1, (band - bottom) / 5)) }
        return nil
    }

    private func choose(_ day: String) {
        guard !saving, !tracking else { return }
        if candidate != nil { place(Destination(day: day, point: nil, page: nil)) }
        else { open(day) }
    }

    private func place(_ destination: Destination) {
        guard !saving, let candidate else { return }
        let day = destination.day
        let point = destination.point
        let draftSession = day.flatMap { drafts[$0]?.session }
        let session = source.id
        if let retry, retry.day == day, retry.point == point,
           retry.expectedRevision == destination.page?.revision {
            commit(retry)
            return
        }

        saving = true
        retry = nil
        if let dock = frames[.candidate], !dock.isEmpty,
           !frames.values.contains(where: { $0.contains(anchor) }) || anchor == .zero {
            anchor = CGPoint(x: dock.midX, y: dock.midY)
        }
        show("正在保存")
        let operation = UUID()
        inFlightID = operation
        let media = store.journalMedia
        let cutout = candidate.image
        let targetPageID = day.flatMap { page(on: $0)?.id }
        DispatchQueue.global(qos: .userInitiated).async {
            let staged = Result {
                guard let data = cutout.pngData() else { throw JournalDataError.invalid }
                return try media.stage(data, kind: .sticker)
            }
            DispatchQueue.main.async {
                guard inFlightID == operation else { return }
                switch staged {
                case .success(let asset):
                    commit(JournalQuickDrop(id: operation, day: day, media: asset, point: point,
                        expectedRevision: destination.page?.revision, sourceSession: session,
                        expectedPageID: point == nil ? nil : targetPageID, draftSession: draftSession))
                case .failure(let error):
                    saving = false
                    inFlightID = nil
                    change(.list)
                    show(errorText(error))
                }
            }
        }
    }

    private func commit(_ request: JournalQuickDrop) {
        saving = true
        show("正在保存")
        defer { saving = false; inFlightID = nil }
        do {
            let previousDraft = request.day.flatMap { drafts[$0] }
            let receipt = try store.journal { repo, _ in
                try repo.drop(request)
            }
            let sticker = candidate?.image
            let releasedAt = anchor
            candidate = nil
            retry = nil
            anchor = .zero
            store.journalChanged(preferredDay: receipt.inDraft == true ? nil : receipt.day)
            NotebookFeedback.success()
            if let day = receipt.day, let element = receipt.element {
                recent = day
                if receipt.inDraft == true, let old = previousDraft?.page {
                    undo[day] = Array((undo[day, default: []] + [old]).suffix(30))
                    redo[day] = nil
                }
                selections[day] = element.id
                focusOnOpen = element.id
                do { try reload() }
                catch { alert = "贴纸已保存，手帐读取失败，请重新打开该日期。" }
                let logicalWidth = frames[.canvas]?.width ?? (frames[.list]?.width ?? 360) - 32
                let scale = logicalWidth / 360
                let viewport = frames[.canvasViewport] ?? frames[.list] ?? .zero
                let center = CGPoint(x: viewport.midX + (element.rect.midX - 180) * scale,
                                     y: viewport.minY + min(element.rect.midY * scale + 16, viewport.height * 0.55))
                settle(sticker, from: releasedAt, towards: center, scale: min(1, scale * 1.15))
                change(.canvas(day))
                show(receipt.inDraft == true ? "已贴入草稿" : "已放入 \(day)",
                     undo: receipt.inDraft == true ? nil : receipt.operation, temporary: true)
            } else {
                show("已收藏", temporary: true)
            }
        } catch {
            if let failure = error as? JournalDataError,
               failure == .conflict || failure == .draftExists || failure == .noSpace {
                retry = nil
                try? reload()
            } else { retry = request }
            change(.list)
            show(errorText(error))
        }
    }

    private func settle(_ image: UIImage?, from origin: CGPoint, towards destination: CGPoint, scale: CGFloat) {
        guard !reduceMotion, let image else { return }
        settledSticker = image
        settledAnchor = origin
        settledOpacity = 1
        settledScale = 1
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(16))
            withAnimation(.easeOut(duration: 0.24)) {
                settledAnchor = destination
                settledScale = scale
                settledOpacity = 0
            }
            try? await Task.sleep(for: .milliseconds(250))
            settledSticker = nil
        }
    }

    private func undoDrop(_ operation: UUID) {
        do {
            _ = try store.journal { repo, _ in try repo.undoDrop(operation) }
            store.journalChanged()
            try reload()
            show("已撤销", temporary: true)
        } catch { show(errorText(error)) }
    }

    private func finish(_ day: String, allowEmptyPage: Bool = false) {
        guard flushDraft(day), let draft = drafts[day] else { return }
        do {
            _ = try store.journal { repo, _ in
                try repo.commitDraft(day: day, session: draft.session, operation: UUID(), removeEmptyPage: allowEmptyPage)
            }
            store.journalChanged()
            try reload()
            undo[day] = nil
            redo[day] = nil
            show(allowEmptyPage ? "已清空手帐" : "已保存手帐", temporary: true)
            NotebookFeedback.success()
        } catch { show(errorText(error)) }
    }

    private func resizeLayer(_ id: UUID, factor: CGFloat, on page: JournalPage) {
        edit(page) { modified in
            guard let index = modified.elements.firstIndex(where: { $0.id == id }) else { return }
            let element = modified.elements[index]
            modified.elements[index].scale = max(0.25, min(3, element.scale * factor))
        }
    }

    private func orderLayer(_ id: UUID, front: Bool, on page: JournalPage) {
        edit(page) { modified in
            guard let index = modified.elements.firstIndex(where: { $0.id == id }) else { return }
            let layer = modified.elements.remove(at: index)
            modified.elements.insert(layer, at: front ? modified.elements.count : 0)
        }
    }

    private func moveLayer(_ id: UUID, delta: CGSize, on page: JournalPage) {
        edit(page) { modified in
            guard let index = modified.elements.firstIndex(where: { $0.id == id }) else { return }
            let rect = modified.elements[index].rect
            modified.elements[index].rect.origin = CGPoint(
                x: min(360 - rect.width, max(0, rect.minX + delta.width)),
                y: min(page.height - rect.height, max(0, rect.minY + delta.height)))
        }
    }

    private func edit(_ page: JournalPage, _ update: (inout JournalPage) -> Void) {
        var edited = page
        update(&edited)
        guard edited != page else { return }
        persistDraft(edited)
        undo[page.day] = Array((undo[page.day, default: []] + [page]).suffix(30))
        redo[page.day] = nil
    }

    private func persistDraft(_ page: JournalPage) {
        var draft = drafts[page.day] ?? JournalDraft(session: UUID(), baseRevision: page.revision, page: page)
        draft.page = page
        drafts[page.day] = draft
        pendingDrafts.insert(page.day)
        _ = flushDraft(page.day)
    }

    private func flushDraft(_ day: String) -> Bool {
        guard pendingDrafts.contains(day), let draft = drafts[day] else { return true }
        do {
            try store.journal { repo, _ in try repo.saveDraft(draft) }
            pendingDrafts.remove(day)
            return true
        } catch {
            show("修改还没写入草稿")
            return false
        }
    }

    private func history(_ page: JournalPage, backward: Bool) {
        let day = page.day
        let stack = backward ? undo[day] : redo[day]
        guard let previous = stack?.last else { return }
        persistDraft(previous)
        if backward {
            undo[day]?.removeLast()
            redo[day, default: []].append(page)
        } else {
            redo[day]?.removeLast()
            undo[day, default: []].append(page)
        }
    }

    private func show(_ text: String, undo: UUID? = nil, temporary: Bool = false) {
        let token = UUID()
        noticeToken = token
        notice = text
        undoOperation = undo
        if temporary {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(5))
                if noticeToken == token { notice = nil; undoOperation = nil }
            }
        }
    }

    private func errorText(_ error: Error) -> String {
        switch error as? JournalDataError {
        case .noSpace: return "这页已满，请换一页或收藏"
        case .missingAsset: return "素材无法读取，请重试"
        case .conflict, .draftExists: return "手帐已更新，请重新放置"
        default: return "未能保存，请重试"
        }
    }
}
