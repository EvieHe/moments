import XCTest
@testable import MomentsPersonal

final class HomeVisualGeometryTests: XCTestCase {
    func testSharedTonalControlContrastOverWorstCaseScenes() {
        for dark in [false,true] {
            for selected in [false,true] {
                let ink=MomentGlassTone.foreground(selected:selected,darkSurface:dark)
                let backing=MomentGlassTone.background(selected:selected,darkSurface:dark)
                for scene in [MomentGlassTone.black,MomentGlassTone.white] {
                    let composed=backing.over(scene,opacity:selected ? MomentGlassTone.selectedOpacity:MomentGlassTone.inactiveOpacity)
                    XCTAssertGreaterThanOrEqual(ink.contrast(composed),4.5)
                }
                XCTAssertGreaterThanOrEqual(ink.contrast(backing),4.5)
            }
        }
    }

    func testGlassPaletteNeverInvertsToDarkPlateAndSelectionIsLuminous() {
        for dark in [false,true] {
            let inactive=MomentGlassTone.background(selected:false,darkSurface:dark)
            let selected=MomentGlassTone.background(selected:true,darkSurface:dark)
            XCTAssertGreaterThan(inactive.luminance,0.75)
            XCTAssertGreaterThan(selected.luminance,inactive.luminance)
            XCTAssertLessThan(MomentGlassTone.foreground(selected:true,darkSurface:dark).luminance,0.05)
            XCTAssertLessThan(MomentGlassTone.inactiveOpacity,0.75)
            XCTAssertLessThan(MomentGlassTone.selectedOpacity,1)
        }
    }

    func testImmersiveViewportIncludesSystemBarsAndPreservesPaperRatio() {
        let safe=CGRect(x:0,y:0,width:390,height:760)
        let screen=NotebookBrowseGeometry.screenViewport(in:safe,top:59,bottom:34)
        XCTAssertEqual(screen,CGRect(x:0,y:-59,width:390,height:853))
        for ratio in [CGFloat(0.5),0.75,1,1.5,2] {
            let paper=NotebookBrowseGeometry.paperRect(in:screen,extent:CGSize(width:ratio*400,height:400),presentation:.fullScreen)
            XCTAssertEqual(paper.width/paper.height,ratio,accuracy:0.001)
            XCTAssertEqual(paper.midX,screen.midX,accuracy:0.001)
            XCTAssertEqual(paper.midY,screen.midY,accuracy:0.001)
            XCTAssertTrue(screen.insetBy(dx:-0.01,dy:-0.01).contains(paper))
            XCTAssertTrue(abs(paper.width-screen.width)<0.01 || abs(paper.height-screen.height)<0.01)
        }
    }

    func testTideInspiredFirstFoldAndFullScreenRail() {
        XCTAssertEqual(HomeVisualGeometry.firstScreenMinimumHeight(590),0)
        XCTAssertEqual(HomeVisualGeometry.firstScreenMinimumHeight(780),694)
        let viewport=CGSize(width:390,height:650)
        let extent=CGSize(width:300,height:400)
        let card=NotebookBrowseGeometry.paperSize(in:viewport,extent:extent)
        let full=NotebookBrowseGeometry.paperSize(in:viewport,extent:extent,presentation:.fullScreen)
        XCTAssertGreaterThan(full.width,card.width)
        XCTAssertEqual(full.width,390,accuracy:0.001)
        XCTAssertEqual(full.height,520,accuracy:0.001)
        XCTAssertEqual(NotebookBrowseGeometry.stride(390,presentation:.fullScreen),390)
        for d in stride(from:CGFloat(-1),through:1,by:0.05) {
            let p=NotebookBrowseGeometry.projection(distance:d,width:390,reduced:false,presentation:.fullScreen)
            XCTAssertEqual(p.scale,1)
            XCTAssertEqual(p.offset,0)
            XCTAssertEqual(p.degrees,0)
            XCTAssertEqual(p.opacity,1)
        }
        let tall=NotebookBrowseGeometry.paperSize(in:viewport,extent:CGSize(width:100,height:500),presentation:.fullScreen)
        XCTAssertEqual(tall.height,650,accuracy:0.001)
        XCTAssertEqual(tall.width,130,accuracy:0.001)
    }

    func testAllGregorianMonthShapesUseOnlyRequiredRows() {
        for leading in 0...6 {
            for days in 28...31 {
                let rows = HomeVisualGeometry.rows(leading: leading, days: days)
                XCTAssertTrue((4...6).contains(rows))
                XCTAssertGreaterThanOrEqual(rows * 7, leading + days)
                XCTAssertLessThan((rows - 1) * 7, leading + days)
            }
        }
        XCTAssertEqual(HomeVisualGeometry.rows(leading: 0, days: 28), 4)
        XCTAssertEqual(HomeVisualGeometry.rows(leading: 2, days: 31), 5)
        XCTAssertEqual(HomeVisualGeometry.rows(leading: 6, days: 31), 6)
    }

    func testCoverFlightEndpointsAndFiniteContinuousMotion() {
        let start = HomeVisualGeometry.coverFlight(0, referenceWidth: 403)
        let end = HomeVisualGeometry.coverFlight(1, referenceWidth: 403)
        XCTAssertEqual(start.travel, 0)
        XCTAssertEqual(start.angle, 0)
        XCTAssertEqual(start.coverOpacity, 1)
        XCTAssertEqual(start.paperOpacity, 0)
        XCTAssertEqual(end.travel, 1)
        XCTAssertEqual(end.angle, 0)
        XCTAssertEqual(HomeVisualGeometry.coverFlight(0.5,referenceWidth:403).angle,-25,accuracy:0.0001)
        XCTAssertEqual(end.coverOpacity, 0)
        XCTAssertEqual(end.paperOpacity, 1)
        XCTAssertEqual(end.lift, 0, accuracy: 0.0001)
        var previous = start
        for index in 1...1000 {
            let pose = HomeVisualGeometry.coverFlight(CGFloat(index) / 1000, referenceWidth: 403)
            XCTAssertGreaterThanOrEqual(pose.travel, previous.travel)
            XCTAssertLessThanOrEqual(pose.angle,0.0001)
            XCTAssertLessThanOrEqual(abs(pose.angle-previous.angle),0.1)
            XCTAssertGreaterThanOrEqual(pose.paperOpacity, previous.paperOpacity)
            XCTAssertLessThanOrEqual(pose.coverOpacity, previous.coverOpacity)
            XCTAssertGreaterThanOrEqual(pose.lift, -10.001)
            XCTAssertLessThanOrEqual(abs(pose.tilt), 1.001)
            XCTAssertGreaterThanOrEqual(pose.paperOpacity+pose.coverOpacity,0.999)
            XCTAssertLessThanOrEqual(abs(pose.angle),25.001)
            previous = pose
        }
    }

    func testCoverArcScalesWithViewportAndNeverTurnsEdgeOn() {
        let progress: CGFloat = 0.385
        let reference = HomeVisualGeometry.coverFlight(progress, referenceWidth: 403)
        let narrow = HomeVisualGeometry.coverFlight(progress, referenceWidth: 320)
        XCTAssertEqual(reference.lift, -10, accuracy: 0.0001)
        XCTAssertEqual(narrow.lift, -10 * 320 / 403, accuracy: 0.0001)
        XCTAssertEqual(HomeVisualGeometry.coverFlight(0.85, referenceWidth: 403).coverOpacity, 0)
    }

    func testSharedNativeCardRadiusIsFiniteAndProportional() {
        XCTAssertEqual(HomeVisualGeometry.cardCornerRadius(width:160),20)
        XCTAssertEqual(HomeVisualGeometry.cardCornerRadius(width:300),30)
        XCTAssertEqual(HomeVisualGeometry.cardCornerRadius(width:390),30)
        XCTAssertEqual(HomeVisualGeometry.cardCornerRadius(width:0),0)
        XCTAssertEqual(HomeVisualGeometry.cardCornerRadius(width:.infinity),0)
        for width in stride(from:CGFloat(1),through:1000,by:1) {
            let radius=HomeVisualGeometry.cardCornerRadius(width:width)
            XCTAssertGreaterThan(radius,0)
            XCTAssertLessThanOrEqual(radius,min(30,width/2))
        }
    }

    func testApprovedThinBindingRetainsBookIdentityWithoutChangingOuterSize() {
        for width:CGFloat in [1,2,40,80,128,160,300,768] {
            let size=CGSize(width:width,height:width*4/3)
            let b=HomeVisualGeometry.notebookBinding(size:size)
            XCTAssertGreaterThanOrEqual(b.frontSize.width,1)
            XCTAssertGreaterThanOrEqual(b.frontSize.height,1)
            XCTAssertGreaterThanOrEqual(b.edge,0)
            XCTAssertLessThanOrEqual(b.edge,4)
            XCTAssertEqual(b.frontSize.width+b.edge,size.width,accuracy:0.0001)
            XCTAssertEqual(b.frontSize.height+b.edge,size.height,accuracy:0.0001)
            XCTAssertLessThanOrEqual(b.spine,12)
            XCTAssertLessThanOrEqual(b.radius,min(b.frontSize.width,b.frontSize.height)/2)
        }
        let b=HomeVisualGeometry.notebookBinding(size:CGSize(width:160,height:213))
        XCTAssertEqual(b.edge,4)
        XCTAssertEqual(b.frontSize.width,156)
        XCTAssertEqual(b.radius,19.5)
    }

    func testReferenceBrowseProjectionAndReduceMotion() {
        let width: CGFloat = 403
        let center = NotebookBrowseGeometry.projection(distance: 0, width: width, reduced: false)
        let left = NotebookBrowseGeometry.projection(distance: -1, width: width, reduced: false)
        let right = NotebookBrowseGeometry.projection(distance: 1, width: width, reduced: false)
        XCTAssertEqual(center.scale, 1)
        XCTAssertEqual(left.degrees, 48, accuracy: 0.001)
        XCTAssertEqual(right.degrees, -48, accuracy: 0.001)
        XCTAssertEqual(right.scale, 0.83, accuracy: 0.001)
        XCTAssertEqual(left.offset, -right.offset, accuracy: 0.001)
        XCTAssertEqual(NotebookBrowseGeometry.projection(distance: 3.1, width: width, reduced: false).opacity, 0)
        let reduced = NotebookBrowseGeometry.projection(distance: 1, width: width, reduced: true)
        XCTAssertEqual(reduced.offset, 0)
        XCTAssertEqual(reduced.degrees, 0)
        XCTAssertEqual(reduced.scale, 1)
    }

    func testBackdropDockAndChromeShareReversibleFlightClock() {
        XCTAssertEqual(HomeVisualGeometry.readerBackdrop(0),0)
        XCTAssertEqual(HomeVisualGeometry.readerBackdrop(0.45),1)
        XCTAssertEqual(HomeVisualGeometry.readerChrome(0.37),0)
        XCTAssertEqual(HomeVisualGeometry.readerChrome(1),1)
        XCTAssertEqual(HomeVisualGeometry.dockOpacity(0),1)
        XCTAssertEqual(HomeVisualGeometry.dockOpacity(0.77),0)
        var previous = CGFloat(0)
        for i in 0...740 {
            let t=CGFloat(i)/740
            let strength=HomeVisualGeometry.readerBackdrop(t)
            XCTAssertGreaterThanOrEqual(strength,previous)
            XCTAssertLessThanOrEqual(strength,1)
            previous=strength
        }
    }

    func testPaperDepthLightDoesNotShadeFocusedPageOrReducedMotion() {
        let center=NotebookBrowseGeometry.projection(distance:0,width:403,reduced:false)
        let side=NotebookBrowseGeometry.projection(distance:1,width:403,reduced:false)
        let reduced=NotebookBrowseGeometry.projection(distance:1,width:403,reduced:true)
        XCTAssertEqual(center.light,0)
        XCTAssertEqual(center.perspectiveScale,1)
        XCTAssertEqual(side.light,1,accuracy:0.001)
        XCTAssertLessThan(side.perspectiveScale,1)
        XCTAssertEqual(reduced.light,0)
        XCTAssertEqual(reduced.perspectiveScale,1)
    }


    func testNeighborProjectionContinuouslySpreadsAndFlattensInReader() {
        for width:CGFloat in [320,390,403,768] {
            let start=NotebookBrowseGeometry.projection(distance:1,width:width,reduced:false)
            let end=NotebookBrowseGeometry.projection(distance:1,width:width,reduced:false,reading:1)
            XCTAssertEqual(start.degrees,-48,accuracy:0.001)
            XCTAssertEqual(end.degrees,0,accuracy:0.001)
            XCTAssertEqual(end.light,0,accuracy:0.001)
            XCTAssertEqual(end.scale,1,accuracy:0.001)
            XCTAssertEqual(end.offset+NotebookBrowseGeometry.stride(width),width*0.999,accuracy:0.001)
            var previous=start
            for i in 1...360 {
                let q=CGFloat(i)/360
                let p=NotebookBrowseGeometry.projection(distance:1,width:width,reduced:false,reading:q)
                XCTAssertGreaterThanOrEqual(p.offset,previous.offset)
                XCTAssertGreaterThanOrEqual(p.degrees,previous.degrees)
                XCTAssertLessThanOrEqual(p.light,previous.light)
                previous=p
            }
            let hidden=NotebookBrowseGeometry.projection(distance:1,width:width,reduced:false,reveal:0)
            XCTAssertEqual(hidden.opacity,0)
            XCTAssertEqual(hidden.offset+NotebookBrowseGeometry.stride(width),0,accuracy:0.001)
        }
    }

    func testPlaybackFollowsVisibleGeometryAndBoundsMediaWork() {
        for i in 0...400 {
            let position=CGFloat(i)/20
            let pages=(0..<22).filter {
                NotebookPagePlayback.visible(distance:CGFloat($0)-position,opacity:1,enabled:true).media
            }
            XCTAssertLessThanOrEqual(pages.count,3)
        }
        XCTAssertTrue(NotebookPagePlayback.visible(distance:-1,opacity:0.9,enabled:true).media)
        XCTAssertTrue(NotebookPagePlayback.visible(distance:1,opacity:0.9,enabled:true).media)
        XCTAssertFalse(NotebookPagePlayback.visible(distance:2,opacity:0.2,enabled:true).media)
        XCTAssertTrue(NotebookPagePlayback.visible(distance:2,opacity:0.2,enabled:true).effects)
        XCTAssertEqual(NotebookPagePlayback.visible(distance:0,opacity:0,enabled:true),.inactive)
        XCTAssertEqual(NotebookPagePlayback.visible(distance:0,opacity:1,enabled:false),.inactive)
    }

    @MainActor func testAuthoredArrivalDoesNotReplayAcrossRendererHandoffOrMediaEviction() {
        let scope=NotebookPlaybackContinuity()
        XCTAssertNil(scope.arrivalElapsed("a",now:10))
        XCTAssertEqual(scope.beginArrival("a",now:10),10)
        XCTAssertEqual(scope.beginArrival("a",now:10.2),10)
        XCTAssertEqual(scope.arrivalElapsed("a",now:11) ?? -1,1,accuracy:0.001)
        for index in 0..<110 { _=scope.elapsed("asset-\(index)",now:11) }
        XCTAssertEqual(scope.arrivalElapsed("a",now:12) ?? -1,2,accuracy:0.001)
        XCTAssertNil(scope.arrivalElapsed("b",now:12))
        scope.reset()
        XCTAssertNil(scope.arrivalElapsed("a",now:13))
    }

    func testAuthoredEffectPauseAndValidityAreNotChangedByPhysics() {
        var decoration=PersonalLayer(sticker:"",at:.center,kind:.decoration)
        decoration.decorationMotion=JournalDecorationMotion(effect:.float,speed:1.4)
        XCTAssertTrue(JournalPlaybackBudget.playsAuthoredEffect(decoration))
        decoration.decorationMotion?.paused=true
        XCTAssertFalse(JournalPlaybackBudget.playsAuthoredEffect(decoration))
        decoration.decorationMotion?.paused=false
        decoration.decorationMotion?.speed=4
        XCTAssertFalse(JournalPlaybackBudget.playsAuthoredEffect(decoration))
        XCTAssertEqual(NotebookStickerMotion.zero.offset(decoration,order:0),.zero)
    }


    func testDailyStickerEntranceSharesAbsoluteTimeAndFinishesAt450ms() {
        XCTAssertEqual(HomeVisualGeometry.dailyEntranceProgress(elapsed:-0.01),0)
        XCTAssertEqual(HomeVisualGeometry.dailyEntranceProgress(elapsed:0),0)
        XCTAssertEqual(HomeVisualGeometry.dailyEntranceProgress(elapsed:0.45),1)
        XCTAssertEqual(HomeVisualGeometry.dailyEntranceProgress(elapsed:1),1)
        XCTAssertEqual(HomeVisualGeometry.dailyEntranceProgress(elapsed:.nan),1)
        var last:CGFloat=0
        for ms in 0...450 {
            let p=HomeVisualGeometry.dailyEntranceProgress(elapsed:Double(ms)/1000)
            XCTAssertGreaterThanOrEqual(p,last)
            XCTAssertLessThanOrEqual(p,1)
            // A cell mounted late uses the same absolute phase.
            XCTAssertEqual(p,HomeVisualGeometry.dailyEntranceProgress(elapsed:Double(ms)/1000))
            last=p
        }
        XCTAssertGreaterThan(HomeVisualGeometry.dailyEntranceProgress(elapsed:0.225),0.5)
    }


    func testFeedbackReturnGeometryAndTapOwnership() {
        let viewport=CGRect(x:0,y:0,width:400,height:700)
        let center=CGRect(x:60,y:100,width:280,height:450)
        XCTAssertTrue(HomeVisualGeometry.isBlank(CGPoint(x:20,y:20),viewport:viewport,occupied:[center]))
        XCTAssertFalse(HomeVisualGeometry.isBlank(CGPoint(x:58,y:120),viewport:viewport,occupied:[center]))
        XCTAssertFalse(HomeVisualGeometry.isBlank(CGPoint(x:100,y:150),viewport:viewport,occupied:[center]))
        XCTAssertFalse(HomeVisualGeometry.isBlank(CGPoint(x:500,y:150),viewport:viewport,occupied:[center]))
        XCTAssertFalse(HomeVisualGeometry.isBlank(CGPoint(x:20,y:20),viewport:viewport,occupied:[]))
        XCTAssertEqual(HomeVisualGeometry.readerReturnLift(0),0,accuracy:0.001)
        XCTAssertEqual(HomeVisualGeometry.readerReturnLift(1),0,accuracy:0.001)
        XCTAssertEqual(HomeVisualGeometry.readerReturnLift(0.5),-32,accuracy:0.001)
        XCTAssertEqual(HomeVisualGeometry.notebookFlightDuration,0.42)
        XCTAssertEqual(HomeVisualGeometry.notebookFlightRemainingDuration(from:0,to:1),0.42,accuracy:0.00001)
        XCTAssertEqual(HomeVisualGeometry.notebookFlightRemainingDuration(from:1,to:0),0.42,accuracy:0.00001)
        XCTAssertEqual(HomeVisualGeometry.notebookFlightRemainingDuration(from:0.5,to:0.5),0.12,accuracy:0.00001)
        XCTAssertEqual(HomeVisualGeometry.notebookFlightRemainingDuration(from:0.2,to:0.8),HomeVisualGeometry.notebookFlightRemainingDuration(from:0.8,to:0.2),accuracy:0.00001)
        XCTAssertLessThan(HomeVisualGeometry.coverFlight(0.2,referenceWidth:403).angle,0)
    }

    func testSparseDailyDatesRemainNavigableAfterSkippingSeveralEmptyDays() {
        let dates=["2026-12-09","2026-12-13","2026-12-15","2026-12-17"]
        let today="2026-12-15"
        XCTAssertEqual(DailyRibbonGeometry.nearestDay("2026-12-09",direction:1,available:dates,today:today),"2026-12-13")
        XCTAssertEqual(DailyRibbonGeometry.nearestDay("2026-12-13",direction:1,available:dates,today:today),"2026-12-15")
        XCTAssertEqual(DailyRibbonGeometry.nearestDay("2026-12-13",direction:-1,available:dates,today:today),"2026-12-09")
        XCTAssertNil(DailyRibbonGeometry.nearestDay("2026-12-15",direction:1,available:dates,today:today))
        XCTAssertNil(DailyRibbonGeometry.nearestDay("2026-12-09",direction:-1,available:dates,today:today))
        XCTAssertEqual(DailyHomeRibbonSwipe.direction(from:.init(offset:0,minimum:0,maximum:0),translation:CGPoint(x:-80,y:2)),1)
    }
}
