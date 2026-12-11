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
}
