import SwiftUI
import UIKit

struct CapturePhoto: Identifiable {
    let id = UUID()
    let data: Data
    let image: UIImage
}

private enum CaptureRegion: Hashable {
    case photo, drawer, canvas, canvasViewport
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
    private enum Screen: Equatable { case photo, canvas(String) }
    private struct Candidate {
        let image: UIImage
        let size: CGSize
    }
    private struct Destination {
        let day: String
        let point: CGPoint?
        let page: JournalPage?
    }

    @EnvironmentObject private var store: NotebookStore
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let source: CapturePhoto
    let recordDate: Date
    let saveSource: (() -> Bool)?
    let close: () -> Void

    @State private var screen = Screen.photo
    @State private var frames: [CaptureRegion: CGRect] = [:]
    @State private var sourceZoom: CGFloat = 1
    @State private var heldZoom: CGFloat = 1
    @State private var analyzer = JournalSubjectLiftService()
    @State private var analysis: Result<JournalLiftResult, Error>?
    @State private var candidate: Candidate?
    @State private var pages: [JournalPage] = []
    @State private var drafts: [String: JournalDraft] = [:]
    @State private var pendingDrafts: Set<String> = []
    @State private var selections: [String: UUID] = [:]
    @State private var canvasOffsets: [String: CGFloat] = [:]
    @State private var focusOnOpen: UUID?
    @State private var undo: [String: [JournalPage]] = [:]
    @State private var redo: [String: [JournalPage]] = [:]

    @State private var drawerOpen = false
    @State private var tracking = false
    @State private var start = CGPoint.zero
    @State private var anchor = CGPoint.zero
    @State private var ghost: CGRect?
    @State private var ghostPoint: CGPoint?
    @State private var dates = false
    @State private var chosenDate = Date.now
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
    @State private var landingTask: Task<Void, Never>?

    private var defaultDay: String { JournalDay.key(min(recordDate, .now)) }
    private var currentDay: String? {
        if case .canvas(let day) = screen { return day }
        return nil
    }
    private var activePage: JournalPage? {
        guard case .canvas(let day) = screen else { return nil }
        return page(on: day)
    }

    var body: some View {
        GeometryReader { proxy in
            let content = workspace(size: proxy.size)
                .coordinateSpace(name: "capture")
                .onPreferenceChange(CaptureFrames.self) { frames = $0 }
            CaptureTouchHost(content: content, canBegin: canBegin, touch: touch,
                             scroll: scrollVelocity)
        }
        .task {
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
                    .navigationTitle("选择手帐日期")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("取消") { dates = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("确定") {
                                dates = false
                                let day = JournalDay.key(chosenDate)
                                choose(day)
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
            Text("这一天的纸面内容会被清空。")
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
                if let day = currentDay {
                    canvas(activePage ?? blankPage(day), width: max(1, size.width - 32))
                        .overlay(alignment: .top) {
                            if drawerOpen {
                                photo
                                    .frame(height: size.height * 0.42)
                                    .background(.black, in: RoundedRectangle(cornerRadius: 12))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .captureRegion(.drawer)
                                    .padding(.horizontal, 12)
                                    .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                                    .opacity(ghost == nil ? 1 : 0.36)
                            }
                        }
                    if candidate != nil && !tracking && !saving {
                        candidateActions(day: day)
                    }
                } else {
                    photo
                    if candidate != nil && !tracking && !saving {
                        candidateActions(day: defaultDay)
                    }
                }
            }
            if (tracking || saving), let candidate {
                Image(uiImage: candidate.image)
                    .resizable().scaledToFit()
                    .frame(width: 108, height: 108)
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
                    } else if let day = currentDay, pendingDrafts.contains(day) {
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
            icon("chevron.left", label: "返回原照片") {
                if currentDay != nil {
                    requestReturnToPhoto()
                } else if candidate != nil {
                    confirmCandidateExit = true
                } else {
                    cancelTouch()
                    close()
                }
            }
            Spacer()
            if let day = currentDay {
                Button(day) { chooseDate() }
                    .font(Paper.display(18))
                    .accessibilityLabel("更换手帐日期，当前 \(day)")
                Spacer()
                if let draft = drafts[day] {
                    Button("完成") {
                        if draft.page.elements.isEmpty { confirmEmptyPage = true }
                        else { finish(day) }
                    }
                    .frame(minWidth: 44, minHeight: 44)
                }
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                        drawerOpen.toggle()
                    }
                } label: {
                    Image(uiImage: source.image)
                        .resizable().scaledToFit()
                        .frame(maxWidth: 44, maxHeight: 44)
                        .padding(3)
                        .background(.white)
                        .shadow(color: .black.opacity(0.17), radius: 3, y: 2)
                        .frame(width: 56, height: 56)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(drawerOpen ? "收起原照片" : "展开原照片取贴纸")
            } else if let saveSource {
                Button("保存") {
                    if candidate != nil {
                        show("请先放置或丢弃这张贴纸")
                    } else if !saveSource() {
                        alert = "原记录保存失败，请重试。"
                    }
                }
                .frame(minWidth: 44, minHeight: 44)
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
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                .gesture(MagnificationGesture()
                    .onChanged { sourceZoom = min(4, max(1, heldZoom * $0)) }
                    .onEnded { _ in heldZoom = sourceZoom })
                .onTapGesture(count: 2) {
                    sourceZoom = sourceZoom > 1 ? 1 : 2
                    heldZoom = sourceZoom
                }
                .accessibilityActions {
                    Button("提取照片主体") {
                        lift(at: CGPoint(x: 0.5, y: 0.5), continuing: false, accessible: true)
                    }
                }
                .clipped()
        }
        .clipped()
    }

    private func candidateActions(day: String) -> some View {
        HStack(spacing: 12) {
            if let candidate {
                Image(uiImage: candidate.image).resizable().scaledToFit()
                    .frame(width: 42, height: 42)
                    .accessibilityLabel("待放置贴纸")
            }
            Button("贴到 \(day)") { choose(day) }
                .buttonStyle(.borderedProminent)
                .tint(Paper.accent)
            Button("换一页") { chooseDate() }
            icon("xmark", label: "丢弃待放置贴纸") {
                candidate = nil
                retry = nil
                notice = nil
            }
        }
        .font(Paper.body(14))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(.bottom, notice == nil ? 6 : 52)
        .padding(.horizontal, 12)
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
                            canvasOffsets[page.day] = offset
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

    private func chooseDate() {
        chosenDate = JournalDay.localDate(currentDay ?? defaultDay) ?? .now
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
    }

    private func change(_ screen: Screen) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.26)) { self.screen = screen }
    }

    private func requestReturnToPhoto() {
        if candidate != nil { confirmCandidateExit = true }
        else { returnToPhoto() }
    }

    private func returnToPhoto() {
        if let day = currentDay, !flushDraft(day) { return }
        drawerOpen = false
        change(.photo)
    }

    private func canBegin(_ point: CGPoint) -> Bool {
        guard !saving, !tracking, candidate == nil, pendingSubject == nil,
              screen == .photo || drawerOpen else { return false }
        return frames[.photo]?.contains(point) == true
            && (screen == .photo || frames[.drawer]?.contains(point) == true)
    }

    private func touch(_ state: UIGestureRecognizer.State, _ point: CGPoint) {
        switch state {
        case .began:
            guard let frame = frames[.photo], !frame.isEmpty else { return }
            tracking = true
            start = point
            anchor = point
            let normalized = CGPoint(x: (point.x - frame.minX) / frame.width,
                                     y: (point.y - frame.minY) / frame.height)
            if analysis == nil {
                pendingSubject = normalized
                show("正在识别主体")
            } else {
                lift(at: normalized, continuing: true)
            }
        case .changed:
            guard tracking else { return }
            updateDrop(at: point)
        case .ended:
            guard tracking else { return }
            updateDrop(at: point)
            let target = ghostPoint
            let moved = hypot(point.x - start.x, point.y - start.y) > 12
            if moved && currentDay != nil && candidate == nil { pendingSubject = nil }
            clearTouch()
            if let day = currentDay, candidate != nil {
                if let target {
                    place(Destination(day: day, point: target, page: activePage ?? blankPage(day)))
                } else if !moved {
                    choose(day)
                }
            }
        case .cancelled, .failed:
            cancelTouch()
        default: break
        }
    }

    private func lift(at point: CGPoint, continuing: Bool, accessible: Bool = false) {
        guard (screen == .photo || drawerOpen), !saving, candidate == nil else { return }
        guard case .success(let result) = analysis,
              let index = result.subject(x: point.x, y: point.y) ?? (accessible ? result.cutouts.keys.min() : nil),
              let cutout = result.cutouts[index],
              let size = JournalAutoPlacement.size(aspect: CGFloat(cutout.width) / CGFloat(cutout.height)) else {
            cancelTouch()
            show(analysis == nil ? "正在识别主体，请稍后再试" : "没有找到可提取的主体", temporary: true)
            return
        }
        if !continuing && anchor == .zero, let frame = frames[.photo] {
            anchor = CGPoint(x: frame.midX, y: frame.midY)
        }
        candidate = Candidate(image: UIImage(cgImage: cutout), size: size)
        retry = nil
        notice = nil
        undoOperation = nil
        tracking = continuing
        NotebookFeedback.softImpact()
        if !continuing, let day = currentDay { choose(day) }
    }

    private func updateDrop(at point: CGPoint) {
        anchor = point
        ghost = nil
        ghostPoint = nil
        guard let day = currentDay, let candidate,
              hypot(point.x - start.x, point.y - start.y) > 12,
              let drawer = frames[.drawer], !drawer.contains(point),
              let viewport = frames[.canvasViewport], viewport.contains(point),
              let frame = frames[.canvas], frame.width > 0, frame.contains(point) else { return }
        let logical = CGPoint(x: (point.x - frame.minX) * 360 / frame.width,
                              y: (point.y - frame.minY) * 360 / frame.width)
        let page = activePage ?? blankPage(day)
        guard let rect = JournalAutoPlacement.preciseRect(at: logical, size: candidate.size, pageHeight: page.height)
        else { return }
        ghost = rect
        ghostPoint = logical
    }

    private func clearTouch() {
        tracking = false
        ghost = nil
        ghostPoint = nil
    }

    private func cancelTouch() {
        pendingSubject = nil
        clearTouch()
    }

    private func scrollVelocity() -> (CGRect, CGFloat)? {
        guard tracking, ghost != nil, let viewport = frames[.canvasViewport] else { return nil }
        let distance = viewport.maxY - anchor.y
        guard distance < 36 else { return nil }
        return (viewport, max(1, (36 - distance) / 5))
    }

    private func choose(_ day: String) {
        guard !saving, !tracking else { return }
        if let currentDay, !flushDraft(currentDay) { return }
        do { try reload() }
        catch {
            show("手帐读取失败，请重试")
            return
        }
        if candidate != nil {
            place(Destination(day: day, point: nil, page: nil))
        } else {
            focusOnOpen = nil
            change(.canvas(day))
        }
    }

    private func place(_ destination: Destination) {
        guard !saving, let candidate else { return }
        if let currentDay, !flushDraft(currentDay) { return }
        let day = destination.day
        let point = destination.point
        let draftSession = drafts[day]?.session
        let session = source.id
        if let retry, retry.day == day, retry.point == point,
           retry.expectedRevision == destination.page?.revision {
            commit(retry)
            return
        }

        saving = true
        retry = nil

        show("正在保存")
        let operation = UUID()
        inFlightID = operation
        let media = store.journalMedia
        let cutout = candidate.image
        let targetPageID = page(on: day)?.id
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
                if receipt.inDraft == true, let old = previousDraft?.page {
                    undo[day] = Array((undo[day, default: []] + [old]).suffix(30))
                    redo[day] = nil
                }
                selections[day] = element.id
                focusOnOpen = request.point == nil ? element.id : nil
                do { try reload() }
                catch { alert = "贴纸已保存，手帐读取失败，请重新打开该日期。" }
                let logicalWidth = frames[.canvas]?.width ?? (frames[.photo]?.width ?? 392) - 32
                let scale = logicalWidth / 360
                let viewport = frames[.canvasViewport] ?? frames[.photo] ?? .zero
                let center = CGPoint(x: viewport.midX + (element.rect.midX - 180) * scale,
                                     y: viewport.minY + min(element.rect.midY * scale + 16, viewport.height * 0.55))
                settle(sticker, from: releasedAt, towards: center, scale: min(1, scale * 1.15))
                drawerOpen = false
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
            show(errorText(error))
        }
    }

    private func settle(_ image: UIImage?, from origin: CGPoint, towards destination: CGPoint, scale: CGFloat) {
        guard !reduceMotion, let image else { return }
        landingTask?.cancel()
        settledSticker = image
        settledAnchor = origin
        settledOpacity = 1
        settledScale = 1
        landingTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(16))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.24)) {
                settledAnchor = destination
                settledScale = scale
                settledOpacity = 0
            }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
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
        case .noSpace: return "这页已满，请换一页"
        case .missingAsset: return "素材无法读取，请重试"
        case .conflict, .draftExists: return "手帐已更新，请重新放置"
        default: return "未能保存，请重试"
        }
    }
}
