import XCTest
import CoreGraphics
@testable import MomentsPersonal

final class DailyHomeRibbonSwipeTests: XCTestCase {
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
    func testEdgeStackIsBoundedAndContinuous() {
        for step in [CGFloat(48),70,100,180] {
            var last:Double=0
            for i in 0...1200 {
                let d=step*CGFloat(i)/400
                let pose=DailyRibbonGeometry.stackDepth(outward:d,stride:step)
                let alpha=pose?.opacity ?? 0
                XCTAssertGreaterThanOrEqual(alpha,0);XCTAssertLessThanOrEqual(alpha,0.44)
                XCTAssertLessThan(abs(alpha-last),0.01)
                if let pose {XCTAssertGreaterThanOrEqual(pose.edgeDistance,11);XCTAssertLessThanOrEqual(pose.edgeDistance,26)}
                last=alpha
            }
            XCTAssertEqual(last,0)
            for i in 0...100 {
                let p=CGFloat(i)/100
                let visible=(0..<8).compactMap{DailyRibbonGeometry.stackDepth(outward:(CGFloat($0)-p)*step,stride:step)}
                XCTAssertLessThanOrEqual(visible.count,3)
            }
        }
    }
    func testVisibleStackHasActualOverlapAndNoClippingAtNaturalEdges() throws {
        for viewport in [CGFloat(250),320,375,430,768] {
            for density in [2.0,4.5,6.0] {
                let inset=DailyRibbonGeometry.edgeInset
                let cell=DailyRibbonGeometry.cellWidth(viewport:viewport-2*inset,density:density,spacing:10)
                let step=cell+10
                let front=try XCTUnwrap(DailyRibbonGeometry.stackDepth(outward:step*0.55,stride:step))
                let back=try XCTUnwrap(DailyRibbonGeometry.stackDepth(outward:step*1.55,stride:step))
                let third=try XCTUnwrap(DailyRibbonGeometry.stackDepth(outward:step*2.55,stride:step))
                XCTAssertGreaterThanOrEqual(front.opacity,0.40)
                XCTAssertGreaterThan(front.opacity,back.opacity)
                XCTAssertGreaterThan(back.opacity,third.opacity)
                let frontSize=DailyRibbonGeometry.stackSize(cellWidth:cell,depth:front)
                let backSize=DailyRibbonGeometry.stackSize(cellWidth:cell,depth:back)
                XCTAssertGreaterThan(frontSize,24)
                XCTAssertGreaterThan(frontSize,backSize)
                XCTAssertGreaterThan((frontSize+backSize)/2,abs(front.edgeDistance-back.edgeDistance))
                XCTAssertGreaterThanOrEqual(front.edgeDistance-frontSize/2,2)
                XCTAssertGreaterThanOrEqual(back.edgeDistance-backSize/2,2)
                XCTAssertLessThanOrEqual(front.edgeDistance+frontSize/2,inset+10)
                for count in [0,1,2,5,30,100] {
                    let content=CGFloat(count)*cell+CGFloat(max(0,count-1))*10+2*inset
                    let leading = -max(0,content-viewport)
                    let first=inset+cell/2
                    let left=DailyRibbonGeometry.adjacentCenter(direction:-1,first:first,count:count,stride:step,viewport:viewport,leading:0,contentWidth:content)
                    let right=DailyRibbonGeometry.adjacentCenter(direction:1,first:first+leading,count:count,stride:step,viewport:viewport,leading:leading,contentWidth:content)
                    XCTAssertGreaterThanOrEqual(DailyRibbonGeometry.stackDepth(outward:-left,stride:step)?.opacity ?? 0,0.40)
                    XCTAssertGreaterThanOrEqual(DailyRibbonGeometry.stackDepth(outward:right-viewport,stride:step)?.opacity ?? 0,0.40)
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
                // The closest overflow poster peaks at 0.44; the live rail
                // must remain above it in both visual priority and opacity.
                XCTAssertEqual(previous.opacity,0.45,accuracy:0.0001)
                XCTAssertGreaterThan(previous.opacity,0.44)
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
