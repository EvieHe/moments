import SwiftUI

/// Existing Decor inspector; native editable components are exposed only when
/// every field in the original component contract is supported.
struct VectorKitLibrary: View {
    let day: String
    let ink: Color
    let add: (JournalDecoration) -> Void
    @State private var category = "native"
    @State private var kind = "all"
    private let categories = [("native","Shapes"),("editorial","Editorial"),("food-weekly","Food & Weekly"),("shared","Shared")]
    private var assets: [VectorKitCatalog.Asset] {
        (VectorKitBundle.bundledCatalog?.assets ?? []).filter {
            $0.category == category && VectorKitBundle.isSupported($0) &&
            (kind == "all" || $0.kind == kind)
        }
    }

    var body: some View {
        VStack(alignment:.leading,spacing:5) {
            ScrollView(.horizontal) {
                HStack(spacing:6) {
                    ForEach(categories.indices,id:\.self) { index in
                        let item=categories[index]
                        Button {
                            category=item.0; kind="all"
                        } label: {
                            Text(MomentL10n.text(item.1)).font(.caption).padding(.horizontal,9)
                                .frame(minHeight:44)
                                .background(category == item.0 ? ink.opacity(0.10) : .clear,in:Capsule())
                        }.buttonStyle(.plain)
                        .accessibilityIdentifier("vector-category-"+item.0)
                        .accessibilityAddTraits(category == item.0 ? .isSelected : [])
                    }
                }
            }.scrollIndicators(.hidden)
            if category == "native" {
                ScrollView(.horizontal) {
                    HStack(spacing:8) {
                        ForEach(JournalDecorationKind.nativePresets,id:\.self) { shape in
                            let value=JournalDecoration.preset(shape,date:day)
                            Button { add(value) } label: {
                                VStack(spacing:4) {
                                    JournalDecorationArt(value:value,unit:0.38).frame(width:44,height:38)
                                    Text(MomentL10n.text(shape.rawValue)).font(.caption2)
                                }.frame(width:58).frame(minHeight:44)
                            }.buttonStyle(.plain).accessibilityIdentifier("decor-add-"+shape.rawValue)
                        }
                    }
                }.scrollIndicators(.hidden)
            } else {
                HStack(spacing:14) {
                    ForEach(["all","vector","text-style","component"],id:\.self) { filter in
                        Button { kind=filter } label: {
                            Text(MomentL10n.text(filter == "all" ? "All" : filter == "vector" ? "Decor" : filter == "text-style" ? "Lettering" : "Components"))
                                .font(.caption).fontWeight(kind == filter ? .semibold : .regular)
                                .frame(minHeight:44)
                        }.buttonStyle(.plain)
                        .accessibilityIdentifier("vector-kind-"+filter)
                        .accessibilityAddTraits(kind == filter ? .isSelected : [])
                    }
                }
                if VectorKitBundle.bundledCatalog == nil {
                    Text("Decoration resources unavailable").font(.caption)
                } else {
                    ScrollView(.horizontal) {
                        LazyHGrid(rows:[GridItem(.fixed(54)),GridItem(.fixed(54))],spacing:10) {
                            ForEach(assets,id:\.id) { asset in
                                Button { add(VectorKitBundle.decoration(asset,day:day)) } label: {
                                    JournalDecorationArt(value:VectorKitBundle.decoration(asset,day:day),unit:0.4).padding(6)
                                        .frame(width:78,height:48)
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                    .accessibilityLabel(asset.name)
                                    .accessibilityIdentifier("vector-add-"+asset.id)
                            }
                        }
                    }.frame(height:118).scrollIndicators(.hidden).accessibilityIdentifier("vector-assets-grid")
                }
            }
        }
        .foregroundStyle(ink)
    }
}
