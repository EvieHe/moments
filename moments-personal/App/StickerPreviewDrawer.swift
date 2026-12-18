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
    let loadStickerBytes: () -> Data?
    let loadOriginalBytes: () -> Data?
    let loadArtBytes: () -> Data?
    let renderArt: (StickerArtRecipe,Int) async throws -> Data
    let saveArt: (Data, StickerArtRecipe) async throws -> Void
    let restoreArt: () throws -> Void
    let initialArt: StickerArtRecipe?
    let receivedAppearance: WorkStickerAppearance?
    let saveOutline: (WorkStickerAppearance) throws -> Void
    let initialPreferences: StickerSharePreferences
    let savePreferences: (StickerSharePreferences) throws -> Void
    let sendWork: (WorkStickerAppearance) -> Void
    let name: String?
    let created: Date
    let initialFraming: StickerSourceFraming
    let ink: Color
    let paper: Color
    let reduceTransparency: Bool
    var allowsArt:Bool = true
    let saveFraming: (StickerSourceFraming) throws -> Void
    let close: () -> Void
    @ViewBuilder let options: () -> Options

    @State private var shared: JournalSharedFile?
    @State private var originalOpen = false
    @State private var artOpen = false
    @State private var format: StickerExportFormat = .composite
    @State private var saving = false
    @State private var feedback: String?
    @State private var framing = StickerSourceFraming.initial
    @State private var persisted = StickerSourceFraming.initial
    @State private var interacting = false
    @State private var framingFailed = false
    @State private var discardPrompt = false
    private enum StudioTool: String { case size = "Size", outline = "Outline", background = "Background" }
    private enum ExportAction:Equatable { case save, share }
    private enum ExportFallback { case normal, original, smaller }
    @State private var oversizedExportPrompt=false
    @State private var oversizedExportAction:ExportAction?
    @State private var oversizedHasRawPNG=false
    @State private var tool: StudioTool?
    private struct ColorRequest:Identifiable {
        let id=UUID()
        let format:StickerExportFormat
        let background:Bool
    }
    @State private var colorRequest:ColorRequest?
    @State private var placements: [StickerExportFormat: StickerSharePlacement] = [:]
    @State private var defaultSharePlacement = StickerSharePlacement.initial
    @State private var defaultPlacementInitialized=false
    @State private var appearances: [StickerExportFormat: StickerShareStyle] = [:]
    @State private var preferences = StickerSharePreferences()
    @State private var persistedPreferences = StickerSharePreferences()
    @State private var preferencesFailed = false
    @State private var pendingOutline: WorkStickerAppearance?
    @State private var initialized = false
    @State private var ambientTint: Color?

    private func appearance(_ choice: StickerExportFormat) -> StickerShareStyle {
        var result = appearances[choice] ?? receivedAppearance.map {
            StickerShareStyle(pattern:$0.pattern,color:$0.color.color,thickness:$0.thickness,gap:$0.gap)
        } ?? StickerShareStyle()
        if choice != .transparent, let bg=preferences.backgrounds[choice.rawValue] {result.background=bg.color}
        return result
    }
    private func persistOutline(_ style:StickerShareStyle) {
        let value=WorkStickerAppearance(pattern:style.pattern ?? .solid,
            color:JournalRGB(color:style.color) ?? JournalRGB(r:1,g:1,b:1),
            thickness:style.thickness,gap:style.gap)
        do {
            try saveOutline(value)
            pendingOutline=nil
            // Background is format-local, but outline is shared across formats.
            for format in formats {
                var next=appearance(format)
                next.pattern=value.pattern;next.color=value.color.color
                next.thickness=value.thickness;next.gap=value.gap
                appearances[format]=next
            }
        } catch {pendingOutline=value;feedback=MomentL10n.text("Could not save framing.")}
    }
    private func commitPreferences() {
        if let outline=pendingOutline {
            do {try saveOutline(outline);pendingOutline=nil}
            catch {feedback=MomentL10n.text("Could not save framing.");return}
        }
        preferences.lastFormat=currentFormat.rawValue
        preferences.placements=Dictionary(uniqueKeysWithValues:placements.map{($0.key.rawValue,$0.value)})
        guard preferences != persistedPreferences else {preferencesFailed=false;return}
        do {
            try savePreferences(preferences)
            persistedPreferences=preferences;preferencesFailed=false
        } catch {
            preferencesFailed=true;feedback=MomentL10n.text("Could not save framing.")
        }
    }
    private func appearanceBinding<T>(_ key: WritableKeyPath<StickerShareStyle, T>) -> Binding<T> {
        let choice = currentFormat
        return Binding(get: { appearance(choice)[keyPath:key] }, set: { newValue in
            var value = appearance(choice)
            value[keyPath:key] = newValue
            appearances[choice] = value
        })
    }
    private func placement(_ choice: StickerExportFormat) -> StickerSharePlacement {
        placements[choice] ?? defaultSharePlacement
    }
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
            let inspectorHeight = StickerShareLayout.studioHeight(viewportHeight: geometry.size.height)
            let width = StickerShareLayout.previewWidth(viewport: geometry.size, expanded: tool != nil)
            ZStack {
                ZStack {
                    paper.opacity(reduceTransparency ? 1 : 0.30)
                    if !reduceTransparency, let ambientTint {
                        LinearGradient(colors: [ambientTint.opacity(0.23), paper.opacity(0.18), ambientTint.opacity(0.14)],
                            startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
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
                }.frame(height: 44).padding(.horizontal, 20)
                Spacer(minLength: 8)
                if let image {
                    VStack(spacing: 0) {
                        formatSwipeStrip(width: width)
                        previewPager(image, width: width)
                        pager
                        studioTools.frame(height: 44)
                        if let tool {
                            ScrollView {
                                if currentFormat == .transparent && tool == .background {
                                    Text(MomentL10n.text("PNG"))
                                        .font(.caption).foregroundStyle(ink.opacity(0.6))
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                } else {
                                    studioPanel(tool)
                                }
                            }
                            .scrollIndicators(.hidden)
                            .frame(height: inspectorHeight)
                            .transition(.opacity)
                        }
                        HStack(spacing: 6) {
                            if let feedback {
                                Text(feedback).font(.caption).lineLimit(2)
                                    .multilineTextAlignment(.center)
                                    .foregroundStyle(ink.opacity(0.88))
                                    .accessibilityIdentifier("sticker-export-feedback")
                            }
                            if framingFailed || preferencesFailed || pendingOutline != nil {
                                Button("Retry saving framing") { commitFraming();commitPreferences() }
                                    .font(.caption.weight(.medium))
                            }
                        }
                        .frame(height: StickerShareLayout.statusHeight)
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
                    }.frame(width: max(width, min(geometry.size.width - 32, 340)))
                } else {
                    ContentUnavailableView("Sticker unavailable", systemImage: "photo")
                }
                Spacer(minLength: 16)
            }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(JournalMotion.panel(reduced: reduceMotion), value: tool != nil)
                .onAppear {
                    let normalWidth=StickerShareLayout.previewWidth(viewport:geometry.size,expanded:false)
                    guard normalWidth>1,!defaultPlacementInitialized else{return}
                    defaultPlacementInitialized=true
                    defaultSharePlacement=StickerSharePlacement(baseWidthFraction:min(0.65,max(0.1,Double(geometry.size.width*0.29/normalWidth))))
                }
            }
        }
        .task {
            if let image, !reduceTransparency { ambientTint = StickerAmbientTint.color(image) }
        }
        .onChange(of: image) { _, next in
            ambientTint = reduceTransparency ? nil : next.flatMap { StickerAmbientTint.color($0) }
        }
        .accessibilityAction(.escape) { requestClose() }
        .foregroundStyle(ink)
        .onAppear {
            if !initialized {
                framing=initialFraming;persisted=initialFraming
                preferences=initialPreferences;persistedPreferences=initialPreferences
                placements=Dictionary(uniqueKeysWithValues:initialPreferences.placements.compactMap { key,value -> (StickerExportFormat,StickerSharePlacement)? in
                    guard value != StickerSharePlacement() else{return nil}
                    return StickerExportFormat(rawValue:key).map {($0,value)}
                })
                if let raw=initialPreferences.lastFormat,let choice=StickerExportFormat(rawValue:raw),formats.contains(choice) {format=choice}
                initialized=true
            }
        }
        .onChange(of: initialFraming) { _, value in
            if !interacting && !framingFailed { framing = value; persisted = value }
        }
        .alert("Framing not saved", isPresented: $discardPrompt) {
            Button("Discard changes", role: .destructive) { close() }
            Button("Keep editing", role: .cancel) {}
        } message: { Text("The previously saved framing will be kept.") }
        .confirmationDialog(MomentL10n.text("This sticker exceeds the safe full-resolution export limit."),
            isPresented:$oversizedExportPrompt,titleVisibility:.visible) {
            if oversizedHasRawPNG {
                Button(MomentL10n.text("Original PNG · no outline")) {
                    if let action=oversizedExportAction {performExport(action,fallback:.original)}
                }
            }
            Button(MomentL10n.text("Export smaller · max 4096px")) {
                if let action=oversizedExportAction {performExport(action,fallback:.smaller)}
            }
            Button("Cancel",role:.cancel){oversizedExportAction=nil;oversizedHasRawPNG=false}
        } message: {
            Text(MomentL10n.text("The normal export never silently reduces pixels. Choose the original PNG without an outline, or explicitly export a smaller copy with a 4096px maximum edge."))
        }
        .sheet(item: $shared) { JournalShareSheet(url: $0.url) }
        .sheet(item:$colorRequest) { request in
            let value=appearance(request.format)
            ShareColorPicker(title:request.background ? "Background" : "Edge color",
                initial:request.background ? value.background : value.color) { rgb in
                var style=appearance(request.format)
                if request.background { style.background=rgb.color }
                else {
                    style.color=rgb.color
                    if style.pattern == nil { style.pattern = .solid }
                }
                appearances[request.format]=style
                if request.background {preferences.backgrounds[request.format.rawValue]=rgb;commitPreferences()}
                else {persistOutline(style)}
            }
        }
        .sheet(isPresented:$artOpen) {
            StickerArtSheet(source:loadArtBytes(),currentImage:image,initialRecipe:initialArt,ink:ink,paper:paper,render:renderArt,save:saveArt,restore:restoreArt)
        }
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
            // Keep the inspector's reserved geometry while browsing formats.
            feedback = nil
        }
        commitPreferences()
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
        .contentShape(Rectangle())
    }

    /// The narrow, separate format track preserves paging without consuming
    /// the sticker or the photograph's direct-manipulation surface.
    private func formatSwipeStrip(width: CGFloat) -> some View {
        Text(MomentL10n.text(currentFormat.rawValue))
            .font(.caption2.weight(.medium)).foregroundStyle(ink.opacity(0.7))
            .frame(width: width, height: 32)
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

    private var studioTools: some View {
        HStack(spacing: 6) {
            toolButton(.size, icon: "arrow.up.left.and.arrow.down.right")
            toolButton(.outline, icon: "scribble")
            if allowsArt {
                Button { artOpen=true } label: {
                    VStack(spacing:3) {
                        Image(systemName:"paintbrush.pointed").font(.system(size:16))
                        Text(MomentL10n.text("Art")).font(.caption2)
                    }.frame(minWidth:44,minHeight:44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("sticker-art-open")
            }
            if currentFormat != .transparent { toolButton(.background, icon: "paintpalette") }
            Button {
                let style=appearance(currentFormat)
                sendWork(WorkStickerAppearance(pattern:style.pattern ?? .solid,
                    color:JournalRGB(color:style.color) ?? JournalRGB(r:1,g:1,b:1),
                    thickness:style.thickness,gap:style.gap))
            } label: {
                Image(systemName:"gift").frame(width:44,height:44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Send work").accessibilityIdentifier("sticker-send-work")
            Button {
                placements[currentFormat] = defaultSharePlacement
                preferences.backgrounds.removeValue(forKey:currentFormat.rawValue)
                if var style=appearances[currentFormat] {style.background=StickerShareStyle().background;appearances[currentFormat]=style}
                if currentFormat == .composite { framing = .initial; commitFraming() }
                commitPreferences()
            } label: {
                Image(systemName:"arrow.counterclockwise").frame(width:44,height:44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Reset").accessibilityIdentifier("sticker-studio-reset")
        }.disabled(saving || interacting || framingFailed)
    }

    private func toolButton(_ value: StudioTool, icon: String) -> some View {
        Button {
            let next: StudioTool? = tool == value ? nil : value
            if (next == nil) != (tool == nil) {
                withAnimation(JournalMotion.panel(reduced: reduceMotion)) { tool = next }
            } else {
                // Same inspector budget: do not animate the entire artwork.
                tool = next
            }
        } label: {
            VStack(spacing:3) {
                Image(systemName:icon).font(.system(size:16))
                Text(MomentL10n.text(value.rawValue)).font(.caption2)
            }
            .frame(maxWidth:.infinity,minHeight:44)
            .background(tool == value ? ink.opacity(0.10) : ink.opacity(0.025),
                        in:RoundedRectangle(cornerRadius:12))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(tool == value ? .isSelected : [])
            .accessibilityIdentifier("sticker-studio-" + value.rawValue)
    }

    @ViewBuilder
    private func studioPanel(_ value: StudioTool) -> some View {
        VStack(spacing:4) {
            switch value {
            case .size:
                HStack {
                    Text("Size").font(.caption)
                    Slider(value: Binding(get:{ placement(currentFormat).zoom },set:{ zoom in
                        var p = placement(currentFormat); p.zoom = zoom; placements[currentFormat] = p
                    }),in:0.4...1.25,onEditingChanged:{active in if !active {commitPreferences()}})
                    .accessibilityIdentifier("sticker-size-slider")
                    Text("\(Int(placement(currentFormat).zoom*100))%").font(.caption.monospacedDigit())
                }.frame(minHeight:44)
            case .outline:
                HStack(spacing:4) {
                    ForEach(JournalStrokePattern.allCases,id:\.self) { pattern in
                        Button {
                            var style = appearance(currentFormat); style.pattern = pattern
                            appearances[currentFormat] = style
                            persistOutline(style)
                        } label: {
                            Text(MomentL10n.text(pattern.rawValue)).font(.caption.weight(.medium))
                                .frame(maxWidth:.infinity,minHeight:36)
                                .background((appearance(currentFormat).pattern ?? .solid) == pattern
                                            ? ink.opacity(0.12) : ink.opacity(0.025),in:Capsule())
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                            .accessibilityIdentifier("sticker-outline-" + pattern.rawValue)
                            .accessibilityAddTraits((appearance(currentFormat).pattern ?? .solid) == pattern ? .isSelected : [])
                    }
                }
                shareColorButton(background:false)
                    .accessibilityIdentifier("sticker-outline-color")
                HStack {
                    Text("Width").font(.caption)
                    Slider(value:appearanceBinding(\.thickness),in:1...6,step:0.25,onEditingChanged:{active in if !active {persistOutline(appearance(currentFormat))}})
                        .accessibilityIdentifier("sticker-outline-width")
                }.frame(minHeight:32)
                HStack {
                    Text("Gap").font(.caption)
                    Slider(value:appearanceBinding(\.gap),in:0...6,step:0.5,onEditingChanged:{active in if !active {persistOutline(appearance(currentFormat))}})
                        .accessibilityIdentifier("sticker-outline-gap")
                }.frame(minHeight:32)
                .onChange(of: appearance(currentFormat).gap) { _, _ in enableExplicitOutline() }
                .onChange(of: appearance(currentFormat).thickness) { _, _ in enableExplicitOutline() }
                .onChange(of: appearance(currentFormat).color) { _, _ in enableExplicitOutline() }
            case .background:
                shareColorButton(background:true)
            }
        }.padding(.horizontal,4).disabled(saving || interacting || framingFailed)
    }

    private func shareColorButton(background:Bool)->some View {
        let style=appearance(currentFormat)
        let color=background ? style.background : style.color
        return Button {
            colorRequest=ColorRequest(format:currentFormat,background:background)
        } label: {
            HStack {
                Text(MomentL10n.text(background ? "Background" : "Edge color")).font(.caption)
                Spacer()
                Text(JournalColorPalette.hex(JournalRGB(color:color) ?? JournalRGB(r:1,g:1,b:1)))
                    .font(.caption.monospacedDigit())
                Circle().fill(color).overlay { Circle().strokeBorder(ink.opacity(0.2),lineWidth:1) }
                    .frame(width:24,height:24)
            }.frame(minHeight:32).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func enableExplicitOutline() {
        var style = appearance(currentFormat)
        if style.pattern == nil { style.pattern = .solid; appearances[currentFormat] = style }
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
            let style = appearance(choice)
            let area=CGSize(width:width,height:width)
            let rect=placement(choice).frame(in:area)
            ZStack(alignment:.topLeading) {
                PersonalCutout(image:image,edge:.original,width:style.thickness,hasShadow:false,
                    customTint:style.color,outlinePattern:style.pattern,outlineGap:style.gap,
                    outlineUnit:width/320)
                    .frame(width:rect.width,height:rect.height)
                    .position(x:rect.midX,y:rect.midY)
                    .accessibilityLabel("Transparent sticker preview")
            }.frame(width:width,height:width)
        } else {
            let source = choice == .composite ? original : nil
            StickerShareArtwork(image: image, original: source, caption: caption,
                                framing: framing, width: width,
                                editSource: source != nil && choice == currentFormat ? sourceControls(width: width) : nil,
                                placement: placement(choice), appearance: appearance(choice),
                                editSticker: choice == currentFormat ? stickerControls(width:width, composite:source != nil) : nil,
                                previewTint: !reduceTransparency && preferences.backgrounds[choice.rawValue] == nil ? ambientTint : nil)
        }
    }

    private func stickerControls(width: CGFloat, composite: Bool) -> AnyView {
        let choice = currentFormat
        let area = StickerShareArtwork.heroArea(width:width, composite:composite)
        return AnyView(StickerPhotoTouchSurface(
            framing: .initial,
            onInteraction: { active in interacting=active;if !active {commitPreferences()} },
            onTransform: { delta, multiplier, anchor in
                placements[choice] = placement(choice).adjusted(in:area,delta:delta,multiplier:multiplier,anchor:anchor)
            },
            onTap: {},
            onReset: { placements[choice] = defaultSharePlacement;commitPreferences() },
            identifier: "sticker-hero-transform",
            label: "Size",
            hint: "Drag or pinch to adjust the sticker.",
            transformValue: "\(placement(choice).zoom),\(placement(choice).x),\(placement(choice).y)"
        ))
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
        commitFraming();commitPreferences()
        if framingFailed || preferencesFailed || pendingOutline != nil { discardPrompt = true } else { close() }
    }

    private func renderedPNG(_ choice: StickerExportFormat) throws -> Data {
        guard let bytes = loadStickerBytes() else { throw PersonalStorageError.invalid }
        let style = appearance(choice)
        if choice == .transparent {
            return try StickerShareExport.singleStickerPNG(bytes, style: style)
        }
        let full = try StickerShareExport.decode(bytes)
        let fullOriginal: UIImage?
        if choice == .composite {
            guard let data = loadOriginalBytes() else { throw PersonalStorageError.invalid }
            fullOriginal = try StickerShareExport.decode(data)
        } else { fullOriginal = nil }
        return try StickerShareExport.card(image:full,original:fullOriginal,caption:caption,
            framing:framing,placement:placement(choice),style:style)
    }

    private func share() {
        commitPreferences()
        guard !interacting,!framingFailed,!saving,!preferencesFailed,pendingOutline==nil else{return}
        performExport(.share)
    }

    private func save() {
        commitPreferences()
        guard !interacting,!framingFailed,!saving,!preferencesFailed,pendingOutline==nil else{return}
        performExport(.save)
    }

    private func performExport(_ action:ExportAction,fallback:ExportFallback = .normal) {
        guard !saving else{return}
        saving=true;feedback=nil
        Task { @MainActor in
            defer {saving=false}
            do {
                let data:Data
                switch fallback {
                case .normal:
                    data=try renderedPNG(currentFormat)
                case .original:
                    guard let bytes=loadStickerBytes() else{throw PersonalStorageError.invalid}
                    data=try StickerShareExport.rawPNG(bytes)
                case .smaller:
                    guard let bytes=loadStickerBytes() else{throw PersonalStorageError.invalid}
                    data=try StickerShareExport.singleStickerPNGDownsampled(bytes,style:appearance(currentFormat))
                }
                switch action {
                case .share:
                    let folder=FileManager.default.temporaryDirectory
                        .appendingPathComponent("MomentsExport-"+UUID().uuidString,isDirectory:true)
                    do {
                        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
                        let url=folder.appendingPathComponent(currentFormat.filename)
                        try data.write(to:url,options:.atomic)
                        shared=JournalSharedFile(url:url)
                    } catch {
                        try? FileManager.default.removeItem(at:folder);throw error
                    }
                case .save:
                    let authorization=await PHPhotoLibrary.requestAuthorization(for:.addOnly)
                    guard authorization == .authorized || authorization == .limited else {
                        feedback=MomentL10n.text("Allow photo access in Settings to save.");return
                    }
                    try await PHPhotoLibrary.shared().performChanges {
                        PHAssetCreationRequest.forAsset().addResource(with:.photo,data:data,options:nil)
                    }
                    feedback=MomentL10n.text("Saved to Photos.")
                }
                oversizedExportAction=nil;oversizedHasRawPNG=false
            } catch StickerShareExportError.requiresDownsample {
                oversizedExportAction=action
                oversizedHasRawPNG=loadStickerBytes()?.starts(with:[137,80,78,71,13,10,26,10]) ?? false
                oversizedExportPrompt=true
            } catch {
                feedback=MomentL10n.text(action == .share ? "Could not prepare the image.":"Could not save the image.")
            }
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
    var placement: StickerSharePlacement = .initial
    var appearance = StickerShareStyle()
    var editSticker: AnyView? = nil
    // Display-only. Export callers omit this value and retain their exact
    // persisted background, alpha, caption and image pixels.
    var previewTint: Color? = nil

    static func heroArea(width: CGFloat, composite: Bool) -> CGSize {
        CGSize(width:width,height:width*(composite ? StickerShareLayout.topRatio : 0.87))
    }

    private var heroHeight: CGFloat { width * (original == nil ? 1 : StickerShareLayout.topRatio) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment:.top) {
                if let previewTint {
                    LinearGradient(colors: [previewTint.opacity(0.70), previewTint, previewTint.opacity(0.86)],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                        .background(.ultraThinMaterial)
                } else {
                    appearance.background
                }
                let area = Self.heroArea(width:width,composite:original != nil)
                let rect = placement.frame(in:area)
                ZStack(alignment:.topLeading) {
                    PersonalCutout(image: image, edge: .white, width: appearance.pattern == nil ? appearance.thickness * width / 320 : appearance.thickness,
                        hasShadow:false,customTint:appearance.color,outlinePattern:appearance.pattern,
                        outlineGap:appearance.gap,outlineUnit:width/320)
                        .compositingGroup()
                        .shadow(color: .black.opacity(0.19), radius: 4 * width / 320, x: 0, y: 4 * width / 320)
                        .frame(width:rect.width,height:rect.height)
                        .position(x:rect.midX,y:rect.midY)
                    if let editSticker { editSticker.frame(width:area.width,height:area.height) }
                }.frame(width:area.width,height:area.height)
                if original == nil {
                    Text(caption).font(.system(size: width * 0.028, weight: .medium))
                        .foregroundStyle(Color(red: 0.24, green: 0.19, blue: 0.15))
                        .lineLimit(1).padding(.horizontal,12)
                        .position(x:width/2,y:width*0.93)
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
        .background(previewTint ?? appearance.background)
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
    var identifier = "sticker-view-original"
    var label = "View original photo"
    var hint = "Drag to reframe, pinch to zoom, or tap to view the original."
    var transformValue: String? = nil

    final class TouchView: UIView {
        var activate: (() -> Void)?
        override func accessibilityActivate() -> Bool { activate?(); return true }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.backgroundColor = .clear
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = identifier
        view.accessibilityLabel = MomentL10n.text(label)
        view.accessibilityHint = MomentL10n.text(hint)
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
        view.accessibilityValue = transformValue ?? String(format: "%.3f,%.3f,%.3f", framing.zoom, framing.x, framing.y)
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

/// Sample at most 32×32 pixels once per active sticker. Ignore transparent
/// pixels and almost-white outlines; unpremultiply partial alpha before use.
/// Keep the result in the modal state, independent of export preferences.
private enum StickerAmbientTint {
    static func color(_ image: UIImage) -> Color? {
        guard let cg = image.cgImage else { return nil }
        let side = 32
        var rgba = [UInt8](repeating: 0, count: side * side * 4)
        let sampled = rgba.withUnsafeMutableBytes { bytes -> Bool in
            guard let base = bytes.baseAddress,
                  let context = CGContext(data: base, width: side, height: side,
                    bitsPerComponent: 8, bytesPerRow: side * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            else { return false }
            context.interpolationQuality = .low
            context.draw(cg, in: CGRect(x: 0, y: 0, width: CGFloat(side), height: CGFloat(side)))
            return true
        }
        guard sampled else { return nil }
        var red = 0.0, green = 0.0, blue = 0.0, total = 0.0
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let alpha = Double(rgba[i + 3]) / 255
            guard alpha > 0.60 else { continue }
            let r = min(1, Double(rgba[i]) / 255 / alpha)
            let g = min(1, Double(rgba[i + 1]) / 255 / alpha)
            let b = min(1, Double(rgba[i + 2]) / 255 / alpha)
            let highest = max(r, max(g, b)), lowest = min(r, min(g, b))
            guard lowest < 0.88 else { continue }
            let weight = alpha * (0.4 + highest - lowest)
            red += r * weight; green += g * weight; blue += b * weight; total += weight
        }
        guard total > 0 else { return nil }
        // Soften the extracted pigment toward a warm neutral for a light,
        // legible glass backdrop. The original image is never altered.
        return Color(red: red / total * 0.47 + 0.51,
                     green: green / total * 0.47 + 0.49,
                     blue: blue / total * 0.47 + 0.46)
    }
}
