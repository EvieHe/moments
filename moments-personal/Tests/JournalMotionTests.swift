import XCTest
import SwiftUI
@testable import MomentsPersonal

final class JournalMotionTests: XCTestCase {
    @MainActor
    func testSlotHoldUsesInitialStationaryIntervalAndRejectsPinch() {
        let gate=InteractionTouchGate()
        gate.begin(at:10,point:.zero)
        gate.trackMovement(at:10.1,point:CGPoint(x:8,y:0))
        gate.trackMovement(at:11,point:CGPoint(x:100,y:0))
        XCTAssertFalse(gate.qualifiesForSlotHold,"A paused crop never becomes a swap")
        gate.end()
        gate.begin(at:12,point:.zero)
        gate.trackMovement(at:12.2,point:CGPoint(x:2,y:3))
        gate.trackMovement(at:12.55,point:CGPoint(x:90,y:0))
        XCTAssertTrue(gate.qualifiesForSlotHold)
        gate.multiple()
        XCTAssertFalse(gate.qualifiesForSlotHold)
        gate.end()
        XCTAssertFalse(gate.qualifiesForSlotHold)
    }

    func testFullScreenRetreatKeepsRestingPageFlushAndHonorsReducedMotion() {
        XCTAssertEqual(NotebookPagingRetreat.progress(distance:0,reduced:false),0)
        XCTAssertEqual(NotebookPagingRetreat.progress(distance:0.5,reduced:false),1)
        XCTAssertEqual(NotebookPagingRetreat.progress(distance:0.25,reduced:false),0.5)
        XCTAssertEqual(NotebookPagingRetreat.progress(distance:-0.25,reduced:false),0.5)
        XCTAssertEqual(NotebookPagingRetreat.progress(distance:0.5,reduced:true),0)
        XCTAssertEqual(NotebookPagingRetreat.progress(distance:.nan,reduced:false),0)
    }

    func testReaderTurnTitleAndReleaseFollowVisiblePaperInBothDirections() {
        for direction in [-1,1] {
            let turn=ReaderPageTurn(source:"a",destination:"b",direction:direction,width:390)
            let sign = -CGFloat(direction)
            XCTAssertFalse(turn.showsDestination(at:sign*190))
            XCTAssertTrue(turn.showsDestination(at:sign*200))
            XCTAssertFalse(turn.showsDestination(at:sign*75))
            XCTAssertFalse(turn.showsDestination(at:-sign*390))
            var previous=Double.infinity
            for distance in stride(from:390,through:0,by:-1) {
                let offset=sign*CGFloat(390-distance)
                let duration=NotebookBrowseGeometry.settleDuration(offset:offset,target:sign*390,width:390)
                XCTAssertLessThanOrEqual(duration,previous)
                XCTAssertTrue((0.10...0.29).contains(duration))
                previous=duration
            }
        }
        XCTAssertEqual(NotebookBrowseGeometry.settleDuration(offset:.nan,target:0,width:0),0.22)
    }

    func testShelfAdmissionAndDefaultPreviewDoNotHideUnvisitedPaper() {
        let indices=NotebookBrowseGeometry.visibleIndices(position:27,count:54)
        func mounted(_ presentation:NotebookBrowsePresentation,_ flight:Bool)->[Int] {
            let radius=NotebookBrowseGeometry.artworkRadius(presentation:presentation,shelfFlight:flight)
            return indices.filter {abs(CGFloat($0)-27)<radius}
        }
        XCTAssertEqual(mounted(.fullScreen,true),[27])
        XCTAssertEqual(mounted(.cards,true),[26,27,28])
        XCTAssertEqual(mounted(.fullScreen,false),[26,27,28])
        XCTAssertTrue(mounted(.cards,false).contains(29))
        let item=PersonalLayer(sticker:"test",at:.center)
        let ordinary=NotebookArrivalTrack(recipe:nil,layer:item,order:4)
        XCTAssertGreaterThan(ordinary.opacity(progress:0),0.5)
        XCTAssertLessThan(ordinary.opacity(progress:0),ordinary.opacity(progress:0.5))
        XCTAssertEqual(ordinary.opacity(progress:1),1)
        let authored=NotebookArrivalTrack(recipe:.init(effect:.cascade,speed:.fast),layer:item,order:4)
        XCTAssertEqual(authored.opacity(progress:0),0)
        XCTAssertEqual(authored.opacity(progress:1),1)
    }

    @MainActor func testNativeReaderCutoutUsesLocalDriverAndResetsAtRest() {
        let reader=NotebookReaderMotion()
        let layer=CALayer()
        reader.layerDriver.register(layer,index:0,weight:0.74,order:1,reduced:false)
        reader.update(offset:-40,inertia:5)
        XCTAssertNotEqual(layer.affineTransform(),.identity)
        reader.update(offset:-240,inertia:0)
        XCTAssertEqual(layer.affineTransform(),.identity)
        reader.layerDriver.remove(layer)
        XCTAssertEqual(reader.layerDriver.registeredCount,0)
    }

    func testSimpleStickerUsesScreenBudgetAndPreservesSpecialArtwork() {
        var item=PersonalLayer(sticker:"cat",at:.center)
        item.scale=0.3
        XCTAssertTrue(NotebookCutoutStyle.supports(item))
        XCTAssertEqual(NotebookReaderImageBudget.editorTier(item,unit:1,scale:3,cropping:false),.small)
        XCTAssertEqual(NotebookReaderImageBudget.editorTier(item,unit:3,scale:3,cropping:false),.medium)
        XCTAssertEqual(NotebookReaderImageBudget.editorTier(item,unit:1,scale:3,cropping:true),.detail)
        item.edge = .card
        XCTAssertFalse(NotebookCutoutStyle.supports(item))
        item.edge = .original;item.stickerMask=[]
        XCTAssertFalse(NotebookCutoutStyle.supports(item))
        item.stickerMask=nil;item.flippedX=true
        XCTAssertFalse(NotebookCutoutStyle.supports(item))
        item.flippedX=false;item.objectOpacity=0.5
        XCTAssertFalse(NotebookCutoutStyle.supports(item))
        item.objectOpacity=nil;item.kind = .photo
        XCTAssertFalse(NotebookCutoutStyle.supports(item))
        XCTAssertEqual(NotebookReaderImageBudget.editorTier(item,unit:1,scale:3,cropping:false),.medium)
    }

    @MainActor func testNotebookInertiaSignalIgnoresPurePageTranslation() {
        let signal=NotebookLayerInertiaSignal()
        signal.update(displacement:0,position:3)
        XCTAssertEqual(signal.sample, .init())
        signal.update(displacement:4,position:3)
        XCTAssertEqual(signal.sample.displacement,4)
        XCTAssertEqual(signal.sample.position,3)
        signal.update(displacement:4,position:3.5)
        XCTAssertEqual(signal.sample.position,3.5)
        signal.update(displacement:0,position:9)
        XCTAssertEqual(signal.sample, .init())
        let reader=NotebookReaderMotion()
        reader.update(offset:150,inertia:0)
        XCTAssertEqual(reader.layerInertia.sample, .init())
        reader.update(offset:155,inertia:2)
        XCTAssertEqual(reader.layerInertia.sample.displacement,2)
        reader.reset()
        XCTAssertEqual(reader.layerInertia.sample, .init())
    }

    @MainActor func testNotebookPagerPrimesRememberedPageAndClearsPendingFocus() {
        let pager=NotebookPagerMotion()
        pager.primeInitialPage(index:27)
        XCTAssertEqual(pager.sample.position,27)
        XCTAssertEqual(pager.window.position,27)
        XCTAssertTrue(pager.isScrolling)
        XCTAssertFalse(pager.canPrepare(index:27))
        XCTAssertEqual(pager.layerDriver.sample, .init())
        XCTAssertNil(pager.window.arrivalIndex)
        pager.stop()
        XCTAssertFalse(pager.isScrolling)
        pager.primeInitialPage(index:0)
        XCTAssertEqual(pager.window.position,0)
        pager.stop()
    }

    @MainActor func testNotebookPlaybackContinuityIsScopedAndResetsOnlyOnSessionEnd() {
        let state=NotebookPlaybackContinuity()
        let pageA=NotebookPlaybackScope(continuity:state,page:"a")
        let pageB=NotebookPlaybackScope(continuity:state,page:"b")
        let a=pageA.key("movie|clip"),b=pageB.key("movie|clip")
        XCTAssertNotEqual(a,b)
        let layer=UUID(),other=UUID()
        XCTAssertEqual(pageA.layer(layer).key("movie"),pageA.layer(layer).key("movie"))
        XCTAssertNotEqual(pageA.layer(layer).key("movie"),pageA.layer(other).key("movie"))
        XCTAssertNotEqual(pageA.layer(layer).key("movie"),pageB.layer(layer).key("movie"))
        XCTAssertEqual(state.elapsed(a,now:100),0)
        XCTAssertEqual(state.elapsed(a,now:100.25),0.25,accuracy:0.001)
        XCTAssertEqual(state.elapsed(b,now:100.25),0)
        XCTAssertEqual(state.elapsed(a,now:101),1,accuracy:0.001)
        state.reset()
        XCTAssertEqual(state.elapsed(a,now:102),0)
    }
    @MainActor func testNotebookPlaybackContinuityKeepsEpochAcrossFrameBudgetAndPressure() {
        let state=NotebookPlaybackContinuity()
        _=state.elapsed("old",now:1)
        for index in 0..<100 {_=state.elapsed("asset-\(index)",now:2)}
        state.releaseFrames()
        XCTAssertEqual(state.elapsed("old",now:3),2)
        state.reset()
        XCTAssertEqual(state.elapsed("old",now:4),0)
    }
    func testNotebookPhaseMetadataIsBoundedAndRecentlyUsedSurvives() {
        var state=NotebookPlaybackPhaseState()
        state.rememberSample(0.4,key:"warm")
        for index in 0..<NotebookPlaybackPhaseState.capacity {
            _=state.elapsed("asset-\(index)",now:1)
            _=state.lastSample("warm")
        }
        XCTAssertEqual(state.count,NotebookPlaybackPhaseState.capacity)
        XCTAssertEqual(state.lastSample("warm"),0.4)
        XCTAssertEqual(state.elapsed("asset-0",now:2),0)
    }
    func testNotebookSpringRetainsInertiaThenSettlesAndRespectsBound() {
        var spring = NotebookStickerSpring()
        for _ in 0..<24 { spring.step(scrollVelocity: 850,dt:1.0/120.0) }
        XCTAssertGreaterThan(abs(spring.displacement), 3)
        spring.step(scrollVelocity:0,dt:1.0/120.0)
        XCTAssertGreaterThan(abs(spring.displacement), 2)
        for _ in 0..<20 { spring.step(scrollVelocity:-850,dt:1.0/120.0) }
        XCTAssertGreaterThan(spring.displacement,0)
        for _ in 0..<240 {
            spring.step(scrollVelocity:0,dt:1.0/120.0)
            XCTAssertLessThanOrEqual(abs(spring.displacement),10)
        }
        XCTAssertEqual(spring.displacement,0)
        XCTAssertEqual(spring.velocity,0)
    }
    func testNotebookSpringReleaseReboundsAndSleepsAcrossRefreshRates() {
        for rate:CGFloat in [30,60,120] {
            var spring=NotebookStickerSpring()
            for _ in 0..<Int(rate*0.22) { spring.step(scrollVelocity:950,dt:1/rate) }
            let released=spring.displacement
            XCTAssertLessThan(released,-3)
            spring.step(scrollVelocity:0,dt:1/rate)
            XCTAssertLessThan(spring.displacement,-2)
            var crossed=false
            for _ in 0..<Int(rate*1.5) {
                spring.step(scrollVelocity:0,dt:1/rate)
                crossed = crossed || spring.displacement>0.1
                XCTAssertLessThanOrEqual(abs(spring.displacement),10)
            }
            XCTAssertTrue(crossed)
            XCTAssertTrue(spring.settled)
        }
    }
    func testNotebookMixedPaperSizesAndReaderReturnIntent() {
        for ratio: CGFloat in [0.75,9.0/16.0,1,0.3] {
            let size = NotebookBrowseGeometry.paperSize(in:CGSize(width:390,height:575),extent:CGSize(width:ratio*100,height:100))
            XCTAssertEqual(size.width/size.height,ratio,accuracy:0.0001)
            XCTAssertLessThanOrEqual(size.width,351)
            XCTAssertLessThanOrEqual(size.height,559)
        }
        XCTAssertTrue(NotebookBrowseGeometry.readerReturn(translation:CGSize(width:12,height:-110),projected:CGSize(width:12,height:-150)))
        XCTAssertFalse(NotebookBrowseGeometry.readerReturn(translation:CGSize(width:100,height:-95),projected:CGSize(width:100,height:-180)))
        XCTAssertFalse(NotebookBrowseGeometry.readerReturn(translation:CGSize(width:4,height:-20),projected:CGSize(width:4,height:-300)))
        XCTAssertFalse(NotebookBrowseGeometry.readerReturn(translation:CGSize(width:0,height:-32),projected:CGSize(width:0,height:-300)))
        XCTAssertTrue(NotebookBrowseGeometry.readerReturn(translation:CGSize(width:0,height:-60),projected:CGSize(width:0,height:-300)))
    }
    func testNotebookProjectionWindowAndFocus() {
        XCTAssertEqual(NotebookBrowseGeometry.visibleIndices(position:0,count:0),0..<0)
        XCTAssertEqual(NotebookBrowseGeometry.visibleIndices(position:0,count:100),0..<6)
        XCTAssertEqual(NotebookBrowseGeometry.visibleIndices(position:99,count:100),94..<100)
        XCTAssertLessThanOrEqual(NotebookBrowseGeometry.visibleIndices(position:50.5,count:1000).count,12)
        let center=NotebookBrowseGeometry.projection(distance:0,width:390,reduced:false,focusWidth:350,pageWidth:350)
        let side=NotebookBrowseGeometry.projection(distance:1,width:390,reduced:false,focusWidth:350,pageWidth:260)
        let far=NotebookBrowseGeometry.projection(distance:4.7,width:390,reduced:false)
        XCTAssertEqual(center.opacity,1)
        XCTAssertEqual(center.offset,0)
        XCTAssertEqual(center.degrees,0)
        XCTAssertLessThanOrEqual(abs(side.degrees),22)
        XCTAssertLessThan(side.opacity,center.opacity)
        XCTAssertLessThan(side.depth,center.depth)
        XCTAssertEqual(far.opacity,0,accuracy:0.001)
    }
    func testNotebookMaterialMotionKeepsFixedStructureAndMovesLooseMedia() {
        let photo = PersonalLayer(sticker:"photo",at:.center,kind:.photo)
        let sticker = PersonalLayer(sticker:"sticker",at:.center,kind:.sticker)
        let motion = NotebookStickerMotion(displacement:8)
        XCTAssertNotEqual(motion.offset(photo,order:0),.zero)
        XCTAssertNotEqual(motion.offset(sticker,order:0),.zero)
        XCTAssertLessThan(abs(motion.offset(photo,order:0).width),abs(motion.offset(sticker,order:0).width))
        var fixed=photo;fixed.locked=true
        XCTAssertEqual(motion.offset(fixed,order:0),.zero)
        fixed=photo;fixed.calendarSlotDate="2026-12-15"
        XCTAssertEqual(motion.offset(fixed,order:0),.zero)
        XCTAssertTrue(NotebookBrowseGeometry.shouldMount(distance:2.9))
        XCTAssertFalse(NotebookBrowseGeometry.shouldMount(distance:3.1))
        XCTAssertEqual(NotebookStickerMotion.zero.offset(sticker,order:0),.zero)
    }

    @MainActor func testReaderMotionAndPagePlanResetAreIndependent() {
        let reader=NotebookReaderMotion()
        reader.update(offset:80,inertia:-5)
        XCTAssertEqual(reader.sample.offset,80)
        XCTAssertEqual(reader.sample.inertia,-5)
        reader.reset()
        XCTAssertEqual(reader.sample.offset,0)
        XCTAssertEqual(reader.sample.inertia,0)
        let pager=NotebookPagerMotion()
        var builds=0
        func plan()->NotebookPagerPagePlan {
            builds+=1
            return .init(page:PersonalPage(),size:CGSize(width:200,height:260),motionCount:0,accessibilityTitle:"Page")
        }
        let viewport=CGSize(width:390,height:600)
        _=pager.preparedPage("page-a",revision:1,viewport:viewport,build:plan)
        _=pager.preparedPage("page-a",revision:1,viewport:viewport,build:plan)
        XCTAssertEqual(builds,1)
        _=pager.preparedPage("page-b",revision:1,viewport:viewport,build:plan)
        _=pager.preparedPage("page-a",revision:2,viewport:viewport,build:plan)
        _=pager.preparedPage("page-a",revision:2,viewport:CGSize(width:430,height:600),build:plan)
        XCTAssertEqual(builds,4)
    }

    @MainActor func testCoarsePagerWindowAndReaderRegrab() {
        let window=NotebookPagerWindow()
        window.update(1.02)
        XCTAssertEqual(window.position,1)
        window.update(1.24)
        XCTAssertEqual(window.position,1)
        window.update(1.26)
        XCTAssertEqual(window.position,1.25)
        let reader=NotebookReaderMotion()
        reader.drag(offset:-80,motionEnabled:true,time:100)
        reader.interrupt()
        XCTAssertEqual(reader.sample.offset,-80)
        reader.drag(offset:-60,motionEnabled:true,time:100.02)
        XCTAssertEqual(reader.sample.offset,-60)
        reader.reset()
        XCTAssertEqual(reader.sample.inertia,0)
    }

    func testNeighborPrefetchInterleavesDensePagesWithoutDuplicateAssets() {
        let dense=(0..<100).map{"dense-\($0)"}
        let result=PersonalStore.interleavedPreviewKeys([dense,["other-bg","dense-0","other-photo"]],limit:5)
        XCTAssertEqual(result,["dense-0","other-bg","dense-1","dense-2","other-photo"])
        XCTAssertEqual(PersonalStore.interleavedPreviewKeys([["","a","a"],["a","b"]],limit:8),["a","b"])
        XCTAssertTrue(PersonalStore.interleavedPreviewKeys([dense],limit:0).isEmpty)
    }

    func testCoverRegrabDoesNotJumpAndSupportsReversal() {
        for progress:CGFloat in [0,0.2,0.5,0.8,1] {
            for translation:CGFloat in [-100,-20,0,20,100] {
                let base=NotebookBrowseGeometry.regrabBase(presentation:progress,translation:translation,travel:270)
                XCTAssertEqual(NotebookBrowseGeometry.returnProgress(base:base,translation:translation),progress,accuracy:0.00001)
            }
        }
        XCTAssertTrue(NotebookBrowseGeometry.shouldFinishReturn(progress:0.4,translation:CGSize(width:0,height:-30),projected:CGSize(width:0,height:-40)))
        XCTAssertFalse(NotebookBrowseGeometry.shouldFinishReturn(progress:0.8,translation:CGSize(width:0,height:-20),projected:CGSize(width:0,height:-22)))
        XCTAssertFalse(NotebookBrowseGeometry.shouldFinishReturn(progress:0.88,translation:CGSize(width:0,height:-32),projected:CGSize(width:0,height:-300)))
        XCTAssertFalse(NotebookBrowseGeometry.shouldFinishReturn(progress:0.7,translation:CGSize(width:0,height:35),projected:CGSize(width:0,height:70)))
    }

    @MainActor func testMotionSamplesAreIsolatedAndBounded() {
        let continuity=NotebookPlaybackContinuity()
        let first=NotebookPlaybackScope(continuity:continuity,page:"first").layer(UUID())
        let second=NotebookPlaybackScope(continuity:continuity,page:"second").layer(UUID())
        let a=first.key("system"),b=second.key("system")
        continuity.rememberSample(0.45,for:a)
        XCTAssertEqual(continuity.lastSample(a),0.45)
        XCTAssertNil(continuity.lastSample(b))
        continuity.rememberSample(.nan,for:a)
        XCTAssertEqual(continuity.lastSample(a),0.45)
        for i in 0..<100 {continuity.rememberSample(0.5,for:"asset-\(i)")}
        continuity.releaseFrames()
        XCTAssertEqual(continuity.lastSample(a),0.45)
        for i in 100..<NotebookPlaybackPhaseState.capacity+100 {
            continuity.rememberSample(0.5,for:"asset-\(i)")
        }
        XCTAssertNil(continuity.lastSample(a))
        continuity.reset()
        XCTAssertNil(continuity.lastSample("asset-99"))
    }

    @MainActor func testPreparedLayerDriverMatchesExistingInertiaAndSettlesWithoutObservers() {
        let driver=NotebookPagerLayerDriver()
        let layer=CALayer()
        let asset=PersonalLayer(sticker:"photo",at:.center,kind:.photo)
        let order=3,index=2
        let weight=NotebookStickerMotion.zero.weight(asset,order:order)
        driver.register(layer,index:index,weight:weight,order:order,reduced:false)
        XCTAssertEqual(driver.registeredCount,1)
        for position in [CGFloat(0.5),1,2,3] {
            let d:CGFloat=6
            driver.update(position:position,displacement:d)
            let expected=NotebookStickerMotion(displacement:d*max(0.18,1-abs(CGFloat(index)-position)*0.23))
            let pose=NotebookPagerLayerDriver.pose(driver.sample,index:index,weight:weight,order:order,reduced:false)
            XCTAssertEqual(pose.offset.width,expected.offset(asset,order:order).width,accuracy:0.001)
            XCTAssertEqual(pose.offset.height,expected.offset(asset,order:order).height,accuracy:0.001)
            XCTAssertEqual(pose.angle,expected.rotation(asset,order:order),accuracy:0.001)
            XCTAssertEqual(layer.affineTransform(),pose.affine)
        }
        driver.update(position:3,displacement:0)
        XCTAssertEqual(layer.affineTransform(),.identity)
        let settled=driver.sample
        driver.update(position:4,displacement:0)
        XCTAssertEqual(driver.sample,settled)
        driver.remove(layer)
        XCTAssertEqual(driver.registeredCount,0)
    }

    @MainActor func testArrivalAdmissionDoesNotConsumeNeighborOrCancelledTurn() {
        let session=NotebookPlaybackContinuity()
        let window=NotebookPagerWindow()
        let original=session.sessionID
        window.update(0.9,settled:false)
        XCTAssertNil(window.arrivalIndex)
        XCTAssertNil(session.arrivalEpoch("b"))
        window.update(0,settled:true)
        XCTAssertEqual(window.arrivalIndex,0)
        XCTAssertEqual(session.beginArrival("a",now:10),10)
        window.update(1.02,settled:true)
        XCTAssertEqual(window.arrivalIndex,1)
        window.clearAdmission()
        XCTAssertNil(window.arrivalIndex)
        XCTAssertEqual(session.beginArrival("b",now:11),11)
        XCTAssertEqual(session.beginArrival("a",now:12),10)
        session.releaseFrames()
        XCTAssertTrue(session.arrivalFinished("a",duration:0.5,now:12))
        session.skipArrival("none")
        XCTAssertTrue(session.arrivalSkipped("none"))
        XCTAssertTrue(session.arrivalFinished("none",duration:0.5,now:12))
        XCTAssertEqual(session.sessionID,original)
        session.reset()
        XCTAssertNil(session.arrivalEpoch("a"))
        XCTAssertFalse(session.arrivalSkipped("none"))
        XCTAssertNotEqual(session.sessionID,original)
        XCTAssertEqual(session.beginArrival("a",now:13),13)
    }

    func testNativeArrivalTracksPreserveSavedRecipeAndDecoration() {
        let asset=PersonalLayer(sticker:"photo",at:.center,kind:.photo)
        for effect in JournalPageRevealRecipe.Effect.allCases where effect != .none {
            var recipe=JournalPageRevealRecipe.initial;recipe.effect=effect
            for speed in JournalPageRevealRecipe.Speed.allCases {
                recipe.speed=speed
                for order in [0,1,29,59] {
                    let track=NotebookArrivalTrack(recipe:recipe,layer:asset,order:order)
                    XCTAssertEqual(track.delay,recipe.delay(order))
                    XCTAssertEqual(track.duration,recipe.duration)
                    XCTAssertEqual(track.scale,recipe.scale)
                    XCTAssertEqual(track.lift,recipe.lift)
                    XCTAssertEqual(track.progress(elapsed:track.end+1),1)
                    XCTAssertEqual(track.progress(elapsed:track.delay),0,accuracy:0.001)
                }
            }
        }
        var recipe=JournalPageRevealRecipe.initial
        let decoration=PersonalLayer(sticker:"",at:.center,kind:.decoration)
        XCTAssertTrue(NotebookArrivalPolicy.eligible(decoration,authored:recipe))
        recipe.effect = .none
        XCTAssertFalse(NotebookArrivalPolicy.eligible(decoration,authored:recipe))
    }

    func testReaderImageBudgetBoundsDenseOverlappingPages() {
        XCTAssertEqual(NotebookReaderImageBudget.tier(edge:120,detailAllowed:true),.small)
        XCTAssertEqual(NotebookReaderImageBudget.tier(edge:400,detailAllowed:true),.medium)
        XCTAssertEqual(NotebookReaderImageBudget.tier(edge:900,detailAllowed:true),.detail)
        XCTAssertEqual(NotebookReaderImageBudget.tier(edge:900,detailAllowed:false),.medium)
        var layers:[PersonalLayer]=[]
        for _ in 0..<60 {
            var photo=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center,kind:.photo)
            photo.photoAspect=1;photo.photoFrameWidth=300;photo.photoFrameHeight=300
            layers.append(photo)
        }
        let tiers=NotebookReaderImageBudget.tiers(layers,unit:1,scale:3,allowDetail:true)
        XCTAssertEqual(tiers.count,60)
        XCTAssertLessThanOrEqual(tiers.values.filter{$0 == .detail}.count,2)
        XCTAssertFalse(NotebookReaderImageBudget.tiers(layers,unit:1,scale:3,allowDetail:false).values.contains(.detail))
    }

    func testTemplateSubjectMovesOnceWithoutAnimatingItsFrameOrLockedArt() {
        var layer=PersonalLayer(sticker:"cat",at:.center)
        let loose=NotebookStickerMotion.zero.weight(layer,order:0)
        layer.studioSlotIndex=1;layer.studioInstanceMember=true
        let weight=NotebookStickerMotion.zero.weight(layer,order:0)
        XCTAssertGreaterThan(weight,0);XCTAssertLessThan(weight,loose)
        XCTAssertEqual(NotebookStickerMotion.zero.offset(layer,order:0),.zero)
        XCTAssertTrue(NotebookArrivalPolicy.eligible(layer,authored:nil))
        var authored=JournalPageRevealRecipe.initial;authored.effect = .none
        XCTAssertFalse(NotebookArrivalPolicy.eligible(layer,authored:authored))
        layer.locked=true
        XCTAssertEqual(NotebookStickerMotion.zero.weight(layer,order:0),0)
        XCTAssertFalse(NotebookArrivalPolicy.eligible(layer,authored:nil))
        layer.locked=nil;layer.kind = .photo
        XCTAssertGreaterThan(NotebookStickerMotion.zero.weight(layer,order:0),0)
        XCTAssertLessThan(NotebookStickerMotion.zero.weight(layer,order:0),weight)
        layer.locked=true
        XCTAssertEqual(NotebookStickerMotion.zero.weight(layer,order:0),0)
        layer.locked=nil
        XCTAssertFalse(NotebookArrivalPolicy.eligible(layer,authored:nil))
    }

    func testDefaultReaderArrivalDoesNotOverrideAuthoredNone() {
        XCTAssertEqual(NotebookArrivalPolicy.resolved(nil).effect,.together)
        var authored=JournalPageRevealRecipe.initial;authored.effect = .none
        XCTAssertEqual(NotebookArrivalPolicy.resolved(authored),authored)
        var fixed=PersonalLayer(sticker:"photo",at:.center,kind:.photo)
        XCTAssertTrue(NotebookArrivalPolicy.eligible(fixed,authored:nil))
        fixed.locked=true
        XCTAssertFalse(NotebookArrivalPolicy.eligible(fixed,authored:nil))
    }

    func testNewMotionFollowsLayerOrderButLegacyReadingOrderDecodes() throws {
        let right = PersonalLayer(sticker:"right",at:LayerPoint(x:0.8,y:0.4),kind:.photo)
        let left = PersonalLayer(sticker:"left",at:LayerPoint(x:0.2,y:0.4),kind:.photo)
        var page = PersonalPage()
        page.items = [right,left]
        XCTAssertEqual(JournalPageRevealRecipe.initial.rank(right,in:page),0)
        XCTAssertEqual(JournalPageRevealRecipe.initial.rank(left,in:page),1)
        var old = JournalPageRevealRecipe.initial
        old.order = .reading
        let reopened = try JSONDecoder().decode(JournalPageRevealRecipe.self,from:JSONEncoder().encode(old))
        XCTAssertEqual(reopened.rank(left,in:page),0)
        XCTAssertEqual(reopened.ranks(in:page)[left.id],0)
        XCTAssertEqual(reopened.ranks(in:page)[right.id],1)
    }

    func testCascadeDoesNotCollapseAfterTenOfThirtyItems() {
        var recipe = JournalPageRevealRecipe.initial
        for speed in JournalPageRevealRecipe.Speed.allCases {
            recipe.speed = speed
            let times=(0..<30).map { recipe.delay($0) }
            XCTAssertTrue(zip(times,times.dropFirst()).allSatisfy { $0.1-$0.0 >= 1.0/60.0 })
            XCTAssertLessThan(recipe.delay(999),1.0)
            XCTAssertTrue(times.allSatisfy(\.isFinite))
        }
        recipe.effect = .together
        XCTAssertEqual(recipe.delay(29),0)
    }

    func testActiveReaderDoesNotSilentlyFreezeMotionBeyondCoverBudget() {
        func digest(_ digit:String)->String {String(repeating:digit,count:64)}
        var media=(0..<7).map { _ in
            PersonalLayer(sticker:digest("a"),at:.center,kind:.photo)
        }
        for index in 0..<5 {media[index].photoMovie=digest("b")}
        media[4].motionPaused=true
        var sticker=PersonalLayer(sticker:digest("c"),at:.center,kind:.sticker)
        sticker.dynamicSticker=JournalDynamicSticker(frames:[digest("c"),digest("d")],fps:2,sourceMovie:digest("e"))
        media[5]=sticker
        var page=PersonalPage()
        page.items=media
        let expected=Set([media[0].id,media[1].id,media[2].id,media[3].id,sticker.id])
        XCTAssertEqual(JournalPlaybackBudget.foregroundIDs(page),expected)
        XCTAssertEqual(Set(media.filter(JournalPlaybackBudget.playsInReader).map(\.id)),expected)
        XCTAssertEqual(JournalPlaybackBudget.foregroundIDs(page,surface:.coverPreview).count,3)
        page.paperBackground=PaperBackgroundAsset(still:digest("f"),movie:digest("1"))
        let visible=Set([media[2].id,media[3].id,media[4].id,sticker.id])
        XCTAssertEqual(JournalPlaybackBudget.foregroundIDs(page,surface:.notebookPager),expected)
        XCTAssertEqual(JournalPlaybackBudget.foregroundIDs(page,surface:.notebookPager,visibleIDs:visible),
                       Set([media[2].id,media[3].id,sticker.id]))
        XCTAssertEqual(JournalPlaybackBudget.foregroundIDs(page),expected)
        XCTAssertEqual(JournalPlaybackBudget.foregroundIDs(page,surface:.coverPreview,visibleIDs:visible),
                       Set([media[2].id,media[3].id]))
        XCTAssertEqual(page.items[4].motionPaused,true)
        XCTAssertEqual(page.items[5].dynamicSticker,sticker.dynamicSticker)
    }

    func testCoverFlightGeometryHasExactEndpointsAndRejectsClippedSource() {
        let source = CGRect(x: 20, y: 100, width: 267, height: 358)
        let target = CGRect(x: 0, y: 0, width: 390, height: 760)
        XCTAssertTrue(JournalMotion.usableCover(source, viewport: target))
        XCTAssertFalse(JournalMotion.usableCover(source.offsetBy(dx: 230, dy: 0), viewport: target))
        XCTAssertEqual(JournalMotion.coverFrame(source: source, destination: target, progress: 0), source)
        XCTAssertEqual(JournalMotion.coverFrame(source: source, destination: target, progress: 1), target)
        let middle = JournalMotion.coverFrame(source: source, destination: target, progress: 0.5)
        XCTAssertEqual(middle.midX, (source.midX + target.midX) / 2, accuracy: 0.001)
        XCTAssertEqual(middle.height, (source.height + target.height) / 2, accuracy: 0.001)
    }

    func testEdgeBackRejectsVerticalAndNonEdgeDragsAndCancelsShortSwipe() {
        XCTAssertEqual(JournalMotion.edgeProgress(startX: 90, translation: CGSize(width: 160, height: 0), width: 340), 0)
        XCTAssertEqual(JournalMotion.edgeProgress(startX: 8, translation: CGSize(width: 60, height: 90), width: 340), 0)
        let short = JournalMotion.edgeProgress(startX: 8, translation: CGSize(width: 50, height: 5), width: 340)
        XCTAssertFalse(JournalMotion.shouldCompleteBack(progress: short, projected: 80, width: 340))
        XCTAssertTrue(JournalMotion.shouldCompleteBack(progress: 130, projected: 130, width: 340))
        XCTAssertTrue(JournalMotion.shouldCompleteBack(progress: 70, projected: 210, width: 340))
        XCTAssertFalse(JournalMotion.shouldCompleteBack(progress: 8, projected: 210, width: 340))
    }

    func testReaderTurnDirectionsAndBoundedFingerTracking() {
        XCTAssertEqual(JournalMotion.readerPageDirection(startX:150,translation:CGSize(width:-90,height:3)),1)
        XCTAssertEqual(JournalMotion.readerPageDirection(startX:150,translation:CGSize(width:90,height:3)),-1)
        XCTAssertEqual(JournalMotion.readerPageDirection(startX:12,translation:CGSize(width:90,height:3)),0)
        XCTAssertEqual(JournalMotion.readerPageDirection(startX:150,translation:CGSize(width:50,height:90)),0)
        XCTAssertEqual(JournalMotion.readerPageDirection(startX:150,translation:CGSize(width:10,height:0)),0)
        XCTAssertEqual(JournalMotion.readerPageOffset(-500,width:340),-340)
        XCTAssertEqual(JournalMotion.readerPageOffset(500,width:340),340)
        XCTAssertEqual(JournalMotion.readerPageOffset(-64,width:340),-64)
    }

    func testReaderTurnCommitRejectsShortAndVerticalOrReversedFlick() {
        XCTAssertFalse(JournalMotion.readerPageCommit(translation:CGSize(width:20,height:0),projected:CGSize(width:400,height:0),width:340))
        XCTAssertFalse(JournalMotion.readerPageCommit(translation:CGSize(width:45,height:0),projected:CGSize(width:-200,height:0),width:340))
        XCTAssertFalse(JournalMotion.readerPageCommit(translation:CGSize(width:90,height:100),projected:CGSize(width:300,height:100),width:340))
        XCTAssertTrue(JournalMotion.readerPageCommit(translation:CGSize(width:-90,height:5),projected:CGSize(width:-100,height:5),width:340))
        XCTAssertTrue(JournalMotion.readerPageCommit(translation:CGSize(width:45,height:0),projected:CGSize(width:170,height:0),width:340))
        XCTAssertFalse(JournalMotion.readerPageCommit(translation:CGSize(width:100,height:0),projected:CGSize(width:100,height:0),width:0))
    }

    func testMonthIntentUsesObservedDeltaWhenVelocityIsMissingOrNoisy() {
        XCTAssertTrue(JournalMotion.monthPanHasHorizontalIntent(translation:.init(width:14,height:2),velocity:.zero))
        XCTAssertTrue(JournalMotion.monthPanHasHorizontalIntent(translation:.init(width:-20,height:3),velocity:.init(width:0,height:90)))
        XCTAssertFalse(JournalMotion.monthPanHasHorizontalIntent(translation:.init(width:12,height:18),velocity:.init(width:100,height:0)))
        XCTAssertTrue(JournalMotion.monthPanHasHorizontalIntent(translation:.init(width:2,height:1),velocity:.init(width:90,height:5)))
    }

    func testMonthDirectionIgnoresDiagonalAndSmallMotion() {
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width: -120, height: 10)), 1)
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width: 100, height: 10)), -1)
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width: 40, height: 0)), 0)
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width: 100, height: 100)), 0)
    }

    func testMonthReleaseKeepsEstablishedThresholdAndRejectsShortFlick() {
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width:100,height:0),velocity:.zero,width:430),-1)
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width:-100,height:0),velocity:.zero,width:430),1)
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width:30,height:0),velocity:CGSize(width:2000,height:0),width:390),0)
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width:55,height:0),velocity:CGSize(width:900,height:0),width:390),-1)
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width:100,height:110),velocity:CGSize(width:1000,height:0),width:390),0)
    }

    func testCalendarSwipeBlocksActivationEvenWhenMonthDoesNotChange() {
        XCTAssertFalse(CalendarSwipeState().isDragging)
        let short = CalendarSwipeState(translation: CGSize(width: 25, height: 1))
        XCTAssertTrue(short.isDragging)
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width: 25, height: 1)), 0)
        let vertical = CalendarSwipeState(translation: CGSize(width: 1, height: 80))
        XCTAssertTrue(vertical.isDragging)
        XCTAssertEqual(vertical.offset, 0)
        let horizontal = CalendarSwipeState(translation: CGSize(width: -100, height: 5))
        XCTAssertTrue(horizontal.isDragging)
        XCTAssertLessThan(horizontal.offset, 0)
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width: -100, height: 5)), 1)
    }

    func testContentRevealTimingIsBoundedAndConsistent() {
        for style in [JournalRevealStyle.calendar,.paper,.tile] {
            XCTAssertGreaterThan(style.duration,0)
            XCTAssertLessThanOrEqual(style.duration,0.30)
            XCTAssertEqual(style.delay(order:-100),style.delay(order:0))
            XCTAssertGreaterThan(style.delay(order:29),style.delay(order:28))
            XCTAssertLessThan(style.delay(order:999),0.85)
            XCTAssertLessThan(style.delay(order:7)+style.duration,0.46)
            XCTAssertGreaterThanOrEqual(style.initialScale,0.9)
            XCTAssertLessThanOrEqual(style.lift,5)
        }
    }

    func testDailyPageWindowRefreshesBothEndsWithoutFutureDates() {
        let today="2026-12-09",day="2025-01-01"
        let window=DailyPageWindow.keys(around:day,today:today)
        XCTAssertEqual(window.count,361)
        XCTAssertEqual(window[180],day)
        XCTAssertFalse(DailyPageWindow.needsRefresh(window,day:day,today:today))
        XCTAssertTrue(DailyPageWindow.needsRefresh(window,day:window[2],today:today))
        XCTAssertTrue(DailyPageWindow.needsRefresh(window,day:window[358],today:today))
        let newer=DailyPageWindow.keys(around:window[358],today:today)
        XCTAssertTrue(newer.contains(window[358]))
        XCTAssertGreaterThan(newer.last!,window.last!)
        let end=DailyPageWindow.keys(around:today,today:today)
        XCTAssertEqual(end.last,today)
        XCTAssertFalse(DailyPageWindow.needsRefresh(end,day:today,today:today))
        XCTAssertTrue(DailyPageWindow.needsRefresh(end,day:today,today:"2026-12-10"))
    }

    func testDailyFlightRejectsInvalidSourceAndNeverProducesNonfiniteDestination() {
        let source=CGRect(x:20,y:40,width:200,height:300)
        XCTAssertTrue(DailyFlightGeometry.validSource(CGRect(x:0.2,y:0.1,width:0.5,height:0.6),in:source))
        XCTAssertFalse(DailyFlightGeometry.validSource(CGRect(x:0.8,y:0.1,width:0.5,height:0.6),in:source))
        XCTAssertFalse(DailyFlightGeometry.validSource(CGRect(x:0,y:0,width:1,height:1),in:.zero))
        XCTAssertEqual(DailyFlightGeometry.fit(CGSize(width:CGFloat.infinity,height:40),in:source),.zero)
        XCTAssertEqual(DailyFlightGeometry.fit(CGSize(width:100,height:100),in:source),CGRect(x:20,y:90,width:200,height:200))
        XCTAssertEqual(DailyFlightGeometry.artworkFrame(source),source.insetBy(dx:StickerGridMetrics.artworkInset,dy:StickerGridMetrics.artworkInset))
        XCTAssertEqual(DailyFlightGeometry.artworkFrame(.zero),.zero)
    }
    func testDailyFlightTargetsExcludeOffscreenPartialAndInvalidGeometry() {
        let visible=UUID(),partial=UUID(),outside=UUID(),invalid=UUID(),missing=UUID()
        let viewport=CGRect(x:0,y:100,width:320,height:500)
        let valid=CGRect(x:20,y:130,width:200,height:180)
        let frames:[UUID:CGRect]=[visible:valid,partial:CGRect(x:20,y:550,width:200,height:180),
            outside:CGRect(x:340,y:130,width:200,height:180),invalid:.zero]
        let targets=DailyFlightGeometry.visibleTargets(ids:[visible,partial,outside,invalid,missing],frames:frames,viewport:viewport)
        XCTAssertEqual(targets,[visible:valid])
        XCTAssertTrue(DailyFlightGeometry.visibleTargets(ids:[visible],frames:frames,viewport:.zero).isEmpty)
        XCTAssertTrue(DailyFlightGeometry.visibleTargets(ids:[outside],frames:frames,viewport:viewport).isEmpty)
    }

    func testDailyDensityFocusPreservesVisibleStickerAndViewportFraction() {
        let upper=UUID(),lower=UUID(),offscreen=UUID(),invalid=UUID()
        let viewport=CGRect(x:0,y:100,width:320,height:400)
        let frames:[UUID:CGRect]=[
            upper:CGRect(x:20,y:120,width:80,height:80),
            lower:CGRect(x:200,y:340,width:80,height:80),
            offscreen:CGRect(x:200,y:510,width:80,height:80),
            invalid:.zero
        ]
        let focus=DailyGridFocus.target(point:CGPoint(x:240,y:380),frames:frames,viewport:viewport)
        XCTAssertEqual(focus?.id,lower)
        XCTAssertEqual(focus?.fraction ?? -1,0.7,accuracy:0.001)
        XCTAssertEqual(DailyGridFocus.target(point:CGPoint(x:60,y:160),frames:frames,viewport:viewport)?.id,upper)
        XCTAssertNil(DailyGridFocus.target(point:CGPoint(x:240,y:510),frames:frames,viewport:viewport))
        XCTAssertNil(DailyGridFocus.target(point:CGPoint(x:240,y:380),frames:[offscreen:frames[offscreen]!,invalid:.zero],viewport:viewport))
        XCTAssertNil(DailyGridFocus.target(point:CGPoint(x:240,y:380),frames:frames,viewport:.zero))
    }

    func testRevealEpochRestartsOnlyOnNewArrivalOrReplay() {
        var epoch=JournalRevealEpoch()
        let a=UUID(),b=UUID()
        XCTAssertFalse(epoch.advance(phase:.reveal,replay:nil))
        XCTAssertFalse(epoch.advance(phase:.reveal,replay:nil))
        XCTAssertTrue(epoch.advance(phase:.arrival,replay:a))
        XCTAssertFalse(epoch.advance(phase:.arrival,replay:a))
        XCTAssertFalse(epoch.advance(phase:.immediate,replay:a))
        XCTAssertFalse(epoch.advance(phase:.arrival,replay:a))
        XCTAssertTrue(epoch.advance(phase:.arrival,replay:b))
        XCTAssertFalse(epoch.advance(phase:.immediate,replay:nil))
        XCTAssertFalse(epoch.advance(phase:.reveal,replay:nil))
        XCTAssertTrue(epoch.advance(phase:.arrival,replay:nil))
        XCTAssertFalse(epoch.advance(phase:.arrival,replay:nil))
        XCTAssertFalse(epoch.advance(phase:.concealed,replay:nil))
        XCTAssertTrue(epoch.advance(phase:.arrival,replay:nil))
    }

    func testReduceMotionDisablesCustomTransitions() {
        XCTAssertNil(JournalMotion.route(reduced: true))
        XCTAssertNil(JournalMotion.panel(reduced: true))
        XCTAssertNil(JournalMotion.local(reduced: true))
    }
}
