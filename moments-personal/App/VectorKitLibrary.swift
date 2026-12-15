import SwiftUI

/// Existing Decor inspector; native editable components are exposed only when
/// every field in the original component contract is supported.
struct VectorKitLibrary: View {
    let day: String
    let ink: Color
    var addAnimated:((JournalDecoration,JournalDecorationMotion,Bool)->Bool)?=nil
    let add: (JournalDecoration, Bool) -> Bool
    @State private var keepAdding = false
    @AppStorage("moments.decor.category.v2") private var category = "ins"
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    @AppStorage("moments.decor.recent.v1") private var recentIDs = ""
    @AppStorage("moments.decor.favorites.v1") private var favoriteIDs = ""
    private var categories: [(String,String)] {
        let series = [("ins","INS"),("jelly","Glass"),("ink","Ink doodles"),("paper","Paper"),("tape","Washi"),("watercolor","Watercolor"),("lettering","Lettering"),("color-doodle","Color doodles")]
        let available = Set(VectorKitBundle.supplementalAssets.map(\.category))
        return (addAnimated == nil ? []:[("motion","Dynamic")]) + series.filter{available.contains($0.0)} + [("native","Shapes"),("components","Components"),("recent","Recent"),("favorites","Favorites")]
    }
    private var activeCategory:String {categories.contains(where:{$0.0==category}) ? category:(categories.first?.0 ?? "native")}
    private var recent: [String] { recentIDs.split(separator:"|").map(String.init) }
    private var favorites: [String] { favoriteIDs.split(separator:"|").map(String.init) }
    private func toggleFavorite(_ id:String) {
        var next=favorites
        if next.contains(id) { next.removeAll{$0==id} } else { next.insert(id,at:0) }
        favoriteIDs=next.prefix(256).joined(separator:"|")
    }
    private func addAsset(_ asset:VectorKitCatalog.Asset) {
        guard add(VectorKitBundle.decoration(asset,day:day),keepAdding) else{return}
        recentIDs=([asset.id]+recent.filter{$0 != asset.id}).prefix(48).joined(separator:"|")
    }
    private var searchTerm:String {query.trimmingCharacters(in:.whitespacesAndNewlines)}
    private func tags(_ asset:VectorKitCatalog.Asset)->String {
        let name=asset.name.lowercased()
        if JournalDecoration.isSupplementalArtworkID(asset.id) {return SupplementalDecorSearch.tags(asset)}
        if ["b-06","b-07","b-05","a-31","e-17"].contains(asset.id) || name.contains("date") || name.contains("calendar") {return "calendar date month week 日历 日期 月历 周历"}
        if name.contains("frame") || name.contains("stamp") || name.contains("border") {return "frame stamp border photo 相框 邮票 邮戳 边框"}
        if name.contains("headphone") {return "everyday headphone headphones 生活 耳机"}
        if name.contains("music") {return "everyday music 生活 音乐"}
        if name.contains("flower") {return "everyday flower 生活 花朵 手绘"}
        return ""
    }
    private var assets: [VectorKitCatalog.Asset] {
        let catalog=VectorKitBundle.availableAssets
        let filtered=catalog.filter { asset in
            let tag=tags(asset)
            let matchesCategory:Bool
            if !searchTerm.isEmpty {matchesCategory=true}
            else {switch activeCategory {
                case "components":matchesCategory=VectorKitBundle.isNativeComponent(asset)
                case "recent":matchesCategory=recent.contains(asset.id)
                case "favorites":matchesCategory=favorites.contains(asset.id)
                default:matchesCategory=asset.category==activeCategory
            }}
            let haystack=[asset.id,asset.name,asset.category,asset.kind,tag].joined(separator:" ")
            return matchesCategory &&
                (searchTerm.isEmpty || searchTerm.split(whereSeparator:{ $0.isWhitespace }).allSatisfy{ haystack.localizedCaseInsensitiveContains(String($0)) })
        }
        if searchTerm.isEmpty && activeCategory=="recent" {return recent.compactMap { id in filtered.first{$0.id==id} }}
        if searchTerm.isEmpty && activeCategory=="favorites" {return favorites.compactMap { id in filtered.first{$0.id==id} }}
        guard !searchTerm.isEmpty else {return filtered}
        // Keep global search, but bring matches in the current category and
        // direct name/ID matches ahead of broad tag matches on the first screen.
        func rank(_ asset:VectorKitCatalog.Asset)->Int {
            let categoryPriority=asset.category==activeCategory ? 0:4
            if asset.id.localizedCaseInsensitiveCompare(searchTerm) == .orderedSame ||
                asset.name.localizedCaseInsensitiveCompare(searchTerm) == .orderedSame {return categoryPriority}
            if asset.name.localizedCaseInsensitiveContains(searchTerm) ||
                asset.id.localizedCaseInsensitiveContains(searchTerm) {return categoryPriority+1}
            return categoryPriority+2
        }
        return filtered.enumerated().sorted {
            let lhs=rank($0.element),rhs=rank($1.element)
            return lhs==rhs ? $0.offset<$1.offset : lhs<rhs
        }.map(\.element)
    }

    private var matchingNative:[JournalDecorationKind] {
        if searchTerm.isEmpty {return activeCategory == "native" ? JournalDecorationKind.nativePresets:[]}
        return JournalDecorationKind.nativePresets.filter {shape in
            let words:String
            switch shape {
            case .rectangle:words="rectangle square rounded box 矩形 方块 圆角 方形"
            case .ellipse:words="ellipse circle round oval 椭圆 圆形 圆"
            case .star:words="star 星星 五角星"
            case .curve:words="line curve 线条 曲线 手绘"
            case .stamp:words="stamp seal 邮戳 印章 邮票"
            default:words=""
            }
            return (shape.rawValue+" "+words).localizedCaseInsensitiveContains(searchTerm)
        }
    }
    private var motionPresets:[JournalSystemMotionPreset] {
        guard addAnimated != nil else{return []}
        let available=JournalSystemMotionPreset.allCases.filter{JournalSystemMotionFrames.shared.available($0)}
        if searchTerm.isEmpty {return activeCategory=="motion" ? available:[]}
        return available.filter{$0.matches(searchTerm)}
    }
    private func categoryName(_ value:String)->String {
        value=="Dynamic" && MomentL10n.locale.identifier.lowercased().hasPrefix("zh") ? "动态":MomentL10n.text(value)
    }
    private var motionGrid:some View {
        ScrollView(.horizontal) {
            LazyHGrid(rows:[GridItem(.fixed(78)),GridItem(.fixed(78))],spacing:10) {
                ForEach(motionPresets) { preset in
                    Button {
                        _ = addAnimated?(preset.placement(day:day),.init(systemPreset:preset),keepAdding)
                    } label:{
                        VStack(spacing:3) {
                            JournalSystemMotionPreview(preset:preset)
                                .frame(width:76,height:54)
                                .background(Color(red:0.15,green:0.19,blue:0.18),in:RoundedRectangle(cornerRadius:8))
                            Text(preset.name).font(.system(size:10)).lineLimit(1)
                        }.frame(width:88).frame(minHeight:70).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(preset.name)
                        .accessibilityIdentifier("system-motion-"+preset.rawValue)
                }
            }.frame(height:164)
        }.scrollIndicators(.hidden)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:5) {
            HStack(spacing:7) {
                Image(systemName:"magnifyingglass").font(.caption)
                TextField(MomentL10n.text("Search"),text:$query)
                    .font(.caption).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($searchFocused).submitLabel(.search)
                    .onSubmit { searchFocused=false }
                    .accessibilityIdentifier("decor-search")
                if searchFocused {
                    Button { searchFocused=false } label:{Image(systemName:"keyboard.chevron.compact.down")}
                        .buttonStyle(.plain).frame(minWidth:44,minHeight:44)
                        .accessibilityLabel(MomentL10n.text("Done"))
                        .accessibilityIdentifier("decor-search-done")
                }
                if !query.isEmpty {
                    Button {query=""} label:{Image(systemName:"xmark.circle.fill")}
                        .buttonStyle(.plain).accessibilityLabel("Clear search")
                }
                if !searchFocused {
                    Button {
                        keepAdding.toggle()
                    } label: {
                        VStack(spacing:2) {
                            Image(systemName:keepAdding ? "checkmark.circle.fill":"plus.square.on.square").font(.body)
                            Text(MomentL10n.text("Keep adding")).font(.system(size:10))
                        }.frame(minWidth:44,minHeight:44)
                            .foregroundStyle(keepAdding ? ink:ink.opacity(0.65))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityLabel(MomentL10n.text("Keep adding"))
                        .accessibilityIdentifier("decor-keep-adding")
                        .accessibilityAddTraits(keepAdding ? .isSelected:[])
                }
            }.padding(.horizontal,10).frame(minHeight:44)
                .background(ink.opacity(0.055),in:RoundedRectangle(cornerRadius:10))

            if searchTerm.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing:6) {
                    ForEach(categories.indices,id:\.self) { index in
                        let item=categories[index]
                        Button {
                            category=item.0;query=""
                        } label: {
                            Text(categoryName(item.1)).font(.caption).padding(.horizontal,9)
                                .frame(minHeight:44)
                                .background(activeCategory == item.0 ? ink.opacity(0.10) : .clear,in:Capsule())
                        }.buttonStyle(.plain)
                        .accessibilityIdentifier("vector-category-"+item.0)
                        .accessibilityAddTraits(activeCategory == item.0 ? .isSelected : [])
                    }
                }
            }.scrollIndicators(.hidden).accessibilityIdentifier("decor-category-strip")
            }
            if !matchingNative.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing:8) {
                        ForEach(matchingNative,id:\.self) { shape in
                            let value=JournalDecoration.preset(shape,date:day)
                            Button { _ = add(value,keepAdding) } label: {
                                VStack(spacing:4) {
                                    JournalDecorationArt(value:value,unit:0.38).frame(width:44,height:38)
                                    Text(MomentL10n.text(shape.rawValue)).font(.caption2)
                                }.frame(width:58).frame(minHeight:44)
                            }.buttonStyle(.plain).accessibilityIdentifier("decor-add-"+shape.rawValue)
                        }
                    }
                }.scrollIndicators(.hidden)
            }
            if !motionPresets.isEmpty {motionGrid}
            if activeCategory == "motion" && searchTerm.isEmpty,let addAnimated {
                ScrollView(.horizontal) {
                    HStack(spacing:12) {
                        ForEach(JournalDecorationMotion.Effect.allCases,id:\.self) {effect in
                            Button(MomentL10n.text(effect.rawValue)) {
                                _ = addAnimated(.preset(.star,date:day),.init(effect:effect),keepAdding)
                            }.font(.caption).frame(minHeight:44)
                        }
                    }
                }.scrollIndicators(.hidden)
            }
            if activeCategory != "motion" && activeCategory != "native" || !searchTerm.isEmpty {
                if VectorKitBundle.availableAssets.isEmpty {
                    Text("Decoration resources unavailable").font(.caption)
                } else if assets.isEmpty && motionPresets.isEmpty {
                    Text(MomentL10n.text("No decorations found")).font(.caption)
                        .frame(maxWidth:.infinity,minHeight:44)
                } else if !assets.isEmpty {
                    ScrollView(.horizontal) {
                        LazyHGrid(rows:searchTerm.isEmpty ? [GridItem(.fixed(72)),GridItem(.fixed(72))] : [GridItem(.fixed(72))],spacing:10) {
                            ForEach(assets,id:\.id) { asset in
                                VStack(spacing:2) {
                                    Button { addAsset(asset) } label: {
                                        JournalDecorationArt(value:VectorKitBundle.decoration(asset,day:day),unit:0.4).padding(4)
                                            .frame(width:88,height:44)
                                            .contentShape(Rectangle())
                                    }.buttonStyle(.plain)
                                        .accessibilityLabel(asset.name)
                                        .accessibilityIdentifier("vector-add-"+asset.id)
                                    HStack(spacing:4) {
                                        Text(asset.name).font(.system(size:9)).lineLimit(1)
                                        if VectorKitBundle.isNativeComponent(asset) {
                                            Image(systemName:"pencil.circle").font(.caption2)
                                                .accessibilityLabel(MomentL10n.text("Editable component"))
                                        }
                                        Spacer(minLength:0)
                                        Button {toggleFavorite(asset.id)} label:{
                                            Image(systemName:favorites.contains(asset.id) ? "heart.fill":"heart").font(.caption2)
                                        }.buttonStyle(.plain).accessibilityLabel("Favorite "+asset.name)
                                            .accessibilityIdentifier("vector-favorite-"+asset.id)
                                    }.frame(width:88)
                                }
                            }
                        }
                    }.id(activeCategory+"|"+searchTerm).frame(height:searchTerm.isEmpty ? 154:80).scrollIndicators(.hidden).accessibilityIdentifier("vector-assets-grid")
                }
            }
        }
        .foregroundStyle(ink)
    }
}
