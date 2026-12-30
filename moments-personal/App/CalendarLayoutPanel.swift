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
    let stage:(JournalCalendarRecipe,Bool,PersonalPage,UUID,[String:UUID],Set<UUID>)->Void
    let discard:()->Void
    let chooseMedia:()->Void
    @State private var recipe=JournalCalendarRecipe(kind:.quiet,date:.now)
    @State private var period=Date()
    var selectedIDs:Set<UUID>?=nil
    var selectedOrder:[UUID]?=nil
    var canvasTransform:JournalCalendarRecipe.DraftTransform?=nil
    var canvasRecipe:JournalCalendarRecipe?=nil
    var canvasAssignments:[String:UUID]?=nil
    var canvasOverflowIDs:Set<UUID>?=nil
    @State private var overflowIDs:Set<UUID>=[]
    @State private var previousSlotOrder:[String]=[]
    var canvasDraftID:UUID?=nil
    var previewImage:((String)->UIImage?)?=nil
    private let autoFill=false
    @State private var manualAssignments=false
    @State private var started=false
    @State private var initialized=false
    @State private var splitGap=false
    @State private var splitMargins=false
    @State private var draftID=UUID()
    @State private var assignments:[String:UUID]=[:]
    @State private var error:String?
    @State private var lastValidTransform:JournalCalendarRecipe.DraftTransform?
    private enum TemplateAction {case save,rename(UUID)}
    @State private var templateAction:TemplateAction?
    @State private var templateName=""
    private func load(_ definition:JournalSavedCalendar) {
        recipe=definition.recipe
        period=recipe.date ?? .now
        manualAssignments=false;assignments=[:];overflowIDs=[];previousSlotOrder=[]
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
    private func draftTransform(_ key:WritableKeyPath<JournalCalendarRecipe.DraftTransform,Double>)->Binding<Double> {
        Binding(get:{(recipe.draftTransform ?? .init())[keyPath:key]},set:{value in
            var next=recipe.draftTransform ?? .init()
            next[keyPath:key]=value
            recipe.draftTransform=next
        })
    }
    private var slots:[JournalCalendarRecipe.Slot] {
        guard let paper=source.fixedBounds else{return []}
        return recipe.slots(in:paper) ?? []
    }
    private var unassignedMedia:[PersonalLayer] {
        source.retainedItems.filter { item in
            item.hasMedia && !item.isEmptyPhotoFrame && item.locked != true &&
                (rebuilding || item.calendarSlotDate==nil) && item.calendarLabelDate==nil && item.calendarHeaderRole==nil
        }
    }
    private func slotLabel(_ key:String)->String {slots.first{$0.key==key}?.label ?? key}
    @ViewBuilder
    private func mediaThumbnail(_ key:String,size:CGFloat,fallback:String)->some View {
        if let image=previewImage?(key) ?? store.cachedPaperImage(key) {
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
                    Text("Unassigned media · \(unassignedMedia.count)").font(.caption)
                    Text("Choose a date slot for existing photos or stickers. Items left unassigned stay on the paper. Replacing an occupied slot swaps its previous media to the selected item's former position.")
                        .font(.caption2).foregroundStyle(.secondary)
                    ScrollView(.horizontal) {
                        HStack(spacing:7) {
                            ForEach(unassignedMedia) { item in
                                let assigned=assignments.first(where:{$0.value==item.id})?.key
                                Menu {
                                    ForEach(slots,id:\.key) { slot in
                                        Button("Assign to \(slot.label)") {
                                            manualAssignments=true
                                            assignments=PersonalStore.calendarDraftAssignments(assignments,moving:item.id,to:slot.key)
                                            overflowIDs.remove(item.id)
                                            preview()
                                        }
                                    }
                                    if let assigned {
                                        Button("Unassign",role:.destructive) {
                                            manualAssignments=true
                                            assignments.removeValue(forKey:assigned)
                                            overflowIDs.remove(item.id)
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
                                    .accessibilityLabel("Assign \(item.isSticker ? "sticker":"photo") to a calendar date")
                            }
                        }
                    }.scrollIndicators(.hidden)
                }
            }
        }
    }
    private func preview() {
        guard started else{return}
        do {
            let nextKeys=slots.map(\.key)
            let ids=Set(unassignedMedia.map(\.id))
            overflowIDs.formIntersection(ids)
            if !manualAssignments && (!rebuilding || selectedIDs != nil) {
                let onPaperIDs=Set(source.items.map(\.id))
                // The shelf is opt-in; a new layout must not silently consume retained private media.
                let media=unassignedMedia.filter{onPaperIDs.contains($0.id) && (selectedIDs?.contains($0.id) ?? true)}
                let ids=media.map(\.id)
                let supplied=(selectedOrder ?? []).filter{ids.contains($0)}
                let order=supplied+ids.filter{!supplied.contains($0)}
                assignments=Dictionary(uniqueKeysWithValues:zip(nextKeys,order))
                overflowIDs=Set(order.dropFirst(nextKeys.count))
            } else if !previousSlotOrder.isEmpty && previousSlotOrder != nextKeys {
                var remapped:[String:UUID]=[:]
                for (index,key) in previousSlotOrder.enumerated() {
                    guard let item=assignments[key],ids.contains(item) else{continue}
                    if nextKeys.indices.contains(index) {remapped[nextKeys[index]]=item}
                    else {overflowIDs.insert(item)}
                }
                let vacant=nextKeys.filter{remapped[$0]==nil}
                let ordered=source.retainedItems.map(\.id).filter{overflowIDs.contains($0)}
                for (key,id) in zip(vacant,ordered) {
                    remapped[key]=id;overflowIDs.remove(id)
                }
                assignments=remapped
            }
            let validKeys=Set(nextKeys)
            assignments=assignments.filter{validKeys.contains($0.key) && ids.contains($0.value)}
            overflowIDs.subtract(assignments.values)
            previousSlotOrder=nextKeys
            let page=try store.calendarProposal(recipe,source:source,autoFill:autoFill,rebuilding:rebuilding,draftID:draftID,assignments:assignments,overflowIDs:overflowIDs)
            stage(recipe,autoFill,page,draftID,assignments,overflowIDs)
            lastValidTransform=recipe.draftTransform
            error=nil
        } catch {
            if recipe.draftTransform != lastValidTransform {recipe.draftTransform=lastValidTransform}
            self.error=error.localizedDescription
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:5) {
            templateMenu
            if rebuilding {
                Text(MomentL10n.text("Off-paper media")+" · "+String(source.offPaperMedia.count)).font(.caption2).foregroundStyle(.secondary)
            } else if !source.items.isEmpty {
                Text("Media follows layer order. Extra items stay on the page.").font(.caption2).foregroundStyle(.secondary)
            }
            ScrollView(.horizontal) {
                HStack(spacing:6) {
                    ForEach(JournalCalendarRecipe.Kind.allCases) {kind in
                        Button {
                            recipe=JournalCalendarRecipe(kind:kind,date:period);started=true;preview()
                        } label:{
                            Text(MomentL10n.text(kind.rawValue)).font(.caption).padding(.horizontal,10)
                                .frame(minHeight:44).studioIndicator(recipe.kind==kind,ink:ink)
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
            DisclosureGroup {
                assignmentControls
            } label:{
                HStack {
                    Text(MomentL10n.text("Choose media"))
                    Spacer()
                    Text("\(assignments.count) / \(slots.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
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
            LayoutSpacingAdjustment(size:Binding(get:{recipe.draftTransform?.scale ?? 1},set:{value in
                var next=recipe.draftTransform ?? .init();next.scale=value
                recipe.draftTransform=next;preview()
            }),gapX:$recipe.gapX,gapY:$recipe.gapY,
                margin:$recipe.margin,margins:$recipe.margins,gapRange:0...30)
            if started {
                LayoutGroupAdjustment(horizontal:draftTransform(\.dx),vertical:draftTransform(\.dy),rotation:draftTransform(\.rotation))
            }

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
            .onChange(of:canvasOverflowIDs){_,value in
                if let value,value != overflowIDs {overflowIDs=value}
            }
            .onChange(of:canvasAssignments){_,value in
                guard let value,value != assignments else{return}
                assignments=value;manualAssignments=true
            }
            .onChange(of:canvasTransform){_,value in
                guard let value,recipe.draftTransform != value else{return}
                recipe.draftTransform=value
            }
            .onAppear {
                guard !initialized else{return}
                initialized=true
                if let external=canvasRecipe,let id=canvasDraftID {
                    recipe=external;period=external.date ?? .now;draftID=id
                    assignments=canvasAssignments ?? [:];overflowIDs=canvasOverflowIDs ?? []
                    previousSlotOrder=slots.map(\.key);manualAssignments=true;started=true
                } else if rebuilding,let previous=source.calendarSheet {
                    recipe=previous;period=previous.date ?? .now
                } else if !unassignedMedia.isEmpty {started=true;preview()}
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
