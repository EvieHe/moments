import SwiftUI

/// Direct layout controls: the real page is the preview and each completed
/// interaction is one validated, undoable transaction.
@MainActor
struct PageLayoutPanel:View {
    let source:PersonalPage
    let store:PersonalStore
    let theme:PaperTheme
    var selectedIDs:Set<UUID>?=nil
    let apply:(PersonalPage,JournalFixedLayout.Options)->Void
    @State private var rebuilding=false
    @State private var hasPreview=false
    @State private var confirmRebuild=false
    @State private var templateName=""
    @State private var templateAction:TemplateAction?
    private enum TemplateAction:Identifiable {case save,rename(UUID);var id:String {switch self {case .save:return "save";case .rename(let id):return id.uuidString}}}
    @State private var options=JournalFixedLayout.Options()
    @State private var recipe=JournalRecipeGeometry.Settings()
    @State private var recipeEnabled=false
    @State private var splitMargins=false
    @State private var previews:[Int:PersonalPage]=[:]
    @State private var error:String?
    private struct PreviewKey:Equatable {
        let page:PersonalPage
        let options:JournalFixedLayout.Options
        let selection:Set<UUID>?
        let recipe:JournalRecipeGeometry.Settings?
    }

    private var targetIDs:Set<UUID>? {selectedIDs}
    private var ratio:JournalPaperRatio {source.paperRatio ?? .portrait}
    private var candidateIDs:[Int] {Array(0..<max(1,min(6,source.items.filter{$0.hasMedia && $0.locked != true && (targetIDs?.contains($0.id) ?? true)}.count)))}
    private var variantIDs:[Int] {previews.isEmpty ? candidateIDs:previews.keys.sorted()}
    private func settings(_ variant:Int)->JournalFixedLayout.Options {
        var settings=options;settings.variant=variant;settings.selected=targetIDs
        settings.recipe=recipeEnabled ? recipe:nil
        settings.photoStyle=recipeEnabled ? nil:recipe
        return settings
    }
    private func proposal(_ variant:Int)throws->PersonalPage {
        try JournalFixedLayout.arrange(source,ratio:ratio,options:settings(variant))
    }
    private func chooseComposition(_ composition:JournalFixedLayout.Composition) {
        let previous=options.composition,wasRecipe=recipeEnabled,previousRecipe=recipe
        options.composition=composition
        recipeEnabled = composition == .grid || composition == .cluster || composition == .stack
        if composition == .grid || composition == .cluster {
            recipe.distributionX=recipe.distributionX ?? 0.92
            recipe.distributionY=recipe.distributionY ?? 0.92
        }
        if composition == .grid {
            let count=source.items.filter{$0.hasMedia && $0.locked != true && (targetIDs?.contains($0.id) ?? true)}.count
            if count>0 && (recipe.rows*recipe.columns<count || !wasRecipe) {
                recipe.columns=min(6,max(1,Int(ceil(sqrt(Double(count))))))
                recipe.rows=min(6,max(1,(count+recipe.columns-1)/recipe.columns))
            }
        }
        do {let result=try proposal(0);options.variant=0;error=nil;hasPreview=true;apply(result,settings(0))}
        catch {options.composition=previous;recipeEnabled=wasRecipe;recipe=previousRecipe;self.error=MomentL10n.text("The stickers need more space")}
    }
    private var compositionStrip:some View {
        ScrollView(.horizontal) {
            HStack(spacing:5) {
                ForEach(JournalFixedLayout.Composition.allCases,id:\.self) { composition in
                    Button {chooseComposition(composition)} label:{
                        Text(MomentL10n.text(composition.rawValue)).font(.caption)
                            .padding(.horizontal,9).frame(minHeight:44)
                            .studioIndicator(options.composition==composition,ink:theme.ink)
                    }.buttonStyle(.plain)
                        .accessibilityIdentifier("layout-composition-"+composition.rawValue)
                        .accessibilityAddTraits(options.composition==composition ? .isSelected:[])
                }
            }
        }.scrollIndicators(.hidden)
    }
    private func commit(_ variant:Int) {
        options.variant=variant
        do {let result=try proposal(variant);error=nil;hasPreview=true;apply(result,settings(variant))}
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

    private var stackEndpointControl:some View {
        GeometryReader { geo in
            let width=max(1,geo.size.width-44),height=max(1,geo.size.height-44)
            let path=recipe.stackPath ?? .standard(recipe.direction)
            let a=CGPoint(x:22+path.startX*width,y:22+path.startY*height)
            let b=CGPoint(x:22+path.endX*width,y:22+path.endY*height)
            ZStack {
                RoundedRectangle(cornerRadius:8).fill(theme.ink.opacity(0.035))
                Path {p in p.move(to:a);p.addLine(to:b)}.stroke(theme.ink.opacity(0.45),style:StrokeStyle(lineWidth:1.5,dash:[4,4]))
                ForEach([true,false],id:\.self){start in
                    Circle().fill(theme.ink).frame(width:14,height:14)
                        .frame(width:44,height:44).contentShape(Rectangle())
                        .position(start ? a:b)
                        .gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("stack-endpoints")).onChanged{value in
                            let x=Double(min(1,max(0,(value.location.x-22)/width)))
                            let y=Double(min(1,max(0,(value.location.y-22)/height)))
                            var next=recipe.stackPath ?? .standard(recipe.direction)
                            if start {next.startX=x;next.startY=y}else{next.endX=x;next.endY=y}
                            if next.valid {recipe.stackPath=next}
                        })
                        .accessibilityLabel(start ? "Stack start":"Stack end")
                }
            }.coordinateSpace(name:"stack-endpoints")
        }.frame(height:90)
    }

    private var photoShapeControls:some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Picker("Shape",selection:$recipe.shape) {ForEach(JournalRecipeGeometry.Shape.allCases,id:\.self){Text(MomentL10n.text($0.rawValue)).tag($0)}}
                    .accessibilityIdentifier("layout-photo-shape")
                if recipe.shape == .rectangle || recipe.shape == .rounded {
                    Picker("Ratio",selection:$recipe.aspect) {
                        ForEach([1.0,0.75,4.0/3,9.0/16,16.0/9],id:\.self){v in Text(v==1 ? "1:1":v==0.75 ? "3:4":v==4.0/3 ? "4:3":v==9.0/16 ? "9:16":"16:9").tag(v)}
                    }
                }
            }.pickerStyle(.menu)
            if recipe.shape == .rounded {
                HStack {Text("Corners").font(.caption);Slider(value:$recipe.corner,in:0...0.5,onEditingChanged:{if !$0 {commit(options.variant)}})}
            }
        }
    }

    private var editablePhotos:[PersonalLayer] {
        source.items.filter { $0.isPhoto && $0.hasMedia && $0.locked != true && (targetIDs?.contains($0.id) ?? true) }
    }

    private func setIndividualShape(_ shape:JournalRecipeGeometry.Shape?,for id:UUID) {
        let previous=options
        options.individualPhotoShapes[id]=shape
        if shape == nil {options.releaseIndividualPhotoShapes.insert(id)}
        else {options.releaseIndividualPhotoShapes.remove(id)}
        commit(options.variant)
        if error != nil {options=previous}
    }

    private var individualPhotoShapeMenu:some View {
        Menu {
            ForEach(editablePhotos) { photo in
                let position=(editablePhotos.firstIndex(where:{$0.id==photo.id}) ?? 0)+1
                Menu(MomentL10n.text("Photo")+" "+String(position)) {
                    Button("Use layout shape") {setIndividualShape(nil,for:photo.id)}
                    ForEach(JournalRecipeGeometry.Shape.allCases,id:\.self) { shape in
                        Button(MomentL10n.text(shape.rawValue)) {setIndividualShape(shape,for:photo.id)}
                    }
                }
            }
        } label:{
            Label("Individual photo shape",systemImage:"photo.on.rectangle").font(.caption).frame(minHeight:44)
        }
        .accessibilityIdentifier("layout-individual-photo-shape")
    }

    private func distribution(_ axis:WritableKeyPath<JournalRecipeGeometry.Settings,Double?>)->Binding<Double> {
        Binding(get:{recipe[keyPath:axis] ?? 0.92},set:{value in
            recipe[keyPath:axis]=value
        })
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
                }.pickerStyle(.segmented).onChange(of:recipe.direction){_,_ in recipe.stackPath=nil;commit(0)}
                stackEndpointControl
                HStack {
                    Text("Overlap").font(.caption)
                    Slider(value:$recipe.overlap,in:0...0.8,onEditingChanged:{if !$0 {commit(0)}})
                }
            } else {
                HStack {
                    Text("Column spacing").font(.caption)
                    Slider(value:distribution(\.distributionX),in:0...1)
                        .accessibilityIdentifier("recipe-column-spacing")
                }
                HStack {
                    Text("Row spacing").font(.caption)
                    Slider(value:distribution(\.distributionY),in:0...1)
                        .accessibilityIdentifier("recipe-row-spacing")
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
                Slider(value:Binding(get:{recipe.margin},set:{recipe.margin=$0;recipe.margins=nil}),in:0...48)
                    .accessibilityIdentifier("recipe-margin")
                Button("More"){splitMargins.toggle()}.font(.caption2).frame(minHeight:44)
            }
            if splitMargins || recipe.margins != nil {
                edgeMargin("Top",keyPath:\.top)
                edgeMargin("Right",keyPath:\.right)
                edgeMargin("Bottom",keyPath:\.bottom)
                edgeMargin("Left",keyPath:\.left)
            }
            Picker("Alignment",selection:$recipe.alignment) {
                ForEach(JournalRecipeGeometry.Alignment.allCases,id:\.self){Text($0.rawValue.capitalized).tag($0)}
            }.pickerStyle(.segmented).onChange(of:recipe.alignment){_,_ in commit(0)}
        }
    }

    private func edgeMargin(_ title:String,keyPath:WritableKeyPath<JournalRecipeGeometry.Margins,Double>)->some View {
        HStack {
            Text(title).font(.caption)
            Slider(value:Binding(get:{(recipe.margins ?? .init(recipe.margin))[keyPath:keyPath]},set:{value in
                var next=recipe.margins ?? .init(recipe.margin)
                next[keyPath:keyPath]=value
                recipe.margins=next
            }),in:0...48)
        }
    }

    private func loadTemplate(_ saved:JournalSavedLayout) {
        recipe=saved.settings
        recipeEnabled=true
        switch recipe.kind {case .grid:options.composition = .grid;case .cluster:options.composition = .cluster;case .stack:options.composition = .stack}
        commit(0)
    }

    private var templateMenu:some View {
        Menu {
            if recipeEnabled && error==nil {
                Button("Save as template"){templateName="";templateAction = .save}
            }
            ForEach(store.savedLayouts) {saved in
                Menu(saved.name) {
                    Button("Use template"){loadTemplate(saved)}
                    Button("Copy to draft"){loadTemplate(saved)}
                    Button("Rename"){templateName=saved.name;templateAction = .rename(saved.id)}
                    Button("Delete",role:.destructive){do {try store.removeLayout(saved.id)}catch {self.error=error.localizedDescription}}
                }
            }
        } label:{Label("My templates",systemImage:"square.grid.2x2").font(.caption).frame(minHeight:44)}
    }

    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            if (source.frozenLayout != nil || source.layoutApplied == true) && !rebuilding {
                Text("Layout saved. Individual media remain editable.").font(.caption).foregroundStyle(.secondary)
                Button("Rebuild layout"){confirmRebuild=true}.frame(minHeight:44)
            } else {
            templateMenu
            compositionStrip
            photoShapeControls
            if hasPreview {
                HStack {
                    Button { options.translation.height -= 12; commit(options.variant) } label:{
                        Label(MomentL10n.text("Move layout up"),systemImage:"arrow.up")
                    }.accessibilityIdentifier("layout-move-up")
                    Button { options.translation.height += 12; commit(options.variant) } label:{
                        Label(MomentL10n.text("Move layout down"),systemImage:"arrow.down")
                    }.accessibilityIdentifier("layout-move-down")
                }.font(.caption).frame(minHeight:44)
            }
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
            }
            if let error {
                Text(error).font(.caption2).foregroundStyle(.secondary)
                if recipeEnabled && options.composition != .stack {
                    Button(MomentL10n.text("Fit to paper")) {
                        recipe.fitInset=48
                        recipe.size=0.75
                        commit(0)
                    }.frame(minHeight:44)
                }
            }
        }.foregroundStyle(theme.ink)
            .onChange(of:recipe){_,_ in if recipeEnabled || !variantIDs.isEmpty {commit(options.variant)}}
            .confirmationDialog("Rebuild this layout?",isPresented:$confirmRebuild,titleVisibility:.visible) {
                Button("Rebuild") {
                    rebuilding=true
                    if let saved=source.frozenLayout {
                        recipe=saved.settings;recipeEnabled=true
                        switch recipe.kind {case .grid:options.composition = .grid;case .cluster:options.composition = .cluster;case .stack:options.composition = .stack}
                    }
                }
            } message:{Text("Only this layout's existing media will be rearranged. Other objects stay in place.")}
            .alert("Template name",isPresented:Binding(get:{templateAction != nil},set:{if !$0 {templateAction=nil}})) {
                TextField("Name",text:$templateName)
                Button("Save") {
                    do {
                        switch templateAction {case .save:var settings=recipe;switch options.composition {case .cluster:settings.kind = .cluster;case .stack:settings.kind = .stack;default:settings.kind = .grid};try store.saveLayout(name:templateName,settings:settings)
                        case .rename(let id):try store.renameLayout(id,name:templateName)
                        case nil:break}
                        error=nil
                    } catch {self.error=error.localizedDescription}
                    templateAction=nil
                }
                Button("Cancel",role:.cancel){templateAction=nil}
            }
            .task(id:PreviewKey(page:source,options:options,selection:selectedIDs,recipe:recipeEnabled ? recipe:nil)) {
                guard !recipeEnabled else{previews=[:];return}
                var result:[Int:PersonalPage]=[:]
                var signatures=Set<String>()
                for id in candidateIDs {
                    guard !Task.isCancelled else {return}
                    if let page=try? proposal(id) {
                        let frames=page.items.filter{$0.hasMedia && $0.locked != true && (targetIDs?.contains($0.id) ?? true)}.map{PaperBoardGeometry.occupied([$0])}
                        if signatures.insert(JournalRecipeGeometry.signature(frames)).inserted {result[id]=page}
                    }
                    await Task.yield()
                }
                guard !Task.isCancelled else {return}
                previews=result
            }
    }
}
