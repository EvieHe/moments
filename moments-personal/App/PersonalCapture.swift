import SwiftUI
import UIKit

enum CaptureTargetAction:Hashable {
    case diary,back,journal,library,source,month(Int),collection(UUID?)
}

enum PersonalRegion: Hashable {
    case photo, paper(String), paperBasis(String), dates(String), material(String), trayViewport, top, viewport, sourceThumbnail, cover(String), coverViewport
    case dailyMaterial(UUID, String, String), dailyRibbonViewport, dailyRibbonHostViewport
    case notebookTarget(UUID), targetsViewport, targetAction(CaptureTargetAction), libraryDrop, targetCollectionViewport
}

struct PersonalFrames: PreferenceKey {
    static let defaultValue: [Int: [PersonalRegion: CGRect]] = [:]
    static func reduce(value: inout [Int: [PersonalRegion: CGRect]], nextValue: () -> [Int: [PersonalRegion: CGRect]]) {
        value.merge(nextValue()) { old, new in old.merging(new) { _, latest in latest } }
    }
}

private struct CaptureLayoutEpochKey: EnvironmentKey {
    static let defaultValue = 0
}
extension EnvironmentValues {
    var captureLayoutEpoch: Int {
        get { self[CaptureLayoutEpochKey.self] }
        set { self[CaptureLayoutEpochKey.self] = newValue }
    }
}

private struct CaptureRegionReporter: ViewModifier {
    @Environment(\.captureLayoutEpoch) private var epoch
    let region: PersonalRegion
    func body(content: Content) -> some View {
        content.background {
            GeometryReader { geometry in
                Color.clear.preference(key: PersonalFrames.self,
                    value: [epoch: [region: geometry.frame(in: .named("personalCapture"))]])
            }
        }
    }
}

private struct BoardRegionReporter: ViewModifier {
    @Environment(\.captureLayoutEpoch) private var epoch
    let day: String
    let board: PaperBoardGeometry
    func body(content: Content) -> some View {
        content.background {
            GeometryReader { geometry in
                let frame = geometry.frame(in: .named("personalCapture"))
                let basis = CGRect(x: frame.minX - board.extent.minX * board.unit,
                                   y: frame.minY - board.extent.minY * board.unit,
                                   width: 340 * board.unit, height: 340 * board.unit)
                Color.clear.preference(key: PersonalFrames.self,
                    value: [epoch: [.paper(day): frame, .paperBasis(day): basis]])
            }
        }
    }
}
extension View {
    func personalRegion(_ region: PersonalRegion) -> some View {
        modifier(CaptureRegionReporter(region: region))
    }
    func personalBoard(_ day: String, board: PaperBoardGeometry) -> some View {
        modifier(BoardRegionReporter(day: day, board: board))
    }
}

/// Fine-grained display state: pointer samples do not publish on the
/// route/controller object observed by the notebook root.
@MainActor
final class CaptureHeldPresentation: ObservableObject {
    struct Snapshot: Equatable {
        var rect: CGRect? = nil
        var ready = false
    }
    @Published private(set) var snapshot = Snapshot()
    func update(rect: CGRect?, ready: Bool) {
        let next = Snapshot(rect: rect, ready: ready)
        if snapshot != next { snapshot = next }
    }
}

@MainActor
final class PersonalCapture: ObservableObject {
    struct Source: Identifiable {
        let id = UUID()
        let data: Data
        let thumbnail: UIImage
    }

    struct Held {
        let image: UIImage
        let offset: CGPoint
        var stickerKey: String? = nil
    }

    enum Route: Equatable { case home, paper(String), photo, targets }

    enum TargetFeedback: Equatable { case entered(String), opened(String) }
    static let hoverDuration: Double = 1
    private let targetSelection = UISelectionFeedbackGenerator()
    private let targetOpening = UIImpactFeedbackGenerator(style: .soft)
    var onTargetFeedback: ((TargetFeedback) -> Void)?
    private var lastTargetFeedbackTime: TimeInterval?

    @Published var route: Route = .home {
        didSet {
            if oldValue != route {
                if let span = routeTrace { JournalTrace.end(span); routeTrace = nil }
                if route != .home { routeTrace = JournalTrace.begin("RouteToLayout") }
                if requiresFreshFrames { invalidateLayout() }
            }
            refreshPresentation()
        }
    }
    private var routeTrace: JournalTrace.Span?
    private var liftTrace: JournalTrace.Span?
    private var lastReady = false
    @Published private(set) var layoutEpoch = 0
    var requiresFreshFrames = false

    func invalidateLayout() {
        layoutEpoch += 1
        frames = [:]
    }

    func acceptFrames(_ reported: [Int: [PersonalRegion: CGRect]]) {
        guard let fresh = reported[layoutEpoch] else { return }
        frames = fresh.filter { region, rect in
            guard !rect.isNull, !rect.isEmpty, rect.width.isFinite, rect.height.isFinite else { return false }
            switch (route, region) {
            case (.home, .cover), (.home, .coverViewport), (.home, .dailyMaterial), (.home, .dailyRibbonViewport), (.home, .dailyRibbonHostViewport),
                 (.photo, .photo), (.targets, .dates), (.targets, .notebookTarget), (.targets, .targetsViewport), (.targets,.targetAction), (.targets,.libraryDrop), (.targets,.targetCollectionViewport), (.paper, .top), (.paper, .viewport),
                 (.paper, .sourceThumbnail), (.paper, .trayViewport), (.paper, .material): return true
            case (.paper(let day), .paper(let reportedDay)), (.paper(let day), .paperBasis(let reportedDay)): return day == reportedDay
            default: return false
            }
        }
        let ready: Bool
        switch route {
        case .photo: ready = frames[.photo] != nil
        case .paper(let day): ready = frames[.paper(day)] != nil && frames[.viewport] != nil
        case .targets: ready = frames.keys.contains { if case .dates = $0 { return true }; return false }
        case .home: ready = true
        }
        if ready, let span = routeTrace {
            JournalTrace.end(span)
            routeTrace = nil
        }
    }
    @Published var source: Source?
    let presentation = CaptureHeldPresentation()
    @Published var held: Held? { didSet { refreshPresentation() } }
    private(set) var finger = CGPoint.zero
    @Published var target: String?
    @Published private(set) var hoveredBook: UUID?
    @Published private(set) var hoveredAction:CaptureTargetAction?
    private var navigationEntryPoint:CGPoint?
    var onNavigateTarget:(CaptureTargetAction)->Void={_ in}
    var onCollect:(UIImage,Data?,String?,String?)->Void={_,_,_,_ in}
    var expandedTargetBook: UUID?
    var onExpandTargetBook: (UUID) -> Void = { _ in }
    var canTargetPage: (String) -> Bool = { PageRef.targetSyntax($0) }
    var targetScrollVelocity: (CGPoint, CGRect) -> CGFloat = {
        NotebookTargetGeometry.scrollVelocity(point: $0, viewport: $1)
    }
    @Published var origin: String?
    @Published var selectingPlacement = false { didSet { refreshPresentation() } }
    @Published private(set) var matching = false
    @Published private(set) var returningToSource = false { didSet { refreshPresentation() } }
    private var sourceReturnTask: Task<Void, Never>?
    private var sourceReturnArmed = false
    private var photoReturnNeedsEntry = false
    static let sourceReturnDuration: Double = 0.55
    var isTracking: Bool { tracking }
    private(set) var lastDropWasContinuous = false
    var frames: [PersonalRegion: CGRect] = [:] {
        didSet {
            if route == .targets, held != nil, !selectingPlacement { updateTarget(at: finger) }
            refreshPresentation()
        }
    }
    var onNotice: (String) -> Void = { _ in }
    var onDrop: (UIImage, Data?, String?, String, LayerPoint) -> Void = { _, _, _, _, _ in }
    var onLeave: () -> Void = {}
    var materialImage: (String) -> UIImage? = { _ in nil }
    var onMaterialLift: () -> Void = {}
    var onMaterialCancel: () -> Void = {}
    var onHeldPointer: (CGPoint?) -> Void = { _ in }
    var trayActive = false
    private var libraryOrigin: String?
    private var homeStickerOrigin = false
    var reduceMotion = false

    private let analyze: (Data, @escaping (Result<JournalLiftResult, Error>) -> Void) -> Void
    private var analysis: Result<JournalLiftResult, Error>?
    private var waitingPoint: CGPoint?
    private var tracking = false
    private var pickup = CGPoint.zero
    private var entryPoint: CGPoint?
    private var canExit = false
    private var hoverTask: Task<Void, Never>?

    init(analyze: ((Data, @escaping (Result<JournalLiftResult, Error>) -> Void) -> Void)? = nil) {
        let detector = JournalSubjectLiftService()
        self.analyze = analyze ?? detector.analyze
    }

    func openPhoto(_ data: Data, thumbnail: UIImage, day: String) {
        resetHolding()
        let source = Source(data: data, thumbnail: thumbnail)
        self.source = source
        origin = day
        analysis = nil
        matching = true
        transition(.photo)
        analyze(data) { [weak self] result in
            guard let self, self.source?.id == source.id else { return }
            self.analysis = result
            self.matching = false
            if let point = self.waitingPoint, self.tracking {
                self.waitingPoint = nil
                self.lift(at: point)
            }
        }
    }

    func reopenPhoto() {
        guard source != nil else { return }
        if case .paper(let day) = route { origin = day }
        transition(.photo)
    }

    func closePhoto() {
        resetHolding()
        if let origin { transition(.paper(origin)) }
    }

    func useSticker(_ image: UIImage, key: String, day: String?) {
        resetHolding()
        source = nil
        origin = day
        held = Held(image: image, offset: .zero, stickerKey: key)
        selectingPlacement = true
        transition(day.map(Route.paper) ?? .targets)
    }

    func chooseSubject() {
        guard case .photo = route else { return }
        guard case .success(let result) = analysis,
              let image = result.cutouts.sorted(by: { $0.key < $1.key }).first?.value else {
            onNotice(matching ? "The photo is still being analyzed." : "No separate subject was found.")
            return
        }
        selectSubject(image)
    }

    var recognitionFailed: Bool {
        guard case .failure(let error) = analysis else { return false }
        if let lift = error as? JournalLiftError, case .noSubjects = lift { return false }
        return true
    }

    var detectedSubjectCount: Int {
        guard case .success(let result) = analysis else { return 0 }
        return result.totalSubjects ?? result.cutouts.count
    }

    var subjectOptions: [(Int, CGImage)] {
        guard case .success(let result) = analysis else { return [] }
        return result.cutouts.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    func selectSubject(_ image: CGImage) {
        held = Held(image: UIImage(cgImage: image), offset: .zero)
        selectingPlacement = true
        transition(.targets)
    }

    func selectDate(_ day: String) {
        guard route == .targets, held != nil, PageRef.targetSyntax(day), canTargetPage(day) else { return }
        stopHover()
        entryPoint = finger
        canExit = false
        transition(.paper(day))
        emitTargetFeedback(.opened(day))
    }

    func activateTarget(_ action:CaptureTargetAction) {
        guard route == .targets,held != nil else { return }
        stopHover()
        navigationEntryPoint=finger
        entryPoint=finger
        if action == .source {
            guard source != nil else { return }
            if tracking {
                stopSourceReturn()
                sourceReturnArmed=false
                photoReturnNeedsEntry=true
                transition(.photo)
                targetOpening.impactOccurred()
            } else { cancel() }
            return
        }
        invalidateLayout()
        onNavigateTarget(action)
        targetOpening.impactOccurred()
    }

    private func validCollectionDrop(_ point:CGPoint)->Bool {
        route == .targets && held != nil &&
            visibleTargetFrame(.libraryDrop)?.contains(point)==true &&
            (entryPoint.map{hypot($0.x-point.x,$0.y-point.y)>8} ?? true)
    }

    func collectByTap() {
        guard selectingPlacement,route == .targets,let held,frames[.libraryDrop] != nil else { return }
        finishCollection(held)
    }

    private func finishCollection(_ held:Held) {
        let original=held.stickerKey == nil ? source?.data : nil
        let from=origin
        resetHolding()
        source=nil;analysis=nil;origin=nil;matching=false
        transition(.home)
        onCollect(held.image,original,held.stickerKey,from)
    }

    func validDrop(at point: CGPoint, canvas: CGRect) -> Bool {
        guard canvas.contains(point) else { return false }
        if requiresFreshFrames {
            guard case .paper(let day) = route, frames[.paper(day)] == canvas,
                  let viewport = frames[.viewport] else { return false }
            return viewport.contains(point)
        }
        return frames[.viewport]?.contains(point) ?? true
    }

    func canCommitContinuousDrop(at point: CGPoint, canvas: CGRect) -> Bool {
        tracking && held != nil && !returningToSource && validDrop(at: point, canvas: canvas) &&
        (entryPoint.map { hypot($0.x - point.x, $0.y - point.y) > 8 } ?? true)
    }

    func choosePoint(_ point: CGPoint) {
        guard selectingPlacement, case .paper(let day) = route, let held,
              let canvas = frames[.paper(day)], validDrop(at: point, canvas: canvas) else { return }
        finish(held, day: day, canvas: canvas, point: point)
    }

    /// An explicit center command is semantic, not a physical hit test.
    /// The editor may supply a logical command which is independent of
    /// the transient instruction row and viewport geometry. Physical taps
    /// and drags still require the exact fresh hit-test frames.
    func placeInCenter(preferVisibleGeometry:Bool = true, fallback: ((Held,String,Data?)->Void)? = nil) {
        guard selectingPlacement, case .paper(let day) = route,
              let held, canTargetPage(day) else { return }
        if preferVisibleGeometry,let frame=frames[.paper(day)] {
            let visible=frames[.viewport].map { frame.intersection($0) } ?? frame
            if !visible.isNull && !visible.isEmpty {
                let point=CGPoint(x:visible.midX,y:visible.midY)
                if validDrop(at:point,canvas:frame) {
                    finish(held,day:day,canvas:frame,point:point)
                    return
                }
            }
        }
        guard let fallback else { return }
        let original=held.stickerKey == nil ? source?.data:nil
        lastDropWasContinuous=false
        if original != nil { origin=day }
        resetHolding()
        fallback(held,day,original)
    }

    private func material(at point: CGPoint) -> String? {
        guard trayActive, frames[.trayViewport]?.contains(point) == true else { return nil }
        return frames.compactMap { region, rect -> String? in
            if case .material(let key) = region, rect.contains(point) { return key }
            return nil
        }.sorted().first
    }

    private func homeMaterial(at point: CGPoint) -> (key:String, day:String)? {
        guard route == .home, frames[.dailyRibbonViewport]?.contains(point) == true,
              frames[.dailyRibbonHostViewport]?.contains(point) == true else { return nil }
        return frames.compactMap { region, rect -> (key:String,day:String,distance:CGFloat)? in
            guard case .dailyMaterial(_,let key,let day) = region, rect.contains(point) else { return nil }
            return (key,day,hypot(rect.midX-point.x,rect.midY-point.y))
        }.min(by:{$0.distance < $1.distance}).map { ($0.key,$0.day) }
    }

    func canBegin(_ point: CGPoint) -> Bool {
        guard !tracking, held == nil else { return false }
        if route == .home { return homeMaterial(at:point) != nil }
        if route == .photo { return frames[.photo]?.contains(point) == true }
        if case .paper = route { return material(at: point) != nil }
        return false
    }

    func touch(_ state: UIGestureRecognizer.State, at point: CGPoint) {
        defer { refreshPresentation() }
        switch state {
        case .began:
            guard canBegin(point) else { return }
            liftTrace = JournalTrace.begin("HoldThresholdToLift")
            if route == .home, let item=homeMaterial(at:point),let image=materialImage(item.key) {
                tracking=true;homeStickerOrigin=true;source=nil;origin=item.day
                pickup=point;finger=point;entryPoint=point
                held=Held(image:image,offset:.zero,stickerKey:item.key)
                if let span=liftTrace {JournalTrace.end(span);liftTrace=nil}
                UIImpactFeedbackGenerator(style:.soft).impactOccurred()
                transition(.targets)
                return
            }
            if case .paper(let day) = route, let key = material(at: point), let image = materialImage(key) {
                tracking = true
                libraryOrigin = day
                pickup = point
                finger = point
                entryPoint = point
                canExit = point.y > (frames[.top]?.maxY ?? 100) + 45
                held = Held(image: image, offset: .zero, stickerKey: key)
                trayActive = false
                onMaterialLift()
                if let span = liftTrace { JournalTrace.end(span); liftTrace = nil }
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                return
            }
            guard let frame = frames[.photo], frame.width > 0, frame.height > 0 else { return }
            tracking = true
            pickup = point
            finger = point
            let location = CGPoint(x: (point.x - frame.minX) / frame.width, y: (point.y - frame.minY) / frame.height)
            if matching {
                waitingPoint = location
                onNotice("Finding the subject…")
            } else {
                lift(at: location)
            }
        case .changed:
            guard tracking else { return }
            finger = point
            advance(point)
        case .ended:
            guard tracking else { return }
            onHeldPointer(nil)
            finger = point
            if let held, case .paper(let day) = route, let canvas = frames[.paper(day)],
               canCommitContinuousDrop(at: point, canvas: canvas) {
                finish(held, day: day, canvas: canvas, point: point)
            } else if let held,validCollectionDrop(point) {
                finishCollection(held)
            } else { cancel() }
        case .cancelled, .failed:
            if tracking { cancel() }
        default: break
        }
    }

    private func stickerEdge(in canvas: CGRect) -> CGFloat {
        if case .paper(let day) = route, let basis = frames[.paperBasis(day)] {
            return basis.width * 0.32
        }
        return canvas.width * 0.32
    }

    func placement(in canvas: CGRect, at point: CGPoint, held: Held) -> LayerPoint {
        let size = PersonalCapture.fit(held.image.size, max: stickerEdge(in: canvas))
        return LayerPoint.at(point, in: canvas, size: size,
            offset: CGSize(width: held.offset.x * size.width, height: held.offset.y * size.height))
    }

    private func refreshPresentation() {
        let canvas: CGRect?
        if case .paper(let day) = route { canvas = frames[.paper(day)] }
        else { canvas = nil }
        let ready = canvas.map { canCommitContinuousDrop(at: finger, canvas: $0) } ?? false
        let isReady = held != nil && (selectingPlacement || ready || (tracking && validCollectionDrop(finger)))
        if isReady && !lastReady { JournalTrace.event("ValidDropPreview") }
        lastReady = isReady
        presentation.update(rect: heldFrame(canvas: canvas, fallbackEdge: 110), ready: isReady)
        if case .paper = route, tracking, held != nil, !selectingPlacement, !returningToSource,
           canvas != nil, entryPoint.map({ hypot($0.x - finger.x, $0.y - finger.y) > 8 }) ?? true {
            onHeldPointer(finger)
        } else if route == .targets, tracking, held != nil, !selectingPlacement {
            onHeldPointer(finger)
        } else { onHeldPointer(nil) }
    }

    // One visual representation lives above all routes. The same landing
    // projection is used by the preview and the persisted command.
    func heldFrame(canvas: CGRect?, fallbackEdge: CGFloat) -> CGRect? {
        guard let held, !selectingPlacement else { return nil }
        let size = Self.fit(held.image.size, max: canvas.map { stickerEdge(in: $0) } ?? fallbackEdge)
        var center = CGPoint(x: finger.x + held.offset.x * size.width,
                             y: finger.y + held.offset.y * size.height)
        if let canvas, canCommitContinuousDrop(at: finger, canvas: canvas) {
            let point = placement(in: canvas, at: finger, held: held)
            center = CGPoint(x: canvas.minX + point.x * canvas.width,
                             y: canvas.minY + point.y * canvas.height)
        }
        return CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2,
                      width: size.width, height: size.height)
    }

    static func fit(_ size: CGSize, max edge: CGFloat) -> CGSize {
        guard size.width > 0, size.height > 0 else { return .zero }
        let scale = edge / max(size.width, size.height)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    private func lift(at point: CGPoint) {
        guard case .success(let result) = analysis, let label = result.subject(x: point.x, y: point.y),
              let cutout = result.cutouts[label] else {
            onNotice("No separate subject was found here.")
            return
        }
        let relative = result.positionInCutout(label, at: point)
        held = Held(image: UIImage(cgImage: cutout), offset: CGPoint(x: 0.5 - relative.x, y: 0.5 - relative.y))
        if let span = liftTrace { JournalTrace.end(span); liftTrace = nil }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        advance(finger)
    }

    private func advance(_ point: CGPoint) {
        guard held != nil else { return }
        switch route {
        case .photo:
            guard let frame = frames[.photo], let day = origin else { return }
            if photoReturnNeedsEntry {
                if frame.insetBy(dx: 16, dy: 16).contains(point) {
                    photoReturnNeedsEntry = false
                    pickup = point
                }
                return
            }
            guard hypot(pickup.x - point.x, pickup.y - point.y) > 22,
                  !frame.insetBy(dx: 16, dy: 16).contains(point) else { return }
            transition(.paper(day))
            entryPoint = point
            canExit = point.y > (frames[.top]?.maxY ?? 100) + 45
        case .paper(let day):
            if requiresFreshFrames && frames[.paper(day)] == nil { return }
            if source != nil, held?.stickerKey == nil {
                let inside = frames[.sourceThumbnail]?.contains(point) == true
                if !inside {
                    sourceReturnArmed = true
                    stopSourceReturn()
                } else if sourceReturnArmed {
                    if !returningToSource {
                        returningToSource = true
                        targetSelection.selectionChanged()
                        sourceReturnTask = Task { @MainActor [weak self] in
                            try? await Task.sleep(for: .seconds(Self.sourceReturnDuration))
                            guard !Task.isCancelled, let self, self.tracking,
                                  self.route == .paper(day),
                                  self.frames[.sourceThumbnail]?.contains(self.finger) == true else { return }
                            self.stopSourceReturn()
                            self.sourceReturnArmed = false
                            self.photoReturnNeedsEntry = true
                            self.origin = day
                            self.transition(.photo)
                            self.targetOpening.impactOccurred()
                        }
                    }
                    return
                }
            }
            let top = frames[.top]?.maxY ?? 65
            if point.y > top + 45 { canExit = true }
            if canExit && point.y < top - 3 {
                canExit = false
                stopSourceReturn()
                transition(.targets)
                updateTarget(at: point)
            }
        case .targets: updateTarget(at: point)
        case .home: break
        }
    }

    private func visibleTargetFrame(_ region: PersonalRegion) -> CGRect? {
        guard let frame = frames[region] else { return nil }
        if case .targetAction(let action)=region {
            switch action {
            case .back,.journal,.library,.source: return frame
            case .collection:
                guard let viewport=frames[.targetCollectionViewport] else { return nil }
                let visible=frame.intersection(viewport)
                return visible.isNull || visible.isEmpty ? nil : visible
            case .diary,.month: break
            }
        }
        if let viewport = frames[.targetsViewport] {
            let visible = frame.intersection(viewport)
            return visible.isNull || visible.isEmpty ? nil : visible
        }
        return requiresFreshFrames ? nil : frame
    }

    private func updateTarget(at point: CGPoint) {
        guard route == .targets,!selectingPlacement else { return }
        if let entry=navigationEntryPoint {
            // Frame invalidation or a new view appearing underneath a
            // stationary finger is not a second navigation gesture.
            guard hypot(entry.x-point.x,entry.y-point.y)>8 else { return }
            navigationEntryPoint=nil
        }
        let action=frames.compactMap { region,_ -> CaptureTargetAction? in
            guard case .targetAction(let action)=region,
                  visibleTargetFrame(region)?.contains(point)==true else { return nil }
            return action
        }.first
        if let action {
            if hoveredAction==action { return }
            stopHover()
            hoveredAction=action
            targetSelection.selectionChanged()
            hoverTask=Task { @MainActor [weak self] in
                try? await Task.sleep(for:.seconds(Self.hoverDuration))
                guard !Task.isCancelled,let self,self.route == .targets,self.tracking,
                      self.hoveredAction==action,self.visibleTargetFrame(.targetAction(action))?.contains(self.finger)==true
                else { return }
                self.activateTarget(action)
            }
            return
        }
        if hoveredAction != nil { stopHover() }
        // While scrolling near an edge, do not arm a row passing under the
        // finger. Resume normal dwell when the user moves into the list.
        if let viewport = frames[.targetsViewport],
           targetScrollVelocity(point, viewport) != 0 {
            if target != nil || hoveredBook != nil { stopHover() }
            return
        }
        let nearest = frames.compactMap { region, _ -> (String, CGFloat)? in
            guard case .dates(let day) = region, PageRef.targetSyntax(day), canTargetPage(day),
                  let frame = visibleTargetFrame(region), frame.contains(point) else { return nil }
            return (day, hypot(point.x - frame.midX, point.y - frame.midY))
        }.min { a, b in a.1 == b.1 ? a.0 < b.0 : a.1 < b.1 }?.0
        let book: UUID? = nearest == nil ? frames.compactMap { region, _ -> (UUID, CGFloat)? in
            guard case .notebookTarget(let id) = region, id != expandedTargetBook,
                  let frame = visibleTargetFrame(region), frame.contains(point) else { return nil }
            return (id, hypot(point.x - frame.midX, point.y - frame.midY))
        }.min { a, b in a.1 == b.1 ? a.0.uuidString < b.0.uuidString : a.1 < b.1 }?.0 : nil
        guard nearest != target || book != hoveredBook else { return }
        stopHover()
        if let nearest {
            target = nearest
            emitTargetFeedback(.entered(nearest))
            targetOpening.prepare()
            hoverTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(Self.hoverDuration))
                guard !Task.isCancelled, let self, self.route == .targets,
                      self.tracking, self.target == nearest, self.canTargetPage(nearest),
                      self.visibleTargetFrame(.dates(nearest))?.contains(self.finger) == true else { return }
                self.selectDate(nearest)
            }
        } else if let book {
            hoveredBook = book
            targetSelection.selectionChanged()
            hoverTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(Self.hoverDuration))
                guard !Task.isCancelled, let self, self.route == .targets,
                      self.tracking, self.hoveredBook == book,
                      self.visibleTargetFrame(.notebookTarget(book))?.contains(self.finger) == true else { return }
                self.expandedTargetBook=book
                self.navigationEntryPoint=self.finger
                self.entryPoint=self.finger
                self.stopHover()
                self.onExpandTargetBook(book)
                self.targetOpening.impactOccurred()
            }
        }
    }

    func setExpandedTargetBook(_ id: UUID?) {
        guard expandedTargetBook != id else { return }
        expandedTargetBook = id
        stopHover()
    }

    private func emitTargetFeedback(_ event: TargetFeedback) {
        switch event {
        case .entered:
            let now = ProcessInfo.processInfo.systemUptime
            if let last = lastTargetFeedbackTime, now - last < 0.15 { return }
            lastTargetFeedbackTime = now
            targetSelection.selectionChanged()
            targetSelection.prepare()
        case .opened:
            targetOpening.impactOccurred()
        }
        onTargetFeedback?(event)
    }

    func cancel() {
        let hadSource = source != nil
        let previous = origin
        let libraryDay = libraryOrigin
        let fromHome=homeStickerOrigin
        resetHolding()
        if fromHome {origin=nil;transition(.home);onLeave()}
        else if let libraryDay {
            transition(.paper(libraryDay))
            onMaterialCancel()
        } else if hadSource { transition(.photo) }
        else if let previous { transition(.paper(previous)) }
        else { transition(.home); onLeave() }
    }

    func reset() {
        resetHolding()
        source = nil
        analysis = nil
        matching = false
        origin = nil
        route = .home
    }

    private func finish(_ held: Held, day: String, canvas: CGRect, point: CGPoint) {
        let result = placement(in: canvas, at: point, held: held)
        let original = held.stickerKey == nil ? source?.data : nil
        lastDropWasContinuous = tracking
        if original != nil { origin = day }
        resetHolding()
        onDrop(held.image, original, held.stickerKey, day, result)
    }

    private func resetHolding() {
        if let span = liftTrace { JournalTrace.end(span); liftTrace = nil }
        lastReady = false
        stopHover()
        stopSourceReturn()
        sourceReturnArmed = false
        photoReturnNeedsEntry = false
        tracking = false
        lastTargetFeedbackTime = nil
        navigationEntryPoint=nil
        libraryOrigin = nil
        homeStickerOrigin = false
        waitingPoint = nil
        held = nil
        selectingPlacement = false
        canExit = false
        entryPoint = nil
    }

    private func stopSourceReturn() {
        sourceReturnTask?.cancel()
        sourceReturnTask = nil
        if returningToSource { returningToSource = false }
    }

    private func stopHover() {
        hoverTask?.cancel()
        hoverTask = nil
        if target != nil { target = nil }
        if hoveredBook != nil { hoveredBook = nil }
        if hoveredAction != nil { hoveredAction=nil }
    }

    private func transition(_ route: Route) {
        // During the held gesture, destination geometry must be settled
        // immediately. Preserve the source/destination hierarchy in the root.
        withAnimation(tracking ? nil : JournalMotion.route(reduced: reduceMotion)) { self.route = route }
    }
}
