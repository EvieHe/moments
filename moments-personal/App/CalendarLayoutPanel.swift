import SwiftUI
import UIKit

/// A calendar is a normal journal layout, not a separate demo. Until Start
/// calendar is pressed, merely opening the Layout panel changes no data.
@MainActor
struct CalendarLayoutPanel:View {
    let source:PersonalPage
    let store:PersonalStore
    let ink:Color
    var rebuilding=false
    let stage:(JournalCalendarRecipe,Bool,PersonalPage,UUID,[String:UUID])->Void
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
    @State private var assignments:[String:UUID]=[:]
    @State private var error:String?
    private enum TemplateAction {case save,rename(UUID)}
    private struct RepresentativeChoice:Identifiable {
        let slot:JournalCalendarRecipe.Slot
        let records:[DailyStickerRecord]
        var id:String {slot.key}
    }
    @State private var templateAction:TemplateAction?
    @State private var templateName=""
    private func load(_ definition:JournalSavedCalendar) {
        recipe=definition.recipe
        period=recipe.date ?? .now
        assignments=[:]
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
    private var slots:[JournalCalendarRecipe.Slot] {
        guard let paper=source.fixedBounds else{return []}
        return recipe.slots(in:paper) ?? []
    }
    private var unassignedMedia:[PersonalLayer] {
        let keys=Set(slots.map(\.key))
        return source.items.filter { item in
            let dateIsAvailable=item.calendarSlotDate.map{rebuilding && !keys.contains($0)} ?? true
            return item.hasMedia && !item.isEmptyPhotoFrame && item.locked != true &&
                dateIsAvailable && item.calendarLabelDate==nil && item.calendarHeaderRole==nil
        }
    }
    private var representativeChoices:[RepresentativeChoice] {
        guard recipe.kind != .year else{return []}
        return slots.compactMap { slot in
            let records=store.dailyRecords(slot.key)
            return records.count>1 ? RepresentativeChoice(slot:slot,records:records):nil
        }
    }
    private func slotLabel(_ key:String)->String {slots.first{$0.key==key}?.label ?? key}
    @ViewBuilder
    private func mediaThumbnail(_ key:String,size:CGFloat,fallback:String)->some View {
        if let image=store.cachedPaperImage(key) {
            Image(uiImage:image).resizable().scaledToFill()
                .frame(width:size,height:size).clipped()
                .clipShape(RoundedRectangle(cornerRadius:8))
        } else {
            Image(systemName:fallback).font(.system(size:size*0.34,weight:.medium))
                .frame(width:size,height:size)
                .background(ink.opacity(0.08),in:RoundedRectangle(cornerRadius:8))
        }
    }
    private var assignmentControls:some View {
        Group {
            if !unassignedMedia.isEmpty {
                VStack(alignment:.leading,spacing:5) {
                    Text("Unassigned media · \\(unassignedMedia.count)").font(.caption)
                    Text("Choose a date slot for existing photos or stickers. Items left unassigned stay on the paper. Replacing an occupied slot swaps its previous media to the selected item's former position.")
                        .font(.caption2).foregroundStyle(.secondary)
                    ScrollView(.horizontal) {
                        HStack(spacing:7) {
                            ForEach(unassignedMedia) { item in
                                let assigned=assignments.first(where:{$0.value==item.id})?.key
                                Menu {
                                    ForEach(slots,id:\.key) { slot in
                                        Button("Assign to \\(slot.label)") {
                                            var next=assignments.filter { $0.value != item.id }.reduce(into:[String:UUID]()) { result,pair in result[pair.key]=pair.value }
                                            next[slot.key]=item.id
                                            assignments=next
                                            preview()
                                        }
                                    }
                                    if let assigned {
                                        Button("Unassign",role:.destructive) {
                                            assignments.removeValue(forKey:assigned)
                                            preview()
                                        }
                                    }
                                } label: {
                                    HStack(spacing:8) {
                                        ZStack(alignment:.topTrailing) {
                                            mediaThumbnail(item.sticker,size:48,fallback:item.isSticker ? "sparkles":"photo")
                                            if assigned != nil {
                                                Image(systemName:"checkmark.circle.fill")
                                                    .font(.system(size:13)).symbolRenderingMode(.palette)
                                                    .foregroundStyle(.white,.green)
                                                    .offset(x:3,y:-3)
                                            }
                                        }
                                        VStack(alignment:.leading,spacing:3) {
                                            Text(item.isSticker ? "Sticker":"Photo").font(.caption.weight(.medium))
                                            Text(assigned.map(slotLabel) ?? "Unassigned")
                                                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                    }
                                    .padding(6).frame(minWidth:112,minHeight:60,alignment:.leading)
                                    .background(ink.opacity(assigned == nil ? 0.06:0.14),in:RoundedRectangle(cornerRadius:11))
                                }.buttonStyle(.plain)
                                    .accessibilityLabel("Assign \\(item.isSticker ? "sticker":"photo") to a calendar date")
                            }
                        }
                    }.scrollIndicators(.hidden)
                }
            }
        }
    }
    private var representativeControls:some View {
        Group {
            if !representativeChoices.isEmpty {
                VStack(alignment:.leading,spacing:5) {
                    Text("Choose representatives for dates with multiple stickers").font(.caption)
                    Text("This selection is also used by the daily collection.")
                        .font(.caption2).foregroundStyle(.secondary)
                    ForEach(representativeChoices) { choice in
                        Menu {
                            ForEach(Array(choice.records.enumerated()),id:\.element.id) { index,record in
                                Button {
                                    do {try store.setDailyRepresentative(record.id,day:choice.slot.key);preview()}
                                    catch {self.error=error.localizedDescription}
                                } label: {
                                    HStack(spacing:9) {
                                        mediaThumbnail(record.asset,size:38,fallback:"sparkles")
                                        Text("Sticker \\(index+1)").font(.caption)
                                        Spacer()
                                        if store.notebook.dailyRepresentatives?[choice.slot.key]==record.id {
                                            Image(systemName:"checkmark.circle.fill").foregroundStyle(.tint)
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack {
                                Text(choice.slot.label).font(.caption)
                                Spacer()
                                Text("\\(choice.records.count) choices").font(.caption2).foregroundStyle(.secondary)
                            }.frame(minHeight:38)
                        }
                    }
                }
            }
        }
    }
    private func preview() {
        guard started else{return}
        do {
            let validKeys=Set(slots.map(\.key))
            let filtered=assignments.reduce(into:[String:UUID]()) { result,pair in
                if validKeys.contains(pair.key) {result[pair.key]=pair.value}
            }
            if filtered != assignments {assignments=filtered}
            let page=try store.calendarProposal(recipe,source:source,autoFill:autoFill,rebuilding:rebuilding,draftID:draftID,assignments:assignments)
            stage(recipe,autoFill,page,draftID,assignments)
            error=nil
        } catch {self.error=error.localizedDescription;discard()}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:5) {
            templateMenu
            if rebuilding {
                Text("Matching dates keep their media. Items outside the new period remain on the paper and can be assigned to new slots below.").font(.caption2).foregroundStyle(.secondary)
            } else if !source.items.isEmpty {
                Text("Existing artwork stays in place. Assign existing media to dates below or leave it on the paper.").font(.caption2).foregroundStyle(.secondary)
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
            Toggle("Fill unambiguous daily stickers",isOn:$autoFill).font(.caption)
                .onChange(of:autoFill){_,_ in preview()}
            assignmentControls
            representativeControls
            if recipe.kind == .year && autoFill {
                Text("Year slots are filled manually so no month receives an arbitrary photo.").font(.caption2).foregroundStyle(.secondary)
            }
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
