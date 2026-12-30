import XCTest
import UIKit
@testable import MomentsPersonal

final class TimePrintTests:XCTestCase {
    @MainActor func testGalleryAndArtwork() throws {
        let gallery=MomentTemplate.gallery()
        XCTAssertEqual(Set(gallery.map(\.catalogID)).count,gallery.count)
        XCTAssertEqual(gallery.filter{ $0.timePrint != nil }.count,4)
        XCTAssertEqual(gallery.filter{ $0.noelID != nil }.count,31)
        for style in JournalCalendarRecipe.Print.allCases {
            for variant in ["portrait","tall","square","sample"] {
                XCTAssertNotNil(style.image(variant),style.rawValue+variant)
            }
        }
        for font in ["Newsreader-Regular","Newsreader-ExtraBold","Licorice-Regular","D-DIN","DMSans-Regular","DMMono-Regular","Fraunces-Regular"] {
            XCTAssertNotNil(UIFont(name:font,size:18),font)
        }
        let busy=try XCTUnwrap(gallery.first{$0.petLife == .busyDay})
        let plan=busy.routes([true,true,true],available:Array(0..<12))
        XCTAssertEqual(plan,[0:0,1:4,2:8])
        XCTAssertTrue(StudioCatalogCategory.pets.includes(busy))
        XCTAssertFalse(StudioCatalogCategory.life.includes(busy))
        let december=try XCTUnwrap(gallery.first{$0.noelID == "noel-21"})
        XCTAssertTrue(StudioCatalogCategory.christmas.includes(december))
        XCTAssertTrue(StudioCatalogCategory.calendar.includes(december))
    }

    @MainActor func testDatesAndReopen() throws {
        let cal=MomentTemplate.calendar
        for (year,month,days) in [(2024,2,29),(2026,2,28),(2026,8,31),(2026,11,30)] {
            let date=try XCTUnwrap(cal.date(from:DateComponents(year:year,month:month,day:1,hour:12)))
            for recipe in MomentTemplate.timePrints(date:date) {
                let expected=recipe.timePrint == .tree ? 12:recipe.timePrint == .nine ? 9:days
                XCTAssertEqual(recipe.capacity,expected)
                for ratio in JournalPaperRatio.allCases {
                    var source=PersonalPage()
                    source.paperRatio=ratio
                    let empty=try recipe.apply(to:source)
                    XCTAssertTrue(empty.fitsPaper && empty.paperGeometryValid,recipe.catalogID)
                    XCTAssertEqual(empty.studioVacantIndices.count,expected)
                    XCTAssertFalse(empty.items.contains{$0.hasMedia || $0.content=="YEAR IN REVIEW"})
                    let original=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center,kind:.photo)
                    source.items=[original]
                    let filled=try recipe.apply(to:source)
                    XCTAssertEqual(filled.studioOccupiedIndices,Set([0]))
                    XCTAssertEqual(filled.items.count-filled.visiblePrintItems.count,recipe.timePrint == .sea ? 1:0)
                    XCTAssertEqual(try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(filled)),filled)
                }
            }
        }
    }
}
