import XCTest
@testable import MomentsPersonal

final class DecemberNotebookTests: XCTestCase {
    func testSinglePageUsesGenerousWidthAndSameFlightGeometry() {
        let viewport=CGRect(x:0,y:0,width:393,height:650)
        let extent=CGSize(width:340,height:453)
        let single=NotebookBrowseGeometry.paperSize(in:viewport.size,extent:extent,pageCount:1)
        let multi=NotebookBrowseGeometry.paperSize(in:viewport.size,extent:extent,pageCount:2)
        XCTAssertGreaterThan(single.width,viewport.width*0.84)
        XCTAssertEqual(multi.width,viewport.width*NotebookBrowseGeometry.paperFraction,accuracy:0.001)
        XCTAssertEqual(single.width/single.height,extent.width/extent.height,accuracy:0.001)
        XCTAssertEqual(NotebookBrowseGeometry.paperRect(in:viewport,extent:extent,pageCount:1).size,single)
        XCTAssertLessThanOrEqual(single.height,viewport.height-16)
    }

    func testBindingRemainsOpaqueUntilInnerArtworkIsReady() {
        for shelf: CGFloat in [145, 420, 785] {
            let start = HomeVisualGeometry.coverFlight(0, referenceWidth: 390)
            let final = HomeVisualGeometry.coverFlight(1, referenceWidth: 390)
            XCTAssertEqual(start.centerY(from: shelf, to: 390), shelf, accuracy: 0.001)
            XCTAssertEqual(final.centerY(from: shelf, to: 390), 390, accuracy: 0.001)
            XCTAssertLessThan(HomeVisualGeometry.coverFlight(0.93, referenceWidth: 390)
                .centerY(from: shelf, to: 390), 390)
            var peak = 0.0
            for step in 0...500 {
                let pose = HomeVisualGeometry.coverFlight(CGFloat(step)/500, referenceWidth: 390)
                let reverse=HomeVisualGeometry.coverFlight(CGFloat(500-step)/500,referenceWidth:390)
                XCTAssertEqual(pose.angle,reverse.angle,accuracy:0.00001)
                peak=max(peak,abs(pose.angle))
                XCTAssertLessThanOrEqual(abs(pose.angle),25)
                XCTAssertEqual(max(pose.coverOpacity,pose.paperOpacity), 1, accuracy: 0.00001)
            }
            XCTAssertEqual(peak, 25, accuracy: 0.001)
        }
    }

    func testPageFramesAndCornerHandoff() {
        for width: CGFloat in [320,375,390,430,768] {
            for height: CGFloat in [320,568,740,890] {
                for ratio: CGFloat in [0.3,9.0/16,0.75,1,1.4] {
                    let area = NotebookBrowseGeometry.viewport(
                        in: CGRect(x:0,y:0,width:width,height:height), stripHeight:46)
                    let frame = NotebookBrowseGeometry.paperRect(in:area,extent:CGSize(width:ratio*400,height:400))
                    XCTAssertEqual(frame.midX, area.midX, accuracy: 0.001)
                    XCTAssertEqual(frame.midY, area.midY, accuracy: 0.001)
                    XCTAssertTrue(area.contains(frame))
                    XCTAssertEqual(frame.width/frame.height,ratio,accuracy:0.001)
                    XCTAssertLessThan(frame.width,NotebookBrowseGeometry.stride(width,reduced:true))
                }
            }
        }
        XCTAssertEqual(HomeVisualGeometry.paperRadius(width:280),30,accuracy:0.01)
        XCTAssertEqual(HomeVisualGeometry.paperRadius(width:370,reading:1),30,accuracy:0.01)
    }

    func testMixedAspectSideTapersWithoutOccludingCenter() {
        for width: CGFloat in [320,375,390,430,768] {
            let focus = width * NotebookBrowseGeometry.paperFraction
            for n in 1...100 {
                let paper = focus*CGFloat(n)/100
                let p = NotebookBrowseGeometry.projection(distance:1,width:width,reduced:false,
                                                            focusWidth:focus,pageWidth:paper)
                let edge = paper * p.scale * p.perspectiveScale * cos(CGFloat(p.degrees) * .pi / 180) / 2
                let left = p.offset + NotebookBrowseGeometry.stride(width) - edge
                XCTAssertGreaterThan(left,focus/2)
                XCTAssertGreaterThanOrEqual(p.degrees,-48)
                XCTAssertLessThanOrEqual(p.degrees,-20)
                if n <= 75 { XCTAssertEqual(p.degrees,-20,accuracy:0.001) }
            }
        }
    }

    func testStripMountsBoundedPagesAndHandlesReverseDrag() {
        let normal=CGSize(width:390,height:720)
        XCTAssertEqual(NotebookStripGeometry.height(viewport:normal,count:1,density:1),0)
        XCTAssertEqual(NotebookStripGeometry.height(viewport:normal,count:50,density:3),0)
        XCTAssertEqual(NotebookStripGeometry.height(viewport:CGSize(width:600,height:350),count:8,density:1),0)
        XCTAssertEqual(NotebookStripGeometry.height(viewport:normal,count:50,density:1),46)
        for count in [0,1,2,8,50,10_000] {
            for position: CGFloat in [-5,0,0.5,1,6.5,49,80,9999] {
                let range=NotebookStripGeometry.range(around:position,count:count)
                XCTAssertLessThanOrEqual(range.count,13)
                XCTAssertGreaterThanOrEqual(range.lowerBound,0)
                XCTAssertLessThanOrEqual(range.upperBound,count)
                let bounded=NotebookStripGeometry.position(from:position,translation:0,count:count)
                if count > 0 { XCTAssertTrue(range.contains(Int(bounded.rounded()))) }
            }
        }
        XCTAssertEqual(NotebookStripGeometry.position(from:5,translation:40.5,count:50),3.5)
        XCTAssertEqual(NotebookStripGeometry.position(from:5,translation:-27,count:50),6)
        XCTAssertEqual(NotebookStripGeometry.position(from:5,translation:-500,count:6),5)
        XCTAssertEqual(NotebookStripGeometry.position(from:0,translation:80,count:6),0)
    }

    func testWeekModeDoesNotShiftAtDSTOrNewYear() throws {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=try XCTUnwrap(TimeZone(identifier:"America/Los_Angeles"))
        calendar.firstWeekday=2
        for (month,day) in [(1,1),(3,8),(11,1),(12,31)] {
            let date=try XCTUnwrap(calendar.date(from:DateComponents(year:2026,month:month,day:day)))
            let week=HomeVisualGeometry.week(containing:date,calendar:calendar).compactMap { $0 }
            XCTAssertEqual(week.count,7)
            XCTAssertTrue(week.contains(date))
            XCTAssertEqual(week.map {calendar.component(.weekday,from:$0)},Array(1...7))
        }
    }

    func testGridSizingReservesEveryRowWithoutChangingHitArea() {
        for width:CGFloat in [320,375,390,430,768] {
            let cell=HomeVisualGeometry.calendarCellHeight(width:width)
            XCTAssertGreaterThanOrEqual(cell,44)
            for count in [1,4,5,6] {
                for joined in [true,false] {
                    let height=HomeVisualGeometry.calendarGridHeight(rows:count,width:width,joined:joined)
                    let rows=cell*CGFloat(count)
                    let gaps:CGFloat=joined ? 0:CGFloat(count-1)*3
                    XCTAssertEqual(height,43+rows+gaps,accuracy:0.001)
                }
            }
        }
    }

    func testReaderCentersOnlyWhenItFitsAndKeepsLegacyScrollAnchor() {
        XCTAssertEqual(NotebookBrowseGeometry.readerTop(height:680,paper:360,fixed:true),160)
        XCTAssertEqual(NotebookBrowseGeometry.readerTop(height:680,paper:360,fixed:false),16)
        XCTAssertEqual(NotebookBrowseGeometry.readerTop(height:610,paper:550,fixed:true),19)
        XCTAssertEqual(NotebookBrowseGeometry.readerTop(height:500,paper:870,fixed:true),16)
    }
}
