import SwiftUI

/// Direct layout controls: the real page is the preview and each completed
/// interaction is one validated, undoable transaction.
@MainActor
struct PageLayoutPanel:View {
    let source:PersonalPage
    let store:PersonalStore
    let theme:PaperTheme
    var selectedIDs:Set<UUID>?=nil
    let apply:(PersonalPage)->Void
    @State private var options=JournalFixedLayout.Options()
    @State private var recipe=JournalRecipeGeometry.Settings()
    @State private var recipeEnabled=false
    @State private var previews:[Int:PersonalPage]=[:]
    @State private var error:String?
    private struct PreviewKey:Equatable {
        let page:PersonalPage
        let options:JournalFixedLayout.Options
        let selection:Set<UUID>?
        let recipe:JournalRecipeGeometry.Settings?
    }

    private var ratio:JournalPaperRatio {source.paperRatio ?? .portrait}
    private var candidateIDs:[Int] {Array(0..<max(1,min(6,source.items.filter{$0.hasMedia && $0.locked != true && (selectedIDs?.contains($0.id) ?? true)}.count)))}
    private var variantIDs:[Int] {previews.isEmpty ? candidateIDs:previews.keys.sorted()}
    private func proposal(_ variant:Int)throws->PersonalPage {
        var settings=options;settings.variant=variant;settings.selected=selectedIDs
        settings.recipe=recipeEnabled ? recipe:nil
        return try JournalFixedLayout.arrange(source,ratio:ratio,options:settings)
    }
    private func chooseComposition(_ composition:JournalFixedLayout.Composition) {
        let previous=options.composition,wasRecipe=recipeEnabled,previousRecipe=recipe
        options.composition=composition
        recipeEnabled = composition == .grid || composition == .cluster || composition == .stack
        if composition == .grid {
            let count=source.items.filter{$0.hasMedia && $0.locked != true && (selectedIDs?.contains($0.id) ?? true)}.count
            if recipe.rows*recipe.columns<count {
                recipe.columns=min(6,max(1,Int(ceil(sqrt(Double(count))))))
                recipe.rows=min(6,max(1,(count+recipe.columns-1)/recipe.columns))
            }
        }
        do {let result=try proposal(0);options.variant=0;error=nil;apply(result)}
        catch {options.composition=previous;recipeEnabled=wasRecipe;recipe=previousRecipe;self.error=MomentL10n.text("The stickers need more space")}
    }
    private var compositionStrip:some View {
        ScrollView(.horizontal) {
            HStack(spacing:5) {
                ForEach(JournalFixedLayout.Composition.allCases,id:\.self) { composition in
                    Button {chooseComposition(composition)} label:{
                        Text(MomentL10n.text(composition.rawValue)).font(.caption)
                            .padding(.horizontal,9).frame(minHeight:44)
                            .background(theme.ink.opacity(options.composition==composition ? 0.14:0.04),in:Capsule())
                    }.buttonStyle(.plain)
                        .accessibilityIdentifier("layout-composition-"+composition.rawValue)
                        .accessibilityAddTraits(options.composition==composition ? .isSelected:[])
                }
            }
        }.scrollIndicators(.hidden)
    }
    private func commit(_ variant:Int) {
        options.variant=variant
        do {let result=try proposal(variant);error=nil;apply(result)}
        catch {self.error=MomentL10n.text("The stickers need more space")}
    }

    @ViewBuilder
    private func thumbnail(_ id:Int) -> some View {
        if let page=previews[id] {
            let extent=page.boardExtent()
            let widthUnit:CGFloat=64.0/max(CGFloat(1),extent.width)
            let heightUnit:CGFloat=84.0/max(CGFloat(1),extent.height)
            let unit:CGFloat=min(widthUnit,heightUnit)
            let board=PaperBoardGeometry(extent:extent,unit:unit)
            JournalStaticCanvas(page:page,board:board,visibleHeight:board.size.height,store:store)
                .background(page.paperColor?.color ?? Color.white)
                .journalGrade(page.pageGrade)
                .frame(width:64,height:84)
                .allowsHitTesting(false)
        } else {
            RoundedRectangle(cornerRadius:4)
                .fill(theme.ink.opacity(0.05)).frame(width:64,height:84)
        }
    }

    private func variantButton(_ id:Int) -> some View {
        let selected=options.variant==id
        let label=MomentL10n.text("Layout")+" "+String(id+1)
        return Button {commit(id)} label:{
            thumbnail(id)
                .padding(4)
                .background(theme.ink.opacity(selected ? 0.14:0.04),in:RoundedRectangle(cornerRadius:9))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier("fixed-layout-variant-"+String(id))
        .accessibilityAddTraits(selected ? .isSelected:[])
    }

    private var variantStrip:some View {
        ScrollView(.horizontal) {
            HStack(spacing:8) {
                ForEach(variantIDs,id:\.self) {id in variantButton(id)}
            }
        }.scrollIndicators(.hidden)
    }

    private var recipeControls:some View {
        VStack(alignment:.leading,spacing:6) {
            if options.composition == .grid {
                HStack {
                    Picker("Rows",selection:$recipe.rows) {ForEach(1...6,id:\.self){Text(String($0)).tag($0)}}
                        .accessibilityIdentifier("recipe-rows")
                    Picker("Columns",selection:$recipe.columns) {ForEach(1...6,id:\.self){Text(String($0)).tag($0)}}
                        .accessibilityIdentifier("recipe-columns")
                }.pickerStyle(.menu).onChange(of:recipe.rows){_,_ in commit(0)}
                    .onChange(of:recipe.columns){_,_ in commit(0)}
            }
            if options.composition == .stack {
                Picker("Direction",selection:$recipe.direction) {
                    ForEach(JournalRecipeGeometry.Direction.allCases,id:\.self) {Text($0.rawValue.capitalized).tag($0)}
                }.pickerStyle(.segmented).onChange(of:recipe.direction){_,_ in commit(0)}
                HStack {
                    Text("Overlap").font(.caption)
                    Slider(value:$recipe.overlap,in:0...0.8,onEditingChanged:{if !$0 {commit(0)}})
                }
            } else {
                HStack {
                    Text("Horizontal gap").font(.caption)
                    Slider(value:$recipe.gapX,in:0...30,onEditingChanged:{if !$0 {commit(0)}})
                }
                HStack {
                    Text("Vertical gap").font(.caption)
                    Slider(value:$recipe.gapY,in:0...30,onEditingChanged:{if !$0 {commit(0)}})
                }
            }
            HStack {
                Text("Size").font(.caption)
                Slider(value:$recipe.size,in:0.45...1,onEditingChanged:{if !$0 {commit(0)}})
                    .accessibilityIdentifier("recipe-size")
                Text("\(Int(recipe.size*100))%").font(.caption2.monospacedDigit())
            }
            HStack {
                Text("Margin").font(.caption)
                Slider(value:$recipe.margin,in:0...48,onEditingChanged:{if !$0 {commit(0)}})
                    .accessibilityIdentifier("recipe-margin")
            }
            Picker("Alignment",selection:$recipe.alignment) {
                ForEach(JournalRecipeGeometry.Alignment.allCases,id:\.self){Text($0.rawValue.capitalized).tag($0)}
            }.pickerStyle(.segmented).onChange(of:recipe.alignment){_,_ in commit(0)}
        }
    }

    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            compositionStrip
            if recipeEnabled {
                recipeControls
            } else {
            HStack {
                Button {
                    let current=variantIDs.firstIndex(of:options.variant) ?? -1
                    if !variantIDs.isEmpty {commit(variantIDs[(current+1)%variantIDs.count])}
                } label:{
                    Label(MomentL10n.text("Try another layout"),systemImage:"shuffle").font(.caption)
                }.buttonStyle(.plain).frame(minHeight:44).accessibilityIdentifier("layout-rearrange")
                Spacer()
                Toggle(MomentL10n.text("Allow overlap"),isOn:$options.allowsOverlap)
                    .font(.caption).fixedSize(horizontal:true,vertical:false)
                    .onChange(of:options.allowsOverlap){_,_ in commit(options.variant)}
                    .accessibilityIdentifier("fixed-layout-overlap")
            }
            variantStrip
            HStack {
                Text(MomentL10n.text("Spacing")).font(.caption)
                Slider(value:$options.spread,in:0...1,onEditingChanged:{if !$0 {commit(options.variant)}})
                    .accessibilityIdentifier("compose-density")
            }
            HStack {
                Text(MomentL10n.text("Margin")).font(.caption)
                Slider(value:$options.margin,in:8...48,onEditingChanged:{if !$0 {commit(options.variant)}})
                    .accessibilityIdentifier("fixed-layout-margin")
            }
            }
            if let error {Text(error).font(.caption2).foregroundStyle(.secondary)}
        }.foregroundStyle(theme.ink)
            .task(id:PreviewKey(page:source,options:options,selection:selectedIDs,recipe:recipeEnabled ? recipe:nil)) {
                var result:[Int:PersonalPage]=[:]
                var signatures=Set<String>()
                for id in candidateIDs {
                    guard !Task.isCancelled else {return}
                    if let page=try? proposal(id) {
                        let frames=page.items.filter{$0.hasMedia && $0.locked != true && (selectedIDs?.contains($0.id) ?? true)}.map{PaperBoardGeometry.occupied([$0])}
                        if signatures.insert(JournalRecipeGeometry.signature(frames)).inserted {result[id]=page}
                    }
                    await Task.yield()
                }
                guard !Task.isCancelled else {return}
                previews=result
            }
    }
}
