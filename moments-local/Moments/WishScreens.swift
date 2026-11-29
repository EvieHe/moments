import SwiftUI

private enum WishScope: String, CaseIterable {
    case wanted = "想做的", completed = "已实现", all = "全部"
}

struct WishListView: View {
    @EnvironmentObject private var store: NotebookStore
    @Binding var showingSettings: Bool

    @State private var query = ""
    @State private var scope: WishScope = .wanted
    @State private var cityFilter = ""
    @State private var themeFilter = ""
    @State private var tagFilter = ""
    @State private var showFilters = false
    @State private var adding = false
    @State private var selectedWish: MomentWish?
    @State private var randomWish: MomentWish?

    private var filtered: [MomentWish] {
        store.wishes.filter { wish in
            switch scope {
            case .wanted: guard !wish.completed else { return false }
            case .completed: guard wish.completed else { return false }
            case .all: break
            }
            let haystack = (wish.title + " " + wish.note + " " + wish.city + " "
                            + wish.theme + " " + wish.tags.joined(separator: " ")).lowercased()
            if !query.isEmpty && !haystack.contains(query.lowercased()) { return false }
            if !cityFilter.isEmpty && !wish.city.contains(cityFilter) { return false }
            if !themeFilter.isEmpty && wish.theme != themeFilter { return false }
            if !tagFilter.isEmpty && !wish.tags.contains(where: { $0.contains(tagFilter) }) { return false }
            return true
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 23) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("约会")
                            .font(Paper.display(31))
                            .foregroundStyle(Paper.ink)
                    }
                    Spacer()
                    Button { showingSettings = true } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(Paper.ink)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("设置")
                }

                Button {
                    adding = true
                } label: {
                    HStack {
                        Image(systemName: "plus")
                        Text("新建约会心愿")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }
                    .font(Paper.display(17))
                    .foregroundStyle(Paper.ink)
                    .padding(17)
                    .watercolorSurface(radius: 12)
                }
                .buttonStyle(PaperPressStyle())

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(Paper.quiet)
                    TextField("搜索心愿、城市、主题或标签", text: $query)
                        .font(Paper.display(15))
                        .accessibilityIdentifier("wish.search")
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Paper.quiet)
                        }.accessibilityLabel("清空搜索")
                    }
                }
                .padding(13)
                .watercolorSurface(radius: 12)

                HStack(spacing: 5) {
                    ForEach(WishScope.allCases, id: \.self) { item in
                        Button { scope = item } label: {
                            Text(item.rawValue)
                                .font(Paper.display(15))
                                .foregroundStyle(scope == item ? Paper.accent : Paper.quiet)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .watercolorSelection(scope == item)
                        }
                        .accessibilityAddTraits(scope == item ? .isSelected : [])
                    }
                    Spacer(minLength: 1)
                    Button { showFilters = true } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 16))
                            .foregroundStyle(Paper.ink)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("按城市、主题和标签筛选")
                }
                .padding(3)
                .watercolorSurface(radius: 18)
                Hairline()

                if !store.sharedWishes.isEmpty {
                    Text("TA 分享的心愿")
                        .font(Paper.display(22))
                    ForEach(store.sharedWishes) { wish in
                        Button { selectedWish = wish } label: { WishCard(wish: wish) }
                            .buttonStyle(PaperPressStyle())
                    }
                    Hairline()
                }

                if filtered.isEmpty {
                    emptyState
                } else {
                    LazyVStack(spacing: 14) {
                        ForEach(filtered) { wish in
                            Button { selectedWish = wish } label: {
                                WishCard(wish: wish)
                            }
                            .buttonStyle(PaperPressStyle(scale: 0.98))
                        }
                    }
                    Button {
                        if let candidate = filtered.randomElement() { randomWish = candidate }
                    } label: {
                        HStack {
                            WatercolorArt(name: "a04-picnic-basket")
                                .frame(width: 52, height: 40)
                            Label("随机挑一个", systemImage: "shuffle")
                        }
                            .font(Paper.display(16))
                            .foregroundStyle(Paper.accent)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 48)
                            .watercolorSurface(radius: 17, tone: .rose)
                    }
                    .buttonStyle(PaperPressStyle())
                    .accessibilityIdentifier("wish.random")
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 15)
            .padding(.bottom, 35)
        }
        .scrollIndicators(.hidden)
        .watercolorPage()
        .sheet(isPresented: $adding) { WishEditor(wish: nil) }
        .sheet(item: $selectedWish) { wish in WishDetailSheet(wishID: wish.id) }
        .sheet(item: $randomWish) { wish in
            RandomWishSheet(wish: wish, candidates: filtered)
        }
        .sheet(isPresented: $showFilters) {
            WishFilterSheet(city: $cityFilter, theme: $themeFilter, tag: $tagFilter)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            if store.wishes.isEmpty {
                WatercolorArt(name: MomentsArt.cafe)
                    .frame(width: 170, height: 105)
                    .frame(maxWidth: .infinity)
            }
            Text(store.wishes.isEmpty ? "还有很多想一起做的事。" : "这里暂时没有匹配的心愿。")
                .font(Paper.display(24))
                .foregroundStyle(Paper.ink)
            Text(store.wishes.isEmpty
                 ? "先留下一件小事。下一次见面，我们就有了可以期待的东西。"
                 : "可以切换状态或清除搜索与筛选条件。")
                .font(Paper.display(15))
                .foregroundStyle(Paper.quiet)
            if store.wishes.isEmpty {
                Button("记录第一个心愿") { adding = true }
                    .font(Paper.display(16))
                    .foregroundStyle(Paper.accent)
            } else {
                Button("清除搜索与筛选") {
                    query = ""
                    cityFilter = ""; themeFilter = ""; tagFilter = ""
                    scope = .all
                }
                .font(Paper.display(16))
                .foregroundStyle(Paper.accent)
            }
        }
        .padding(.vertical, 40)
    }
}

private struct WishCard: View {
    let wish: MomentWish
    var body: some View {
        HStack(spacing: 13) {
            WatercolorArt(name: MomentsArt.wish(wish.theme))
                .frame(width: 82, height: 77)
            VStack(alignment: .leading, spacing: 8) {
                Text(wish.title)
                    .font(Paper.display(21))
                    .foregroundStyle(Paper.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 5) {
                    if !wish.city.isEmpty { Text(wish.city); Text("·") }
                    Text(wish.theme)
                    if let first = wish.tags.first { Text("·"); Text(first) }
                }
                .font(Paper.display(12))
                .foregroundStyle(Paper.quiet)
                .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: wish.completed ? "checkmark.seal" : "chevron.right")
                .font(.system(size: 13))
                .foregroundStyle(Paper.accent)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .watercolorSurface(radius: 15)
        .accessibilityElement(children: .combine)
    }
}

private struct WishFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var city: String
    @Binding var theme: String
    @Binding var tag: String
    private let themes = ["", "户外", "宅家", "美食", "旅行", "自由安排"]

    var body: some View {
        NavigationStack {
            Form {
                Section("城市") {
                    TextField("不限城市", text: $city)
                }
                Section("主题") {
                    Picker("主题", selection: $theme) {
                        ForEach(themes, id: \.self) { item in
                            Text(item.isEmpty ? "全部" : item).tag(item)
                        }
                    }
                }
                Section("标签") {
                    TextField("输入标签关键词", text: $tag)
                }
                Button("清除筛选") { city = ""; theme = ""; tag = "" }
                    .foregroundStyle(Paper.accent)
            }
            .scrollContentBackground(.hidden)
            .watercolorPage()
            .navigationTitle("筛选约会")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }.foregroundStyle(Paper.accent)
                }
            }
        }
    }
}

struct WishEditor: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.dismiss) private var dismiss
    let wish: MomentWish?
    @State private var title: String
    @State private var city: String
    @State private var theme: String
    @State private var tags: String
    @State private var note: String

    init(wish: MomentWish?) {
        self.wish = wish
        _title = State(initialValue: wish?.title ?? "")
        _city = State(initialValue: wish?.city ?? "")
        _theme = State(initialValue: wish?.theme ?? "自由安排")
        _tags = State(initialValue: wish?.tags.joined(separator: "，") ?? "")
        _note = State(initialValue: wish?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(wish == nil ? "下一次约会" : "编辑约会")
                        .font(Paper.display(37))
                        .foregroundStyle(Paper.ink)
                    Text("想做的事")
                        .font(Paper.display(14))
                        .foregroundStyle(Paper.quiet)
                    TextField("例如：去山顶看一次日出", text: $title, axis: .vertical)
                        .font(Paper.display(23))
                        .lineLimit(2...4)
                        .padding(12)
                        .watercolorSurface(radius: 14)
                        .accessibilityIdentifier("wish.title")
                    Hairline()
                    TextField("城市（可选）", text: $city)
                        .font(Paper.display(16))
                        .padding(12)
                        .watercolorSurface(radius: 14)
                    Picker("主题", selection: $theme) {
                        ForEach(["自由安排","户外","宅家","美食","旅行"], id: \.self) {
                            Text($0).tag($0)
                        }
                    }
                    TextField("标签，例如：周末，纪念日（可选）", text: $tags)
                        .font(Paper.display(16))
                        .padding(12)
                        .watercolorSurface(radius: 14)
                    Text("补充说明")
                        .font(Paper.display(14))
                        .foregroundStyle(Paper.quiet)
                    TextEditor(text: $note)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 90)
                        .font(Paper.display(16))
                        .watercolorSurface(radius: 14)
                        .accessibilityIdentifier("wish.note")
                }
                .padding(25)
            }
            .watercolorPage()
            .navigationTitle("")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }.foregroundStyle(Paper.quiet)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") { persist() }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .foregroundStyle(Paper.accent)
                        .accessibilityIdentifier("wish.save")
                }
            }
        }
    }

    private func persist() {
        var record = wish ?? MomentWish(ownerID: store.deviceID, title: title)
        record.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        record.city = city.trimmingCharacters(in: .whitespacesAndNewlines)
        record.theme = theme
        record.tags = Array(Set(tags.split(whereSeparator: { $0 == "，" || $0 == "," })
                                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                .filter { !$0.isEmpty })).sorted()
        record.note = note
        record.updatedAt = .now
        do {
            try store.saveWish(record)
            NotebookFeedback.success()
            dismiss()
        } catch {
            store.message = error.localizedDescription
        }
    }
}

struct WishDetailSheet: View {
    @EnvironmentObject private var store: NotebookStore
    @EnvironmentObject private var exchange: SecureNearbyCoordinator
    @Environment(\.dismiss) private var dismiss
    let wishID: UUID
    @State private var editing = false
    @State private var recording = false
    @State private var pairing = false

    private var wish: MomentWish? {
        store.wishes.first { $0.id == wishID } ?? store.sharedWishes.first { $0.id == wishID }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let wish {
                    VStack(alignment: .leading, spacing: 22) {
                        Text(wish.completed ? "已经实现的约定" : "下次一起实现")
                            .font(Paper.display(16))
                            .foregroundStyle(Paper.accent)
                        Text(wish.title)
                            .font(Paper.display(38))
                            .foregroundStyle(Paper.ink)
                        Hairline()
                        Text([wish.city.isEmpty ? "地点未定" : wish.city, wish.theme]
                                .joined(separator: " · "))
                            .font(Paper.display(15))
                            .foregroundStyle(Paper.quiet)
                        if !wish.tags.isEmpty {
                            Text(wish.tags.joined(separator: "  ·  "))
                                .font(Paper.display(14))
                                .foregroundStyle(Paper.quiet)
                        }
                        if !wish.note.isEmpty {
                            Text(wish.note)
                                .font(Paper.display(19))
                                .foregroundStyle(Paper.ink)
                        }
                        if let linkedID = wish.fulfilledMemoryID,
                           let memory = store.entries.first(where: { $0.id == linkedID }) {
                            VStack(alignment: .leading, spacing: 11) {
                                Text("那一天").font(Paper.display(19))
                                MemoryExcerpt(entry: memory)
                            }
                            .padding(16)
                            .watercolorSurface(radius: 14)
                        }
                        if wish.ownerID == store.deviceID {
                        Button {
                            recording = true
                        } label: {
                            Label("记录这一天", systemImage: "square.and.pencil")
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 48)
                        }
                        .buttonStyle(PaperPressStyle())
                        
                         .watercolorPrimary()

                        Button(wish.completed ? "恢复为想做" : "标记已实现") {
                            do { try store.setWishCompleted(wishID, completed: !wish.completed) }
                            catch { store.message = error.localizedDescription }
                        }
                        .font(Paper.display(16))
                        .foregroundStyle(Paper.accent)

                        Button("编辑这条心愿") { editing = true }
                            .font(Paper.display(16))
                            .foregroundStyle(Paper.quiet)
                        Button("分享给 TA") {
                            guard exchange.isPaired else { pairing = true; return }
                            do { try exchange.shareWish(wishID) }
                            catch { store.message = error.localizedDescription }
                        }
                        .font(Paper.display(16))
                        .foregroundStyle(Paper.accent)
                        } else {
                            Text("TA 分享给你的只读心愿")
                                .font(Paper.display(14))
                                .foregroundStyle(Paper.quiet)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(26)
                }
            }
            .watercolorPage()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(Paper.ink)
                }
            }
        }
        .sheet(isPresented: $editing) {
            if let wish { WishEditor(wish: wish) }
        }
        .sheet(isPresented: $recording) {
            EntryEditor(entry: nil, initialDate: .now, fulfillingWishID: wishID)
        }
        .sheet(isPresented: $pairing) { NearbyPairingView() }
    }
}

private struct RandomWishSheet: View {
    @Environment(\.dismiss) private var dismiss
    let wish: MomentWish
    let candidates: [MomentWish]
    @State private var picked: MomentWish
    @State private var detail = false

    init(wish: MomentWish, candidates: [MomentWish]) {
        self.wish = wish
        self.candidates = candidates
        _picked = State(initialValue: wish)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 21) {
                Spacer()
                Text("这次去做什么？")
                    .font(Paper.display(30))
                WishCard(wish: picked)
                Button("看看这个心愿") { detail = true }
                    .font(Paper.display(16))
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .watercolorPrimary()
                    .buttonStyle(PaperPressStyle())
                if candidates.count > 1 {
                    Button("再换一个") {
                        if let other = candidates.filter({ $0.id != picked.id }).randomElement() {
                            picked = other
                        }
                    }
                    .foregroundStyle(Paper.quiet)
                }
                Spacer()
            }
            .padding(24)
            .watercolorPage()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $detail) { WishDetailSheet(wishID: picked.id) }
    }
}
