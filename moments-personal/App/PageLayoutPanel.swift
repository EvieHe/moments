import SwiftUI

/// Direct layout controls: the real page is the preview and each completed
/// interaction is one validated, undoable transaction.
@MainActor
struct PageLayoutPanel:View {
    let source:PersonalPage
    let store:PersonalStore
    let theme:PaperTheme
    var selectedIDs:Set<UUID>?=nil
    var selectedOrder:[UUID]?=nil
    var canvasOptions:JournalFixedLayout.Options?=nil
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
        var settings=options;settings.variant=variant;settings.selected=targetIDs;settings.selectedOrder=options.selectedOrder ?? selectedOrder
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
    private func adjustGroup(_ edit:(inout JournalFixedLayout.Options)->Void) {
        let previous=options
        edit(&options)
        do {
            let result=try proposal(options.variant)
            hasPreview=true;error=nil;apply(result,settings(options.variant))
        } catch {
            options=previous
            self.error=MomentL10n.text("This transform does not fit the paper")
        }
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

    private var eligibleCount:Int {
        source.items.filter { $0.hasMedia && $0.locked != true && (targetIDs?.contains($0.id) ?? true) }.count
    }
    private func startCluster(_ saved:JournalRecipeGeometry.Settings? = nil) {
        guard eligibleCount>0 else{return}
        var next=saved ?? .init()
        next.kind = .cluster
        next.clusterColumns = next.clusterColumns ?? min(6,max(1,Int(ceil(sqrt(Double(eligibleCount))))))
        next.gapX=max(0,next.gapX);next.gapY=max(0,next.gapY)
        options.composition = .cluster; options.variant=0
        recipeEnabled=true;recipe=next
        commit(0)
    }
    private var recipeControls: some View {
        VStack(alignment:.leading,spacing:6) {
            let count=recipe.clusterColumns ?? 1
            HStack {
                let limit=min(6,max(1,eligibleCount))
                Text("Per row: \(count)").font(.caption)
                    .accessibilityIdentifier("recipe-per-row")
                Spacer(minLength:4)
                Button {recipe.clusterColumns=max(1,count-1)} label:{
                    Image(systemName:"minus").frame(minWidth:44,minHeight:44)
                }.buttonStyle(.plain).disabled(count<=1)
                    .accessibilityLabel("Decrease items per row")
                    .accessibilityIdentifier("recipe-per-row-decrease")
                Button {recipe.clusterColumns=min(limit,count+1)} label:{
                    Image(systemName:"plus").frame(minWidth:44,minHeight:44)
                }.buttonStyle(.plain).disabled(count>=limit)
                    .accessibilityLabel("Increase items per row")
                    .accessibilityIdentifier("recipe-per-row-increase")
                Text("\((eligibleCount+count-1)/count) rows").font(.caption).foregroundStyle(.secondary)
            }
            LayoutSpacingAdjustment(size:Binding(get:{options.groupScale},set:{value in adjustGroup{$0.groupScale=value}}),gapX:$recipe.gapX,gapY:$recipe.gapY,
                margin:$recipe.margin,margins:$recipe.margins,gapRange:-64...100)
            DisclosureGroup(MomentL10n.text("Alignment")) {
                Picker("Within row",selection:Binding(get:{recipe.clusterRowAlignment ?? .center},set:{recipe.clusterRowAlignment=$0})) {
                    Text("Top").tag(JournalRecipeGeometry.Alignment.top)
                    Text("Center").tag(JournalRecipeGeometry.Alignment.center)
                    Text("Bottom").tag(JournalRecipeGeometry.Alignment.bottom)
                }.pickerStyle(.segmented)
                Picker("Within column",selection:Binding(get:{recipe.clusterColumnAlignment ?? .center},set:{recipe.clusterColumnAlignment=$0})) {
                    Text("Left").tag(JournalRecipeGeometry.HorizontalAlignment.leading)
                    Text("Center").tag(JournalRecipeGeometry.HorizontalAlignment.center)
                    Text("Right").tag(JournalRecipeGeometry.HorizontalAlignment.trailing)
                }.pickerStyle(.segmented)
            }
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
        rebuilding=true
        startCluster(saved.settings)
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
                Button("Rebuild layout"){rebuilding=true;startCluster(source.frozenLayout?.settings)}
                    .frame(minHeight:44).accessibilityIdentifier("layout-rebuild")
            } else if eligibleCount>0 {
                templateMenu
                recipeControls
                if hasPreview {
                    LayoutGroupAdjustment(
                        horizontal:Binding(get:{Double(options.translation.width)},set:{value in adjustGroup{$0.translation.width=CGFloat(value)}}),
                        vertical:Binding(get:{Double(options.translation.height)},set:{value in adjustGroup{$0.translation.height=CGFloat(value)}}),
                        rotation:Binding(get:{options.groupRotation},set:{value in adjustGroup{$0.groupRotation=value}})
                    )
                }
            }
            if let error {
                Text(error).font(.caption2).foregroundStyle(.secondary)
                if recipeEnabled && options.composition != .stack {
                    Button(MomentL10n.text("Fit to paper")) {
                        options.groupScale=1
                        recipe.fitInset=48
                        recipe.size=0.75
                        commit(0)
                    }.frame(minHeight:44)
                }
            }
        }.foregroundStyle(theme.ink)
            .onChange(of:source){_,_ in
                guard eligibleCount>0 else{return}
                if recipeEnabled {commit(options.variant)}
                else if source.frozenLayout == nil && source.layoutApplied != true {startCluster()}
            }
            .onChange(of:recipe){_,_ in if recipeEnabled || !variantIDs.isEmpty {commit(options.variant)}}
            .onChange(of:canvasOptions){_,external in
                guard let external else{return}
                options.translation=external.translation
                options.groupScale=external.groupScale
                options.groupRotation=external.groupRotation
                options.selectedOrder=external.selectedOrder
            }
            .onAppear {
                if let external=canvasOptions,let saved=external.recipe {
                    options=external;recipe=saved;recipeEnabled=true;hasPreview=true
                    rebuilding=source.frozenLayout != nil || source.layoutApplied == true
                } else if source.frozenLayout == nil && source.layoutApplied != true {startCluster()}
            }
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


/// Identical controls for ordinary and calendar layout drafts; no model writes.
@MainActor struct LayoutGroupAdjustment:View {
    @Binding var horizontal:Double
    @Binding var vertical:Double
    @Binding var rotation:Double
    var body:some View {
        DisclosureGroup(MomentL10n.text("Move or rotate group")) {
            HStack {
                Button{vertical=max(-120,vertical-12)} label:{
                    Label(MomentL10n.text("Move layout up"),systemImage:"arrow.up")
                }.accessibilityIdentifier("layout-move-up")
                Button{vertical=min(120,vertical+12)} label:{
                    Label(MomentL10n.text("Move layout down"),systemImage:"arrow.down")
                }.accessibilityIdentifier("layout-move-down")
            }.frame(minHeight:44)
            Slider(value:$horizontal,in:-120...120){Text("Horizontal position")}.accessibilityIdentifier("layout-offset-x")
            Slider(value:$vertical,in:-120...120){Text("Vertical position")}.accessibilityIdentifier("layout-offset-y")
            Slider(value:$rotation,in:-90...90){Text("Rotate group")}.accessibilityIdentifier("layout-rotate-group")
        }.font(.caption)
    }
}


/// Shared logical controls; layout-specific feasibility limits are supplied by the caller.
@MainActor struct LayoutSpacingAdjustment:View {
    @Binding var size:Double
    @Binding var gapX:Double
    @Binding var gapY:Double
    @Binding var margin:Double
    @Binding var margins:JournalRecipeGeometry.Margins?
    let gapRange:ClosedRange<Double>
    private func edge(_ field:WritableKeyPath<JournalRecipeGeometry.Margins,Double>)->Binding<Double> {
        Binding(get:{(margins ?? .init(margin))[keyPath:field]},set:{value in
            var next=margins ?? .init(margin)
            next[keyPath:field]=value;margins=next
        })
    }
    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            Slider(value:$size,in:0.25...2.5){Text("Size")}.accessibilityIdentifier("recipe-size")
            Slider(value:Binding(get:{(gapX+gapY)/2},set:{gapX=$0;gapY=$0}),in:gapRange){Text("Spacing")}
                .accessibilityIdentifier("recipe-spacing")
            Slider(value:Binding(get:{margin},set:{margin=$0;margins=nil}),in:0...48){Text("Margin")}
                .accessibilityIdentifier("recipe-margin")
            DisclosureGroup(MomentL10n.text("Fine adjustments")) {
                Slider(value:$gapX,in:gapRange){Text("Column spacing")}.accessibilityIdentifier("recipe-column-spacing")
                Slider(value:$gapY,in:gapRange){Text("Row spacing")}.accessibilityIdentifier("recipe-row-spacing")
                Slider(value:edge(\.top),in:0...48){Text("Top")}
                Slider(value:edge(\.right),in:0...48){Text("Right")}
                Slider(value:edge(\.bottom),in:0...48){Text("Bottom")}
                Slider(value:edge(\.left),in:0...48){Text("Left")}
            }
        }.font(.caption)
    }
}
