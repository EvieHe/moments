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
    let create: () -> Void
    let settings: () -> Void
    let legacyHome: () -> Void
    @AppStorage("moments.home.demo.notebook") private var pinned = ""
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.accessibilityReduceTransparency) private var reducedTransparency
    @State private var selection = "pet-adventure"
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
            if !saved.isEmpty { return saved }
        }
        return PetLifeTemplate.allCases.map { Frame(id: "pet-" + $0.rawValue, pet: $0) }
    }

    var body: some View {
        let frames = pages
        let current = frames.first(where: { $0.id == selection }) ?? frames.first
        let dark: Bool = {
            guard let pet = current?.pet else { return false }
            return ![PetLifeTemplate.trouble, .darling, .chaos, .smallLove].contains(pet)
        }()
        GeometryReader { geo in
            ZStack {
                TabView(selection: $selection) {
                    ForEach(frames) { frame in
                        artwork(frame, active: frame.id == selection)
                            .contentShape(Rectangle())
                            .onTapGesture { withAnimation(reducedMotion ? nil : .easeInOut(duration: 0.22)) { controls.toggle() } }
                            .accessibilityAction(named: Text(controls ? "Hide controls" : "Show controls")) {
                                controls.toggle()
                            }
                            .tag(frame.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .ignoresSafeArea()
                if controls {
                    VStack {
                        HStack {
                            Spacer()
                            Menu {
                                Button { pickingBook = true } label: { Label("选择首页手帐", systemImage: "book") }
                                if !pinned.isEmpty {
                                    Button { pinned = ""; selection = "pet-adventure" } label: { Label("恢复系统作品", systemImage: "sparkles") }
                                }
                                Button(action: settings) { Label("设置", systemImage: "gearshape") }
                                Button(action: legacyHome) { Label("原首页", systemImage: "rectangle.grid.2x2") }
                            } label: {
                                Image(systemName: "ellipsis").font(.system(size: 22, weight: .semibold))
                                    .frame(width: 48, height: 48)
                                    .foregroundStyle(dark ? Color.white : Color.black.opacity(0.8))
                                    .modifier(PetGlass())
                            }
                            .accessibilityLabel("首页选项")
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
                        HStack(spacing: 11) {
                            control("calendar", title: "日历", dark: dark) { selectCalendar(); open(.calendar) }
                            control("plus", title: "创作", dark: dark, primary: true) { selectCalendar(); create() }
                            control("square.on.square", title: "素材", dark: dark) { selectStickers(); open(.stickers) }
                        }
                        .padding(.top, 10)
                    }
                    .padding(.horizontal, 24).padding(.top, 6).padding(.bottom, 10)
                    .transition(.opacity.combined(with: .offset(y: reducedMotion ? 0 : 8)))
                }
                if let drawer {
                    Color.black.opacity(0.18).ignoresSafeArea()
                        .onTapGesture { closeDrawer() }.accessibilityHidden(true)
                    VStack(spacing: 0) {
                        Spacer(minLength: 48)
                        VStack(spacing: 8) {
                            Capsule().fill(Color.secondary.opacity(0.4)).frame(width: 32,height: 4).padding(.top, 10)
                            HStack {
                                Text(drawer == .calendar ? "日历" : "素材").font(.headline)
                                Spacer()
                                Button { closeDrawer() } label: {
                                    Image(systemName: "xmark").font(.system(size: 15,weight: .semibold)).frame(width: 44,height: 44)
                                }.accessibilityLabel("关闭")
                            }.padding(.horizontal, 20)
                            Group {
                                if drawer == .calendar { calendar() } else { stickers() }
                            }.frame(maxWidth: .infinity,maxHeight: .infinity)
                        }
                        .frame(height: max(220,geo.size.height * 0.82))
                        .background(.regularMaterial,in: RoundedRectangle(cornerRadius: 32))
                        .clipShape(RoundedRectangle(cornerRadius: 32))
                        .environment(\.colorScheme,.light)
                        .padding(.horizontal, 8)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(2)
                }
            }
        }
        .onAppear { normalizeSelection() }
        .onChange(of: frames.map(\.id)) { _, _ in normalizeSelection() }
        .sheet(isPresented: $pickingBook) {
            NavigationStack {
                List {
                    bookRow(.diary, id: "diary")
                    ForEach(store.books) { book in bookRow(.custom(book.id), id: book.id.uuidString) }
                }
                .navigationTitle("首页手帐")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { pickingBook = false } } }
            }
            .presentationDetents([.medium,.large])
        }
    }

    private func bookRow(_ ref: NotebookRef, id: String) -> some View {
        let keys = store.pageKeys(ref).filter { store.canOpen($0) }
        return Button {
            pinned = id
            selection = keys.first.map { "page-" + $0 } ?? "pet-adventure"
            pickingBook = false
        } label: {
            HStack {
                Text(store.bookName(ref))
                Spacer()
                if pinned == id { Image(systemName: "checkmark") }
                Text("\(keys.count)").foregroundStyle(.secondary)
            }
        }.disabled(keys.isEmpty)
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
            Image(systemName: symbol).font(.system(size: primary ? 28 : 22, weight: .medium))
                .frame(width: primary ? 67 : 56,height: primary ? 67 : 56)
                .foregroundStyle(dark ? Color.white : Color.black.opacity(0.82))
                .modifier(PetGlass())
        }.buttonStyle(.plain).accessibilityLabel(title)
    }

    private func artwork(_ frame: Frame, active: Bool) -> some View {
        GeometryReader { viewport in
            let bounds = viewport.size
            if let pet = frame.pet {
                ZStack {
                    pet.paperColor.color
                    if let image = UIImage(named: pet.posterName) {
                        // Full-bleed ambient extension; never crop the actual composition.
                        if !reducedTransparency && pet == .issue {
                            Image(uiImage: image).resizable().scaledToFill()
                                .frame(width: bounds.width,height: bounds.height)
                                .blur(radius: 65).clipped()
                        }
                        Image(uiImage: image).resizable().interpolation(.high).scaledToFit()
                            .frame(width: bounds.width,height: bounds.height)
                    }
                }.frame(width: bounds.width,height: bounds.height).clipped()
            } else if let key = frame.key, store.canOpen(key) {
                let page = store.displayPage(key)
                ZStack {
                    NotebookImmersiveBackdrop(page: page,theme: store.notebook.theme,store: store,viewport: bounds)
                    JournalCoverPreview(day:key,page:page,theme:store.notebook.theme,store:store,
                        fullPage:true,playBackground:active && !reducedMotion,playForeground:active && !reducedMotion)
                }.frame(width: bounds.width,height: bounds.height).clipped()
            } else { Color(white:0.92) }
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
