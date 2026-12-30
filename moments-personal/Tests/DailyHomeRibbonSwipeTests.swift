import XCTest
import CoreGraphics
@testable import MomentsPersonal

final class DailyHomeRibbonSwipeTests: XCTestCase {
    func testMountOffsetUsesPhysicalContentOriginAndClampsToActualExtent() {
        XCTAssertEqual(DailyRibbonGeometry.mountOffset(index:0,stride:106,extent:424,minimum:-12,maximum:412),-12)
        XCTAssertEqual(DailyRibbonGeometry.mountOffset(index:1,stride:106,extent:424,minimum:-12,maximum:412),94)
        XCTAssertEqual(DailyRibbonGeometry.mountOffset(index:4,stride:106,extent:424,minimum:-12,maximum:410),410)
        XCTAssertEqual(DailyRibbonGeometry.mountOffset(index:5,stride:106,extent:0,minimum:0,maximum:0),0)
    }

    func testCenteredCellIsNotSnappedAsAViewportAgain() {
        let width:CGFloat=357
        let cell=DailyRibbonGeometry.cellWidth(viewport:width-48,density:3,spacing:10)
        XCTAssertFalse(DailyRibbonGeometry.shouldSnap(targetWidth:cell,viewport:width))
        XCTAssertFalse(DailyRibbonGeometry.shouldSnap(targetWidth:0,viewport:0))
        XCTAssertTrue(DailyRibbonGeometry.shouldSnap(targetWidth:width,viewport:width))
        let pad=DailyRibbonGeometry.centeredInset(count:5,cellWidth:cell,spacing:10,viewport:width,inset:24)
        XCTAssertEqual(pad+cell/2,width/2,accuracy:0.001)
        let end=DailyRibbonGeometry.contentWidth(count:5,cellWidth:cell,spacing:10)+2*pad
        XCTAssertEqual(DailyRibbonGeometry.snap(proposed:cell+16,viewport:width,content:end,
            cellWidth:cell,spacing:10,inset:pad),cell+10,accuracy:0.001)
    }

    func testEndingAtEdgeDoesNotRetroactivelyCrossTheDay() {
        let interior = DailyHomeRibbonSwipe.Edge(offset: 60, minimum: 0, maximum: 120)
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from: interior, translation: CGPoint(x: 180, y: 0)))
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from: interior, translation: CGPoint(x: -180, y: 0)))
    }

    func testOnlyOutwardHorizontalDragsFromInitialBoundaryCross() {
        let first = DailyHomeRibbonSwipe.Edge(offset: -4, minimum: -4, maximum: 180)
        let last = DailyHomeRibbonSwipe.Edge(offset: 182, minimum: -4, maximum: 180)
        XCTAssertEqual(DailyHomeRibbonSwipe.dayOffset(from: first, translation: CGPoint(x: 80, y: 0)), -1)
        XCTAssertEqual(DailyHomeRibbonSwipe.dayOffset(from: last, translation: CGPoint(x: -80, y: 0)), 1)
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from: first, translation: CGPoint(x: -80, y: 0)))
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from: last, translation: CGPoint(x: 80, y: 0)))
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from: last, translation: CGPoint(x: -43, y: 0)))
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from: last, translation: CGPoint(x: -85, y: 80)))
    }

    func testEmptyDayCanStillBeLeftInEitherDirection() {
        let empty = DailyHomeRibbonSwipe.Edge(offset: 0, minimum: 0, maximum: 0)
        XCTAssertEqual(DailyHomeRibbonSwipe.dayOffset(from: empty, translation: CGPoint(x: 80, y: 0)), -1)
        XCTAssertEqual(DailyHomeRibbonSwipe.dayOffset(from: empty, translation: CGPoint(x: -80, y: 0)), 1)
    }

    func testSnapKeepsNaturalEdgesAndShortLists() {
        XCTAssertEqual(DailyRibbonGeometry.snap(proposed:0,viewport:320,content:640,cellWidth:70,spacing:10,inset:4),0)
        XCTAssertEqual(DailyRibbonGeometry.snap(proposed:320,viewport:320,content:640,cellWidth:70,spacing:10,inset:4),320)
        XCTAssertEqual(DailyRibbonGeometry.snap(proposed:40,viewport:320,content:158,cellWidth:70,spacing:10,inset:4),0)
        XCTAssertEqual(DailyRibbonGeometry.snap(proposed:-90,viewport:320,content:640,cellWidth:70,spacing:10,inset:4),0)
        XCTAssertEqual(DailyRibbonGeometry.snap(proposed:900,viewport:320,content:640,cellWidth:70,spacing:10,inset:4),320)
    }

    func testSnapUsesNearestCenterToPredictedDestination() {
        let first=DailyRibbonGeometry.snap(proposed:112,viewport:320,content:800,cellWidth:70,spacing:10,inset:4)
        let fast=DailyRibbonGeometry.snap(proposed:380,viewport:320,content:800,cellWidth:70,spacing:10,inset:4)
        XCTAssertEqual(first,119,accuracy:0.001)
        XCTAssertEqual(fast,359,accuracy:0.001)
        XCTAssertGreaterThan(fast-first,160)
    }

    func testDensityReservesOrdinarySpacingWithoutHalfScreenPadding() {
        let width=DailyRibbonGeometry.cellWidth(viewport:342,density:4.5,spacing:10)
        XCTAssertEqual(4.5*width+3.5*10,342,accuracy:0.001)
        XCTAssertGreaterThan(DailyRibbonGeometry.cellWidth(viewport:342,density:2,spacing:10),width)
        XCTAssertLessThan(DailyRibbonGeometry.cellWidth(viewport:342,density:6,spacing:10),width)
    }

    func testCrossDayPreviewAndCommitUseDifferentThresholdsAndOriginalEdge() {
        let first=DailyHomeRibbonSwipe.Edge(offset:0,minimum:0,maximum:240)
        let inside=DailyHomeRibbonSwipe.Edge(offset:2,minimum:0,maximum:240)
        XCTAssertEqual(DailyHomeRibbonSwipe.direction(from:first,translation:CGPoint(x:24,y:0)),-1)
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from:first,translation:CGPoint(x:24,y:0)))
        XCTAssertEqual(DailyHomeRibbonSwipe.dayOffset(from:first,translation:CGPoint(x:44,y:0)),-1)
        XCTAssertNil(DailyHomeRibbonSwipe.direction(from:first,translation:CGPoint(x:-80,y:0)))
        XCTAssertNil(DailyHomeRibbonSwipe.direction(from:inside,translation:CGPoint(x:180,y:0)))
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from:first,translation:CGPoint(x:80,y:80)))
        for viewport in [CGFloat(250),320,375,430] {
            var previous:CGFloat=0
            for distance in 0...400 {
                let next=DailyHomeRibbonSwipe.previewOffset(distance:CGFloat(distance),viewport:viewport)
                XCTAssertGreaterThanOrEqual(next,previous)
                XCTAssertLessThanOrEqual(next,viewport*0.92)
                previous=next
            }
        }
    }

    func testPlaybackBudgetUsesVisibleAreaAndDoesNotPlayOffscreenRecords() {
        let ids=(0..<30).map{_ in UUID()}
        let frames=Dictionary(uniqueKeysWithValues:ids.enumerated().map{($0.element,CGRect(x:$0.offset*80,y:100,width:70,height:80))})
        for offset in stride(from:0,to:2300,by:9) {
            let viewport=CGRect(x:offset,y:100,width:320,height:80)
            let selected=DailyRibbonPlayback.candidates(frames:frames,viewport:viewport,eligible:Set(ids))
            XCTAssertLessThanOrEqual(selected.count,2)
            for id in selected {
                guard let frame=frames[id] else {XCTFail("Unknown record");continue}
                let visible=frame.intersection(viewport)
                XCTAssertGreaterThanOrEqual(visible.width*visible.height,frame.width*frame.height*0.8)
            }
            XCTAssertTrue(DailyRibbonPlayback.candidates(frames:frames,viewport:viewport.offsetBy(dx:0,dy:70),eligible:Set(ids)).isEmpty)
        }
        XCTAssertTrue(DailyRibbonPlayback.candidates(frames:frames,viewport:.null,eligible:Set(ids)).isEmpty)
        let chosen=DailyRibbonPlayback.candidates(frames:frames,viewport:CGRect(x:0,y:100,width:320,height:80),eligible:[ids[0]])
        XCTAssertEqual(chosen,[ids[0]],"Static and noneligible assets cannot start a playback task")
    }

    func testInterruptedSettleContinuesFromItsDisplayedCoordinate() {
        for width in [CGFloat(250),375,430] {
            for direction in [-1,1] {
                let start = -CGFloat(direction)*width*0.42
                XCTAssertEqual(DailyRibbonGeometry.interruptedShift(start:start,translation:0,direction:direction,viewport:width),start)
                XCTAssertEqual(DailyRibbonGeometry.interruptedShift(start:start,translation:CGFloat(direction)*width,direction:direction,viewport:width),0)
                XCTAssertEqual(DailyRibbonGeometry.interruptedShift(start:start,translation:-CGFloat(direction)*width,direction:direction,viewport:width),-CGFloat(direction)*width)
            }
        }
        XCTAssertEqual(DailyRibbonGeometry.settleProgress(0),0)
        XCTAssertEqual(DailyRibbonGeometry.settleProgress(1),1)
        for i in 1...1000 {
            XCTAssertGreaterThanOrEqual(DailyRibbonGeometry.settleProgress(CGFloat(i)/1000),DailyRibbonGeometry.settleProgress(CGFloat(i-1)/1000))
        }
    }
    func testEveryRecordCanReachCenterIncludingShortDays() {
        for viewport in [CGFloat(250),320,375,430,768] {
            for density in [2.0,4.5,6.0] {
                let inset=DailyRibbonGeometry.edgeInset
                let cell=DailyRibbonGeometry.cellWidth(viewport:viewport-2*inset,density:density,spacing:10)
                for count in [1,2,3,5,30,100] {
                    let total=DailyRibbonGeometry.contentWidth(count:count,cellWidth:cell,spacing:10)
                    let pad=DailyRibbonGeometry.centeredInset(count:count,cellWidth:cell,spacing:10,viewport:viewport,inset:inset)
                    XCTAssertGreaterThanOrEqual(pad,inset)
                    let extent=max(0,total+2*pad-viewport)
                    XCTAssertEqual(pad+cell/2,viewport/2,accuracy:0.0001)
                    XCTAssertEqual(pad+cell/2+CGFloat(count-1)*(cell+10)-extent,viewport/2,accuracy:0.0001)
                    for index in 0..<count {
                        let target=CGFloat(index)*(cell+10)
                        XCTAssertEqual(DailyRibbonGeometry.snap(proposed:target,viewport:viewport,
                            content:total+2*pad,cellWidth:cell,spacing:10,inset:pad),target,accuracy:0.0001)
                    }
                    let first=pad+cell/2
                    let last=first+CGFloat(count-1)*(cell+10)
                    let left=DailyRibbonGeometry.neighborTranslation(direction:-1,first:first,last:last,viewport:viewport,cellWidth:cell)
                    let right=DailyRibbonGeometry.neighborTranslation(direction:1,first:first,last:last,viewport:viewport,cellWidth:cell)
                    XCTAssertGreaterThan(last+left,0)
                    XCTAssertLessThan(last+left,inset)
                    XCTAssertEqual(last+left,viewport-first-right,accuracy:0.0001)
                    XCTAssertGreaterThan(DailyRibbonGeometry.depth(center:last+left,viewport:viewport,cellWidth:cell).opacity,0)
                }
            }
        }
    }

    func testOffscreenTilesStayInvisibleInsteadOfReappearingAsStacks() {
        for viewport in [CGFloat(250),320,375,430,768] {
            for distance in stride(from:CGFloat(0),through:viewport,by:1) {
                for center in [-distance,viewport+distance] {
                    let pose=DailyRibbonGeometry.depth(center:center,viewport:viewport,cellWidth:70)
                    XCTAssertEqual(pose.opacity,0,accuracy:0.0001)
                    XCTAssertEqual(pose.scale,0.35,accuracy:0.0001)
                    XCTAssertEqual(pose.y,18,accuracy:0.0001)
                }
            }
        }
    }

    func testSparseCollectionNavigationSkipsEmptyDaysAndNeverWraps() {
        let dates=["2025-12-28","2026-01-02","2026-01-09","2026-01-02","2026-01-11"]
        XCTAssertEqual(DailyRibbonGeometry.nearestDay("2026-01-02",direction:-1,available:dates,today:"2026-01-10"),"2025-12-28")
        XCTAssertEqual(DailyRibbonGeometry.nearestDay("2026-01-02",direction:1,available:dates,today:"2026-01-10"),"2026-01-09")
        XCTAssertEqual(DailyRibbonGeometry.nearestDay("2026-01-04",direction:1,available:dates,today:"2026-01-10"),"2026-01-09")
        XCTAssertNil(DailyRibbonGeometry.nearestDay("2026-01-09",direction:1,available:dates,today:"2026-01-10"))
        XCTAssertNil(DailyRibbonGeometry.nearestDay("2025-12-28",direction:-1,available:dates,today:"2026-01-10"))
        XCTAssertNil(DailyRibbonGeometry.nearestDay("2026-01-02",direction:1,available:[],today:"2026-01-10"))
    }
    func testDepthKeepsCentralStrideAndIsContinuousAtBothEdges() {
        for width in [CGFloat(250),320,375,430,768] {
            for density in [2.0,3,4.5,6] {
                let cell=DailyRibbonGeometry.cellWidth(viewport:width-8,density:density,spacing:10)
                let center=DailyRibbonGeometry.depth(center:width/2,viewport:width,cellWidth:cell)
                XCTAssertEqual(center.scale,1);XCTAssertEqual(center.opacity,1)
                var previous=DailyRibbonGeometry.depth(center:0,viewport:width,cellWidth:cell)
                XCTAssertEqual(previous.opacity,0,accuracy:0.0001)
                var lastAlpha = center.opacity
                for fraction in [CGFloat(0.1),0.25,0.5,0.75,0.9,1] {
                    let pose = DailyRibbonGeometry.depth(center:width/2*(1-fraction),viewport:width,cellWidth:cell)
                    XCTAssertLessThan(pose.opacity,lastAlpha,"No flat central opacity band")
                    lastAlpha=pose.opacity
                }
                for x in stride(from:CGFloat(0.25),through:width/2,by:0.25) {
                    let left=DailyRibbonGeometry.depth(center:x,viewport:width,cellWidth:cell)
                    let right=DailyRibbonGeometry.depth(center:width-x,viewport:width,cellWidth:cell)
                    XCTAssertEqual(left.scale,right.scale,accuracy:0.0001)
                    XCTAssertEqual(left.opacity,right.opacity,accuracy:0.0001)
                    XCTAssertGreaterThanOrEqual(left.opacity,previous.opacity-0.0001)
                    XCTAssertLessThan(abs(left.opacity-previous.opacity),0.035)
                    XCTAssertLessThanOrEqual(cell*left.scale,cell)
                    previous=left
                }
            }
        }
    }

    func testNeighborWindowCoversViewportAtEveryDensity() {
        for density in [2.0,3,4.5,5,6] {
            let viewport:CGFloat=350,gap:CGFloat=10,inset:CGFloat=4
            let width=DailyRibbonGeometry.cellWidth(viewport:viewport-2*inset,density:density,spacing:gap)
            let count=DailyRibbonGeometry.windowCount(viewport:viewport,cellWidth:width,spacing:gap,inset:inset)
            XCTAssertLessThanOrEqual(count,8)
            XCTAssertGreaterThanOrEqual(CGFloat(count)*width+CGFloat(count-1)*gap+2*inset,viewport)
        }
    }
}
