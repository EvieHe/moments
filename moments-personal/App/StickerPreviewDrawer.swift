import SwiftUI
import UIKit
import Photos

private enum StickerExportFormat: String, CaseIterable, Identifiable {
    case composite = "Original + Sticker"
    case transparent = "PNG"
    case card = "Card"
    var id: String { rawValue }
    var filename: String { self == .transparent ? "Sticker.png" : "Moment.png" }
}

@MainActor
struct StickerPreviewModal<Options: View>: View {
    let image: UIImage?
    let original: UIImage?
    let name: String?
    let created: Date
    let initialFraming: StickerSourceFraming
    let ink: Color
    let paper: Color
    let reduceTransparency: Bool
    let saveFraming: (StickerSourceFraming) throws -> Void
    let close: () -> Void
    @ViewBuilder let options: () -> Options

    @State private var shared: JournalSharedFile?
    @State private var originalOpen = false
    @State private var format: StickerExportFormat = .composite
    @State private var saving = false
    @State private var feedback: String?
    @State private var framing = StickerSourceFraming.initial
    @State private var persisted = StickerSourceFraming.initial
    @State private var interacting = false
    @State private var framingFailed = false
    @State private var discardPrompt = false
    @GestureState(resetTransaction: Transaction(animation: .easeOut(duration: 0.23))) private var pageDrag: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var formats: [StickerExportFormat] {
        original == nil ? [.card, .transparent] : [.composite, .transparent, .card]
    }
    private var currentFormat: StickerExportFormat { formats.contains(format) ? format : .card }
    private var caption: String {
        let time = created.formatted(.dateTime.month(.abbreviated).day().hour().minute().locale(MomentL10n.locale))
        let title = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return title.isEmpty ? time : title + " · " + time
    }

    var body: some View {
        GeometryReader { geometry in
            let width = min(400, geometry.size.width * StickerShareLayout.widthFraction,
                            max(1, (geometry.size.height - (framingFailed ? 246 : feedback == nil ? 188 : 212)) / StickerShareLayout.compositeHeightRatio))
            ZStack {
                paper.opacity(reduceTransparency ? 1 : 0.20)
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .onTapGesture { requestClose() }
                    .accessibilityHidden(true)
                VStack(spacing: 0) {
                ZStack {
                    if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(name).font(.footnote.weight(.medium)).lineLimit(1)
                            .padding(.horizontal, 50)
                            .accessibilityIdentifier("sticker-detail-name")
                    }
                    HStack {
                        Spacer()
                        options().disabled(interacting || saving || framingFailed)
                    }
                }.frame(minHeight: 44).padding(.horizontal, 20)
                Spacer(minLength: 8)
                if let image {
                    VStack(spacing: 0) {
                        previewPager(image, width: width)
                        pager
                            .padding(.top, 12)
                        if let feedback {
                            Text(feedback).font(.footnote).multilineTextAlignment(.center)
                                .foregroundStyle(ink.opacity(0.88))
                                .accessibilityIdentifier("sticker-export-feedback")
                        }
                        if framingFailed {
                            Button("Retry saving framing") { commitFraming() }
                                .font(.footnote.weight(.medium))
                                .frame(minHeight: 44)
                        }
                        HStack(spacing: 9) {
                            Button(MomentL10n.text(saving ? "Saving…" : "Save")) { save() }
                                .buttonStyle(StickerDrawerAction(fill: paper.opacity(0.85), ink: ink))
                                .accessibilityIdentifier("sticker-save")
                            Button("Share") { share() }
                                .buttonStyle(StickerDrawerAction(fill: ink, ink: paper))
                                .accessibilityIdentifier("sticker-share")
                        }
                        .disabled(saving || interacting || framingFailed)
                        .padding(.top, 12)
                    }.frame(width: width)
                } else {
                    ContentUnavailableView("Sticker unavailable", systemImage: "photo")
                }
                Spacer(minLength: 16)
            }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .accessibilityAction(.escape) { requestClose() }
        .foregroundStyle(ink)
        .onAppear { framing = initialFraming; persisted = initialFraming }
        .onChange(of: initialFraming) { _, value in
            if !interacting && !framingFailed { framing = value; persisted = value }
        }
        .alert("Framing not saved", isPresented: $discardPrompt) {
            Button("Discard changes", role: .destructive) { close() }
            Button("Keep editing", role: .cancel) {}
        } message: { Text("The previously saved framing will be kept.") }
        .sheet(item: $shared) { JournalShareSheet(url: $0.url) }
        .sheet(isPresented: $originalOpen) {
            if let original {
                JournalReadingPhotoView(photo: JournalReadingPhoto(id: "sticker-original", image: original))
            }
        }
    }

    private var pager: some View {
        HStack(spacing: 2) {
            ForEach(formats) { choice in
                Button { select(choice) } label: {
                    Capsule().fill(currentFormat == choice ? ink : ink.opacity(0.23))
                        .frame(width: currentFormat == choice ? 22 : 7, height: 7)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(MomentL10n.text(choice.rawValue))
                .accessibilityAddTraits(currentFormat == choice ? .isSelected : [])
                .accessibilityIdentifier("sticker-format-" + choice.rawValue)
            }
        }.disabled(interacting || saving || framingFailed)
    }

    private func select(_ choice: StickerExportFormat) {
        guard !interacting, !saving, !framingFailed else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.23)) {
            format = choice
            feedback = nil
        }
    }

    private var pageIndex: Int { formats.firstIndex(of: currentFormat) ?? 0 }

    /// Keep adjacent artwork mounted. The track translates continuously,
    /// then snaps to the selected index. The fixed controls never move.
    private func previewPager(_ image: UIImage, width: CGFloat) -> some View {
        let height = width * StickerShareLayout.compositeHeightRatio
        let spacing: CGFloat = 14
        let stride = width + spacing
        return HStack(spacing: spacing) {
            ForEach(formats) { choice in
                let selected = choice == currentFormat
                preview(image, choice: choice, width: width)
                    .frame(width: width, height: height)
                    .allowsHitTesting(selected)
                    .accessibilityHidden(!selected)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .offset(x: -CGFloat(pageIndex) * stride + pageDrag)
        .frame(width: width, height: height, alignment: .leading)
        .clipped()
        .overlay(alignment: .top) {
            // The gesture surface is viewport-fixed, not on a moving page.
            // Keep the source-photo pan/pinch region uncovered.
            Color.clear
                .frame(width: width, height: currentFormat == .composite ? width * StickerShareLayout.topRatio : height)
                .contentShape(Rectangle())
                .gesture(pageGesture(width: width))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Share format preview")
                .accessibilityValue(MomentL10n.text(currentFormat.rawValue))
                .accessibilityHint("Swipe to change format.")
                .accessibilityIdentifier("sticker-format-swipe-area")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: movePage(1)
                    case .decrement: movePage(-1)
                    @unknown default: break
                    }
                }
        }
        .contentShape(Rectangle())
    }

    private func pageGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10)
            .updating($pageDrag) { value, state, transaction in
                guard !interacting, !saving, !framingFailed else { return }
                transaction.animation = nil
                state = reduceMotion ? 0 : StickerPagerMotion.offset(translation: value.translation,
                    index: pageIndex, count: formats.count, width: width)
            }
            .onEnded { value in
                guard !interacting, !saving, !framingFailed else { return }
                let next = StickerPagerMotion.destination(translation: value.translation,
                    predicted: value.predictedEndTranslation, index: pageIndex, count: formats.count, width: width)
                if next != pageIndex { select(formats[next]) }
            }
    }

    private func movePage(_ step: Int) {
        let target = pageIndex + step
        if formats.indices.contains(target) { select(formats[target]) }
    }

    @ViewBuilder
    private func preview(_ image: UIImage, choice: StickerExportFormat, width: CGFloat) -> some View {
        if choice == .transparent {
            Image(uiImage: image).resizable().scaledToFit()
                .padding(width * 0.22)
                .frame(width: width, height: width)
                .accessibilityLabel("Transparent sticker preview")
        } else {
            let source = choice == .composite ? original : nil
            StickerShareArtwork(image: image, original: source, caption: caption,
                                framing: framing, width: width,
                                editSource: source != nil && choice == currentFormat ? sourceControls(width: width) : nil)
        }
    }

    private func sourceControls(width: CGFloat) -> AnyView {
        AnyView(StickerPhotoTouchSurface(
            framing: framing,
            onInteraction: { active in
                interacting = active
                if !active { commitFraming() }
            },
            onTransform: { delta, multiplier, anchor in
                guard let original else { return }
                framing = framing.adjusted(in: CGSize(width: width, height: width * StickerShareLayout.photoRatio),
                                           image: original.size, delta: delta, multiplier: multiplier, anchor: anchor)
            },
            onTap: { originalOpen = true },
            onReset: { framing = .initial; commitFraming() }
        ))
    }

    private func commitFraming() {
        guard framing != persisted else { framingFailed = false; return }
        do {
            try saveFraming(framing)
            persisted = framing
            framingFailed = false
            feedback = nil
        } catch {
            framingFailed = true
            feedback = MomentL10n.text("Could not save framing.")
        }
    }

    private func requestClose() {
        guard !saving else { return }
        // Outside dismissal must not strand the user if a UIKit gesture's
        // interaction-end callback arrives late. Commit the current framing.
        interacting = false
        commitFraming()
        if framingFailed { discardPrompt = true } else { close() }
    }

    private func renderedPNG(_ choice: StickerExportFormat) throws -> Data {
        guard let image else { throw PersonalStorageError.invalid }
        if choice == .transparent {
            guard let data = image.pngData() else { throw PersonalStorageError.invalid }
            return data
        }
        let renderer = ImageRenderer(content:
            StickerShareArtwork(image: image, original: choice == .composite ? original : nil,
                                caption: caption, framing: framing, width: StickerShareLayout.canvasWidth)
        )
        renderer.scale = 3
        guard let data = renderer.uiImage?.pngData() else { throw PersonalStorageError.invalid }
        return data
    }

    private func share() {
        guard !interacting, !framingFailed, !saving else { return }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("MomentsExport-" + UUID().uuidString, isDirectory: true)
        do {
            let choice = currentFormat
            let data = try renderedPNG(choice)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(choice.filename)
            try data.write(to: url, options: .atomic)
            shared = JournalSharedFile(url: url)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            feedback = MomentL10n.text("Could not prepare the image.")
        }
    }

    private func save() {
        guard !saving, !interacting, !framingFailed else { return }
        saving = true
        feedback = nil
        let choice = currentFormat
        Task { @MainActor in
            defer { saving = false }
            do {
                let data = try renderedPNG(choice)
                let authorization = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                guard authorization == .authorized || authorization == .limited else {
                    feedback = MomentL10n.text("Allow photo access in Settings to save.")
                    return
                }
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
                }
                feedback = MomentL10n.text("Saved to Photos.")
            } catch { feedback = MomentL10n.text("Could not save the image.") }
        }
    }
}

/// One continuous card, one outer clipping mask. Export and on-screen
/// artwork are the same view; touch surface is never included in the export.
@MainActor
struct StickerShareArtwork: View {
    // Solid sample from the approved amber/beige reference; no gradient,
    // texture overlay, or artificial divider.
    static let sand = Color(red: 223.0/255, green: 177.0/255, blue: 126.0/255)
    static let actionSand = Color(red: 216.0/255, green: 178.0/255, blue: 143.0/255)
    let image: UIImage
    let original: UIImage?
    let caption: String
    let framing: StickerSourceFraming
    let width: CGFloat
    var editSource: AnyView? = nil

    private var heroHeight: CGFloat { width * (original == nil ? 1 : StickerShareLayout.topRatio) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Self.sand
                VStack(spacing: 8) {
                    PersonalCutout(image: image, edge: .white, width: 3 * width / 320, hasShadow: false)
                        .compositingGroup()
                        .shadow(color: .black.opacity(0.19), radius: 4 * width / 320, x: 0, y: 4 * width / 320)
                        .frame(width: width * 0.65, height: heroHeight * 0.72)
                    if original == nil {
                        Text(caption).font(.system(size: width * 0.028, weight: .medium))
                            .foregroundStyle(Color(red: 0.24, green: 0.19, blue: 0.15))
                            .lineLimit(1).padding(.horizontal, 12)
                    }
                }
            }
            .frame(width: width, height: heroHeight)
            if let original {
                let size = CGSize(width: width, height: width * StickerShareLayout.photoRatio)
                let rect = framing.imageFrame(in: size, image: original.size)
                Image(uiImage: original).resizable()
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .overlay { if let editSource { editSource } }
            }
        }
        .frame(width: width, height: width * (original == nil ? 1 : StickerShareLayout.compositeHeightRatio))
        .background(Self.sand)
        .clipShape(RoundedRectangle(cornerRadius: width * StickerShareLayout.cornerRatio, style: .continuous))
    }
}

/// Pan and pinch are owned by the photograph, not the format pager or the
/// modal. Each recognizer reports incremental changes; save once when the
/// last active recognizer ends. A genuine tap still opens the full original.
private struct StickerPhotoTouchSurface: UIViewRepresentable {
    let framing: StickerSourceFraming
    let onInteraction: (Bool) -> Void
    let onTransform: (CGSize, CGFloat, CGPoint?) -> Void
    let onTap: () -> Void
    let onReset: () -> Void

    final class TouchView: UIView {
        var activate: (() -> Void)?
        override func accessibilityActivate() -> Bool { activate?(); return true }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.backgroundColor = .clear
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "sticker-view-original"
        view.accessibilityLabel = MomentL10n.text("View original photo")
        view.accessibilityHint = MomentL10n.text("Drag to reframe, pinch to zoom, or tap to view the original.")
        view.accessibilityTraits = .button
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.maximumNumberOfTouches = 2
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch(_:)))
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:)))
        tap.require(toFail: pan); tap.require(toFail: pinch)
        pan.delegate = context.coordinator; pinch.delegate = context.coordinator
        view.addGestureRecognizer(pan); view.addGestureRecognizer(pinch); view.addGestureRecognizer(tap)
        return view
    }
    static func dismantleUIView(_ view: TouchView, coordinator: Coordinator) {
        view.activate = nil
        view.isAccessibilityElement = false
        view.isUserInteractionEnabled = false
        for gesture in view.gestureRecognizers ?? [] { view.removeGestureRecognizer(gesture) }
    }

    func updateUIView(_ view: TouchView, context: Context) {
        context.coordinator.parent = self
        view.activate = onTap
        view.accessibilityValue = String(format: "%.3f,%.3f,%.3f", framing.zoom, framing.x, framing.y)
        view.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: MomentL10n.text("Zoom in")) { _ in onTransform(.zero, 1.25, nil); onInteraction(false); return true },
            UIAccessibilityCustomAction(name: MomentL10n.text("Zoom out")) { _ in onTransform(.zero, 0.8, nil); onInteraction(false); return true },
            UIAccessibilityCustomAction(name: MomentL10n.text("Reset framing")) { _ in onReset(); return true }
        ]
    }

    @MainActor final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: StickerPhotoTouchSurface
        private var active: Set<ObjectIdentifier> = []
        init(_ parent: StickerPhotoTouchSurface) { self.parent = parent }
        private func track(_ gesture: UIGestureRecognizer) {
            let id = ObjectIdentifier(gesture)
            if gesture.state == .began {
                let wasEmpty = active.isEmpty
                active.insert(id)
                if wasEmpty { parent.onInteraction(true) }
            } else if gesture.state == .ended || gesture.state == .cancelled || gesture.state == .failed {
                if active.remove(id) != nil && active.isEmpty { parent.onInteraction(false) }
            }
        }
        @objc func pan(_ gesture: UIPanGestureRecognizer) {
            if gesture.state == .began { track(gesture) }
            if gesture.state == .changed || gesture.state == .ended {
                let value = gesture.translation(in: gesture.view)
                gesture.setTranslation(.zero, in: gesture.view)
                parent.onTransform(CGSize(width: value.x, height: value.y), 1, nil)
            }
            if gesture.state != .began { track(gesture) }
        }
        @objc func pinch(_ gesture: UIPinchGestureRecognizer) {
            if gesture.state == .began { track(gesture) }
            if gesture.state == .changed || gesture.state == .ended {
                let scale = gesture.scale
                gesture.scale = 1
                parent.onTransform(.zero, scale, gesture.location(in: gesture.view))
            }
            if gesture.state != .began { track(gesture) }
        }
        @objc func tap(_ gesture: UITapGestureRecognizer) {
            if gesture.state == .ended && active.isEmpty { parent.onTap() }
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            (gestureRecognizer is UIPanGestureRecognizer && other is UIPinchGestureRecognizer) ||
            (gestureRecognizer is UIPinchGestureRecognizer && other is UIPanGestureRecognizer)
        }
    }
}

private struct StickerDrawerAction: ButtonStyle {
    let fill: Color
    let ink: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, minHeight: 51)
            .background(fill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
