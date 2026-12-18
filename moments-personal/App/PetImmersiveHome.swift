import SwiftUI
import UIKit

/// Branch-local visual candidate. All real diary content stays in PersonalStore.
/// Preset posters are display-only; creation continues through PersonalRoot.
@MainActor
struct PetImmersiveHome: View {
    @ObservedObject var store: PersonalStore
    let calendar: () -> AnyView
    let stickers: () -> AnyView
    let selectCalendar: () -> Void
    let selectStickers: () -> Void
    let create: (PetLifeTemplate?) -> Void
    let edit: (String) -> Void
    let newNotebook: () -> Void
    let openNotebook: (NotebookRef) -> Void
    let explicitCover: (NotebookRef) -> AnyView?
    let changeCover: (NotebookRef) -> Void
    @Binding var selection: String
    @Binding var shelfOpen: Bool
    let externalPresentation: Bool
    let settings: () -> Void
    let legacyHome: () -> Void
    @AppStorage("moments.home.demo.notebook") private var pinned = ""
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @AppStorage("moments.home.demo.page") private var pinnedPage = ""
    @State private var heroVisible = true
    @State private var pagerMotion = NotebookPagerMotion()
    @State private var pagerShelfMotion = NotebookReaderMotion()
    @Environment(\.scenePhase) private var scenePhase
    @State private var controls = true
    @State private var drawer: Drawer?
    @State private var pickingBook = false

    private enum Drawer { case calendar, stickers }
    private struct Frame: Identifiable {
        let id: String
        var pet: PetLifeTemplate? = nil
        var key: String? = nil
    }
    private var pinnedRef: NotebookRef? {
        if pinned == "diary" { return .diary }
        guard let id = UUID(uuidString: pinned), store.books.contains(where: { $0.id == id }) else { return nil }
        return .custom(id)
    }
    private var pages: [Frame] {
        if let ref = pinnedRef {
            let saved = store.pageKeys(ref).filter { store.canOpen($0) }.map { Frame(id: "page-" + $0, key: $0) }
            if !saved.isEmpty {
                if let first = saved.first(where: { $0.key == pinnedPage }) {
                    return [first] + saved.filter { $0.id != first.id }
                }
                return saved
            }
        }
        return PetLifeTemplate.allCases.map { Frame(id: "pet-" + $0.rawValue, pet: $0) }
    }

    var body: some View {
        let frames = pages
        let current = frames.first(where: { $0.id == selection }) ?? frames.first
        GeometryReader { geo in
            let height = max(1, geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom)
            let size = CGSize(width: geo.size.width, height: height)
            ZStack {
                if let current {
                    PetHomeAtmosphere(store: store, pet: current.pet, key: current.key, size: size)
                        .id(current.id).ignoresSafeArea().accessibilityHidden(true)
                }
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        VStack(spacing: 0) {
                            hero(frames, current: current, insets: geo.safeAreaInsets)
                                .frame(width: size.width, height: height)
                                .id("home-artwork")
                                .background {
                                    GeometryReader { g in
                                        Color.clear.preference(key: PetHomeHeroVisible.self,
                                            value: g.frame(in: .named("pet-home-scroll")).maxY > height * 0.48)
                                    }
                                }
                            shelf(size: size, top: geo.safeAreaInsets.top, bottom: geo.safeAreaInsets.bottom) {
                                withAnimation(reducedMotion ? nil : .easeInOut(duration: 0.35)) {
                                    proxy.scrollTo("home-artwork", anchor: .top)
                                }
                            }
                            .id("home-shelf")
                        }
                    }
                    .coordinateSpace(name: "pet-home-scroll")
                    .scrollIndicators(.hidden)
                    .scrollTargetBehavior(PetHomeVerticalSnap(heroHeight: height))
                    .onPreferenceChange(PetHomeHeroVisible.self) { visible in
                        heroVisible = visible
                        shelfOpen = !visible
                    }
                    .onAppear {
                        if shelfOpen {
                            proxy.scrollTo("home-shelf", anchor: .top)
                            heroVisible = false
                        }
                    }
                    .accessibilityAction(named: Text("我的空间")) {
                        withAnimation(reducedMotion ? nil : .easeInOut(duration: 0.35)) {
                            proxy.scrollTo("home-shelf", anchor: .top)
                        }
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(drawer == nil)
                    .accessibilityHidden(drawer != nil)
                }
                if let drawer {
                    drawerView(drawer, height: geo.size.height)
                }
            }
        }
        .onAppear { normalizeSelection() }
        .onChange(of: frames.map(\.id)) { _, _ in normalizeSelection() }
        .sheet(isPresented: $pickingBook) {
            VStack(spacing: 18) {
                HStack {
                    Text("首页手账").font(.title3.weight(.medium))
                    Spacer()
                    Button { pickingBook = false } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44).modifier(PetGlass())
                    }.accessibilityLabel("关闭")
                }
                ScrollView {
                    VStack(spacing: 12) {
                        bookRow(.diary, id: "diary")
                        ForEach(store.books) { book in bookRow(.custom(book.id), id: book.id.uuidString) }
                    }
                }.scrollIndicators(.hidden)
            }.padding(24)
                .presentationDetents([.medium,.large])
                .presentationBackground(.regularMaterial)
        }
    }

    private func hero(_ frames: [Frame], current: Frame?, insets: EdgeInsets) -> some View {
        let dark = current?.pet.map { ![PetLifeTemplate.trouble, .darling, .chaos, .smallLove].contains($0) } ?? false
        return ZStack {
            fullScreenRail(frames)
            if controls {
                VStack {
                    HStack {
                        Spacer()
                        Menu {
                            if let key = current?.key {
                                Button { edit(key) } label: { Label("编辑当前页", systemImage: "pencil") }
                                Button { pinWork(key) } label: { Label("设为首页", systemImage: "house") }
                            } else if let pet = current?.pet {
                                Button { create(pet) } label: { Label("做同款", systemImage: "wand.and.stars") }
                            }
                            Button { pickingBook = true } label: { Label("选择首页手账", systemImage: "book") }
                            Button(action: newNotebook) { Label("新建手账", systemImage: "plus") }
                            if !pinned.isEmpty {
                                Button { pinned = ""; pinnedPage = ""; selection = "pet-adventure" } label: { Label("恢复系统作品", systemImage: "sparkles") }
                            }
                            Button(action: settings) { Label("设置", systemImage: "gearshape") }
                            Button(action: legacyHome) { Label("原首页", systemImage: "rectangle.grid.2x2") }
                        } label: {
                            Image(systemName: "ellipsis").font(.system(size: 19, weight: .medium))
                                .frame(width: 44, height: 44)
                                .foregroundStyle(dark ? Color.white : Color.black.opacity(0.8))
                                .modifier(PetGlass())
                        }.accessibilityLabel("首页选项")
                    }
                    Spacer()
                    if frames.count > 1 {
                        let index = frames.firstIndex(where: { $0.id == selection }) ?? 0
                        HStack(spacing: 6) {
                            ForEach(Array(frames.indices.filter { abs($0-index) <= 3 }), id: \.self) { n in
                                Capsule().fill((dark ? Color.white : Color.black).opacity(n == index ? 0.85 : 0.20))
                                    .frame(width: n == index ? 15 : 4, height: 4)
                            }
                        }.accessibilityLabel("第 \(index+1) 页，共 \(frames.count) 页")
                    }
                    HStack(spacing: 10) {
                        control("calendar", title: "日历", dark: dark) { selectCalendar(); open(.calendar) }
                        control("plus", title: "创作", dark: dark, primary: true) { selectCalendar(); create(nil) }
                        control("square.on.square", title: "素材", dark: dark) { selectStickers(); open(.stickers) }
                    }.padding(.top, 7)
                }
                .padding(.horizontal, 24)
                .padding(.top, insets.top + 6).padding(.bottom, insets.bottom + 10)
                .transition(.opacity.combined(with: .offset(y: reducedMotion ? 0 : 8)))
            }
        }
        .clipped()
    }

    private var notebookRefs: [NotebookRef] { [.diary] + store.books.map { .custom($0.id) } }
    private var recentWorks: [String] {
        // The shelf is a view of existing pages, not a parallel work database.
        Array(notebookRefs.flatMap { ref in
            store.pageKeys(ref).filter { store.canOpen($0) && store.hasVisibleContent($0) }.prefix(6)
        }.prefix(12))
    }

    private func shelf(size: CGSize, top: CGFloat, bottom: CGFloat, back: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 30) {
            HStack {
                Text("我的空间").font(.system(size: 31, weight: .medium)).tracking(-0.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: back) {
                    Image(systemName: "chevron.up").font(.system(size: 17, weight: .medium))
                        .frame(width: 44, height: 44).modifier(PetGlass())
                }.accessibilityLabel("返回首页作品")
            }
            HStack {
                Text("手账").font(.title3.weight(.medium))
                Spacer()
                Button(action: newNotebook) {
                    Image(systemName: "plus").font(.system(size: 19, weight: .medium))
                        .frame(width: 44, height: 44).modifier(PetGlass())
                }.accessibilityLabel("新建手账")
            }.padding(.bottom, -15)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible(), spacing: 24)], spacing: 28) {
                ForEach(notebookRefs, id: \.id) { ref in
                    notebookCard(ref)
                }
            }
            if !recentWorks.isEmpty {
                Text("作品").font(.title3.weight(.medium))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible(), spacing: 24)], spacing: 28) {
                    ForEach(recentWorks, id: \.self) { key in workCard(key) }
                }
            }
            Spacer(minLength: 10)
        }
        .padding(.horizontal, 25)
        .padding(.top, top + 18)
        .padding(.bottom, bottom + 32)
        .frame(minHeight: size.height, alignment: .topLeading)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private func notebookCard(_ ref: NotebookRef) -> some View {
        let count = store.pageKeys(ref).count
        return Button { openNotebook(ref) } label: {
            VStack(alignment: .leading, spacing: 9) {
                if let cover = explicitCover(ref) {
                    cover.frame(height: 92).frame(maxWidth: .infinity).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                Spacer(minLength: 4)
                Text(store.bookName(ref)).font(.system(.title2, design: .default).weight(.medium))
                    .lineLimit(2).minimumScaleFactor(0.75)
                Text("\(count) 页").font(.caption).foregroundStyle(.white.opacity(0.67))
            }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 184)
            .modifier(PetHomeGlassSurface(radius: 30, dark: true))
        }.buttonStyle(.plain)
            .contextMenu {
                Button { pinNotebook(ref) } label: { Label("设为首页", systemImage: "house") }
                    .disabled(store.pageKeys(ref).filter { store.canOpen($0) }.isEmpty)
                Button { changeCover(ref) } label: { Label("更换封面", systemImage: "photo") }
            }
            .accessibilityIdentifier("pet-home-book-"+ref.id)
    }

    private func workCard(_ key: String) -> some View {
        Button { edit(key) } label: {
            VStack(alignment: .leading, spacing: 8) {
                JournalCoverPreview(day: key, page: store.displayPage(key), theme: store.notebook.theme, store: store,
                    fullPage: false, playBackground: false, playForeground: false)
                    .frame(height: 118).frame(maxWidth: .infinity).clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 17))
                Text(store.pageLabel(key)).font(.subheadline.weight(.medium)).lineLimit(2)
            }.padding(11).frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 184)
                .modifier(PetHomeGlassSurface(radius: 30, dark: true))
        }.buttonStyle(.plain).contextMenu {
            Button { pinWork(key) } label: { Label("设为首页", systemImage: "house") }
        }
    }

    private func pinNotebook(_ ref: NotebookRef) {
        let keys = store.pageKeys(ref).filter { store.canOpen($0) }
        guard let first = keys.first else { return }
        pinned = ref.id; pinnedPage = ""; selection = "page-" + first
    }
    private func pinWork(_ key: String) {
        guard store.canOpen(key) else { return }
        pinned = store.bookRef(key).id; pinnedPage = key; selection = "page-" + key
    }

    private func drawerView(_ drawer: Drawer, height: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.12).ignoresSafeArea()
                .onTapGesture { closeDrawer() }.accessibilityHidden(true)
            VStack(spacing: 8) {
                Capsule().fill(Color.secondary.opacity(0.4)).frame(width: 32,height: 4).padding(.top, 10)
                HStack {
                    Text(drawer == .calendar ? "日历" : "素材").font(.title3.weight(.medium))
                    Spacer()
                    Button { closeDrawer() } label: {
                        Image(systemName: "xmark").font(.system(size: 15,weight: .medium))
                            .frame(width: 44,height: 44).modifier(PetGlass())
                    }.accessibilityLabel("关闭")
                }.padding(.horizontal, 20)
                Group {
                    if drawer == .calendar { calendar() } else { stickers() }
                }.frame(maxWidth: .infinity,maxHeight: .infinity)
            }
            .frame(height: max(220,height * 0.82))
            .modifier(PetHomeGlassSurface(radius: 34, dark: false))
            .clipShape(RoundedRectangle(cornerRadius: 34))
            .environment(\.colorScheme,.light)
            .padding(.horizontal, 9)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .zIndex(2)
    }

    /// Same native rail, windowed artwork, snap behavior and retreat projection
    /// as PersonalRoot.bookPages. The only difference is explicit homepage tap intent.
    private func fullScreenRail(_ frames: [Frame]) -> some View {
        GeometryReader { geometry in
            let keys = frames.map(\.id)
            let byID = Dictionary(uniqueKeysWithValues: frames.map { ($0.id, $0) })
            let stride = NotebookBrowseGeometry.stride(geometry.size.width,
                reduced: reducedMotion, presentation: .fullScreen)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(keys, id: \.self) { id in
                        Color.clear.frame(width: stride, height: max(1, geometry.size.height))
                            .accessibilityHidden(true).id(id)
                    }
                }
                .scrollTargetLayout()
                .overlay(alignment: .topLeading) {
                    NotebookPagerArtwork(motion: pagerMotion, keys: keys, viewport: geometry.size,
                        reduced: reducedMotion, presentation: .fullScreen,
                        playbackEnabled: !reducedMotion && scenePhase == .active && heroVisible && !externalPresentation && drawer == nil && !pickingBook,
                        arrivalKey: selection, revision: store.contentRevision, shelfMotion: pagerShelfMotion,
                        shelfFlightActive: false, prepare: { id in
                            let frame = byID[id]
                            let page: PersonalPage
                            let title: String
                            if let key = frame?.key {
                                page = store.displayPage(key)
                                title = store.pageLabel(key)
                            } else {
                                page = PersonalPage()
                                title = frame?.pet?.title ?? ""
                            }
                            let count = page.items.filter {
                                JournalPlaybackBudget.playsInReader($0) || JournalPlaybackBudget.playsAuthoredEffect($0)
                            }.count + (page.paperBackground?.movie != nil ? 1 : 0)
                            // Presets are authored screen-sized, saved diary paper remains unchanged.
                            return NotebookPagerPagePlan(page: page, size: geometry.size, motionCount: count,
                                accessibilityTitle: title)
                        }) { id, index, plan in
                            if let frame = byID[id] {
                                artwork(frame, page: plan.page, active: id == selection)
                                    .frame(width: geometry.size.width, height: geometry.size.height)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        guard !pagerMotion.isScrolling,
                                            abs(pagerMotion.sample.position - CGFloat(index)) < 0.12 else { return }
                                        withAnimation(reducedMotion ? nil : .easeInOut(duration: 0.22)) {
                                            controls.toggle()
                                        }
                                    }
                                    .accessibilityLabel(plan.accessibilityTitle)
                                    .accessibilityAction(named: Text(controls ? "Hide controls" : "Show controls")) {
                                        controls.toggle()
                                    }
                            }
                        }
                }
                .background {
                    CaptureScrollProbe(tracksLayout: true) { scroll in
                        pagerMotion.connect(scroll, stride: stride, reduced: reducedMotion)
                    }
                }
            }
            .modifier(NotebookBrowseSnap(presentation: .fullScreen))
            .scrollPosition(id: Binding<String?>(get: { selection }, set: {
                if let value = $0, keys.contains(value) { selection = value }
            }), anchor: .center)
            .scrollIndicators(.hidden)
            .background(Color(red: 0.10, green: 0.14, blue: 0.15))
            .onAppear {
                pagerMotion.primeInitialPage(index: keys.firstIndex(of: selection) ?? 0)
            }
            .onChange(of: keys) { _, next in
                normalizeSelection()
                pagerMotion.primeInitialPage(index: next.firstIndex(of: selection) ?? 0)
            }
            .onDisappear { pagerMotion.stop() }
        }
    }

    private func bookRow(_ ref: NotebookRef, id: String) -> some View {
        let keys = store.pageKeys(ref).filter { store.canOpen($0) }
        return Button {
            pinned = id
            pinnedPage = ""
            selection = keys.first.map { "page-" + $0 } ?? "pet-adventure"
            pickingBook = false
        } label: {
            HStack {
                Text(store.bookName(ref))
                Spacer()
                if pinned == id { Image(systemName: "checkmark") }
                Text("\(keys.count)").foregroundStyle(.secondary)
            }
        }.buttonStyle(.plain)
            .padding(14).modifier(PetHomeGlassSurface(radius: 20, dark: false))
            .disabled(keys.isEmpty)
    }

    private func normalizeSelection() {
        if !pages.contains(where: { $0.id == selection }) { selection = pages.first?.id ?? "pet-adventure" }
    }
    private func open(_ target: Drawer) {
        withAnimation(reducedMotion ? nil : .spring(response: 0.36,dampingFraction: 0.88)) { drawer = target }
    }
    private func closeDrawer() {
        withAnimation(reducedMotion ? nil : .spring(response: 0.32,dampingFraction: 0.90)) { drawer = nil }
        selectCalendar()
    }
    private func control(_ symbol: String, title: String, dark: Bool, primary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: primary ? 25 : 19, weight: .medium))
                .frame(width: primary ? 56 : 46,height: primary ? 56 : 46)
                .foregroundStyle(dark ? Color.white : Color.black.opacity(0.82))
                .modifier(PetGlass())
        }.buttonStyle(.plain).accessibilityLabel(title)
    }

    private func artwork(_ frame: Frame, page: PersonalPage, active: Bool) -> some View {
        GeometryReader { viewport in
            let bounds = viewport.size
            if let pet = frame.pet {
                PetHomeMotionArtwork(pet: pet, size: bounds)
            } else if let key = frame.key, store.canOpen(key) {
                ZStack {
                    NotebookImmersiveBackdrop(page: page, theme: store.notebook.theme, store: store, viewport: bounds)
                    JournalCoverPreview(day: key, page: page, theme: store.notebook.theme, store: store,
                        fullPage: true, playBackground: active && heroVisible && !externalPresentation && drawer == nil && !pickingBook && !reducedMotion, playForeground: active && heroVisible && !externalPresentation && drawer == nil && !pickingBook && !reducedMotion)
                }.frame(width: bounds.width, height: bounds.height).clipped()
            } else { Color(white: 0.92) }
        }
    }

}

private struct PetGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduced
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), !reduced {
            content.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            content.background {
                Capsule().fill(.ultraThinMaterial)
                    .overlay { Capsule().strokeBorder(.white.opacity(0.48),lineWidth: 0.8) }
                    .shadow(color: .black.opacity(0.12),radius: 8,y: 3)
            }
        }
    }
}


/// Snap only the artwork-to-shelf seam. Scrolling through the shelf itself
/// keeps the stock ScrollView deceleration and bounce behavior.
private struct PetHomeVerticalSnap: ScrollTargetBehavior {
    let heroHeight: CGFloat
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let y = target.rect.minY
        guard heroHeight > 0, y > 0, y < heroHeight else { return }
        target.rect.origin.y = y > heroHeight * 0.40 ? heroHeight : 0
    }
}

private struct PetHomeHeroVisible: PreferenceKey {
    static let defaultValue = true
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = nextValue() }
}

/// One fixed, non-interactive atmosphere; never recreate an image per scroll frame.
@MainActor
private struct PetHomeAtmosphere: View {
    @ObservedObject var store: PersonalStore
    let pet: PetLifeTemplate?
    let key: String?
    let size: CGSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var smallImage: UIImage?
    var body: some View {
        ZStack {
            Color(red: 0.22, green: 0.30, blue: 0.32)
            if !reduceTransparency {
                if let pet {
                    pet.paperColor.color
                    if let smallImage {
                        Image(uiImage: smallImage).resizable().scaledToFill()
                            .frame(width: size.width + 100, height: size.height + 100)
                            .blur(radius: 38).clipped()
                    }
                } else if let key, store.canOpen(key) {
                    NotebookImmersiveBackdrop(page: store.displayPage(key), theme: store.notebook.theme, store: store, viewport: size)
                    JournalCoverPreview(day: key, page: store.displayPage(key), theme: store.notebook.theme, store: store,
                        fullPage: true, playBackground: false, playForeground: false)
                        .frame(width: 180, height: 180 * size.height / max(1, size.width))
                        .scaleEffect(size.width / 180 + 0.30)
                        .blur(radius: 36)
                }
                LinearGradient(colors: [.black.opacity(0.11), .black.opacity(0.48)], startPoint: .top, endPoint: .bottom)
            }
        }.frame(width: size.width, height: size.height).clipped()
            .allowsHitTesting(false)
            .task(id: pet?.rawValue) {
                guard let pet, !reduceTransparency,
                      let image = UIImage(named: "moments-pet-home-" + pet.rawValue) ?? UIImage(named: pet.posterName) else { return }
                let scale = min(1, 240 / max(1, image.size.width))
                let thumbnailSize = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
                let format = UIGraphicsImageRendererFormat(); format.scale = 1
                smallImage = UIGraphicsImageRenderer(size: thumbnailSize, format: format).image { _ in
                    image.draw(in: CGRect(origin: .zero, size: thumbnailSize))
                }
            }
    }
}

/// Material shared by the shelf, calendar and lightweight presentation chrome.
/// The artwork remains clear; only the control surfaces have optical depth.
struct PetHomeGlassSurface: ViewModifier {
    let radius: CGFloat
    let dark: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduced
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.background {
            if reduced {
                shape.fill(dark ? Color(red: 0.20, green: 0.26, blue: 0.29) : Color(uiColor: .systemBackground))
            } else {
                shape.fill(dark ? Material.ultraThin : Material.thin)
                    .overlay { shape.fill(dark ? Color.black.opacity(0.08) : Color.white.opacity(0.08)) }
                    .overlay {
                        shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.51), .white.opacity(0.10), .white.opacity(0.22)],
                            startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
                    }
                    .shadow(color: .black.opacity(0.09), radius: 13, x: 0, y: 7)
            }
        }
    }
}
