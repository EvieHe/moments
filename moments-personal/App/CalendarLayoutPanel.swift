import SwiftUI

/// A calendar is a normal journal layout, not a separate demo. Until Start
/// calendar is pressed, merely opening the Layout panel changes no data.
@MainActor
struct CalendarLayoutPanel:View {
    let source:PersonalPage
    let store:PersonalStore
    let ink:Color
    let stage:(JournalCalendarRecipe,Bool,PersonalPage)->Void
    let discard:()->Void
    let chooseMedia:()->Void
    @State private var recipe=JournalCalendarRecipe(kind:.quiet,date:.now)
    @State private var period=Date()
    @State private var autoFill=true
    @State private var started=false
    @State private var error:String?
    private func preview() {
        guard started else{return}
        do {let page=try store.calendarProposal(recipe,source:source,autoFill:autoFill);stage(recipe,autoFill,page);error=nil}
        catch {self.error=error.localizedDescription;discard()}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:5) {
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
                .onChange(of:period){_,value in
                    let next=JournalCalendarRecipe(kind:recipe.kind,date:value)
                    recipe.year=next.year;recipe.month=next.month;recipe.day=next.day;preview()
                }
            Toggle("Fill unambiguous daily photos",isOn:$autoFill).font(.caption)
                .onChange(of:autoFill){_,_ in preview()}
            HStack {
                Text("Size").font(.caption)
                Slider(value:$recipe.size,in:0.45...1,onEditingChanged:{active in if !active {preview()}})
                Text("\(Int(recipe.size*100))%").font(.caption2)
            }
            HStack {
                Text("Margin").font(.caption)
                Slider(value:$recipe.margin,in:0...48,onEditingChanged:{active in if !active {preview()}})
            }
            if recipe.kind != .blue {
                HStack {Text("Horizontal gap").font(.caption);Slider(value:$recipe.gapX,in:0...30,onEditingChanged:{active in if !active {preview()}})}
                HStack {Text("Vertical gap").font(.caption);Slider(value:$recipe.gapY,in:0...30,onEditingChanged:{active in if !active {preview()}})}
            }
            Text("Preview uses plain paper and available local fonts. Final background and exact licensed title font are not included.").font(.caption2).foregroundStyle(.secondary)
            if let error {Text(error).font(.caption2).foregroundStyle(.secondary)}
            HStack {
                if started {
                    Button("Discard",role:.cancel){started=false;discard()}.frame(minHeight:44)
                } else {
                    Button("Start calendar"){started=true;preview()}.frame(minHeight:44)
                }
                Spacer()
                Button("Choose media"){started=false;discard();chooseMedia()}.frame(minHeight:44)
            }.font(.caption)
        }.foregroundStyle(ink)
    }
}
