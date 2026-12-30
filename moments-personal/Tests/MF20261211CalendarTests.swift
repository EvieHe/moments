import XCTest
import UIKit
@testable import MomentsPersonal

@MainActor
final class MF20261211CalendarTests:XCTestCase {
    func testRealDateSlotsAndStableAnchorsAcrossTimeZones() throws {
        for zone in ["Asia/Tokyo","America/New_York","Europe/London","Pacific/Auckland"] {
            var cal=Calendar(identifier:.gregorian);cal.timeZone=try XCTUnwrap(TimeZone(identifier:zone))
            for year in [2024,2025,2026,2028,2100] {
                for month in 1...12 {
                    let date=try XCTUnwrap(cal.date(from:DateComponents(year:year,month:month,day:15,hour:12)))
                    for kind in JournalCalendarRecipe.Kind.allCases {
                        let recipe=JournalCalendarRecipe(kind:kind,date:date,timeZone:cal.timeZone)
                        let decoded=try JSONDecoder().decode(JournalCalendarRecipe.self,from:JSONEncoder().encode(recipe))
                        XCTAssertEqual(decoded,recipe)
                        for ratio in JournalPaperRatio.allCases {
                            let slots=try XCTUnwrap(recipe.slots(in:ratio.extent))
                            let expected=kind == .year ? 12:kind == .week ? 7:(try XCTUnwrap(cal.range(of:.day,in:.month,for:date))).count
                            XCTAssertEqual(slots.count,expected)
                            XCTAssertEqual(Set(slots.map(\.key)).count,expected)
                            XCTAssertEqual(decoded.slots(in:ratio.extent),slots)
                            XCTAssertTrue(slots.allSatisfy{JournalRecipeGeometry.contains(ratio.extent,$0.frame)})
                            if kind == .week {XCTAssertEqual(Set(slots.map{$0.frame.midX}).count,1)}
                        }
                    }
                }
            }
        }
    }

    func testCalendarSaveReplaceUndoAndFrozenDateLabel() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Calendar",finish:.fine)
        let source=store.displayPage(day)
        let recipe=JournalCalendarRecipe(kind:.quiet,date:Date())
        let proposed=try store.calendarProposal(recipe,source:source,autoFill:false)
        XCTAssertEqual(store.displayPage(day),source)
        XCTAssertTrue(proposed.fitsPaper)
        try store.applyCalendarRecipe(recipe,source:source,day:day,autoFill:false)
        let before=store.displayPage(day)
        let slot=try XCTUnwrap(before.items.first{$0.calendarSlotDate != nil})
        let label=try XCTUnwrap(before.items.first{$0.calendarLabelDate==slot.calendarSlotDate})
        let format=UIGraphicsImageRendererFormat();format.scale=1
        let bytes=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:180,height:120),format:format).image {ctx in
            UIColor.brown.setFill();ctx.cgContext.fill(CGRect(x:0,y:0,width:180,height:120))
        }.pngData())
        store.beginHistory()
        try store.replacePhoto(bytes,objectID:slot.id,day:day)
        let filled=store.displayPage(day)
        let afterLabel=try XCTUnwrap(filled.items.first{$0.id==label.id})
        XCTAssertEqual(afterLabel.at,label.at)
        XCTAssertEqual(afterLabel.fontSize,label.fontSize)
        XCTAssertEqual(afterLabel.objectOpacity,0.4)
        XCTAssertEqual(filled.calendarSheet,recipe)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),filled)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),before)
    }

    func testCalendarPersistsTheExactApprovedTitleAndYearMonthFontNames() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Calendar typography",finish:.fine)
        let source=store.displayPage(day)
        for kind in JournalCalendarRecipe.Kind.allCases {
            let recipe=JournalCalendarRecipe(kind:kind,date:Date())
            let page=try store.calendarProposal(recipe,source:source,autoFill:false)
            let title=try XCTUnwrap(page.items.first{$0.calendarHeaderRole=="title"})
            XCTAssertEqual(title.fontPostScriptName,kind.titleFont)
            let subtitle=try XCTUnwrap(page.items.first{$0.calendarHeaderRole=="subtitle"})
            XCTAssertEqual(subtitle.fontPostScriptName,kind == .year ? "CourierNewPSMT":nil)
            let dateLabels=page.items.filter{$0.calendarLabelDate != nil}
            XCTAssertFalse(dateLabels.isEmpty)
            if kind == .year {
                XCTAssertEqual(Set(dateLabels.compactMap(\.fontPostScriptName)),["CourierNewPSMT"])
            } else {
                XCTAssertTrue(dateLabels.allSatisfy{$0.fontPostScriptName==nil})
            }
        }
    }

    func testSavedRecipeDefinitionsDoNotFollowDraftChanges() throws {
        var settings=JournalRecipeGeometry.Settings()
        settings.shape = .rounded;settings.aspect=4.0/3
        let saved=JournalSavedLayout(name:"Quiet grid",settings:settings)
        let member=UUID()
        let instance=JournalFrozenLayout(settings:settings,members:[member])
        settings.shape = .star;settings.aspect=1
        XCTAssertEqual(saved.settings.shape,.rounded)
        XCTAssertEqual(instance.settings.targetAspect,4.0/3)
        XCTAssertTrue(saved.valid);XCTAssertTrue(instance.valid)
        XCTAssertEqual(try JSONDecoder().decode(JournalFrozenLayout.self,from:JSONEncoder().encode(instance)),instance)
    }

    func testCalendarDraftCustomShapeKeepsDateAnchorsAndIdentity() throws {
        let seed=UUID(),paper=JournalPaperRatio.portrait.extent
        let original=JournalCalendarRecipe(kind:.quiet,date:Date())
        let base=try XCTUnwrap(original.slots(in:paper))
        for shape in JournalRecipeGeometry.Shape.allCases {
            var edited=original;edited.shape=shape;edited.aspect=4.0/3
            let slots=try XCTUnwrap(edited.slots(in:paper))
            XCTAssertEqual(slots.map(\.key),base.map(\.key))
            XCTAssertEqual(slots.map(\.labelCenter),base.map(\.labelCenter))
            for (a,b) in zip(slots,base) {
                XCTAssertTrue(JournalRecipeGeometry.contains(b.frame,a.frame))
                XCTAssertEqual(JournalDraftIdentity.id(seed:seed,key:a.key),JournalDraftIdentity.id(seed:seed,key:b.key))
            }
        }
    }

    func testNonemptyCalendarRebuildPreservesAuthoredLayersAndVisualMediaOrder() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Calendar",finish:.fine)
        let note=try store.addText("Keep this note",day:day)
        let format=UIGraphicsImageRendererFormat();format.scale=1
        let bytes=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:180,height:120),format:format).image {ctx in
            UIColor.brown.setFill();ctx.cgContext.fill(CGRect(x:0,y:0,width:180,height:120))
        }.pngData())
        let originalPhoto=try XCTUnwrap(store.keepPhotos([bytes],day:day).first)
        let source=store.displayPage(day),seed=UUID()
        let recipe=JournalCalendarRecipe(kind:.quiet,date:Date())
        let preview=try store.calendarProposal(recipe,source:source,autoFill:false,draftID:seed)
        try store.applyCalendarRecipe(recipe,source:source,day:day,autoFill:false,draftID:seed)
        let applied=store.displayPage(day)
        XCTAssertEqual(preview,applied)
        XCTAssertEqual(Array(applied.items.suffix(source.items.count)),source.items)
        let slot=try XCTUnwrap(applied.items.first{$0.calendarSlotDate != nil})
        try store.replacePhoto(bytes,objectID:slot.id,day:day)
        let before=store.displayPage(day)
        var next=recipe;next.shape = .rounded;next.aspect=4.0/3
        store.beginHistory()
        try store.applyCalendarRecipe(next,source:before,day:day,autoFill:false,rebuilding:true)
        let samePeriod=store.displayPage(day)
        XCTAssertEqual(samePeriod.items.first{$0.id==slot.id}?.calendarSlotDate,slot.calendarSlotDate)
        XCTAssertEqual(samePeriod.items.first{$0.id==slot.id}?.sticker,originalPhoto.sticker)
        XCTAssertEqual(samePeriod.items.first{$0.id==note.id},note)
        XCTAssertEqual(samePeriod.items.first{$0.id==originalPhoto.id},originalPhoto)
        let futureDate=try XCTUnwrap(recipe.calendar.date(byAdding:.month,value:1,to:try XCTUnwrap(recipe.date)))
        let future=JournalCalendarRecipe(kind:.quiet,date:futureDate,timeZone:recipe.calendar.timeZone)
        try store.applyCalendarRecipe(future,source:samePeriod,day:day,autoFill:false,rebuilding:true)
        let after=store.displayPage(day)
        let retained=try XCTUnwrap(after.items.first{$0.id==slot.id})
        let firstVisualSlot=try XCTUnwrap(future.slots(in:try XCTUnwrap(after.fixedBounds))?.first)
        XCTAssertEqual(retained.calendarSlotDate,firstVisualSlot.key)
        XCTAssertEqual(store.bytes(retained.sticker),bytes)
        XCTAssertEqual(after.items.first{$0.id==note.id},note)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),after)
        try store.undoEdit();XCTAssertEqual(store.displayPage(day),samePeriod)
        try store.undoEdit();XCTAssertEqual(store.displayPage(day),before)
    }

    func testSavedCalendarDefinitionsPersistAndAreIndependentOfPageUndo() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        let restoreRoot=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root);try? FileManager.default.removeItem(at:restoreRoot)}
        let store=PersonalStore(root:root),day=try store.createBook(name:"Calendar",finish:.fine)
        let original=JournalCalendarRecipe(kind:.week,date:Date())
        store.beginHistory()
        try store.applyCalendarRecipe(original,source:store.displayPage(day),day:day,autoFill:false)
        try store.saveCalendar(name:"Week template",recipe:original)
        let first=try XCTUnwrap(store.savedCalendars.first)
        var copy=first.recipe;copy.size=0.7;copy.shape = .circle
        try store.saveCalendar(name:"Copy",recipe:copy)
        try store.renameCalendar(first.id,name:"Week original")
        XCTAssertEqual(store.savedCalendars.first?.recipe,original)
        XCTAssertEqual(store.displayPage(day).calendarSheet,original)
        try store.undoEdit()
        XCTAssertNil(store.displayPage(day).calendarSheet)
        XCTAssertEqual(store.savedCalendars.count,2)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.savedCalendars,store.savedCalendars)
        let restored=PersonalStore(root:restoreRoot)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.savedCalendars,store.savedCalendars)
        try store.removeCalendar(first.id)
        XCTAssertEqual(store.savedCalendars.count,1)
        XCTAssertEqual(store.savedCalendars.first?.recipe,copy)
    }

    func testCalendarExplicitAssignmentPreservesDynamicStickerAndLeavesOtherMediaUnassigned() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Calendar",finish:.fine)
        var source=store.displayPage(day)
        let frameA=String(repeating:"a",count:64),frameB=String(repeating:"b",count:64)
        let still=String(repeating:"c",count:64),movie=String(repeating:"d",count:64)
        let dynamicID=UUID(),photoID=UUID(),liveID=UUID()
        var dynamic=PersonalLayer(id:dynamicID,sticker:frameA,at:.center,sourcePhoto:still)
        dynamic.stickerAspect=1.25
        dynamic.dynamicSticker=JournalDynamicSticker(frames:[frameA,frameB],fps:12,sourceMovie:movie)
        var photo=PersonalLayer(id:photoID,sticker:String(repeating:"e",count:64),
            at:LayerPoint(x:0.5,y:0.82),kind:.photo)
        photo.photoAspect=1
        var live=PersonalLayer(id:liveID,sticker:String(repeating:"f",count:64),at:.center,kind:.photo)
        live.photoAspect=1.4;live.photoMovie=movie
        source.items.append(contentsOf:[dynamic,photo,live])
        let recipe=JournalCalendarRecipe(kind:.quiet,date:Date())
        let paper=try XCTUnwrap(source.fixedBounds)
        let slots=try XCTUnwrap(recipe.slots(in:paper))
        let slot=try XCTUnwrap(slots.first),second=try XCTUnwrap(slots.dropFirst().first)
        let proposed=try store.calendarProposal(recipe,source:source,autoFill:false,
            assignments:[slot.key:dynamicID,second.key:liveID])
        let assigned=try XCTUnwrap(proposed.items.first{$0.id==dynamicID})
        XCTAssertEqual(assigned.calendarSlotDate,slot.key)
        XCTAssertTrue(assigned.isSticker)
        XCTAssertEqual(assigned.dynamicSticker,dynamic.dynamicSticker)
        XCTAssertEqual(proposed.items.filter{$0.id==dynamicID}.count,1)
        let assignedLive=try XCTUnwrap(proposed.items.first{$0.id==liveID})
        XCTAssertEqual(assignedLive.calendarSlotDate,second.key)
        XCTAssertTrue(assignedLive.isPhoto)
        XCTAssertEqual(assignedLive.photoMovie,movie)
        XCTAssertNil(proposed.items.first{$0.id==photoID}?.calendarSlotDate)
        XCTAssertTrue(proposed.items.contains(where:{$0.id==photoID}))
        XCTAssertEqual(Set(proposed.items.map(\.id)).count,proposed.items.count)
        XCTAssertThrowsError(try store.calendarProposal(recipe,source:source,autoFill:false,
            assignments:[slot.key:UUID()]))
        XCTAssertThrowsError(try store.calendarProposal(recipe,source:source,autoFill:false,
            assignments:[slot.key:dynamicID,second.key:dynamicID]))
    }

    func testCalendarAssignsAndPersistsRealDynamicStickerMedia() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Dynamic calendar media",finish:.fine)
        func png(_ color:UIColor)throws->Data {
            let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
            return try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:48,height:64),format:format).image {context in
                color.setFill();context.cgContext.fill(CGRect(x:4,y:4,width:40,height:56))
            }.pngData())
        }
        var movie=Data()
        func atom(_ type:String,payload:[UInt8]=[]) {
            let size=UInt32(payload.count+8)
            movie.append(UInt8((size>>24)&0xff));movie.append(UInt8((size>>16)&0xff))
            movie.append(UInt8((size>>8)&0xff));movie.append(UInt8(size&0xff))
            movie.append(contentsOf:type.utf8);movie.append(contentsOf:payload)
        }
        atom("ftyp");atom("moov");atom("mdat",payload:[0])
        XCTAssertTrue(PaperBackgroundAsset.validMovie(movie))
        let framesA=[try png(.red),try png(.orange)]
        let framesB=[try png(.blue),try png(.purple)]
        let stillA=try png(.yellow),stillB=try png(.green)
        let added=try store.keepDynamicStickers([
            DynamicStickerResult(frames:framesA,still:stillA,movie:movie,fps:2),
            DynamicStickerResult(frames:framesB,still:stillB,movie:movie,fps:2)
        ],day:day)
        XCTAssertEqual(added.count,2)
        let recipe=JournalCalendarRecipe(kind:.quiet,date:Date())
        let slots=try XCTUnwrap(recipe.slots(in:try XCTUnwrap(store.displayPage(day).fixedBounds)))
        try store.applyCalendarRecipe(recipe,source:store.displayPage(day),day:day,autoFill:false,
            assignments:[slots[0].key:added[0].id,slots[1].key:added[1].id])
        let page=store.displayPage(day)
        for (index,item) in added.enumerated() {
            let assigned=try XCTUnwrap(page.items.first{$0.id==item.id})
            XCTAssertEqual(assigned.calendarSlotDate,slots[index].key)
            XCTAssertLessThanOrEqual(assigned.logicalSize().width,slots[index].frame.width+0.001)
            XCTAssertLessThanOrEqual(assigned.logicalSize().height,slots[index].frame.height+0.001)
            XCTAssertGreaterThanOrEqual(assigned.displayScale,0.25)
            let sequence=try XCTUnwrap(assigned.dynamicSticker)
            XCTAssertEqual(sequence.frames.count,2)
            XCTAssertEqual(store.bytes(sequence.frames[0]),index==0 ? framesA[0]:framesB[0])
            XCTAssertEqual(store.bytes(sequence.frames[1]),index==0 ? framesA[1]:framesB[1])
            XCTAssertEqual(store.bytes(try XCTUnwrap(assigned.sourcePhoto)),index==0 ? stillA:stillB)
            let movieURL=try XCTUnwrap(store.paperMovieURL(try XCTUnwrap(sequence.sourceMovie)))
            XCTAssertEqual(try Data(contentsOf:movieURL),movie)
        }
        XCTAssertEqual(try store.cleanUnusedMedia(),0)
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.displayPage(day),page)
        for item in added {
            let sequence=try XCTUnwrap(reopened.displayPage(day).items.first{$0.id==item.id}?.dynamicSticker)
            XCTAssertEqual(reopened.bytes(sequence.frames[0]),store.bytes(sequence.frames[0]))
            XCTAssertEqual(try Data(contentsOf:try XCTUnwrap(reopened.paperMovieURL(try XCTUnwrap(sequence.sourceMovie)))),movie)
        }
    }

    func testCalendarDailyRepresentativeNeverGuessesAmongMultipleStickers() throws {
        let metadata=DailyPhotoMetadata.camera(at:.now,zone:.current)
        let first=DailyStickerRecord(id:UUID(),day:"2026-12-11",asset:String(repeating:"a",count:64),
            source:String(repeating:"c",count:64),recorded:.now,metadata:metadata)
        let second=DailyStickerRecord(id:UUID(),day:"2026-12-11",asset:String(repeating:"b",count:64),
            source:String(repeating:"c",count:64),recorded:.now,metadata:metadata)
        XCTAssertNil(JournalCalendarRecipe.resolveDailyRepresentative([first,second],representativeID:nil))
        XCTAssertEqual(JournalCalendarRecipe.resolveDailyRepresentative([first,second],representativeID:first.id),first)
        XCTAssertEqual(JournalCalendarRecipe.resolveDailyRepresentative([first],representativeID:nil),first)
        XCTAssertEqual(JournalCalendarRecipe.resolveDailyRepresentative([first],representativeID:UUID()),first)
    }

    func testStoreDailyRepresentativeUsesTheSameAmbiguityRuleAsCalendar() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=PersonalDay.today
        func png(_ color:UIColor)throws->Data {
            let format=UIGraphicsImageRendererFormat();format.scale=1
            return try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:24,height:24),format:format).image {context in
                color.setFill();context.cgContext.fill(CGRect(x:0,y:0,width:24,height:24))
            }.pngData())
        }
        // Use the same structurally valid ISO-BMFF fixture as the media suite;
        // keepDynamicStickers intentionally rejects malformed movie containers.
        var movie=Data()
        func atom(_ type:String,payload:[UInt8]=[]) {
            let size=UInt32(payload.count+8)
            movie.append(UInt8((size>>24)&0xff));movie.append(UInt8((size>>16)&0xff))
            movie.append(UInt8((size>>8)&0xff));movie.append(UInt8(size&0xff))
            movie.append(contentsOf:type.utf8);movie.append(contentsOf:payload)
        }
        atom("ftyp");atom("moov");atom("mdat",payload:[0])
        XCTAssertTrue(PaperBackgroundAsset.validMovie(movie))
        let stillA=try png(.red),stillB=try png(.blue)
        let results=[
            DynamicStickerResult(frames:[stillA,try png(.orange)],still:stillA,movie:movie,fps:2),
            DynamicStickerResult(frames:[stillB,try png(.green)],still:stillB,movie:movie,fps:2)
        ]
        _=try store.keepDynamicStickers(results,day:day,insertIntoPage:false,recordDaily:true)
        let records=store.dailyRecords(day)
        XCTAssertEqual(records.count,2)
        XCTAssertNil(store.dailyRepresentative(day))
        XCTAssertEqual(store.homeCalendarDailyMark(day)?.id,records.first?.id)
        XCTAssertNil(store.notebook.dailyRepresentatives?[day],"Home fallback must not write a template representative")
        let second=try XCTUnwrap(records.dropFirst().first)
        try store.setDailyRepresentative(second.id,day:day)
        XCTAssertEqual(store.dailyRepresentative(day)?.id,second.id)
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.dailyRecords(day).map { $0.id },records.map { $0.id })
        XCTAssertEqual(reopened.dailyRepresentative(day)?.id,second.id)
        XCTAssertEqual(reopened.homeCalendarDailyMark(day)?.id,second.id)
        try reopened.removeDailyRecords([second.id])
        XCTAssertEqual(reopened.homeCalendarDailyMark(day)?.id,records.first?.id)
        try reopened.removeDailyRecords(Set(records.map(\.id)))
        XCTAssertNil(reopened.homeCalendarDailyMark(day))
    }

    func testHomeCalendarMarkSurvivesBatchRecordingWithoutManualRepresentative() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=PersonalDay.today
        func prepared(_ color:UIColor)throws->JournalLayoutPreparedMedia {
            let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
            let data=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:40,height:40),format:format).image {context in
                color.setFill();context.cgContext.fillEllipse(in:CGRect(x:3,y:3,width:34,height:34))
            }.pngData())
            return .sticker(.still(original:data,cutout:data))
        }
        let first=try prepared(.red),second=try prepared(.blue),third=try prepared(.green)
        XCTAssertNil(store.homeCalendarDailyMark(day))
        XCTAssertEqual(try store.recordCreationStickers([first],day:day,metadata:[nil]),1)
        let initial=try XCTUnwrap(store.homeCalendarDailyMark(day))
        XCTAssertEqual(try store.recordCreationStickers([second,third],day:day,metadata:[nil,nil]),2)
        XCTAssertEqual(store.dailyRecords(day).count,3)
        XCTAssertEqual(store.homeCalendarDailyMark(day)?.id,initial.id)
        XCTAssertNil(store.dailyRepresentative(day))
        XCTAssertNil(store.notebook.dailyRepresentatives?[day])
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.homeCalendarDailyMark(day)?.id,initial.id)
        XCTAssertEqual(reopened.dailyRecords(day).count,3)
        // Library-only collection remains a separate explicit user intent.
        _=try reopened.collectCreationStickers([try prepared(.purple)],scope:nil,day:day)
        XCTAssertEqual(reopened.dailyRecords(day).count,3)
    }

    func testCalendarAssignmentPersistsAndKeepsVisualSlotsWithoutDuplication() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Calendar assignments",finish:.fine)
        func png(_ color:UIColor)throws->Data {
            let format=UIGraphicsImageRendererFormat();format.scale=1
            return try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:90,height:120),format:format).image {context in
                color.setFill();context.cgContext.fill(CGRect(x:0,y:0,width:90,height:120))
            }.pngData())
        }
        let images=[try png(.red),try png(.blue),try png(.green)]
        let media=try store.keepPhotos(images,day:day)
        let recipe=JournalCalendarRecipe(kind:.quiet,date:Date())
        let slots=try XCTUnwrap(recipe.slots(in:try XCTUnwrap(store.displayPage(day).fixedBounds)))
        let original=store.displayPage(day)
        try store.applyCalendarRecipe(recipe,source:original,day:day,autoFill:false,
            assignments:[slots[0].key:media[0].id,slots[1].key:media[1].id])
        let applied=store.displayPage(day)
        for (item,slot) in zip(media.prefix(2),slots.prefix(2)) {
            let value=try XCTUnwrap(applied.items.first{$0.id==item.id})
            XCTAssertEqual(value.calendarSlotDate,slot.key)
            XCTAssertEqual(value.sticker,item.sticker)
        }
        let free=try XCTUnwrap(applied.items.first{$0.id==media[2].id})
        XCTAssertNil(free.calendarSlotDate)
        let freePosition=free.at
        // A frozen calendar cannot be implicitly replaced by the initial setup path.
        XCTAssertThrowsError(try store.applyCalendarRecipe(recipe,source:applied,day:day,autoFill:false,
            assignments:[slots[0].key:media[2].id]))
        XCTAssertEqual(store.displayPage(day),applied)
        store.beginHistory()
        try store.applyCalendarRecipe(recipe,source:applied,day:day,autoFill:false,rebuilding:true,
            assignments:[slots[0].key:media[2].id])
        let swapped=store.displayPage(day)
        let replacement=try XCTUnwrap(swapped.items.first{$0.id==media[2].id})
        let returned=try XCTUnwrap(swapped.items.first{$0.id==media[0].id})
        XCTAssertEqual(replacement.calendarSlotDate,slots[0].key)
        XCTAssertEqual(replacement.sticker,media[2].sticker)
        XCTAssertNil(returned.calendarSlotDate)
        XCTAssertEqual(returned.at,freePosition)
        XCTAssertEqual(returned.sticker,media[0].sticker)
        XCTAssertEqual(swapped.items.first{$0.id==media[1].id}?.calendarSlotDate,slots[1].key)
        for index in media.indices {XCTAssertEqual(store.bytes(media[index].sticker),images[index])}
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),applied)
        for index in media.indices {XCTAssertEqual(store.bytes(media[index].sticker),images[index])}
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day),swapped)
        store.endHistory()
        for index in media.indices {XCTAssertEqual(store.bytes(media[index].sticker),images[index])}
        let nextDate=try XCTUnwrap(recipe.calendar.date(byAdding:.month,value:1,to:try XCTUnwrap(recipe.date)))
        let next=JournalCalendarRecipe(kind:.quiet,date:nextDate,timeZone:recipe.calendar.timeZone)
        let nextSlot=try XCTUnwrap(next.slots(in:try XCTUnwrap(swapped.fixedBounds))?.first)
        try store.applyCalendarRecipe(next,source:swapped,day:day,autoFill:false,rebuilding:true,
            assignments:[nextSlot.key:media[2].id])
        let rebuilt=store.displayPage(day)
        let moved=try XCTUnwrap(rebuilt.items.first{$0.id==media[2].id})
        let unassignedA=try XCTUnwrap(rebuilt.items.first{$0.id==media[0].id})
        let unassignedB=try XCTUnwrap(rebuilt.items.first{$0.id==media[1].id})
        XCTAssertEqual(moved.calendarSlotDate,nextSlot.key)
        XCTAssertEqual(moved.sticker,media[2].sticker)
        XCTAssertNil(unassignedA.calendarSlotDate)
        let secondSlot=try XCTUnwrap(next.slots(in:try XCTUnwrap(rebuilt.fixedBounds))?.dropFirst().first)
        XCTAssertEqual(unassignedB.calendarSlotDate,secondSlot.key)
        XCTAssertEqual(unassignedA.sticker,media[0].sticker)
        XCTAssertEqual(unassignedB.sticker,media[1].sticker)
        for item in media {XCTAssertEqual(rebuilt.items.filter{$0.id==item.id}.count,1)}
        XCTAssertEqual(try store.cleanUnusedMedia(),0)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.displayPage(day),rebuilt)
        for index in media.indices {XCTAssertEqual(reopened.bytes(media[index].sticker),images[index])}
    }

    func testCalendarRebuildKeepsVisualMediaInsteadOfDuplicateLegacyEmptyFrame() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Calendar",finish:.fine)
        let calendar=Calendar(identifier:.gregorian)
        let oldDate=try XCTUnwrap(calendar.date(from:DateComponents(year:2026,month:11,day:1,hour:12)))
        let nextDate=try XCTUnwrap(calendar.date(from:DateComponents(year:2026,month:12,day:1,hour:12)))
        let oldRecipe=JournalCalendarRecipe(kind:.quiet,date:oldDate)
        try store.applyCalendarRecipe(oldRecipe,source:store.displayPage(day),day:day,autoFill:false)
        var source=store.displayPage(day)
        let oldSlot=try XCTUnwrap(oldRecipe.slots(in:try XCTUnwrap(source.fixedBounds))?.first)
        let mediaID=UUID()
        var media=PersonalLayer(id:mediaID,sticker:String(repeating:"a",count:64),at:.center)
        media.calendarSlotDate=oldSlot.key
        source.items.append(media)
        let nextRecipe=JournalCalendarRecipe(kind:.quiet,date:nextDate)
        let target=try XCTUnwrap(nextRecipe.slots(in:try XCTUnwrap(source.fixedBounds))?.first)
        let assigned=try store.calendarProposal(nextRecipe,source:source,autoFill:false,
            rebuilding:true,assignments:[target.key:mediaID])
        let moved=try XCTUnwrap(assigned.items.first{$0.id==mediaID})
        XCTAssertEqual(moved.calendarSlotDate,target.key)
        XCTAssertEqual(assigned.items.filter{$0.id==mediaID}.count,1)
        let unassigned=try store.calendarProposal(nextRecipe,source:source,autoFill:false,rebuilding:true)
        let retained=try XCTUnwrap(unassigned.items.first{$0.id==mediaID})
        XCTAssertEqual(retained.calendarSlotDate,target.key)
        XCTAssertEqual(retained.sticker,media.sticker)
        XCTAssertEqual(unassigned.items.filter{$0.id==mediaID}.count,1)
    }

    func testCalendarRebuildSwapsOccupiedSlotMediaWithoutDeletingEitherItem() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Calendar",finish:.fine)
        var source=store.displayPage(day)
        let firstKey=String(repeating:"a",count:64),secondKey=String(repeating:"b",count:64)
        let still=String(repeating:"c",count:64),movie=String(repeating:"d",count:64)
        let oldID=UUID(),replacementID=UUID()
        var old=PersonalLayer(id:oldID,sticker:firstKey,at:LayerPoint(x:0.32,y:0.42),sourcePhoto:still)
        old.stickerAspect=1.1
        old.dynamicSticker=JournalDynamicSticker(frames:[firstKey,secondKey],fps:12,sourceMovie:movie)
        var replacement=PersonalLayer(id:replacementID,sticker:String(repeating:"e",count:64),
            at:LayerPoint(x:0.72,y:0.68),sourcePhoto:still)
        replacement.stickerAspect=0.9
        source.items.append(contentsOf:[old,replacement])
        let recipe=JournalCalendarRecipe(kind:.quiet,date:Date())
        let paper=try XCTUnwrap(source.fixedBounds)
        let slot=try XCTUnwrap(recipe.slots(in:paper)?.first)
        let initial=try store.calendarProposal(recipe,source:source,autoFill:false,assignments:[slot.key:oldID])
        let originalReplacementPosition=replacement.at
        let rebuilt=try store.calendarProposal(recipe,source:initial,autoFill:false,rebuilding:true,
            assignments:[slot.key:replacementID])
        let placed=try XCTUnwrap(rebuilt.items.first{$0.id==replacementID})
        let returned=try XCTUnwrap(rebuilt.items.first{$0.id==oldID})
        XCTAssertEqual(placed.calendarSlotDate,slot.key)
        XCTAssertEqual(returned.calendarSlotDate,nil)
        XCTAssertEqual(returned.at,originalReplacementPosition)
        XCTAssertEqual(returned.dynamicSticker,old.dynamicSticker)
        XCTAssertEqual(returned.sourcePhoto,old.sourcePhoto)
        XCTAssertEqual(rebuilt.items.filter{$0.id==oldID}.count,1)
        XCTAssertEqual(rebuilt.items.filter{$0.id==replacementID}.count,1)
        XCTAssertEqual(Set(rebuilt.items.map(\.id)).count,rebuilt.items.count)
    }


}


extension MF20261211CalendarTests {
    func testPeriodNavigationRetainsEditedMediaAndDeletedHeader() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Direct editing",finish:.fine)
        let date=try XCTUnwrap(Calendar(identifier:.gregorian).date(from:DateComponents(year:2026,month:5,day:15)))
        let recipe=JournalCalendarRecipe(kind:.quiet,date:date)
        try store.applyCalendarRecipe(recipe,source:store.displayPage(day),day:day,autoFill:false)
        let slot=try XCTUnwrap(store.displayPage(day).items.first{$0.calendarSlotDate != nil})
        let image=UIGraphicsImageRenderer(size:CGSize(width:120,height:100)).image {ctx in
            UIColor.blue.setFill();ctx.cgContext.fill(CGRect(x:0,y:0,width:120,height:100))
        }
        try store.replacePhoto(try XCTUnwrap(image.pngData()),objectID:slot.id,day:day)
        let baseline=store.displayPage(day)
        let original=try XCTUnwrap(baseline.items.first{$0.id==slot.id})
        let revised=try PaperPairGeometry.transformed(baseline,ids:[slot.id],anchor:CGPoint(x:original.at.x*340,y:original.at.y*340),factor:0.75,rotation:0.1,translation:.zero)
        try store.applySelectionTransform(revised,source:baseline,ids:[slot.id],day:day)
        let title=try XCTUnwrap(store.displayPage(day).items.first{$0.calendarHeaderRole=="title"})
        try store.remove(title.id,day:day)
        let before=store.displayPage(day)
        let authored=try XCTUnwrap(before.items.first{$0.id==slot.id})
        XCTAssertEqual(authored.calendarGeometryEdited,true)
        store.beginHistory()
        try store.navigateCalendar(day,delta:1)
        let next=store.displayPage(day)
        let retained=try XCTUnwrap(next.items.first{$0.id==slot.id})
        XCTAssertEqual(retained.at,authored.at)
        XCTAssertEqual(retained.scale,authored.scale)
        XCTAssertEqual(retained.angle,authored.angle)
        XCTAssertEqual(retained.crop,authored.crop)
        XCTAssertEqual(retained.sticker,authored.sticker)
        XCTAssertFalse(next.items.contains{$0.calendarHeaderRole=="title"})
        XCTAssertNotEqual(next.calendarSheet,before.calendarSheet)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),before)
    }
}
