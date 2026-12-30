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
    let remake: (String) -> Void
    let finishDrawer: () -> Void
    let newNotebook: () -> Void
    let openNotebook: (NotebookRef) -> Void
    let explicitCover: (NotebookRef) -> AnyView?
    let changeCover: (NotebookRef) -> Void
    @Binding var selection: String
    @Binding var shelfOpen: Bool
    let shelfMemory: PetHomeShelfMemory
    let externalPresentation: Bool
    let settings: () -> Void
    let legacyHome: () -> Void
    @AppStorage("moments.home.demo.notebook") private var pinned = ""
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage("moments.home.demo.page") private var pinnedPage = ""
    @State private var heroVisible = true
    @State private var pagerMotion = NotebookPagerMotion()
    @State private var pagerShelfMotion = NotebookReaderMotion()
    @Environment(\.scenePhase) private var scenePhase
    @State private var controls = true
    @State private var drawer: Drawer?
    @State private var pickingBook = false
    @State private var railSelection = ""
    @State private var drawerExpanded = false
    @GestureState(resetTransaction: Transaction(animation: .spring(response: 0.32, dampingFraction: 0.9))) private var drawerDrag: CGFloat = 0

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
                    homeRail(frames, current: current, size: size, insets: geo.safeAreaInsets, proxy: proxy)
                    .coordinateSpace(name: "pet-home-scroll")
                    .scrollIndicators(.hidden)
                    .scrollTargetBehavior(PetHomeVerticalSnap(heroHeight: height))
                    .onPreferenceChange(PetHomeHeroOffset.self) { offset in
                        let visible = offset > -height * 0.48
                        if heroVisible != visible { heroVisible = visible }
                        if shelfOpen != !visible && !shelfMemory.restoring { shelfOpen = !visible }
                    }
                    .overlayPreferenceValue(PetHomeHeroOffset.self) { offset in
                        if controls || offset < -height * 0.18 {
                            let y = max(geo.safeAreaInsets.top + 32,
                                        height - geo.safeAreaInsets.bottom - 38 + min(0, offset))
                            let dark = offset < -height * 0.55 || heroUsesLightInk(current)
                            dock(dark: dark)
                                .position(x: size.width / 2, y: y)
                        }
                    }
                    .onAppear {
                        heroVisible = !shelfOpen
                        if shelfOpen && !shelfMemory.restoring { shelfMemory.requestRestore() }
                    }
                    .accessibilityAction(named: Text("我的空间")) {
                        withAnimation(reducedMotion ? nil : .spring(response: 0.48, dampingFraction: 0.91)) {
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
        .onDisappear {
            if shelfOpen { shelfMemory.remember(); shelfMemory.requestRestore() }
            if drawer != nil { finishDrawer() }
        }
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

    private func homeRail(_ frames: [Frame], current: Frame?, size: CGSize,
                          insets: EdgeInsets, proxy: ScrollViewProxy) -> some View {
        let height = size.height
        let reduce = reducedMotion
        return ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                hero(frames, current: current, insets: insets)
                    .frame(width: size.width, height: height)
                    .visualEffect { content, geometry in
                        let travel = max(0, -geometry.frame(in: .named("pet-home-scroll")).minY)
                        let progress = min(1, travel / max(1, height))
                        return content
                            .offset(y: reduce ? 0 : travel * 0.58)
                            .scaleEffect(reduce ? 1 : 1 - progress * 0.12)
                            .opacity(Double(1 - min(1, progress * 1.55)))
                    }
                    .id("home-artwork")
                    .background {
                        GeometryReader { g in
                            Color.clear.preference(key: PetHomeHeroOffset.self,
                                value: g.frame(in: .named("pet-home-scroll")).minY)
                        }
                    }
                shelf(size: size, top: insets.top, bottom: insets.bottom) {
                    withAnimation(reducedMotion ? nil : .spring(response: 0.48, dampingFraction: 0.91)) {
                        proxy.scrollTo("home-artwork", anchor: .top)
                    }
                }
                .id("home-shelf")
            }
            .background {
                CaptureScrollProbe(tracksLayout: true) { scroll in
                    shelfMemory.connect(scroll, heroHeight: height, restoreShelf: shelfOpen)
                }
            }
        }
    }

    private func heroUsesLightInk(_ current: Frame?) -> Bool {
        current?.pet.map { ![PetLifeTemplate.trouble, .darling, .chaos, .smallLove].contains($0) } ?? false
    }

    private func dock(dark: Bool) -> some View {
        HStack(spacing: 10) {
            control("calendar", title: "日历", dark: dark) { selectCalendar(); open(.calendar) }
            control("plus", title: "创作", dark: dark, primary: true) { create(nil) }
            control("square.on.square", title: "素材", dark: dark) { selectStickers(); open(.stickers) }
        }
    }

    private func hero(_ frames: [Frame], current: Frame?, insets: EdgeInsets) -> some View {
        let dark = heroUsesLightInk(current)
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
                    Color.clear.frame(height: 63).accessibilityHidden(true)
                }
                .padding(.horizontal, 24)
                .padding(.top, insets.top + 6).padding(.bottom, insets.bottom + 10)
                .transition(.opacity.combined(with: .offset(y: reducedMotion ? 0 : 8)))
            }
        }
        .clipped()
    }

    private var notebookRefs: [NotebookRef] { [.diary] + store.books.map { .custom($0.id) } }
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
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 26), GridItem(.flexible(), spacing: 26)], spacing: 32) {
                ForEach(notebookRefs, id: \.id) { ref in
                    notebookCard(ref)
                }
            }
            Spacer(minLength: 10)
        }
        .padding(.horizontal, 25)
        .padding(.top, top + 78)
        .padding(.bottom, bottom + 32)
        .frame(minHeight: size.height, alignment: .topLeading)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private func notebookCard(_ ref: NotebookRef) -> some View {
        let keys = store.pageKeys(ref)
        let representative = (ref == pinnedRef ? keys.first(where: { $0 == pinnedPage && store.hasVisibleContent($0) }) : nil)
            ?? keys.reversed().first(where: { store.canOpen($0) && store.hasVisibleContent($0) })
        let cover = explicitCover(ref)
        return Button {
            shelfMemory.remember()
            openNotebook(ref)
        } label: {
            ZStack(alignment: .bottomLeading) {
                GeometryReader { geo in
                    if let cover {
                        cover.frame(width: geo.size.width, height: geo.size.height)
                            .scaleEffect(1.14).blur(radius: 10)
                    } else if let key = representative {
                        JournalCoverPreview(day: key, page: store.displayPage(key), theme: store.notebook.theme, store: store,
                            fullPage: true, playBackground: false, playForeground: false, miniature: true)
                            .frame(width: geo.size.width, height: geo.size.height * 1.32)
                            .scaleEffect(1.16).blur(radius: 8)
                    }
                }.clipped().accessibilityHidden(true)
                if !reduceTransparency { Rectangle().fill(.ultraThinMaterial).opacity(0.24) }
                LinearGradient(colors: [.white.opacity(0.08), .black.opacity(0.04), .black.opacity(0.42)],
                    startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.bookName(ref)).font(.system(size: 26, weight: .regular))
                        .tracking(-0.5).lineLimit(2).minimumScaleFactor(0.70)
                    Text("\(keys.count) 页").font(.system(size: 14, weight: .regular, design: .monospaced))
                        .tracking(1.2).foregroundStyle(.white.opacity(0.82))
                }.padding(18)
            }
            .frame(maxWidth: .infinity).frame(height: 190)
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .modifier(PetHomeGlassSurface(radius: 30, dark: true))
        }.buttonStyle(.plain)
            .contextMenu {
                Button { pinNotebook(ref) } label: { Label("设为首页", systemImage: "house") }
                    .disabled(keys.filter { store.canOpen($0) }.isEmpty)
                Button { changeCover(ref) } label: { Label("更换封面", systemImage: "photo") }
            }
            .accessibilityIdentifier("pet-home-book-"+ref.id)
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
                Capsule().fill(Color.secondary.opacity(0.4)).frame(width: 32,height: 4)
                    .frame(maxWidth: .infinity).frame(height: 28)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 3)
                        .updating($drawerDrag) { value, state, _ in state = value.translation.height }
                        .onEnded { value in
                            let delta = value.predictedEndTranslation.height
                            if delta > 75 {
                                if drawerExpanded { withAnimation(reducedMotion ? nil : .spring(response: 0.38, dampingFraction: 0.9)) { drawerExpanded = false } }
                                else { closeDrawer() }
                            } else if delta < -55 {
                                withAnimation(reducedMotion ? nil : .spring(response: 0.38, dampingFraction: 0.9)) { drawerExpanded = true }
                            }
                        })
                    .accessibilityLabel("调整抽屉高度")
                    .accessibilityAction(named: Text("展开")) { drawerExpanded = true }
                    .accessibilityAction(named: Text("收起")) { if drawerExpanded { drawerExpanded = false } else { closeDrawer() } }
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
            .frame(height: max(220, height * (drawerExpanded ? 0.96 : 0.77)))
            .offset(y: drawerDrag >= 0 ? drawerDrag * 0.82 : max(-18, drawerDrag * 0.20))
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
            let logicalKeys = frames.map(\.id)
            let keys = logicalKeys.count > 1 ? ["loop-before"] + logicalKeys + ["loop-after"] : logicalKeys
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
                        arrivalKey: railSelection.isEmpty ? selection : railSelection, revision: store.contentRevision, shelfMotion: pagerShelfMotion,
                        shelfFlightActive: false, prepare: { id in
                            let frame = byID[logicalID(id, keys: logicalKeys)]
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
                            if let frame = byID[logicalID(id, keys: logicalKeys)] {
                                artwork(frame, page: plan.page, active: id == (railSelection.isEmpty ? selection : railSelection))
                                    .frame(width: geometry.size.width, height: geometry.size.height)
                                    .contentShape(Rectangle())
                                    #if targetEnvironment(simulator)
                                    // Exercise both real startup surfaces. Only the original active
                                    // calendar day cell may emit the Release readiness marker.
                                    .onAppear {
                                        guard ProcessInfo.processInfo.environment["MOMENTS_RELEASE_SMOKE"] == "1",
                                              id == selection, drawer == nil,
                                              geometry.size.width > 0, geometry.size.height > 0 else { return }
                                        selectCalendar()
                                        open(.calendar)
                                    }
                                    #endif
                                    .onTapGesture {
                                        guard !pagerMotion.isScrolling,
                                            abs(pagerMotion.sample.position - CGFloat(index)) < 0.12 else { return }
                                        withAnimation(reducedMotion ? nil : .easeInOut(duration: 0.22)) {
                                            controls.toggle()
                                        }
                                    }
                                    .contextMenu {
                                        if let key = frame.key {
                                            Button { edit(key) } label: { Label("编辑", systemImage: "pencil") }
                                            Button { remake(key) } label: { Label("做同款", systemImage: "wand.and.stars") }
                                            Button { openNotebook(store.bookRef(key)) } label: { Label("前往手账", systemImage: "book") }
                                            Button { pinWork(key) } label: { Label("设为首页", systemImage: "house") }
                                        } else if let pet = frame.pet {
                                            Button { create(pet) } label: { Label("编辑", systemImage: "pencil") }
                                            Button { create(pet) } label: { Label("做同款", systemImage: "wand.and.stars") }
                                        }
                                    } preview: {
                                        staticPreview(frame, page: plan.page)
                                            .frame(width: 216, height: 384)
                                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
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
            .scrollPosition(id: Binding<String?>(get: {
                railSelection.isEmpty ? selection : railSelection
            }, set: { value in
                guard let value, keys.contains(value) else { return }
                railSelection = value
                let logical = logicalID(value, keys: logicalKeys)
                if selection != logical { selection = logical }
            }), anchor: .center)
            .scrollIndicators(.hidden)
            .background(Color(red: 0.10, green: 0.14, blue: 0.15))
            .onAppear {
                let initial = logicalKeys.contains(selection) ? selection : (logicalKeys.first ?? "")
                railSelection = initial
                pagerMotion.primeInitialPage(index: keys.firstIndex(of: initial) ?? 0)
            }
            .onChange(of: keys) { _, next in
                normalizeSelection()
                railSelection = selection
                pagerMotion.primeInitialPage(index: next.firstIndex(of: selection) ?? 0)
            }
            .onChange(of: selection) { _, value in
                if logicalID(railSelection, keys: logicalKeys) != value {
                    railSelection = value
                    pagerMotion.primeInitialPage(index: keys.firstIndex(of: value) ?? 0)
                }
            }
            .task(id: railSelection) {
                let edge = railSelection
                guard edge == "loop-before" || edge == "loop-after" else { return }
                // Wait for the native rail and local spring to finish before
                // recentering the identical page; no animated reverse sweep.
                do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
                while pagerMotion.isScrolling || abs(pagerMotion.sample.displacement) > 0.001 {
                    do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                }
                guard !Task.isCancelled, railSelection == edge,
                      let index = keys.firstIndex(of: logicalID(edge, keys: logicalKeys)) else { return }
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    railSelection = keys[index]
                    pagerMotion.recenterLoopPage(index: index)
                }
            }
            .onDisappear { pagerMotion.stop() }
        }
    }

    private func logicalID(_ id: String, keys: [String]) -> String {
        if id == "loop-before" { return keys.last ?? id }
        if id == "loop-after" { return keys.first ?? id }
        return id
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
        drawerExpanded = false
        withAnimation(reducedMotion ? nil : .spring(response: 0.36,dampingFraction: 0.88)) { drawer = target }
    }
    private func closeDrawer() {
        withAnimation(reducedMotion ? nil : .spring(response: 0.32,dampingFraction: 0.90)) { drawer = nil }
        finishDrawer()
    }
    private func control(_ symbol: String, title: String, dark: Bool, primary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: primary ? 25 : 19, weight: .medium))
                .frame(width: primary ? 56 : 46,height: primary ? 56 : 46)
                .foregroundStyle(dark ? Color.white : Color.black.opacity(0.82))
                .modifier(PetGlass())
        }.buttonStyle(.plain).accessibilityLabel(title)
    }

    @ViewBuilder private func staticPreview(_ frame: Frame, page: PersonalPage) -> some View {
        if let pet = frame.pet {
            if let image = UIImage(named: "moments-pet-home-" + pet.rawValue) ?? UIImage(named: pet.posterName) {
                Image(uiImage: image).resizable().scaledToFill().clipped()
            } else { pet.paperColor.color }
        } else if let key = frame.key {
            JournalCoverPreview(day: key, page: page, theme: store.notebook.theme, store: store,
                fullPage: true, playBackground: false, playForeground: false, miniature: true)
                .environment(\.notebookPagePlayback, nil)
                .environment(\.notebookPagerLayerContext, nil)
        }
    }

    private func artwork(_ frame: Frame, page: PersonalPage, active: Bool) -> some View {
        GeometryReader { viewport in
            let bounds = viewport.size
            if let pet = frame.pet {
                if heroVisible && !externalPresentation && drawer == nil && !pickingBook {
                    PetHomeMotionArtwork(pet: pet, size: bounds)
                } else {
                    staticPreview(frame, page: page).frame(width: bounds.width, height: bounds.height).clipped()
                }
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
        guard heroHeight > 0 else { return }
        let start = context.originalTarget.rect.minY
        let proposed = target.rect.minY
        let threshold = min(90, heroHeight * 0.12)
        if start < heroHeight * 0.45 {
            target.rect.origin.y = proposed > threshold ? heroHeight : 0
        } else if proposed < heroHeight {
            target.rect.origin.y = proposed < heroHeight - threshold ? 0 : heroHeight
        }
    }
}

private struct PetHomeHeroOffset: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = min(value, nextValue()) }
}

/// A single native scroll offset, remembered before navigation. No content
/// snapshots, synthetic scroll gestures, or persisted UI state.
@MainActor
final class PetHomeShelfMemory {
    private weak var scroll: UIScrollView?
    private var relativeOffset: CGFloat = 0
    private var heroHeight: CGFloat = 0
    private(set) var restoring = false
    func remember() {
        guard let scroll else { return }
        let y = scroll.contentOffset.y + scroll.adjustedContentInset.top
        guard y >= heroHeight * 0.48 else { return }
        relativeOffset = max(0, y - heroHeight)
    }
    func requestRestore() { restoring = true }
    func connect(_ view: UIScrollView, heroHeight: CGFloat, restoreShelf: Bool) {
        self.heroHeight = heroHeight
        scroll = view
        guard restoring, restoreShelf, view.contentSize.height >= heroHeight + view.bounds.height - 4 else { return }
        let limit = max(-view.adjustedContentInset.top, view.contentSize.height - view.bounds.height + view.adjustedContentInset.bottom)
        view.setContentOffset(CGPoint(x: view.contentOffset.x, y: min(limit, heroHeight + relativeOffset - view.adjustedContentInset.top)), animated: false)
        restoring = false
    }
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
    private static let thumbnails = NSCache<NSString, UIImage>()
    var body: some View {
        ZStack {
            Color(red: 0.22, green: 0.30, blue: 0.32)
            if !reduceTransparency {
                if let pet {
                    pet.paperColor.color
                    if let smallImage {
                        Image(uiImage: smallImage).resizable().scaledToFill()
                            .frame(width: size.width + 100, height: size.height + 100)
                            .blur(radius: 22).clipped()
                    }
                } else if let key, store.canOpen(key) {
                    NotebookImmersiveBackdrop(page: store.displayPage(key), theme: store.notebook.theme, store: store, viewport: size)
                    JournalCoverPreview(day: key, page: store.displayPage(key), theme: store.notebook.theme, store: store,
                        fullPage: true, playBackground: false, playForeground: false)
                        .frame(width: 180, height: 180 * size.height / max(1, size.width))
                        .scaleEffect(size.width / 180 + 0.30)
                        .blur(radius: 20)
                }
                LinearGradient(colors: [.black.opacity(0.13), .black.opacity(0.30)], startPoint: .top, endPoint: .bottom)
            }
        }.frame(width: size.width, height: size.height).clipped()
            .allowsHitTesting(false)
            .task(id: pet?.rawValue) {
                guard let pet, !reduceTransparency else { return }
                let cacheKey = pet.rawValue as NSString
                if let hit = Self.thumbnails.object(forKey: cacheKey) { smallImage = hit; return }
                guard let image = UIImage(named: "moments-pet-home-" + pet.rawValue) ?? UIImage(named: pet.posterName) else { return }
                let scale = min(1, 240 / max(1, image.size.width))
                let thumbnailSize = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
                let format = UIGraphicsImageRendererFormat(); format.scale = 1
                let thumbnail = UIGraphicsImageRenderer(size: thumbnailSize, format: format).image { _ in
                    image.draw(in: CGRect(origin: .zero, size: thumbnailSize))
                }
                Self.thumbnails.setObject(thumbnail, forKey: cacheKey)
                smallImage = thumbnail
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
                shape.fill(.ultraThinMaterial)
                    .overlay { shape.fill(dark ? Color.white.opacity(0.025) : Color.white.opacity(0.04)) }
                    .overlay {
                        shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.51), .white.opacity(0.10), .white.opacity(0.22)],
                            startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.1)
                    }
                    .overlay { shape.strokeBorder(.white.opacity(0.08), lineWidth: 4).blur(radius: 1.5).clipShape(shape) }
                    .shadow(color: .black.opacity(0.09), radius: 13, x: 0, y: 7)
            }
        }
    }
}

/// Ambient colors are derived from the current paper, not the global home theme.
/// Static decorative layer; the page and all editable state remain unchanged.
@MainActor
struct PetNotebookAmbient: View {
    let page: PersonalPage
    let theme: PaperTheme
    let store: PersonalStore
    let size: CGSize
    @Environment(\.accessibilityReduceTransparency) private var reduced
    var body: some View {
        ZStack {
            if reduced { Color(white: 0.19) }
            else {
                NotebookImmersiveBackdrop(page: page, theme: theme, store: store, viewport: size)
                    .scaleEffect(1.20).blur(radius: 22)
                LinearGradient(colors: [.black.opacity(0.18), .black.opacity(0.48)],
                    startPoint: .top, endPoint: .bottom)
            }
        }.frame(width: size.width, height: size.height).clipped()
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
