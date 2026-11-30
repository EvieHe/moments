#if DEBUG
import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import VisionKit

// J0 lab only. All page placements and collections are ephemeral, deliberately
// not written to NotebookStore, SQLite, points, wishes, backup or peer exchange.
struct JournalLiftLab: UIViewControllerRepresentable {
    let close: () -> Void
    func makeUIViewController(context: Context) -> JournalLiftLabController {
        JournalLiftLabController(close: close)
    }
    func updateUIViewController(_ controller: JournalLiftLabController, context: Context) {}
}

final class JournalLiftLabController: UIViewController, PHPickerViewControllerDelegate, UIGestureRecognizerDelegate {
    private struct Placed { let image: UIImage; let rect: CGRect }
    private let close: () -> Void
    private let liftService = JournalSubjectLiftService()
    private let source = UIImageView()
    private let floating = UIImageView()
    private let status = UILabel()
    private let toolbar = UIStackView()
    private let targetBar = UIStackView()
    private let scroll = UIScrollView()
    private let paper = UIView()
    private let paperTitle = UILabel()
    private var hold: UILongPressGestureRecognizer!
    private var analysis: JournalLiftResult?
    private var sourceToken = UUID()
    private var loadProgress: Progress?
    private var session: JournalDropSession?
    private var activeImage: UIImage?
    private var lastImage: UIImage?
    private var pages: [String: [Placed]] = [:]
    private var heights: [String: CGFloat] = [:]
    private var collection: [UIImage] = []
    private var slots: [JournalDropTarget] = []
    private var lastPage: String?
    private var expandedPage: String?
    private var displayLink: CADisplayLink?
    private var comparison: ImageAnalysisInteraction?
    private var comparisonTask: Task<Void, Never>?
    private let analyzer = ImageAnalyzer()
    private var modeToken = UUID()

    init(close: @escaping () -> Void) { self.close = close; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1)
        toolbar.axis = .horizontal; toolbar.distribution = .fillEqually; toolbar.spacing = 2
        for (name, action) in [
            ("关闭", { [weak self] in self?.cancelTouch(); self?.close() }),
            ("照片", { [weak self] in self?.pick() }),
            ("对照", { [weak self] in self?.toggleComparison() }),
            ("选主体", { [weak self] in self?.chooseSubject() }),
            ("查看", { [weak self] in self?.viewLastPage() }),
            ("PNG", { [weak self] in self?.exportPNG() })
        ] as [(String, () -> Void)] { toolbar.addArrangedSubview(button(name, action)) }
        status.numberOfLines = 0; status.font = .systemFont(ofSize: 13); status.textColor = .darkGray
        status.text = "J0 技术实验 · 不写入正式记录\n导入真实照片，等待识别后长按物件。"
        source.contentMode = .scaleAspectFit
        source.isUserInteractionEnabled = true
        source.backgroundColor = .white
        scroll.backgroundColor = .clear; scroll.isHidden = true
        scroll.addSubview(paper)
        paper.backgroundColor = .white
        paperTitle.font = .systemFont(ofSize: 14, weight: .medium)
        paperTitle.textColor = .darkGray
        targetBar.axis = .horizontal; targetBar.distribution = .fillEqually; targetBar.spacing = 4
        targetBar.isHidden = true
        floating.contentMode = .scaleAspectFit; floating.isUserInteractionEnabled = false
        floating.layer.shadowOpacity = 0.2; floating.layer.shadowRadius = 5
        floating.layer.shadowOffset = CGSize(width: 0, height: 3); floating.isHidden = true
        for child in [source, scroll, toolbar, status, targetBar, floating] { view.addSubview(child) }
        // The recognizer remains on this same root throughout expansion.
        hold = UILongPressGestureRecognizer(target: self, action: #selector(handleHold(_:)))
        hold.minimumPressDuration = 0.5; hold.allowableMovement = 12
        hold.numberOfTouchesRequired = 1; hold.delegate = self
        view.addGestureRecognizer(hold)
        NotificationCenter.default.addObserver(self, selector: #selector(interrupted),
            name: UIApplication.willResignActiveNotification, object: nil)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaLayoutGuide.layoutFrame
        toolbar.frame = CGRect(x: safe.minX + 6, y: safe.minY, width: safe.width - 12, height: 48)
        status.frame = CGRect(x: safe.minX + 16, y: toolbar.frame.maxY, width: safe.width - 32, height: 52)
        let top = status.frame.maxY + 4
        let bottom = safe.maxY - 88
        source.frame = CGRect(x: safe.minX + 16, y: top, width: max(1, safe.width - 32), height: max(1, bottom - top))
        scroll.frame = source.frame
        targetBar.frame = CGRect(x: safe.minX + 8, y: bottom + 8, width: safe.width - 16, height: 72)
        layoutPaper()
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated); cancelTouch()
    }
    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        cancelTouch(); super.viewWillTransition(to: size, with: coordinator)
    }
    deinit { NotificationCenter.default.removeObserver(self); loadProgress?.cancel(); comparisonTask?.cancel() }

    private func button(_ title: String, _ action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal); b.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        b.titleLabel?.numberOfLines = 2; b.titleLabel?.textAlignment = .center
        b.tintColor = UIColor(red: 0.39, green: 0.29, blue: 0.25, alpha: 1)
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }

    private func pick() {
        guard session == nil else { return }
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.filter = .images; config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self; present(picker, animated: true)
    }
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else { return }
        clearComparison(); cancelTouch(); loadProgress?.cancel()
        let token = UUID(); sourceToken = token; analysis = nil; source.image = nil
        activeImage = nil; targetBar.isHidden = true
        status.text = "读取照片并在本机分析主体…"
        loadProgress = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] data, error in
            DispatchQueue.main.async {
                guard let self, self.sourceToken == token else { return }
                guard let data else { self.status.text = error?.localizedDescription ?? "照片读取失败，请重选。"; return }
                self.liftService.analyze(data) { [weak self] result in
                    guard let self, self.sourceToken == token else { return }
                    switch result {
                    case .success(let value):
                        self.analysis = value; self.source.image = UIImage(cgImage: value.source)
                        self.status.text = "识别 \(value.cutouts.count) 个主体 · \(String(format: "%.2f", value.elapsed))s\n长按并拖动到下方目标。"
                    case .failure(let error):
                        // A normal photo can still be selected again. No full-image
                        // substitution for a failed mask; no false sticker success.
                        self.status.text = error.localizedDescription + "\n可重新导入。"
                    }
                }
            }
        }
    }

    private func clearComparison() {
        modeToken = UUID(); comparisonTask?.cancel(); comparisonTask = nil
        if let comparison { source.removeInteraction(comparison) }
        comparison = nil; hold?.isEnabled = true
    }
    private func toggleComparison() {
        guard session == nil else { return }
        if comparison != nil { clearComparison(); status.text = "自定义连续拖动模式"; return }
        guard let image = source.image, ImageAnalyzer.isSupported else { status.text = "此设备/照片尚不能开始系统对照。"; return }
        activeImage = nil; targetBar.isHidden = true; scroll.isHidden = true; expandedPage = nil
        hold.isEnabled = false
        let interaction = ImageAnalysisInteraction()
        source.addInteraction(interaction); interaction.preferredInteractionTypes = .imageSubject
        comparison = interaction; let token = UUID(); modeToken = token
        status.text = "VisionKit 系统交互对照 · 不接入实验投放"
        comparisonTask = Task { [weak self] in
            guard let self else { return }
            do {
                let value = try await self.analyzer.analyze(image, configuration: .init([.visualLookUp]))
                guard !Task.isCancelled, self.modeToken == token else { return }
                self.comparison?.analysis = value
            } catch {
                guard self.modeToken == token else { return }
                self.clearComparison(); self.status.text = error.localizedDescription
            }
        }
    }

    private func dateKey(_ offset: Int) -> String {
        let cal = Calendar(identifier: .gregorian)
        return cal.notebookDayKey(cal.date(byAdding: .day, value: offset, to: .now) ?? .now)
    }
    private func showTargets(dates: Bool = false) {
        let today = dateKey(0)
        slots = dates ? (0..<5).map { .page(dateKey(-$0)) } :
            [.page(today), .page(dateKey(-1)), .page(dateKey(-3)), .newDate, .collection]
        for child in targetBar.arrangedSubviews { targetBar.removeArrangedSubview(child); child.removeFromSuperview() }
        for target in slots {
            let label: String
            switch target {
            case .page(let day): label = day == today ? "今天\n" + String(day.suffix(5)) : String(day.suffix(5))
            case .newDate: label = "新建"
            case .collection: label = "收藏"
            }
            let b = button(label) { [weak self] in
                guard let self, self.session == nil, self.activeImage != nil else { return }
                switch target {
                case .page(let day): self.apply(.automatic(day))
                case .newDate: self.showTargets(dates: true)
                case .collection: self.apply(.collect)
                }
            }
            b.backgroundColor = UIColor(white: 1, alpha: 0.8); b.layer.cornerRadius = 9
            targetBar.addArrangedSubview(b)
        }
        targetBar.isHidden = false; view.setNeedsLayout(); view.layoutIfNeeded()
    }
    private func target(at point: CGPoint) -> JournalDropTarget? {
        guard !targetBar.isHidden else { return nil }
        return zip(slots, targetBar.arrangedSubviews).first { _, item in
            item.bounds.contains(item.convert(point, from: view))
        }?.0
    }
    private func subject(at point: CGPoint) -> UIImage? {
        guard let analysis, let image = source.image, image.size.width > 0, image.size.height > 0 else { return nil }
        let local = source.convert(point, from: view)
        let scale = min(source.bounds.width / image.size.width, source.bounds.height / image.size.height)
        guard scale > 0 else { return nil }
        let w = image.size.width * scale, h = image.size.height * scale
        let x = (local.x - (source.bounds.width - w) / 2) / w
        let y = (local.y - (source.bounds.height - h) / 2) / h
        guard let index = analysis.subject(x: x, y: y), let cut = analysis.cutouts[index] else { return nil }
        return UIImage(cgImage: cut)
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        gestureRecognizer === hold && comparison == nil && scroll.isHidden && source.frame.contains(touch.location(in: view))
    }
    @objc private func handleHold(_ recognizer: UILongPressGestureRecognizer) {
        let p = recognizer.location(in: view)
        switch recognizer.state {
        case .began:
            guard let image = subject(at: p) else { status.text = "没有命中可提取主体，请重选。"; return }
            activeImage = image; lastImage = image
            session = JournalDropSession(); floating.image = image; floating.isHidden = false
            showTargets(); updateDrag(p); UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            displayLink = CADisplayLink(target: self, selector: #selector(frameTick))
            displayLink?.add(to: .main, forMode: .common)
        case .changed: updateDrag(p)
        case .ended:
            guard session != nil else { return }
            updateDrag(p)
            let intent = session?.release(over: target(at: p), canvas: canvasPoint(p)) ?? .cancel
            endTouch(); apply(intent)
        case .cancelled, .failed: cancelTouch()
        default: break
        }
    }
    private func updateDrag(_ point: CGPoint) {
        guard session != nil else { return }
        floating.frame = CGRect(x: point.x - 48, y: point.y - 118, width: 96, height: 96)
        let previous = session?.target
        session?.move(to: point, over: target(at: point), at: CACurrentMediaTime(), canvas: canvasPoint(point))
        let current = session?.target
        if current != previous, current != nil { UISelectionFeedbackGenerator().selectionChanged() }
        for (index, child) in targetBar.arrangedSubviews.enumerated() {
            child.alpha = slots[index] == current ? 1 : 0.72
        }
    }
    @objc private func frameTick() {
        guard let current = session else { return }
        if let next = session?.tick(at: CACurrentMediaTime()) {
            switch next {
            case .page(let day):
                showPage(day)
                scroll.alpha = 0
                let id = current.id
                UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.22, animations: {
                    self.scroll.alpha = 1
                }) { [weak self] _ in
                    guard let self, self.session?.id == id else { return }
                    self.session?.opened()
                }
            case .newDate: showTargets(dates: true)
            case .collection: break
            }
        }
        if session?.phase == .expanded, scroll.frame.contains(current.point) {
            let y = current.point.y - scroll.frame.minY
            let step: CGFloat = y < 28 ? -4 : (y > scroll.bounds.height - 28 ? 4 : 0)
            if step != 0 {
                let maxY = max(0, scroll.contentSize.height - scroll.bounds.height)
                scroll.contentOffset.y = min(maxY, max(0, scroll.contentOffset.y + step))
            }
        }
    }
    private func canvasPoint(_ point: CGPoint) -> CGPoint? {
        guard !scroll.isHidden, scroll.frame.contains(point), paper.bounds.width > 0 else { return nil }
        let p = paper.convert(point, from: view)
        guard paper.bounds.contains(p) else { return nil }
        let scale = paper.bounds.width / 360
        return CGPoint(x: p.x / scale, y: p.y / scale)
    }
    private func endTouch() {
        displayLink?.invalidate(); displayLink = nil; session = nil
        floating.isHidden = true; floating.image = nil
        scroll.layer.removeAllAnimations(); scroll.alpha = 1
        scroll.isHidden = true; expandedPage = nil
    }
    private func cancelTouch() {
        session?.cancel(); endTouch(); targetBar.isHidden = true
        activeImage = nil
    }
    @objc private func interrupted() { cancelTouch() }

    private func showPage(_ day: String) {
        expandedPage = day; scroll.isHidden = false; scroll.contentOffset = .zero
        layoutPaper()
    }
    private func layoutPaper() {
        guard let day = expandedPage else { return }
        let scale = max(1, scroll.bounds.width) / 360
        let height = heights[day] ?? 480
        paper.frame = CGRect(x: 0, y: 0, width: 360 * scale, height: height * scale)
        scroll.contentSize = paper.bounds.size
        for child in paper.subviews { child.removeFromSuperview() }
        paperTitle.text = day + " · 实验页"; paperTitle.frame = CGRect(x: 14, y: 5, width: paper.bounds.width - 28, height: 18)
        paper.addSubview(paperTitle)
        for item in pages[day] ?? [] {
            let iv = UIImageView(image: item.image); iv.contentMode = .scaleAspectFit
            iv.frame = CGRect(x: item.rect.minX * scale, y: item.rect.minY * scale,
                width: item.rect.width * scale, height: item.rect.height * scale)
            paper.addSubview(iv)
        }
        paper.bringSubviewToFront(paperTitle)
    }
    private func apply(_ intent: JournalDropIntent) {
        guard let image = activeImage else { return }
        switch intent {
        case .cancel:
            status.text = "未放置 · 可点选目标或重新长按。"; return
        case .chooseDate: showTargets(dates: true); return
        case .collect:
            guard collection.count < 100 else { status.text = "实验收藏已达上限。"; return }
            collection.append(image); status.text = "实验收藏 \(collection.count) 件（未写入正式贴纸库）"
        case .automatic(let day):
            guard let size = JournalAutoPlacement.size(aspect: image.size.width / image.size.height),
                  let placement = JournalAutoPlacement.place(size: size, pageHeight: heights[day] ?? 480,
                      occupied: (pages[day] ?? []).map(\.rect)) else { status.text = "实验页无剩余空间。"; return }
            heights[day] = placement.pageHeight
            pages[day, default: []].append(Placed(image: image, rect: placement.rect)); lastPage = day
            status.text = "已自动试放至 \(day) · 可点查看\n仅实验内存，不写正式日页。"
        case .precise(let day, let p):
            guard (pages[day]?.count ?? 0) < 200,
                  let size = JournalAutoPlacement.size(aspect: image.size.width / image.size.height) else { return }
            let height = heights[day] ?? 480
            let x = min(360 - 24, max(24 - size.width, p.x - size.width / 2))
            let y = min(height - 24, max(24 - size.height, p.y - size.height / 2))
            pages[day, default: []].append(Placed(image: image, rect: CGRect(origin: CGPoint(x: x, y: y), size: size)))
            lastPage = day; status.text = "已在指定位置试放 · \(day)\n仅实验内存，不写正式日页。"
        }
        lastImage = image; activeImage = nil; targetBar.isHidden = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    private func viewLastPage() {
        guard session == nil else { return }
        if !scroll.isHidden { scroll.isHidden = true; expandedPage = nil; return }
        guard let day = lastPage else { return }
        showPage(day)
    }
    private func chooseSubject() {
        guard session == nil, comparison == nil, let analysis else { return }
        let sheet = UIAlertController(title: "选择已识别主体", message: "实验备用操作", preferredStyle: .actionSheet)
        for index in analysis.cutouts.keys.sorted() {
            sheet.addAction(UIAlertAction(title: "主体 \(index)", style: .default) { [weak self] _ in
                guard let self, let cut = analysis.cutouts[index] else { return }
                self.activeImage = UIImage(cgImage: cut); self.lastImage = self.activeImage; self.showTargets()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        sheet.popoverPresentationController?.sourceView = toolbar
        sheet.popoverPresentationController?.sourceRect = toolbar.bounds
        present(sheet, animated: true)
    }
    private func exportPNG() {
        guard session == nil, let data = lastImage?.pngData() else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        do {
            try data.write(to: url, options: .atomic)
            let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = toolbar
            sheet.popoverPresentationController?.sourceRect = toolbar.bounds
            sheet.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: url) }
            present(sheet, animated: true)
        } catch { status.text = error.localizedDescription }
    }
}
#endif
