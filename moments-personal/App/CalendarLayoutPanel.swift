import SwiftUI

/// A calendar is a normal journal layout, not a separate demo. Until Start
/// calendar is pressed, merely opening the Layout panel changes no data.
@MainActor
struct CalendarLayoutPanel:View {
    let source:PersonalPage
    let store:PersonalStore
    let ink:Color
    var rebuilding=false
    let stage:(JournalCalendarRecipe,Bool,PersonalPage,UUID)->Void
    let discard:()->Void
    let chooseMedia:()->Void
    @State private var recipe=JournalCalendarRecipe(kind:.quiet,date:.now)
    @State private var period=Date()
    @State private var autoFill=true
    @State private var started=false
    @State private var initialized=false
    @State private var splitGap=false
    @State private var splitMargins=false
    @State private var draftID=UUID()
    @State private var error:String?
    private enum TemplateAction {case save,rename(UUID)}
    @State private var templateAction:TemplateAction?
    @State private var templateName=""
    private func load(_ definition:JournalSavedCalendar) {
        recipe=definition.recipe
        period=recipe.date ?? .now
        started=true
        preview()
    }
    private var templateMenu:some View {
        Menu {
            if started && error==nil {
                Button("Save as template"){templateName="";templateAction = .save}
            }
            ForEach(store.savedCalendars) {saved in
                Menu(saved.name) {
                    Button("Use template"){load(saved)}
                    Button("Copy to draft"){load(saved)}
                    Button("Rename"){templateName=saved.name;templateAction = .rename(saved.id)}
                    Button("Delete",role:.destructive){do {try store.removeCalendar(saved.id)}catch {self.error=error.localizedDescription}}
                }
            }
        } label:{Label("My templates",systemImage:"square.grid.2x2").font(.caption).frame(minHeight:44)}
    }
    private func edgeMargin(_ title:String,keyPath:WritableKeyPath<JournalRecipeGeometry.Margins,Double>)->some View {
        HStack {
            Text(title).font(.caption)
            Slider(value:Binding(get:{(recipe.margins ?? .init(recipe.margin))[keyPath:keyPath]},set:{value in
                var next=recipe.margins ?? .init(recipe.margin)
                next[keyPath:keyPath]=value;recipe.margins=next
            }),in:0...48)
        }
    }
    private func preview() {
        guard started else{return}
        do {let page=try store.calendarProposal(recipe,source:source,autoFill:autoFill,rebuilding:rebuilding,draftID:draftID);stage(recipe,autoFill,page,draftID);error=nil}
        catch {self.error=error.localizedDescription;discard()}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:5) {
            templateMenu
            if rebuilding {
                Text("Matching dates keep their media. Photos outside the new period remain on the paper as unassigned items.").font(.caption2).foregroundStyle(.secondary)
            } else if !source.items.isEmpty {
                Text("Existing artwork stays in place. New date slots are added behind it.").font(.caption2).foregroundStyle(.secondary)
            }
            ScrollView(.horizontal) {
                HStack(spacing:6) {
                    ForEach(JournalCalendarRecipe.Kind.allCases) {kind in
                        Button {
                            recipe=JournalCalendarRecipe(kind:kind,date:period);started=true;preview()
                        } label:{
                            Text(MomentL10n.text(kind.rawValue)).font(.caption).padding(.horizontal,10)
                                .frame(minHeight:44).background(ink.opacity(recipe.kind==kind ? 0.14:0.04),in:Capsule())
                        }.buttonStyle(.plain).accessibilityAddTraits(recipe.kind==kind ? .isSelected:[])
                    }
                }
            }.scrollIndicators(.hidden)
            DatePicker("Period",selection:$period,displayedComponents:.date)
                .datePickerStyle(.compact).font(.caption)
                .environment(\.timeZone,TimeZone(identifier:recipe.timeZoneID) ?? .current)
                .onChange(of:period){_,value in
                    let next=JournalCalendarRecipe(kind:recipe.kind,date:value,timeZone:TimeZone(identifier:recipe.timeZoneID) ?? .current)
                    recipe.year=next.year;recipe.month=next.month;recipe.day=next.day;preview()
                }
            Toggle("Fill unambiguous daily photos",isOn:$autoFill).font(.caption)
                .onChange(of:autoFill){_,_ in preview()}
            Menu {
                Button("Template default"){recipe.shape=nil;recipe.aspect=nil;recipe.corner=nil;preview()}
                ForEach(JournalRecipeGeometry.Shape.allCases.filter{$0 != .natural},id:\.self) {shape in
                    Button(shape.rawValue){recipe.shape=shape;preview()}
                }
            } label:{Label(recipe.shape?.rawValue ?? "Template default",systemImage:"square.on.circle").font(.caption).frame(minHeight:44)}
            if recipe.shape == .rectangle || recipe.shape == .rounded {
                HStack {
                    Text("Ratio").font(.caption)
                    Slider(value:Binding(get:{recipe.aspect ?? 1},set:{recipe.aspect=$0}),in:0.25...4,onEditingChanged:{active in if !active {preview()}})
                    Text(String(format:"%.2f",recipe.aspect ?? 1)).font(.caption2.monospacedDigit())
                }
            }
            if recipe.shape == .rounded {
                HStack {
                    Text("Corner").font(.caption)
                    Slider(value:Binding(get:{recipe.corner ?? 0.15},set:{recipe.corner=$0}),in:0...0.5,onEditingChanged:{active in if !active {preview()}})
                }
            }
            HStack {
                Text("Size").font(.caption)
                Slider(value:$recipe.size,in:0.45...1,onEditingChanged:{active in if !active {preview()}})
                Text("\(Int(recipe.size*100))%").font(.caption2)
            }
            HStack {
                Text("Margin").font(.caption)
                Slider(value:Binding(get:{recipe.margin},set:{recipe.margin=$0;recipe.margins=nil}),in:0...48)
                Button("More"){splitMargins.toggle()}.font(.caption2).frame(minHeight:44)
            }
            if splitMargins || recipe.margins != nil {
                edgeMargin("Top",keyPath:\.top)
                edgeMargin("Right",keyPath:\.right)
                edgeMargin("Bottom",keyPath:\.bottom)
                edgeMargin("Left",keyPath:\.left)
            }
            HStack {
                Text("Gap").font(.caption)
                Slider(value:Binding(get:{(recipe.gapX+recipe.gapY)/2},set:{recipe.gapX=$0;recipe.gapY=$0}),in:0...30)
                Button("More"){splitGap.toggle()}.font(.caption2).frame(minHeight:44)
            }
            if splitGap || recipe.gapX != recipe.gapY {
                HStack {Text("Horizontal").font(.caption);Slider(value:$recipe.gapX,in:0...30)}
                HStack {Text("Vertical").font(.caption);Slider(value:$recipe.gapY,in:0...30)}
            }
            Text("Preview uses plain paper and available local fonts. Final background and exact licensed title font are not included.").font(.caption2).foregroundStyle(.secondary)
            if let error {Text(error).font(.caption2).foregroundStyle(.secondary)}
            HStack {
                if started {
                    Button("Discard",role:.cancel){started=false;discard()}.frame(minHeight:44)
                } else {
                    Button(rebuilding ? "Preview rebuild":"Start calendar"){started=true;preview()}.frame(minHeight:44)
                }
                Spacer()
                Button(source.items.isEmpty ? "Choose media":"Back to layouts"){started=false;discard();chooseMedia()}.frame(minHeight:44)
            }.font(.caption)
        }.foregroundStyle(ink)
            .onChange(of:recipe){_,_ in if started {preview()}}
            .onAppear {
                guard !initialized else{return}
                initialized=true
                if rebuilding,let previous=source.calendarSheet {
                    recipe=previous;period=previous.date ?? .now
                }
            }
            .alert("Template name",isPresented:Binding(get:{templateAction != nil},set:{if !$0 {templateAction=nil}})) {
                TextField("Name",text:$templateName)
                Button("Save") {
                    do {
                        switch templateAction {
                        case .save:try store.saveCalendar(name:templateName,recipe:recipe)
                        case .rename(let id):try store.renameCalendar(id,name:templateName)
                        case nil:break
                        }
                        error=nil
                    } catch {self.error=error.localizedDescription}
                    templateAction=nil
                }
                Button("Cancel",role:.cancel){templateAction=nil}
            }
    }
}
