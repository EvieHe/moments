import XCTest
import UIKit
import ImageIO
@testable import MomentsPersonal

final class JournalImportExperienceTests:XCTestCase {
    @MainActor
    func testExplicitDynamicStillFallbackUsesExactSampleAndCutout() async throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:directory)}
        let format=UIGraphicsImageRendererFormat()
        format.scale=1
        let sampled=UIGraphicsImageRenderer(size:CGSize(width:120,height:80),format:format).image {ctx in
            UIColor.white.setFill();ctx.fill(CGRect(x:0,y:0,width:120,height:80))
        }
        let cutout=UIGraphicsImageRenderer(size:CGSize(width:30,height:30),format:format).image {ctx in
            UIColor.red.setFill();ctx.fill(CGRect(x:5,y:5,width:20,height:20))
        }
        let cutoutBytes=try XCTUnwrap(cutout.pngData())
        let url=directory.appendingPathComponent("cutout.png")
        try cutoutBytes.write(to:url)
        let session=DynamicStickerSession()
        session.source=sampled
        session.candidates=[.init(id:0,bounds:CGRect(x:0.1,y:0.1,width:0.3,height:0.3),url:url,preview:cutout)]
        let result=try session.staticReviewCandidate(0)
        guard case .still(let original,let separated)=result else{return XCTFail("Only explicit still fallback is allowed")}
        XCTAssertEqual(separated,cutoutBytes)
        XCTAssertEqual(original,try JournalSubjectLiftService.encodePNG(XCTUnwrap(sampled.cgImage)))
        XCTAssertNotEqual(original,separated)
        XCTAssertThrowsError(try session.staticReviewCandidate(1))
        XCTAssertEqual(session.candidates.count,1)
        let asyncResult=try await session.prepareStaticReviewCandidate(0)
        guard case .still(let asyncOriginal,let asyncCutout)=asyncResult else{return XCTFail("Expected still result")}
        XCTAssertEqual(asyncOriginal,original)
        XCTAssertEqual(asyncCutout,separated)
        let thumbnails=try await session.reviewThumbnails()
        XCTAssertEqual(thumbnails.count,1)
        XCTAssertNotNil(thumbnails[0])
    }

    @MainActor
    func testAsyncStickerReviewBudgetMatchesSynchronousDeduplication() async throws {
        let source=Data([1,2,3]),first=Data([4]),second=Data([5,6])
        let items:[JournalLayoutPreparedMedia]=[
            .sticker(.still(original:source,cutout:first)),
            .sticker(.still(original:source,cutout:second)),
            .sticker(.still(original:source,cutout:first))
        ]
        let counts=try await JournalLayoutPreparedMedia.uniqueByteCountsAsync(items)
        XCTAssertEqual(counts,JournalLayoutPreparedMedia.uniqueByteCounts(items))
        XCTAssertEqual(counts,[3,1,2])
    }

    func testMultipleSubjectsFromOnePhotoPreserveAllSlotsInUserSourceOrder() {
        XCTAssertEqual(JournalSubjectReviewSelection.groupedPermutation(preferred:["b","a","c"],canonical:["a","a","b","c","c"]),[2,0,1,3,4])
        XCTAssertEqual(JournalSubjectReviewSelection.groupedPermutation(preferred:["b","b","unselected"],canonical:["a","a","b"]),[2,0,1])
    }

    @MainActor
    func testDeferredMotionPersistsAcrossReloadAndUpgradesStablePlacement() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let format=UIGraphicsImageRendererFormat();format.scale=1
        func frame(_ color:UIColor)->Data {
            UIGraphicsImageRenderer(size:CGSize(width:40,height:40),format:format).image {ctx in
                color.setFill();ctx.fill(CGRect(x:5,y:5,width:30,height:30))
            }.pngData()!
        }
        let poster=frame(.red),original=frame(.blue),last=frame(.green)
        // ISO framing fixture exercises durable storage; it is not an AV clip
        // and never goes through the Vision/AV generation worker in this test.
        let movie=Data([0,0,0,8,109,111,111,118,0,0,0,16,109,100,97,116,0,1,2,3,4,5,6,7])
        let rect=CGRect(x:0.1,y:0.1,width:0.6,height:0.6)
        let job=JournalDeferredStickerMotion(poster:PersonalStore.digest(poster),original:PersonalStore.digest(original),
            sourceMovie:PersonalStore.digest(movie),time:0,subject:rect,canvas:CGRect(x:0,y:0,width:1,height:1),
            size:CGSize(width:40,height:40),baseEdge:10)
        let deferred=DynamicStickerResult(frames:[poster],still:original,movie:movie,fps:12,deferred:job)
        let day=PersonalDay.today
        let placed=try store.keepReviewedStickers([.sticker(.motion(deferred))],day:day)
        let originalLayer=try XCTUnwrap(placed.first)
        XCTAssertEqual(store.deferredStickerJobs(),[job])
        XCTAssertNil(originalLayer.dynamicSticker)
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.deferredStickerJobs(),[job])
        XCTAssertTrue(PersonalStore.referencedKeys(reopened.notebook).contains(job.sourceMovie))
        try reopened.completeDeferredMotion(job,result:DynamicStickerResult(frames:[poster,last],still:original,movie:movie,fps:12))
        let actual=try XCTUnwrap(reopened.displayPage(day).items.first(where:{$0.id==originalLayer.id}))
        var expected=originalLayer
        expected.deferredMotion=nil
        expected.dynamicSticker=JournalDynamicSticker(frames:[job.poster,PersonalStore.digest(last)],fps:12,sourceMovie:job.sourceMovie)
        XCTAssertEqual(actual,expected)
        XCTAssertEqual(reopened.notebook.stickers[job.poster]?.dynamicSticker,expected.dynamicSticker)
        XCTAssertTrue(reopened.deferredStickerJobs().isEmpty)
        XCTAssertEqual(reopened.bytes(job.poster),poster)
        XCTAssertThrowsError(try reopened.completeDeferredMotion(job,result:DynamicStickerResult(frames:[poster,last],still:original,movie:movie,fps:12)))
    }

    func testStickerReviewModeBatchAndIndividualChoicesRejectStaleResults() {
        let a=JournalSubjectReviewID(source:0,ordinal:0),b=JournalSubjectReviewID(source:0,ordinal:1)
        var choice=JournalSubjectMotionChoice()
        XCTAssertFalse(choice.motion(a,defaultMotion:false))
        XCTAssertTrue(choice.motion(a,defaultMotion:true))
        choice.setBatch(true)
        choice.toggle(b,defaultMotion:false)
        XCTAssertTrue(choice.motion(a,defaultMotion:false))
        XCTAssertFalse(choice.motion(b,defaultMotion:false))
        let still=JournalLayoutPreparedMedia.sticker(.still(original:Data([1]),cutout:Data([2])))
        let motion=JournalLayoutPreparedMedia.sticker(.motion(DynamicStickerResult(frames:[Data([1]),Data([2])],still:Data([3]),movie:Data([4]),fps:12)))
        XCTAssertTrue(choice.matches(still,id:b,defaultMotion:false))
        XCTAssertFalse(choice.matches(still,id:a,defaultMotion:false))
        XCTAssertTrue(choice.matches(motion,id:a,defaultMotion:false))
        choice.setBatch(false)
        XCTAssertFalse(choice.matches(motion,id:a,defaultMotion:true))
        XCTAssertTrue(choice.matches(still,id:a,defaultMotion:true))
        XCTAssertTrue(choice.overrides.isEmpty)
    }

    func testDeselectAllKeepsLaterSubjectResultsUnselected() {
        var selection=JournalSubjectReviewSelection()
        selection.replace(source:0,count:3,limit:30)
        selection.toggleAll(limit:30)
        selection.replace(source:1,count:4,limit:30)
        XCTAssertEqual(selection.available.count,7)
        XCTAssertTrue(selection.selected.isEmpty)
        selection.toggleAll(limit:30)
        selection.replace(source:2,count:2,limit:30)
        XCTAssertEqual(selection.selected.count,9)
    }

    @MainActor
    func testAsyncStillReviewDoesNotRequireMovieOrTracking() async throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:directory)}
        let sampled=UIGraphicsImageRenderer(size:CGSize(width:40,height:40)).image {ctx in
            UIColor.white.setFill();ctx.fill(CGRect(x:0,y:0,width:40,height:40))
        }
        let cutout=UIGraphicsImageRenderer(size:CGSize(width:20,height:20)).image {ctx in
            UIColor.red.setFill();ctx.fill(CGRect(x:2,y:2,width:16,height:16))
        }
        let data=try XCTUnwrap(cutout.pngData()),url=directory.appendingPathComponent("cutout.png")
        try data.write(to:url)
        let session=DynamicStickerSession()
        session.source=sampled
        session.candidates=[.init(id:0,bounds:CGRect(x:0,y:0,width:0.5,height:0.5),url:url,preview:cutout)]
        let result=try await session.prepareStaticReviewCandidate(0)
        guard case .still(let original,let bytes)=result else{return XCTFail("Expected still")}
        XCTAssertEqual(bytes,data)
        XCTAssertEqual(original,try JournalSubjectLiftService.encodePNG(XCTUnwrap(sampled.cgImage)))
        XCTAssertFalse(session.working)
        XCTAssertNil(session.result)
    }

    func testSubjectReviewDefaultsToAllAndPreservesDeselectOnNewResults() {
        var selection=JournalSubjectReviewSelection()
        selection.replace(source:0,count:3)
        let excluded=JournalSubjectReviewID(source:0,ordinal:1)
        selection.toggle(excluded,limit:12)
        selection.replace(source:1,count:3)
        XCTAssertEqual(selection.available.count,6)
        XCTAssertEqual(selection.selected.count,5)
        XCTAssertFalse(selection.selected.contains(excluded))
        selection.replace(source:0,count:3)
        XCTAssertFalse(selection.selected.contains(excluded))
        selection.toggle(JournalSubjectReviewID(source:1,ordinal:0),limit:12)
        XCTAssertEqual(selection.ordered,[.init(source:0,ordinal:0),.init(source:0,ordinal:2),.init(source:1,ordinal:1),.init(source:1,ordinal:2)])
        selection.toggleAll()
        XCTAssertEqual(selection.selected.count,6)
        selection.toggleAll()
        XCTAssertTrue(selection.selected.isEmpty)
    }

    func testSubjectReviewFiltersSourceGeometryAndMetadataInLockstep() throws {
        let original=URL(fileURLWithPath:"/tmp/original")
        let cutouts=(0..<3).map{URL(fileURLWithPath:"/tmp/subject-\($0).png")}
        let bounds=(0..<3).map{CGRect(x:Double($0)*0.2,y:0,width:0.1,height:0.1)}
        let metadata=DailyPhotoMetadata.camera(at:Date(timeIntervalSince1970:1_700_000_000),zone:.current)
        let source=JournalBatchSource(original:original,cutouts:cutouts,metadata:metadata,sourceBounds:bounds,photoIndex:7)
        let filtered=try XCTUnwrap(source.selectingSubjects([2,0]))
        XCTAssertEqual(filtered.original,original)
        XCTAssertEqual(filtered.cutouts,[cutouts[0],cutouts[2]])
        XCTAssertEqual(filtered.sourceBounds,[bounds[0],bounds[2]])
        XCTAssertEqual(filtered.photoIndex,7)
        XCTAssertEqual(filtered.metadata,metadata)
        XCTAssertNil(source.selectingSubjects([]))
    }

    func testSubjectReviewSingleSelectionCanSwitchSubject() {
        var selection=JournalSubjectReviewSelection()
        selection.replace(source:0,count:1,limit:1)
        XCTAssertEqual(selection.ordered,[.init(source:0,ordinal:0)])
        selection.replace(source:1,count:2,limit:1)
        XCTAssertTrue(selection.selected.isEmpty,"Do not choose an arbitrary subject for a single slot")
        selection.toggle(.init(source:0,ordinal:0),limit:1)
        selection.toggle(.init(source:1,ordinal:1),limit:1)
        XCTAssertEqual(selection.ordered,[.init(source:1,ordinal:1)])
        selection.replace(source:2,count:3,limit:1)
        XCTAssertEqual(selection.ordered,[.init(source:1,ordinal:1)])
    }

    func testReviewBudgetCountsSharedOriginalOnlyOnce() {
        let original=Data(repeating:7,count:1000)
        let cutouts=[Data([1,2]),Data([3,4,5]),Data([6,7,8,9])]
        let prepared:[JournalLayoutPreparedMedia]=cutouts.map{.sticker(.still(original:original,cutout:$0))}
        XCTAssertEqual(JournalLayoutPreparedMedia.uniqueByteCounts(prepared).reduce(0,+),1009)
        XCTAssertEqual(JournalLayoutPreparedMedia.uniqueByteCounts(prepared+[.photo(PickedPaperBackground(still:original,movie:nil))]).reduce(0,+),1009)
    }

    @MainActor
    func testDeadlineReturnsOnNonCooperativeProviderAndIgnoresLateResult() async throws {
        let good=try await JournalImportDeadline.run(seconds:2) {42}
        XCTAssertEqual(good,42)
        do {
            _=try await JournalImportDeadline.run(seconds:0.03) {
                try await Task.detached {
                    try await Task.sleep(for:.milliseconds(200))
                    return 99
                }.value
            }
            XCTFail("A stuck provider must release its loading state")
        } catch JournalImportDeadline.Failure.timedOut {}
        let task=Task { @MainActor in
            try await JournalImportDeadline.run(seconds:2) {
                try await Task.sleep(for:.seconds(1))
                return 123
            }
        }
        task.cancel()
        do {
            _=try await task.value
            XCTFail("Cancel must not produce a successful import")
        } catch is CancellationError {}
        try await Task.sleep(for:.milliseconds(250))
        let retried=try await JournalImportDeadline.run(seconds:2) {73}
        XCTAssertEqual(retried,73)
    }

    func testInterruptedDynamicImportRecoversMoreThan24NewFiles() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let media=root.appendingPathComponent("Media",isDirectory:true)
        try FileManager.default.createDirectory(at:media,withIntermediateDirectories:true)
        let marker=root.appendingPathComponent("PendingImportedMedia.json")
        let keys=(0..<38).map{String(format:"%064x",$0)}
        for key in keys {try Data([1]).write(to:media.appendingPathComponent(key))}
        try JSONEncoder().encode(keys).write(to:marker)
        let retained=try XCTUnwrap(keys.first)
        try JournalImportRecovery.recover(marker:marker,media:media,retained:[retained])
        XCTAssertTrue(FileManager.default.fileExists(atPath:media.appendingPathComponent(retained).path))
        for key in keys.dropFirst() {
            XCTAssertFalse(FileManager.default.fileExists(atPath:media.appendingPathComponent(key).path))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath:marker.path))
    }

    func testCorruptImportRecoveryEntryDoesNotDeleteOtherFiles() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let fm=FileManager.default
        let media=root.appendingPathComponent("Media",isDirectory:true)
        try fm.createDirectory(at:media,withIntermediateDirectories:true)
        let a=String(repeating:"a",count:64),b=String(repeating:"b",count:64)
        let first=media.appendingPathComponent(a),bad=media.appendingPathComponent(b)
        try Data([1,2,3]).write(to:first)
        try fm.createDirectory(at:bad,withIntermediateDirectories:false)
        let marker=root.appendingPathComponent("PendingImportedMedia.json")
        try JSONEncoder().encode([a,b]).write(to:marker)
        XCTAssertThrowsError(try JournalImportRecovery.recover(marker:marker,media:media,retained:[]))
        XCTAssertEqual(try Data(contentsOf:first),Data([1,2,3]))
        XCTAssertTrue(fm.fileExists(atPath:marker.path))
        try fm.removeItem(at:bad)
        try JournalImportRecovery.recover(marker:marker,media:media,retained:[a])
        XCTAssertEqual(try Data(contentsOf:first),Data([1,2,3]))
        XCTAssertFalse(fm.fileExists(atPath:marker.path))
    }

    func testImportBudgetIncludesEveryRetainedRetrySource() {
        XCTAssertTrue(JournalImportBudget.fits(adding:48_000_000,occupied:[40_000_000,40_000_000]))
        XCTAssertFalse(JournalImportBudget.fits(adding:48_000_001,occupied:[40_000_000,40_000_000]))
        XCTAssertFalse(JournalImportBudget.fits(adding:20_000_000,occupied:[100_000_000,10_000_000]))
        XCTAssertFalse(JournalImportBudget.fits(adding:0,occupied:[Int.max,Int.max]))
        XCTAssertFalse(JournalImportBudget.fits(adding:-1,occupied:[]))
        XCTAssertFalse(JournalImportBudget.fits(adding:1,occupied:[-1]))
        XCTAssertTrue(JournalImportBudget.fits(adding:0,occupied:[128_000_000]))
    }

    func testProgressIsBoundedAcrossEmptyCompleteAndRetriedBatches() {
        XCTAssertEqual(JournalImportProgress(total:0,completed:0).fraction,0)
        XCTAssertEqual(JournalImportProgress(total:12,completed:3).fraction,0.25)
        XCTAssertEqual(JournalImportProgress(total:12,completed:12).fraction,1)
        XCTAssertEqual(JournalImportProgress(total:12,completed:14).fraction,1)
        XCTAssertEqual(JournalImportProgress(total:12,completed:-1).fraction,0)
    }

    @MainActor
    func testLargeCapturedImagePreviewIsBoundedAndPreservesOriginal() throws {
        let format=UIGraphicsImageRendererFormat()
        format.scale=1
        let data=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:4096,height:3072),format:format).image {context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x:0,y:0,width:4096,height:3072))
        }.jpegData(compressionQuality:0.85))
        let before=PersonalStore.digest(data)
        let thumbnail=try XCTUnwrap(JournalImportPreview.thumbnail(data))
        XCTAssertLessThanOrEqual(max(thumbnail.width,thumbnail.height),160)
        XCTAssertEqual(Double(thumbnail.width)/Double(thumbnail.height),4.0/3.0,accuracy:0.02)
        XCTAssertEqual(PersonalStore.digest(data),before)
        XCTAssertNil(JournalImportPreview.thumbnail(Data([0,1,2,3])))
    }
    func testMixedSelectionCapacityAcrossAllLimits() {
        for limit in [1,12,30] {
            for library in 0...limit+1 {
                for captured in 0...limit+1 {
                    let policy=JournalImportCapacity(limit:limit,library:library,captured:captured)
                    XCTAssertEqual(policy.remaining,max(0,limit-library-captured))
                    XCTAssertEqual(policy.pickerLimit,max(1,limit-captured))
                    XCTAssertEqual(policy.canContinue,library+captured>0 && library+captured<=limit)
                }
            }
        }
    }

    @MainActor
    func testPreparedDailyMetadataStaysWithSourceDuringRetry() throws {
        let day=PersonalDay.today
        let first=DailyPhotoMetadata.camera(at:Date(timeIntervalSince1970:1_700_000_000),zone:TimeZone(secondsFromGMT:8*3600)!)
        let second=DailyPhotoMetadata(capturedAt:Date(timeIntervalSince1970:1_700_001_000),latitude:22.5,longitude:114.0)
        let draft=DailyCaptureDraft(day:day,preparedData:[Data([1]),Data([2]),Data([3])],preparedMetadata:[first,nil,second])
        XCTAssertEqual(draft.metadata(at:0),first)
        XCTAssertNil(draft.metadata(at:1))
        let retry=try XCTUnwrap(draft.retryDraft(indices:[2,0,2]))
        XCTAssertEqual(retry.preparedData,[Data([1]),Data([3])])
        XCTAssertEqual(retry.metadata(at:0),first)
        XCTAssertEqual(retry.metadata(at:1),second)
    }

    @MainActor
    func testInterruptedImportRemovesOnlyUnreferencedNewFiles() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let bytes=UIGraphicsImageRenderer(size:CGSize(width:16,height:16)).image {ctx in
            UIColor.systemRed.setFill();ctx.fill(CGRect(x:0,y:0,width:16,height:16))
        }.pngData()!
        let saved=try store.createImportedPage([PickedPaperBackground(still:bytes,movie:nil)],in:.diary)
        let live=try XCTUnwrap(saved.layers.first?.sticker)
        let orphan=PersonalStore.digest(Data([4,5,6]))
        let unrelated=PersonalStore.digest(Data([7,8,9]))
        let media=root.appendingPathComponent("Media",isDirectory:true)
        let pending=root.appendingPathComponent("PendingImportedMedia.json")
        try Data([4,5,6]).write(to:media.appendingPathComponent(orphan))
        try Data([7,8,9]).write(to:media.appendingPathComponent(unrelated))
        try JSONEncoder().encode([live,orphan]).write(to:pending)
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertTrue(reopened.canOpen(saved.key))
        XCTAssertEqual(reopened.bytes(live),bytes)
        XCTAssertFalse(FileManager.default.fileExists(atPath:media.appendingPathComponent(orphan).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath:media.appendingPathComponent(unrelated).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath:pending.path))
    }

    @MainActor
    func testPreparedGeometryIsStableAcrossRepeatedMediaAndCommit() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let bytes=UIGraphicsImageRenderer(size:CGSize(width:640,height:480)).image {ctx in
            UIColor.systemBlue.setFill();ctx.fill(CGRect(x:0,y:0,width:640,height:480))
        }.pngData()!
        let item=try PickedPaperBackground(still:bytes,movie:nil).preparingImportGeometry()
        XCTAssertEqual(item.importGeometry?.stillKey,PersonalStore.digest(bytes))
        XCTAssertEqual(try XCTUnwrap(item.importGeometry?.aspect),4.0/3.0,accuracy:0.01)
        let store=PersonalStore(root:root)
        for count in [1,3,12] {
            let start=ProcessInfo.processInfo.systemUptime
            let page=try store.createImportedPage(Array(repeating:item,count:count),in:.diary)
            let elapsed=(ProcessInfo.processInfo.systemUptime-start)*1000
            print("IMPORT_PREPARED_COMMIT count=\(count) duration_ms=\(elapsed)")
            XCTAssertEqual(page.layers.count,count)
            XCTAssertEqual(Set(page.layers.map(\.id)).count,count)
            XCTAssertTrue(store.displayPage(page.key).fitsPaper)
        }
    }

    @MainActor
    func testTwelveDistinctLargeOriginalsPrepareAndSaveMetrics() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let format=UIGraphicsImageRendererFormat();format.scale=1
        var originals:[PickedPaperBackground]=[]
        for index in 0..<12 {
            let bytes=try XCTUnwrap(autoreleasepool {
                UIGraphicsImageRenderer(size:CGSize(width:4096,height:3072),format:format).image {ctx in
                    UIColor(hue:CGFloat(index)/12,saturation:0.7,brightness:0.8,alpha:1).setFill()
                    ctx.fill(CGRect(x:0,y:0,width:4096,height:3072))
                    UIColor.white.setFill()
                    ctx.fill(CGRect(x:CGFloat(index)*25,y:0,width:12,height:3072))
                }.jpegData(compressionQuality:0.92)
            })
            originals.append(PickedPaperBackground(still:bytes,movie:nil))
        }
        let start=ProcessInfo.processInfo.systemUptime
        var prepared:[PickedPaperBackground]=[]
        for original in originals {
            prepared.append(try await Task.detached(priority:.userInitiated){try original.preparingImportGeometry()}.value)
        }
        let loadMS=(ProcessInfo.processInfo.systemUptime-start)*1000
        let store=PersonalStore(root:root)
        let saveStart=ProcessInfo.processInfo.systemUptime
        let page=try store.createImportedPage(prepared,in:.diary)
        let saveMS=(ProcessInfo.processInfo.systemUptime-saveStart)*1000
        print("IMPORT_DISTINCT_LARGE count=12 original_bytes=\(originals.reduce(0){$0+$1.still.count}) prepare_ms=\(loadMS) save_ms=\(saveMS)")
        XCTAssertEqual(page.layers.count,12)
        XCTAssertEqual(Set(page.layers.map(\.sticker)).count,12)
        XCTAssertTrue(store.displayPage(page.key).fitsPaper)
        for (layer,original) in zip(page.layers,originals) {
            XCTAssertEqual(store.bytes(layer.sticker),original.still)
        }
    }

    func testNaturalPackingRetainsAspectsAndDoesNotOverlap() {
        let samples=[CGSize(width:23,height:150),CGSize(width:200,height:45),CGSize(width:60,height:60),
                     CGSize(width:120,height:82),CGSize(width:80,height:150),CGSize(width:180,height:65)]
        for count in [1,2,5,12] {
            let sizes=(0..<count).map{samples[$0 % samples.count]}
            for paper in [CGRect(x:15,y:15,width:310,height:425),CGRect(x:15,y:15,width:310,height:242)] {
                for composition in JournalNaturalPacking.Composition.allCases {
                    let frames=JournalNaturalPacking.frames(for:sizes,in:paper,composition:composition)
                    XCTAssertEqual(frames,JournalNaturalPacking.frames(for:sizes,in:paper,composition:composition))
                    XCTAssertEqual(frames.count,count)
                    for (index,frame) in frames.enumerated() {
                        XCTAssertGreaterThanOrEqual(frame.minX,paper.minX-0.01)
                        XCTAssertGreaterThanOrEqual(frame.minY,paper.minY-0.01)
                        XCTAssertLessThanOrEqual(frame.maxX,paper.maxX+0.01)
                        XCTAssertLessThanOrEqual(frame.maxY,paper.maxY+0.01)
                        XCTAssertEqual(frame.width/frame.height,sizes[index].width/sizes[index].height,accuracy:0.001)
                        XCTAssertTrue(frames.dropFirst(index+1).allSatisfy{!$0.intersects(frame)})
                    }
                }
            }
        }
    }

    @MainActor
    func testCreationDraftDoesNotAllocatePageBeforeEditOrDone() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let book=JournalBook(name:"Travel",finish:.fine,paperRatio:.portrait)
        let ref=NotebookRef.custom(book.id)
        let cancelled=try store.beginCreationDraft(in:ref,day:PersonalDay.today,newBook:book)
        XCTAssertTrue(store.canOpen(cancelled))
        XCTAssertTrue(store.books.isEmpty)
        XCTAssertTrue(store.pageKeys(ref).isEmpty)
        XCTAssertFalse(PersonalStore(root:root).canOpen(cancelled))
        store.cancelCreationDraft(cancelled)
        XCTAssertFalse(store.canOpen(cancelled))
        XCTAssertTrue(store.books.isEmpty)
        let saved=try store.beginCreationDraft(in:ref,day:PersonalDay.today,newBook:book)
        try store.saveCreationDraft(saved)
        XCTAssertEqual(store.pageKeys(ref),[saved])
        XCTAssertTrue(PersonalStore(root:root).canOpen(saved))
        let edited=try store.beginCreationDraft(in:ref,day:PersonalDay.today)
        store.beginHistory()
        try store.draft("First line",day:edited)
        XCTAssertFalse(store.isCreationDraft(edited))
        XCTAssertTrue(store.canOpen(edited))
        XCTAssertEqual(PersonalStore(root:root).displayPage(edited).text,"First line")
        try store.undoEdit()
        XCTAssertTrue(store.canOpen(edited))
        XCTAssertEqual(store.displayPage(edited).text,"")
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(edited).text,"First line")
    }

    func testV4MixedSourceCapacityDoesNotPermitThirteenthItem() {
        XCTAssertEqual(JournalCreationCapacity.photoLimit(stickers:12),0)
        XCTAssertEqual(JournalCreationCapacity.photoLimit(stickers:30),0)
        XCTAssertEqual(JournalCreationCapacity.stickerLimit(photos:12),0)
        XCTAssertEqual(JournalCreationCapacity.stickerLimit(photos:1),11)
        XCTAssertTrue(JournalCreationCapacity.canSelectStyle(photos:0,stickers:30))
        XCTAssertFalse(JournalCreationCapacity.canSelectStyle(photos:1,stickers:30))
        XCTAssertFalse(JournalCreationCapacity.canSelectStyle(photos:2,stickers:11))
        XCTAssertEqual(JournalCreationCapacity.photoLimit(stickers:3,templateCapacity:29),26)
    }

    func testV4StickerSweepSelectionUsesPhysicalOrderAndCapacity() {
        let library=["left","middle","right","other"]
        let selected=Set(["left","middle","right","other"])
        let ordered=JournalCreationSelectionOrder.applying(selected,to:[],visits:["right","middle","left","other"],fallback:library,limit:3)
        XCTAssertEqual(ordered,["right","middle","left"])
        let removed=JournalCreationSelectionOrder.applying(Set(["right","left"]),to:ordered,visits:["middle"],fallback:library,limit:3)
        XCTAssertEqual(removed,["right","left"])
        XCTAssertEqual(JournalCreationSelectionOrder.applying(Set(["left","right","other"]),to:removed,visits:["other"],fallback:library,limit:3),["right","left","other"])
        // Lowering a limit never drops previously selected items silently;
        // the next event can remove one or more to regain valid capacity.
        XCTAssertEqual(JournalCreationSelectionOrder.applying(Set(ordered),to:ordered,visits:[],fallback:library,limit:1),ordered)
        XCTAssertEqual(JournalCreationSelectionOrder.applying(Set(["right"]),to:ordered,visits:[],fallback:library,limit:1),["right"])
    }

    func testV4SelectionPermutationKeepsRepeatedSubjectOrdinalsAndRetryOrder() {
        // Store order: source A's two subjects, source C, then sticker B.
        XCTAssertEqual(JournalCreationSelectionOrder.permutation(preferred:["A","B","C"],canonical:["A","A","C","B"]),[0,1,3,2])
        XCTAssertEqual(JournalCreationSelectionOrder.permutation(preferred:["B","A","C"],canonical:["A","C","B"]),[2,0,1])
        XCTAssertEqual(JournalCreationSelectionOrder.permutation(preferred:["A","B","C"],canonical:["A","C"]),[0,1])
        XCTAssertEqual(JournalCreationSelectionOrder.permutation(preferred:["A","B","C"],canonical:["A","C","B"]),[0,2,1])
        XCTAssertEqual(JournalCreationSelectionOrder.permutation(preferred:["B","B"],canonical:["A","B","B","C"]),[1,2,0,3])
    }

    @MainActor
    func testV4MonthSlotsKeepMissingDaysAndDailyRecordIdentity() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let data=creationPhoto(CGSize(width:70,height:100))
        let media=JournalLayoutPreparedMedia.sticker(.still(original:data,cutout:data))
        let days=["2024-02-01","2024-02-29"]
        for day in days {XCTAssertEqual(try store.recordCreationStickers([media],day:day,metadata:[nil]),1)}
        let records=try days.map{try XCTUnwrap(store.homeCalendarDailyMark($0))}
        XCTAssertNotEqual(records[0].id,records[1].id)
        XCTAssertEqual(records[0].asset,records[1].asset)
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=try XCTUnwrap(TimeZone(identifier:"Asia/Shanghai"))
        let date=try XCTUnwrap(calendar.date(from:DateComponents(year:2024,month:2,day:29,hour:12)))
        let period=JournalCreationMonth(date:date,calendar:calendar)
        XCTAssertEqual(period.days.count,29)
        let recipe=try XCTUnwrap(period.recipe(MomentTemplate(calendar:JournalCalendarRecipe(kind:.quiet,date:date))))
        XCTAssertNil(period.recipe(MomentTemplate(calendar:JournalCalendarRecipe(kind:.year,date:date))))
        let before=store.notebook.dailyStickers
        var source=PersonalPage();source.paperRatio = .portrait
        let plan=try store.creationTemplateSlotPlan(recipe,source:source,incomingCount:records.count,month:period,dateKeys:days)
        XCTAssertEqual(plan.incoming,[0:0,1:28])
        let result=try store.createImportedPage([],in:.diary,automatic:false,template:recipe,dailyRecords:records,month:period)
        let reopened=PersonalStore(root:root)
        let page=reopened.displayPage(result.key)
        let layers=page.retainedItems.filter{$0.dailyPlacementEvent != nil}
        XCTAssertEqual(Set(layers.compactMap(\.studioSlotIndex)),[0,28])
        XCTAssertEqual(Set(layers.compactMap{$0.dailyPlacementEvent?.recordID}),Set(records.map(\.id)))
        XCTAssertEqual(Set(layers.map(\.id)).count,2)
        XCTAssertEqual(reopened.notebook.dailyStickers,before)
        XCTAssertEqual(reopened.notebook.dailyRepresentatives,store.notebook.dailyRepresentatives)
        // An existing template's media must not be assigned to dates for
        // which the monthly snapshot has no record.
        let old=try store.createImportedPage([.init(still:creationPhoto(CGSize(width:90,height:70)),movie:nil)],
            in:.diary,template:MomentTemplate(.coast))
        let oldPage=store.displayPage(old.key)
        let appended=try store.appendCreationMedia([],stickerIDs:[],day:old.key,expected:oldPage,
            automatic:false,template:recipe,dailyRecords:records,month:period)
        let converted=store.displayPage(old.key)
        XCTAssertEqual(Set(appended.compactMap(\.studioSlotIndex)),[0,28])
        XCTAssertTrue(Set(old.layers.map(\.id)).isSubset(of:Set(converted.offPaperMedia.map(\.id))))
        XCTAssertEqual(converted.items.filter(\.hasMedia).count,2)
        try store.removeDailyRecords([records[0].id])
        let manifest=store.notebook
        XCTAssertThrowsError(try store.createImportedPage([],in:.diary,automatic:false,template:recipe,dailyRecords:records,month:period))
        XCTAssertEqual(store.notebook,manifest)
    }

    @MainActor
    func testV4FrozenDailyReferenceAndTargetCannotSilentlyChange() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=PersonalDay.today,data=creationPhoto(CGSize(width:100,height:140))
        XCTAssertEqual(try store.recordCreationStickers([.sticker(.still(original:data,cutout:data))],day:day,metadata:[nil]),1)
        let record=try XCTUnwrap(store.dailyRecords(day).first)
        let snapshot=try store.creationReferenceSnapshot(stickers:[],records:[record])
        let plan=JournalCreationSubmission(purpose:.free,notebook:.diary,dailyRecords:[record],
            referenceSnapshot:snapshot,expectedPaperRatio:.story)
        try store.validateCreationIntent(plan)
        try store.removeSticker(record.asset)
        try store.validateCreationIntent(plan) // retained daily art remains valid
        let changed=JournalCreationSubmission(purpose:.free,notebook:.diary,dailyRecords:[record],
            referenceSnapshot:snapshot,expectedPaperRatio:.square)
        XCTAssertThrowsError(try store.validateCreationIntent(changed))
        try store.removeDailyRecords([record.id])
        let before=store.notebook
        XCTAssertThrowsError(try store.validateCreationIntent(plan))
        XCTAssertEqual(store.notebook,before)
    }

    @MainActor
    func testV4BackgroundStylePreparationMatchesCommitAndNeverWrites() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let original=creationPhoto(CGSize(width:1600,height:1200))
        let cutout=creationPhoto(CGSize(width:340,height:760))
        let photo=try PickedPaperBackground(still:original,movie:nil).preparingImportGeometry()
        let subject=JournalLayoutPreparedMedia.sticker(.still(original:original,cutout:cutout))
        let id=try XCTUnwrap(store.collectCreationStickers([subject],scope:nil,day:PersonalDay.today).first)
        let plan=JournalCreationSubmission(purpose:.collage,notebook:.diary,originals:[photo],stickers:[id],extracted:[subject],mediaOrder:[2,0,1])
        let before=store.notebook
        let started=ProcessInfo.processInfo.systemUptime
        let prepared=try await store.prepareCreationStylePreview(plan)
        print("MOMENTS_V4_TIMING|mixed-style-prepare|"+String(ProcessInfo.processInfo.systemUptime-started))
        XCTAssertEqual(store.notebook,before)
        let synchronous=try store.creationLayoutPreview(plan)
        XCTAssertEqual(prepared.page.items.map(\.sticker),synchronous.items.map(\.sticker))
        XCTAssertEqual(prepared.page.items.map(\.stickerAspect),synchronous.items.map(\.stickerAspect))
        XCTAssertEqual(prepared.page.items.map(\.photoAspect),synchronous.items.map(\.photoAspect))
        XCTAssertFalse(prepared.allowed.isEmpty)
        let choice=try XCTUnwrap(JournalDirectLayout.allCatalogChoices(count:3).first(where:{prepared.allowed.contains($0.id)}))
        let reused=try await store.prepareCreationStylePreview(plan,reusing:prepared.page)
        XCTAssertEqual(reused.page.items,prepared.page.items)
        XCTAssertEqual(reused.allowed,prepared.allowed)
        let result=try store.createImportedPage([photo],in:.diary,stickerIDs:[id],extracted:[subject],mediaOrder:[2,0,1],layoutChoice:choice)
        XCTAssertEqual(result.layers.map(\.sticker),prepared.page.items.map(\.sticker))
        XCTAssertTrue(result.layers.allSatisfy{$0.directLayoutChoice==choice.id})
        var target=prepared.page;target.items=[]
        let predicted=try JournalDirectLayout.initial(prepared.page.items,on:target,choice:choice)
        XCTAssertEqual(result.layers.map(\.directLayoutOuterBounds),predicted.map(\.directLayoutOuterBounds))
        XCTAssertEqual(result.layers.map(\.at),predicted.map(\.at))
        XCTAssertEqual(result.layers.map(\.photoFrameWidth),predicted.map(\.photoFrameWidth))
        XCTAssertEqual(store.pageKeys(.diary),[result.key])
    }

    @MainActor
    func testV4ExistingPagePreviewMatchesAppendGeometryAndPreservesOriginal() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=PersonalDay.today
        let data=creationPhoto(CGSize(width:100,height:140))
        let subject=JournalLayoutPreparedMedia.sticker(.still(original:data,cutout:data))
        XCTAssertEqual(try store.recordCreationStickers([subject],day:day,metadata:[nil]),1)
        let record=try XCTUnwrap(store.dailyRecords(day).first)
        let created=try store.createImportedPage([],in:.diary,automatic:false,dailyRecords:[record])
        let baseline=store.displayPage(created.key),before=store.notebook
        let snapshot=try store.creationReferenceSnapshot(stickers:[],records:[record])
        let plan=JournalCreationSubmission(purpose:.collage,notebook:.diary,page:created.key,baseline:baseline,
            dailyRecords:[record],referenceSnapshot:snapshot,expectedPaperRatio:.story)
        let prepared=try await store.prepareCreationStylePreview(plan)
        XCTAssertEqual(store.notebook,before)
        let paper=try XCTUnwrap(prepared.page.fixedBounds)
        let choice=try XCTUnwrap(JournalDirectLayout.singleChoices(try XCTUnwrap(prepared.page.items.first),in:paper)
            .first(where:{prepared.allowed.contains($0.id)}))
        let solved=try XCTUnwrap(prepared.placementBounds[choice.id])
        let added=try store.appendCreationMedia([],stickerIDs:[],day:created.key,expected:baseline,
            automatic:true,layoutChoice:choice,dailyRecords:[record])
        XCTAssertEqual(added.first?.directLayoutOuterBounds,solved)
        let page=store.displayPage(created.key)
        XCTAssertEqual(page.items.first,baseline.items.first)
        XCTAssertEqual(added.first?.dailyPlacementEvent?.recordID,record.id)
        XCTAssertNotEqual(added.first?.id,baseline.items.first?.id)
        XCTAssertEqual(store.dailyRecords(day),[record])
        XCTAssertThrowsError(try store.appendCreationMedia([],stickerIDs:[],day:created.key,expected:baseline,
            automatic:false,dailyRecords:[record]))
        XCTAssertEqual(store.displayPage(created.key),page)
    }

    @MainActor
    func testV4DailyFreeAppendPreservesLegacyVacantPaperPlacement() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=PersonalDay.today
        let data=creationPhoto(CGSize(width:100,height:140))
        XCTAssertEqual(try store.recordCreationStickers([.sticker(.still(original:data,cutout:data))],day:day,metadata:[nil]),1)
        let record=try XCTUnwrap(store.dailyRecords(day).first)
        let key=try store.createImportedPage([],in:.diary,automatic:false,dailyRecords:[record]).key
        let baseline=store.displayPage(key)
        let added=try store.appendCreationMedia([],stickerIDs:[],day:key,expected:baseline,automatic:false,dailyRecords:[record])
        let page=store.displayPage(key)
        XCTAssertEqual(page.items.first,baseline.items.first)
        XCTAssertEqual(added.count,1)
        XCTAssertEqual(added.first?.dailyPlacementEvent?.recordID,record.id)
        XCTAssertNotEqual(added.first?.id,baseline.items.first?.id)
        XCTAssertTrue(page.fitsPaper)
        let oldBounds=PaperBoardGeometry.occupied(baseline.items)
        XCTAssertFalse(oldBounds.intersects(PaperBoardGeometry.occupied(added)))
        XCTAssertEqual(store.dailyRecords(day),[record])
        XCTAssertEqual(PersonalStore(root:root).displayPage(key),page)
    }

    @MainActor
    func testV4PreparedExtractionStylesPreserveOriginalRecordingAndExplicitCollection() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let original=creationPhoto(CGSize(width:120,height:90))
        let cutout=creationPhoto(CGSize(width:60,height:80))
        let day=PersonalDay.today,id=PersonalStore.digest(cutout)
        let media=JournalLayoutPreparedMedia.sticker(.still(original:original,cutout:cutout))
        let free=try store.createImportedPage([],in:.diary,automatic:false,extracted:[media])
        XCTAssertEqual(free.layers.first?.sourcePhoto,PersonalStore.digest(original))
        let records=store.dailyRecords(day)
        XCTAssertEqual(records.count,1)
        XCTAssertNil(store.notebook.stickers[id])
        XCTAssertNotNil(store.notebook.retainedDailyStickers?[id])
        let preview=try store.creationLayoutPreview(JournalCreationSubmission(purpose:.collage,notebook:.diary,extracted:[media]))
        let paper=try XCTUnwrap(preview.fixedBounds)
        let layout=try XCTUnwrap(JournalDirectLayout.singleChoices(try XCTUnwrap(preview.items.first),in:paper).first)
        let before=store.notebook
        XCTAssertThrowsError(try store.createImportedPage([],in:.diary,automatic:false,extracted:[media],collect:true,layoutChoice:layout))
        XCTAssertEqual(store.notebook,before)
        let collage=try store.createImportedPage([],in:.diary,extracted:[media],layoutChoice:layout)
        XCTAssertEqual(collage.layers.first?.directLayoutChoice,layout.id)
        let template=try store.createImportedPage([],in:.diary,automatic:false,template:MomentTemplate(.coast),extracted:[media],collect:true)
        XCTAssertEqual(template.layers.count,1)
        XCTAssertNotNil(store.notebook.stickers[id])
        XCTAssertEqual(store.dailyRecords(day),records)
        _=try store.createImportedPage([],in:.diary,automatic:false,stickerIDs:[id])
        XCTAssertEqual(PersonalStore(root:root).dailyRecords(day),records)
    }

    @MainActor
    func testV4DailyRecordReuseKeepsRecordIdentityAndDoesNotWriteNewDailyRecords() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let asset=creationPhoto(CGSize(width:60,height:90))
        let first=creationPhoto(CGSize(width:90,height:60)),second=creationPhoto(CGSize(width:80,height:70))
        let day=PersonalDay.today
        XCTAssertEqual(try store.recordCreationStickers([.sticker(.still(original:first,cutout:asset)),.sticker(.still(original:second,cutout:asset))],day:day,metadata:[nil,nil]),2)
        let records=store.dailyRecords(day)
        let result=try store.createImportedPage([],in:.diary,automatic:false,dailyRecords:records)
        XCTAssertEqual(result.layers.compactMap{$0.dailyPlacementEvent?.recordID},records.map(\.id))
        XCTAssertEqual(Set(result.layers.map(\.id)).count,2)
        XCTAssertEqual(result.layers.map(\.sourcePhoto),records.map{Optional($0.source)})
        XCTAssertEqual(store.dailyRecords(day),records)
        let baseline=store.displayPage(result.key)
        XCTAssertThrowsError(try store.appendCreationMedia([],stickerIDs:[],day:result.key,expected:baseline,automatic:false,dailyRecords:[records[0],records[0]]))
        XCTAssertEqual(store.displayPage(result.key),baseline)
    }

    @MainActor
    func testV4ExplicitLayoutChoiceIsCommittedOnceAndInvalidChoiceDoesNotWrite() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let photos=[CGSize(width:80,height:120),CGSize(width:120,height:80)].map {
            PickedPaperBackground(still:creationPhoto($0),movie:nil)
        }
        let choice=try XCTUnwrap(JournalDirectLayout.allCatalogChoices(count:2).last)
        let result=try store.createImportedPage(photos,in:.diary,layoutChoice:choice)
        XCTAssertEqual(result.layers.map(\.directLayoutChoice),Array(repeating:Optional(choice.id),count:2))
        XCTAssertEqual(store.pageKeys(.diary),[result.key])
        XCTAssertEqual(PersonalStore(root:root).displayPage(result.key).items.map(\.directLayoutChoice),result.layers.map(\.directLayoutChoice))
        let invalid=try XCTUnwrap(JournalDirectLayout.allCatalogChoices(count:3).first)
        let before=store.notebook
        XCTAssertThrowsError(try store.createImportedPage(photos,in:.diary,layoutChoice:invalid))
        XCTAssertEqual(store.notebook,before)
        XCTAssertThrowsError(try store.createImportedPage(photos,in:.diary,automatic:false,layoutChoice:choice))
        XCTAssertEqual(store.notebook,before)
    }

    @MainActor
    func testV4FreeAndCollageCommitRespectMixedMediaPermutation() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let a=creationPhoto(CGSize(width:80,height:120))
        let b=creationPhoto(CGSize(width:120,height:80))
        let c=creationPhoto(CGSize(width:60,height:60))
        let id=try XCTUnwrap(store.collectCreationStickers([.sticker(.still(original:c,cutout:c))],scope:nil,day:PersonalDay.today).first)
        let originals=[PickedPaperBackground(still:a,movie:nil),PickedPaperBackground(still:b,movie:nil)]
        let expected=[PersonalStore.digest(a),id,PersonalStore.digest(b)]
        for automatic in [false,true] {
            let created=try store.createImportedPage(originals,in:.diary,automatic:automatic,stickerIDs:[id],mediaOrder:[0,2,1])
            XCTAssertEqual(created.layers.map(\.sticker),expected)
            XCTAssertEqual(Set(PersonalStore(root:root).displayPage(created.key).retainedItems.filter(\.hasMedia).map(\.sticker)),Set(expected))
        }
        let before=store.notebook
        XCTAssertThrowsError(try store.createImportedPage(originals,in:.diary,automatic:false,stickerIDs:[id],mediaOrder:[0,0,1]))
        XCTAssertEqual(store.notebook,before)
        // A photo fallback from subject review is not a pure-sticker selection.
        XCTAssertThrowsError(try store.createImportedPage([],in:.diary,automatic:false,stickerIDs:Array(repeating:id,count:12),extracted:[.photo(originals[0])]))
        XCTAssertEqual(store.notebook,before)
    }

    @MainActor
    func testFreeCreationAndTemplateOverflowRetainEveryOriginal() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let originals=[CGSize(width:80,height:240),CGSize(width:160,height:90),CGSize(width:80,height:80)].map {size in
            PickedPaperBackground(still:creationPhoto(size),movie:nil)
        }
        let new=try store.createImportedPage(originals,in:.diary,automatic:false)
        XCTAssertTrue(new.layers.allSatisfy{$0.directLayoutGroup==nil && $0.crop==nil})
        for (layer,source) in zip(new.layers,originals) {
            XCTAssertEqual(store.bytes(layer.sticker),source.still)
        }
        let result=try store.createImportedPage(originals,in:.diary,automatic:false,template:MomentTemplate(.coast))
        XCTAssertNotEqual(new.key,result.key)
        let reopened=PersonalStore(root:root)
        let templated=reopened.displayPage(result.key)
        XCTAssertEqual(templated.items.filter(\.hasMedia).count,1)
        XCTAssertEqual(templated.offPaperMedia.count,2)
        XCTAssertEqual(Set(templated.retainedItems.filter(\.hasMedia).map(\.sticker)),
                       Set(originals.map{PersonalStore.digest($0.still)}))
        XCTAssertTrue(reopened.page(PersonalDay.today).items.isEmpty)
    }

    @MainActor
    func testCollageFitAndRoundTripKeepCropAndIdentity() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let originals=[CGSize(width:90,height:150),CGSize(width:170,height:100)].map {size in
            PickedPaperBackground(still:creationPhoto(size),movie:nil)
        }
        let result=try store.createImportedPage(originals,in:.diary)
        let fixed=store.displayPage(result.key),ids=Set(result.layers.map(\.id))
        store.beginHistory()
        try store.setCollageContain(true,ids:ids,groupDefault:true,day:result.key,expected:fixed)
        let contained=store.displayPage(result.key)
        for layer in contained.items {
            XCTAssertTrue(layer.directLayoutContainsPhoto)
            XCTAssertEqual(layer.photoContentWidth/layer.photoContentHeight,try XCTUnwrap(layer.photoAspect),accuracy:0.001)
        }
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(result.key),fixed)
        try store.applyNaturalComposition(.orderly,ids:ids,day:result.key,expected:fixed)
        let natural=store.displayPage(result.key)
        XCTAssertTrue(natural.items.allSatisfy{$0.directLayoutGroup==nil && $0.previousCollage != nil})
        try store.restoreCollage(ids:ids,day:result.key,expected:natural)
        let restored=store.displayPage(result.key)
        XCTAssertEqual(restored.items.map(\.id),fixed.items.map(\.id))
        XCTAssertEqual(restored.items.map(\.at),fixed.items.map(\.at))
        XCTAssertEqual(restored.items.map(\.logicalAspect),fixed.items.map(\.logicalAspect))
        XCTAssertEqual(restored.items.map(\.directLayoutChoice),fixed.items.map(\.directLayoutChoice))
    }

    @MainActor
    func testSelectedStickerReuseAndUndoDoNotChangeCollection() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let data=creationPhoto(CGSize(width:80,height:120))
        let prepared=JournalLayoutPreparedMedia.sticker(.still(original:data,cutout:data))
        let ids=try store.collectCreationStickers([prepared],scope:nil,day:PersonalDay.today)
        let id=try XCTUnwrap(ids.first)
        XCTAssertTrue(store.pageKeys(.diary).isEmpty)
        let result=try store.createImportedPage([],in:.diary,automatic:false,stickerIDs:[id,id])
        XCTAssertEqual(Set(result.layers.map(\.id)).count,2)
        XCTAssertEqual(Set(result.layers.map(\.sticker)),[id])
        store.beginHistory()
        let source=store.displayPage(result.key)
        let added=try store.appendCreationMedia([],stickerIDs:[id],day:result.key,expected:source,automatic:false)
        XCTAssertEqual(added.count,1)
        XCTAssertThrowsError(try store.appendCreationMedia([],stickerIDs:[id],day:result.key,expected:source,automatic:false))
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(result.key),source)
        XCTAssertNotNil(store.notebook.stickers[id])
    }

    @MainActor
    func testFreeStickerThirtyOnOccupiedPaperPreservesScaleAndUndo() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let source=creationPhoto(CGSize(width:240,height:240))
        let large=creationPhoto(CGSize(width:120,height:120))
        let small=creationPhoto(CGSize(width:60,height:60))
        let records:[JournalLayoutPreparedMedia]=[.sticker(.still(original:source,cutout:large)),.sticker(.still(original:source,cutout:small))]
        let ids=try store.collectCreationStickers(records,scope:nil,day:PersonalDay.today)
        XCTAssertEqual(ids.count,2)
        let batch=(0..<30).map{ids[$0%2]}
        let result=try store.createImportedPage([],in:.diary,automatic:false,stickerIDs:batch)
        XCTAssertEqual(result.layers.count,30)
        XCTAssertEqual(Set(result.layers.map(\.id)).count,30)
        let expectedLarge=136.0,expectedSmall=68.0
        for (index,layer) in result.layers.enumerated() {
            XCTAssertEqual(Double(layer.logicalSize().width),index%2==0 ? expectedLarge:expectedSmall,accuracy:0.01)
        }
        let before=store.displayPage(result.key)
        let box=PaperBoardGeometry.occupied(result.layers)
        let paper=try XCTUnwrap(before.fixedBounds)
        XCTAssertEqual(box.midX,paper.midX,accuracy:0.001)
        XCTAssertEqual(box.midY,paper.midY,accuracy:0.001)
        for (a,b) in zip(result.layers,result.layers.dropFirst()) {XCTAssertLessThan(a.at.x,b.at.x);XCTAssertLessThan(a.at.y,b.at.y)}
        store.beginHistory()
        let added=try store.appendCreationMedia([],stickerIDs:batch,day:result.key,expected:before,automatic:false)
        XCTAssertEqual(added.count,30)
        let after=store.displayPage(result.key)
        XCTAssertEqual(after.items.count,60)
        XCTAssertEqual(Array(after.items.prefix(30)),before.items)
        XCTAssertTrue(after.offPaperMedia.isEmpty)
        XCTAssertEqual(added.map{$0.logicalSize()},result.layers.map{$0.logicalSize()})
        XCTAssertEqual(PersonalStore(root:root).displayPage(result.key),after)
        XCTAssertThrowsError(try store.appendCreationMedia([],stickerIDs:batch+[ids[0]],day:result.key,expected:after,automatic:false))
        XCTAssertEqual(store.displayPage(result.key),after)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(result.key),before)
    }

    func testFreeStickerSingleSmallSourceAndAbsoluteSize() throws {
        var tiny=PersonalLayer(sticker:"tiny",at:.center,sourcePhoto:"source")
        tiny.templateStickerBaseEdge=5.44;tiny.stickerAspect=0.5
        var page=PersonalPage();page.paperRatio = .portrait
        let layer=try XCTUnwrap(JournalFreeStickerImport.place([tiny],on:page).first)
        XCTAssertEqual(layer.stickerLongestEdge,136,accuracy:0.001)
        XCTAssertEqual(layer.at.x,0.5,accuracy:0.001)
        XCTAssertEqual(layer.at.y,2.0/3,accuracy:0.001)
        let large=JournalFreeStickerImport.resized(layer,to:1100,paper:page.fixedBounds)
        XCTAssertEqual(large.stickerLongestEdge,1100,accuracy:0.001)
        XCTAssertTrue(large.editorPropertiesValid)
        let small=JournalFreeStickerImport.resized(large,to:3.4,paper:page.fixedBounds)
        XCTAssertEqual(small.stickerLongestEdge,3.4,accuracy:0.001)
        let again=JournalFreeStickerImport.resized(small,to:1100,paper:page.fixedBounds)
        XCTAssertEqual(again.stickerLongestEdge,1100,accuracy:0.001)
        XCTAssertEqual(again.stickerAspect,tiny.stickerAspect)
        var tinyAuthored=tiny;tinyAuthored.scale=0.25;tinyAuthored.templateStickerBaseEdge=0.5
        XCTAssertEqual(JournalFreeStickerImport.resized(tinyAuthored,to:tinyAuthored.stickerLongestEdge,paper:page.fixedBounds),tinyAuthored)
        page.items=[layer]
        let transformed=try PaperPairGeometry.transformed(page,ids:[layer.id],anchor:CGPoint(x:170,y:340*2/3),factor:8,rotation:0,translation:.zero,allowIndependentClipping:true)
        XCTAssertEqual(try XCTUnwrap(transformed.items.first).stickerLongestEdge,1088,accuracy:0.001)
        XCTAssertTrue(transformed.fitsPaper)
    }

    @MainActor
    func testFreeStickerGeometryMetadataSurvivesPngDownsampling() throws {
        let source=creationPhoto(CGSize(width:240,height:240))
        let sampled=try XCTUnwrap(UIImage(data:creationPhoto(CGSize(width:60,height:60)))?.cgImage)
        let encoded=try JournalSubjectLiftService.encodePNG(sampled,sourceBaseEdge:81.6)
        XCTAssertEqual(try XCTUnwrap(PersonalStore.freeStickerBaseEdge(cutout:encoded,source:source)),81.6,accuracy:0.01)
    }

    func testFreeStickerReviewSelectionCapsAtThirty() {
        var selection=JournalSubjectReviewSelection()
        selection.replace(source:0,count:35,limit:JournalFreeStickerImport.limit)
        XCTAssertEqual(selection.available.count,35)
        XCTAssertEqual(selection.selected.count,30)
        selection.toggle(.init(source:0,ordinal:34),limit:JournalFreeStickerImport.limit)
        XCTAssertEqual(selection.selected.count,30)
        selection.toggle(.init(source:0,ordinal:0),limit:JournalFreeStickerImport.limit)
        selection.toggle(.init(source:0,ordinal:34),limit:JournalFreeStickerImport.limit)
        XCTAssertTrue(selection.selected.contains(.init(source:0,ordinal:34)))
        selection.toggleAll(limit:JournalFreeStickerImport.limit)
        XCTAssertTrue(selection.selected.isEmpty)
        selection.toggleAll(limit:JournalFreeStickerImport.limit)
        XCTAssertEqual(selection.selected.count,30)
    }

    @MainActor
    func testCreationDailyRecordingKeepsDateIdentityWithoutCreatingPage() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day="2026-10-07"
        let data=creationPhoto(CGSize(width:70,height:100))
        let input=JournalLayoutPreparedMedia.sticker(.still(original:data,cutout:data))
        XCTAssertEqual(try store.recordCreationStickers([input],day:day,metadata:[nil]),1)
        XCTAssertEqual(try store.recordCreationStickers([input],day:day,metadata:[nil]),0)
        XCTAssertTrue(store.pageKeys(.diary).isEmpty)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.notebook.dailyStickers?.map(\.day),[day])
        XCTAssertTrue(reopened.pageKeys(.diary).isEmpty)
    }

    @MainActor
    func testMotionStickerShareExportsActualAnimatedFrames() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        let frames=try [UIColor.systemRed,UIColor.systemBlue].enumerated().map {index,color in
            let bytes=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:20,height:20)).image { context in
                color.setFill()
                context.fill(CGRect(x:CGFloat(index*3),y:0,width:12,height:14))
            }.pngData())
            let url=root.appendingPathComponent("\(index).png")
            try bytes.write(to:url,options:.atomic)
            return url
        }
        let files=try BatchStickerMotionExport.write([.init(frames:frames,fps:4)],in:root.appendingPathComponent("Export"))
        let url=try XCTUnwrap(files.first)
        let source=try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL,nil))
        XCTAssertEqual(CGImageSourceGetCount(source),2)
        for index in 0..<2 {XCTAssertNotNil(CGImageSourceCreateImageAtIndex(source,index,nil))}
    }

    @MainActor
    func testV4SmallCutoutFillsTheSameSlotAtBothZoomLimits() throws {
        let paper=JournalPaperRatio.portrait.extent
        var layer=PersonalLayer(sticker:"test",at:.center)
        layer.stickerAspect=0.5
        layer.templateStickerBaseEdge=5.44
        let hero=MomentTemplate(cafe:.moonNotes)
        let large=try hero.arranged(layer,index:0,in:paper)
        XCTAssertEqual(large.logicalSize().height,paper.height,accuracy:0.001)
        XCTAssertEqual(large.logicalSize().width,paper.height/2,accuracy:0.001)
        XCTAssertTrue(large.stickerSizeValid)
        XCTAssertEqual(layer.templateStickerBaseEdge,5.44)
        let clock=MomentTemplate(pet:.hours)
        let small=try clock.arranged(large,index:2,in:paper)
        XCTAssertEqual(small.logicalSize().height,0.15*paper.height,accuracy:0.001)
        let again=try hero.arranged(small,index:0,in:paper)
        XCTAssertEqual(again.logicalSize().height,large.logicalSize().height,accuracy:0.001)
        var oversized=layer;oversized.templateStickerBaseEdge=800
        let compact=try clock.arranged(oversized,index:2,in:paper)
        XCTAssertEqual(compact.logicalSize().height,small.logicalSize().height,accuracy:0.001)
    }

    @MainActor
    func testV4TemplateChoiceAndFillProgressDistinguishCapacityAndType() {
        let cutout=MomentTemplate(pet:.adventure),photo=MomentTemplate(cafe:.moonNotes)
        for stickers in [true,false] {
            let best=JournalTemplateSelection.priority(stickers ? cutout:photo,count:1,stickersOnly:stickers)
            let other=JournalTemplateSelection.priority(stickers ? photo:cutout,count:1,stickersOnly:stickers)
            XCTAssertLessThan(best,other)
        }
        let exact=JournalTemplateSelection.priority(MomentTemplate(winter:.quiet),count:3,stickersOnly:true)
        let partial=JournalTemplateSelection.priority(MomentTemplate(pet:.hours),count:3,stickersOnly:true)
        let overflow=JournalTemplateSelection.priority(cutout,count:3,stickersOnly:true)
        XCTAssertLessThan(exact,partial)
        XCTAssertLessThan(partial,overflow)
        XCTAssertTrue(JournalTemplateSelection.fillProgress(selected:4,capacity:4).hasSuffix("4 / 4"))
        XCTAssertTrue(JournalTemplateSelection.fillProgress(selected:3,capacity:4).hasSuffix("3 / 4"))
        XCTAssertEqual(JournalTemplateSelection.fillProgress(selected:4,capacity:4),studioText("已选 4 / 4","Selected 4 / 4"))
        XCTAssertEqual(JournalTemplateSelection.fillProgress(selected:4,capacity:1),studioText("入页 1 · 素材区 3","1 on page · 3 in tray"))
    }

    @MainActor
    func testV4SparseClockPreviewMatchesPersistedOrderWithoutSampleMedia() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        var page=PersonalPage();page.paperRatio = .portrait
        let originals=[60,80,100].map {creationPhoto(CGSize(width:CGFloat($0),height:100))}
        let media=originals.map{JournalLayoutPreparedMedia.sticker(.still(original:$0,cutout:$0))}
        for kind in [PetLifeTemplate.hours,.busyDay] {
            let recipe=MomentTemplate(pet:kind)
            let pair=try store.creationTemplateSlotPlan(recipe,source:page,incomingCount:2)
            XCTAssertEqual(pair.incoming,[0:0,1:6])
            let three=try store.creationTemplateSlotPlan(recipe,source:page,incomingCount:3)
            XCTAssertEqual(three.incoming,[0:0,1:4,2:8])
            let result=try store.createImportedPage([],in:.diary,automatic:false,template:recipe,extracted:media)
            let saved=PersonalStore(root:root).displayPage(result.key)
            let layers=saved.items.filter{$0.studioSlotIndex != nil && $0.isSticker}
            XCTAssertEqual(layers.count,3)
            XCTAssertTrue(saved.offPaperMedia.isEmpty)
            XCTAssertEqual(saved.paperRatio,.story)
            let extra=try store.creationTemplateSlotPlan(recipe,source:saved,incomingCount:1)
            XCTAssertEqual(extra.incoming,[0:2])
            for layer in layers {XCTAssertEqual(extra.previous[layer.id],layer.studioSlotIndex)}
            XCTAssertEqual(JournalTemplateSelection.slots(Array(1..<12),for:recipe,count:1),[6])
            for (offset,bytes) in originals.enumerated() {
                let item=try XCTUnwrap(layers.first{$0.sticker==PersonalStore.digest(bytes)})
                XCTAssertEqual(item.studioSlotIndex,three.incoming[offset])
            }
        }
    }

    @MainActor
    func testV4FutureDailyStickerSurvivesReopenWithoutOpeningAFutureJournal() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=PersonalDay.key(try XCTUnwrap(PersonalDay.calendar.date(byAdding:.day,value:7,to:Date())))
        let data=creationPhoto(CGSize(width:90,height:120))
        let media=JournalLayoutPreparedMedia.sticker(.still(original:data,cutout:data))
        XCTAssertFalse(store.canOpen(day))
        XCTAssertThrowsError(try store.recordCreationStickers([media],day:"2026-02-31",metadata:[nil]))
        XCTAssertEqual(try store.recordCreationStickers([media],day:day,metadata:[nil]),1)
        XCTAssertEqual(try store.recordCreationStickers([media],day:day,metadata:[nil]),0)
        let reopened=PersonalStore(root:root)
        XCTAssertTrue(reopened.dailyRecords(PersonalDay.today).isEmpty)
        XCTAssertFalse(reopened.canOpen(day))
        XCTAssertTrue(reopened.pageKeys(.diary).isEmpty)
        XCTAssertEqual(reopened.nearestDailyDate(PersonalDay.today,direction:1),day)
        XCTAssertNil(reopened.nearestDailyDate(PersonalDay.today,direction:1,today:PersonalDay.today))
        let days=DailyPageWindow.keys(around:day)
        XCTAssertEqual(days.count,361)
        XCTAssertEqual(days.dropFirst(180).first,day)
        let record=try XCTUnwrap(reopened.homeCalendarDailyMark(day))
        let created=try reopened.createImportedPage([],in:.diary,day:day,automatic:false,dailyRecords:[record])
        XCTAssertEqual(created.layers.first?.dailyPlacementEvent?.day,day)
        XCTAssertEqual(reopened.dailyRecords(day),[record])
        XCTAssertThrowsError(try reopened.beginCreationDraft(in:.diary,day:day))
    }

    @MainActor
    func testLegacyNovemberStickerExportsWithoutInventingDailyRecords() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day="2024-11-07"
        let month=JournalCreationMonth(date:try XCTUnwrap(PersonalDay.date(day)),calendar:PersonalDay.calendar)
        let data=creationPhoto(CGSize(width:52,height:69))
        let original=try store.place(data,original:nil,day:day,at:.center).layer
        let (period,records)=store.monthSources(month)
        XCTAssertTrue(records.isEmpty)
        XCTAssertEqual(period.journalDays,[day])
        let recipe=try XCTUnwrap(period.recipe(MomentTemplate(.lamp,date:Date())))
        let created=try store.createImportedPage([],in:.diary,automatic:false,template:recipe,month:period)
        let page=PersonalStore(root:root).displayPage(created.key)
        let item=try XCTUnwrap(page.items.first{$0.studioSlotIndex==6 && $0.isSticker})
        XCTAssertNotEqual(item.id,original.id)
        XCTAssertEqual(item.sticker,original.sticker)
        XCTAssertNil(item.dailyPlacementEvent)
        XCTAssertTrue(store.dailyRecords(day).isEmpty)
        XCTAssertEqual(store.representativeLayer(day)?.id,original.id)
        let media=JournalLayoutPreparedMedia.sticker(.still(original:data,cutout:data))
        XCTAssertEqual(try store.recordCreationStickers([media],day:day,metadata:[nil]),1)
        let (updated,current)=store.monthSources(month)
        XCTAssertTrue(updated.journalMarks.isEmpty)
        XCTAssertEqual(current.count,1)
        let before=store.pageKeys(.diary)
        XCTAssertThrowsError(try store.createImportedPage([],in:.diary,automatic:false,template:recipe,month:period))
        XCTAssertEqual(store.pageKeys(.diary),before)
    }

    @MainActor
    func testFullNovemberExportUsesBrowsedMonthAndKeepsEveryDate() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let calendar=PersonalDay.calendar
        let date=try XCTUnwrap(PersonalDay.date("2024-11-01"))
        let month=JournalCreationMonth(date:date,calendar:calendar)
        let unrelated=try XCTUnwrap(PersonalDay.date("2024-12-16"))
        let image=creationPhoto(CGSize(width:52,height:69))
        let media=JournalLayoutPreparedMedia.sticker(.still(original:image,cutout:image))
        XCTAssertEqual(month.days.count,30)
        for key in month.days+["2024-12-16"] {
            XCTAssertEqual(try store.recordCreationStickers([media],day:key,metadata:[nil]),1)
        }
        let records=month.days.compactMap{store.homeCalendarDailyMark($0)}
        XCTAssertEqual(records.map(\.day),month.days)
        let before=store.notebook.dailyStickers
        let representatives=store.notebook.dailyRepresentatives
        var source=PersonalPage();source.paperRatio = .portrait
        let paper=try XCTUnwrap(source.fixedBounds)
        let recipes=[MomentTemplate(.lamp,date:unrelated),
            MomentTemplate(calendar:JournalCalendarRecipe(kind:.quiet,date:unrelated)),
            MomentTemplate(calendar:JournalCalendarRecipe(kind:.blue,date:unrelated))]
        for original in recipes {
            let recipe=try XCTUnwrap(month.recipe(original))
            let planned=try store.creationTemplateSlotPlan(recipe,source:source,incomingCount:30,month:month,dateKeys:records.map(\.day))
            let grid=recipe.calendarDefinition?.slots(in:paper)
            for i in 0..<30 {
                XCTAssertEqual(planned.incoming[i],i)
                XCTAssertEqual(recipe.slot(i,in:paper,calendarSlots:grid).frame,recipe.slot(i,in:paper).frame)
            }
            let result=try store.createImportedPage([],in:.diary,automatic:false,template:recipe,dailyRecords:records,month:month)
            let reopened=PersonalStore(root:root)
            let layers=reopened.displayPage(result.key).items.filter{$0.dailyPlacementEvent != nil}
            XCTAssertEqual(layers.count,30)
            for i in records.indices {
                let layer=try XCTUnwrap(layers.first{$0.studioSlotIndex==i})
                XCTAssertEqual(layer.dailyPlacementEvent?.day,month.days[i])
                XCTAssertEqual(layer.dailyPlacementEvent?.recordID,records[i].id)
            }
            XCTAssertEqual(reopened.notebook.dailyStickers,before)
            XCTAssertEqual(reopened.notebook.dailyRepresentatives,representatives)
        }
    }

    @MainActor
    func testTemplateUsesVisibleCutoutWithoutChangingCollectionOrDate() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let format=UIGraphicsImageRendererFormat()
        format.scale=1;format.opaque=false
        let data=UIGraphicsImageRenderer(size:CGSize(width:180,height:160),format:format).pngData {ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(x:20,y:32,width:20,height:60))
        }
        let media=JournalLayoutPreparedMedia.sticker(.still(original:creationPhoto(CGSize(width:180,height:160)),cutout:data))
        let key=try XCTUnwrap(store.collectCreationStickers([media],scope:nil,day:PersonalDay.today).first)
        let before=store.notebook.dailyStickers
        let recipe=MomentTemplate(pet:.adventure)
        let work=try store.createImportedPage([],in:.diary,automatic:false,template:recipe,stickerIDs:[key])
        let reopened=PersonalStore(root:root)
        let layer=try XCTUnwrap(reopened.displayPage(work.key).items.first{$0.studioSlotIndex==0 && $0.isSticker})
        XCTAssertEqual(try XCTUnwrap(layer.stickerAspect),1.0/3.0,accuracy:0.001)
        let trim=try XCTUnwrap(layer.templateStickerTrim)
        XCTAssertEqual(trim.pixelRect(width:180,height:160).size,CGSize(width:20,height:60))
        XCTAssertEqual(reopened.bytes(key),data)
        XCTAssertEqual(reopened.notebook.dailyStickers,before)
    }

    @MainActor
    func testTinyTemplateReplacementRetainsFrameAcrossOrientationsAndSources() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let large=creationPhoto(CGSize(width:440,height:440))
        let horizontal=creationPhoto(CGSize(width:24,height:8))
        let vertical=creationPhoto(CGSize(width:8,height:24))
        let recipe=MomentTemplate(cafe:.keepFrame)
        let photos=(0..<4).map{_ in PickedPaperBackground(still:large,movie:nil)}
        let created=try store.createImportedPage(photos,in:.diary,automatic:false,template:recipe)
        let key=created.key
        let original=store.displayPage(key)
        let target=try XCTUnwrap(original.items.first{$0.studioSlotIndex==1 && $0.isPhoto})
        let other=original.items.filter{$0.id != target.id}
        let size=target.logicalSize()
        let first=JournalLayoutPreparedMedia.sticker(.still(original:large,cutout:horizontal))
        let second=JournalLayoutPreparedMedia.sticker(.still(original:large,cutout:vertical))
        let sticker=try XCTUnwrap(store.collectCreationStickers([first],scope:nil,day:PersonalDay.today).first)
        try store.replaceWithCollectedSticker(sticker,target:target,day:key)
        let a=try XCTUnwrap(store.displayPage(key).items.first{$0.id==target.id})
        XCTAssertEqual(a.logicalSize().width,size.width,accuracy:0.01)
        try store.replaceWithReviewedSticker(second,target:a,day:key,expected:store.displayPage(key))
        let b=try XCTUnwrap(store.displayPage(key).items.first{$0.id==target.id})
        XCTAssertEqual(b.logicalSize().height,size.height,accuracy:0.01)
        XCTAssertEqual(b.at,target.at)
        XCTAssertEqual(b.angle,target.angle)
        XCTAssertThrowsError(try store.replaceWithReviewedSticker(first,target:a,day:key,expected:original))
        try store.replaceWithCollectedSticker(sticker,target:b,day:key)
        let c=try XCTUnwrap(store.displayPage(key).items.first{$0.id==target.id})
        XCTAssertEqual(c.logicalSize().width,size.width,accuracy:0.01)
        try store.replacePhoto(large,objectID:target.id,day:key)
        let saved=PersonalStore(root:root).displayPage(key)
        let last=try XCTUnwrap(saved.items.first{$0.id==target.id})
        XCTAssertTrue(last.isPhoto)
        XCTAssertEqual(last.logicalSize().width,size.width,accuracy:0.01)
        XCTAssertEqual(last.logicalSize().height,size.height,accuracy:0.01)
        XCTAssertEqual(last.studioSlotIndex,target.studioSlotIndex)
        XCTAssertEqual(saved.items.filter{$0.id != target.id},other)
    }

    @MainActor
    func testBreakingMewsFinishReopenAndBlankCancellationKeepOneOriginal() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let source=creationPhoto(CGSize(width:90,height:150))
        let cutout=creationPhoto(CGSize(width:57,height:82))
        let subject=JournalLayoutPreparedMedia.sticker(.still(original:source,cutout:cutout))
        let recipe=MomentTemplate(pet:.mews)
        let commit=JournalCreationSubmission(purpose:.template,notebook:.diary,extracted:[subject],template:recipe)
        await store.prepareTemplateSubjects(commit)
        let page=try store.createImportedPage([],in:.diary,automatic:false,template:recipe,extracted:[subject])
        try store.finish(page.key)
        try store.rememberPage(page.key)
        let blank=try store.beginCreationDraft(in:.diary,day:PersonalDay.today)
        store.cancelCreationDraft(blank)
        let restored=PersonalStore(root:root)
        XCTAssertEqual(restored.pageKeys(.diary),[page.key])
        XCTAssertEqual(restored.lastPage(.diary),page.key)
        let saved=restored.displayPage(page.key)
        XCTAssertEqual(saved.paperRatio,.story)
        XCTAssertEqual(saved.items.filter{$0.studioSlotIndex==0 && $0.isSticker}.count,1)
        XCTAssertEqual(restored.bytes(PersonalStore.digest(source)),source)
        XCTAssertEqual(restored.bytes(PersonalStore.digest(cutout)),cutout)
        XCTAssertEqual(restored.dailyRecords(PersonalDay.today).count,1)
    }

    @MainActor
    func testSameSourceHonoursRemovedPlaceWithoutChangingAnotherDay() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day="2024-11-07",next="2024-11-08"
        let original=creationPhoto(CGSize(width:125,height:145))
        let a=JournalLayoutPreparedMedia.sticker(.still(original:original,cutout:creationPhoto(CGSize(width:31,height:42))))
        let b=JournalLayoutPreparedMedia.sticker(.still(original:original,cutout:creationPhoto(CGSize(width:43,height:54))))
        let location=DailyPhotoMetadata(latitude:22.5,longitude:114.0)
        try store.recordCreationStickers([a],day:day,metadata:[location])
        let first=try XCTUnwrap(store.dailyRecords(day).first)
        try store.setDailyPlace(first.id,name:"",removeLocation:true)
        try store.recordCreationStickers([a,b],day:day,metadata:[location,location])
        try store.recordCreationStickers([b],day:next,metadata:[location])
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.dailyRecords(day).count,2)
        XCTAssertTrue(reopened.dailyRecords(day).allSatisfy{$0.metadata.latitude==nil && $0.metadata.longitude==nil})
        XCTAssertEqual(reopened.dailyRecords(next).first?.metadata.latitude,location.latitude)
    }

    @MainActor
    func testV4ThreeSelectedPhotosKeepOrderWhenOneRepresentationFails() async throws {
        let inputs=[41,52,63].map {creationPhoto(CGSize(width:CGFloat($0),height:60))}
        var batch=PersonalStore.OrderedLayoutImport()
        for (index,bytes) in inputs.enumerated() {
            let provider=NSItemProvider()
            if index==2 {
                provider.registerDataRepresentation(forTypeIdentifier:"public.jpeg",visibility:.all) {done in
                    done(nil,NSError(domain:"TestPhotoProvider",code:1))
                    return nil
                }
            }
            provider.registerDataRepresentation(forTypeIdentifier:"public.png",visibility:.all) {done in
                done(bytes,nil)
                return nil
            }
            if index==2 {XCTAssertEqual(provider.registeredTypeIdentifiers.first,"public.jpeg")}
            let item=try await PaperBackgroundLoader.loadForeground(provider,mixed:true,creation:true)
            XCTAssertTrue(batch.insert(item,at:index))
        }
        XCTAssertEqual(batch.ordered.map(\.still),inputs)
        let unreadable=NSItemProvider()
        unreadable.registerDataRepresentation(forTypeIdentifier:"public.png",visibility:.all) {done in
            done(Data([0]),nil)
            return nil
        }
        let flattened=try XCTUnwrap(UIImage(data:inputs[0])?.jpegData(compressionQuality:0.9))
        unreadable.registerDataRepresentation(forTypeIdentifier:"public.jpeg",visibility:.all) {done in
            done(flattened,nil)
            return nil
        }
        do {
            _=try await PaperBackgroundLoader.loadForeground(unreadable,mixed:true,creation:true)
            XCTFail("An unreadable source must remain eligible for explicit retry")
        } catch PersonalStorageError.invalid {}
    }

    @MainActor
    private func creationPhoto(_ size:CGSize)->Data {
        UIGraphicsImageRenderer(size:size).image {context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(origin:.zero,size:size))
        }.pngData()!
    }

}
