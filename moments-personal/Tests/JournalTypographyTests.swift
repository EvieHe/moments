import XCTest
import UIKit
@testable import MomentsPersonal

final class JournalTypographyTests:XCTestCase {
    func testRequestedTitleFacesKeepStableNamesAndStyleFallbacks() {
        XCTAssertEqual(JournalFontCatalog.requested.map(\.id),
            ["SouthParadise","SilenceRocken","OfficeTypeWritter","GamaHand","Sansino"])
        XCTAssertEqual(JournalFontCatalog.requestedFont("South Paradise")?.id,"SouthParadise")
        XCTAssertEqual(JournalFontCatalog.requestedFont("Office Type Writter")?.id,"OfficeTypeWritter")
        XCTAssertEqual(JournalFontCatalog.requestedFont("OfficeTypewriter")?.id,"OfficeTypeWritter")
        XCTAssertEqual(JournalFontCatalog.fallbackTypeface(for:"SouthParadise"),.handwritten)
        XCTAssertEqual(JournalFontCatalog.fallbackTypeface(for:"SilenceRocken"),.serif)
        XCTAssertEqual(JournalFontCatalog.fallbackTypeface(for:"OfficeTypeWritter"),.mono)
        XCTAssertEqual(JournalFontCatalog.fallbackTypeface(for:"GamaHand"),.handwritten)
        XCTAssertEqual(JournalFontCatalog.fallbackTypeface(for:"Sansino"),.system)
    }

    func testCalendarTitleFacesRemainRenderResolvableWithoutBundledFonts() {
        let cases:[(String,NoteTypeface)]=[
            ("SouthParadise",.handwritten),("SilenceRocken",.serif),
            ("OfficeTypeWritter",.mono),("GamaHand",.handwritten),("Sansino",.system)
        ]
        for (name,fallback) in cases {
            let font=JournalTextMetrics.font(size:24,typeface:fallback,bold:false,postScriptName:name)
            XCTAssertGreaterThan(font.pointSize,0,name)
            XCTAssertTrue(font.lineHeight.isFinite,name)
        }
        XCTAssertEqual(JournalCalendarRecipe.Kind.quiet.titleFont,"SouthParadise")
        XCTAssertEqual(JournalCalendarRecipe.Kind.blue.titleFont,"OfficeTypeWritter")
        XCTAssertEqual(JournalCalendarRecipe.Kind.week.titleFont,"GamaHand")
        XCTAssertEqual(JournalCalendarRecipe.Kind.year.titleFont,"SilenceRocken")
    }
}
