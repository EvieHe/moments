import XCTest
import UIKit
@testable import MomentsPersonal

@MainActor
final class EditorR6Tests:XCTestCase {
    func testNewReaderGatesDoNotChangeLegacyVersions() {
        XCTAssertEqual(MomentsSchema.backupVersion(capture:false,composition:false,v31:false,editor:true),8)
        XCTAssertEqual(MomentsSchema.archiveVersion(capture:false,composition:false,v31:false,editor:true),9)
        XCTAssertEqual(MomentsSchema.workVersion(extendedPage:true,editor:true),4)
        XCTAssertFalse(MomentsSchema.acceptsBackup(7,capture:false,composition:false,editor:true))
        XCTAssertTrue(MomentsSchema.acceptsBackup(8,capture:false,composition:false,editor:true))
        XCTAssertFalse(MomentsSchema.acceptsArchive(8,capture:false,composition:false,editor:true))
        XCTAssertTrue(MomentsSchema.acceptsArchive(9,capture:false,composition:false,editor:true))
        XCTAssertFalse(MomentsSchema.acceptsWork(3,minimumReader:3,extendedPage:true,editor:true))
        XCTAssertTrue(MomentsSchema.acceptsWork(4,minimumReader:4,extendedPage:true,editor:true))
        XCTAssertEqual(MomentsSchema.backupVersion(capture:false,composition:false,v31:false),2)
    }
    func testAuthoredMediaOverflowPreservesGeometryAndStrictLayout() throws {
        var source=PersonalPage();source.paperRatio = .portrait
        let paper=try XCTUnwrap(source.fixedBounds)
        var photo=PersonalLayer(sticker:String(repeating:"a",count:64),at:LayerPoint(x:0.5,y:0.5),kind:.photo)
        photo.photoFrameWidth=100;photo.photoFrameHeight=60
        source.items=[photo]
        XCTAssertTrue(source.fitsPaper)
        let anchor=CGPoint(x:photo.at.x*340,y:photo.at.y*340)
        let offset=CGSize(width:paper.maxX-anchor.x+12,height:0)
        let free=try PaperPairGeometry.transformed(source,ids:[photo.id],anchor:anchor,factor:1,rotation:Double.pi/4,translation:offset,allowIndividualOverflow:true)
        let result=try XCTUnwrap(free.items.first)
        XCTAssertEqual(result.at.x,(paper.maxX+12)/340,accuracy:0.001)
        XCTAssertEqual(result.angle,42,accuracy:0.001) // Existing 3° rotation dead zone.
        XCTAssertEqual(result.displayScale,photo.displayScale)
        XCTAssertTrue(result.permitsAuthoredMediaOverflow);XCTAssertTrue(free.fitsPaper)
        XCTAssertEqual(try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(free)),free)
        var unapproved=free;unapproved.items[0].authoredPaperOverflow=nil
        XCTAssertFalse(unapproved.fitsPaper)
        XCTAssertFalse(free.containsNewLayoutGeometry(from:source))
        XCTAssertTrue(free.containsNewLayoutGeometry(from:free))
        XCTAssertEqual(free.authoredClippedItems.map(\.id),[photo.id])
        let strict=try PaperPairGeometry.transformed(source,ids:[photo.id],anchor:anchor,factor:1,rotation:Double.pi/4,translation:offset)
        XCTAssertTrue(paper.insetBy(dx:-0.01,dy:-0.01).contains(PaperBoardGeometry.occupied(strict.items)))
        XCTAssertNotEqual(strict.items[0].at,result.at)
        var corrupt=free;corrupt.items[0].at.x=999
        XCTAssertFalse(corrupt.fitsPaper)
    }
    func testGroupTransformCannotReuseIndividualOverflowPermission() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        for color in [UIColor.red,UIColor.blue] {
            let image=UIGraphicsImageRenderer(size:CGSize(width:80,height:80)).image { context in
                color.setFill();context.fill(CGRect(x:0,y:0,width:80,height:80))
            }
            try store.keepPhoto(try XCTUnwrap(image.pngData()),day:day)
        }
        let page=store.displayPage(day),paper=try XCTUnwrap(page.fixedBounds)
        let photos=page.items.filter(\.isPhoto)
        XCTAssertEqual(photos.count,2)
        guard photos.count==2 else{return}
        for (index,original) in photos.enumerated() {
            var photo=original
            photo.photoFrameWidth=60;photo.photoFrameHeight=60;photo.scale=1;photo.angle=0
            photo.at=LayerPoint(x:(paper.maxX+(index==0 ? -70:20))/340,y:index==0 ? 0.4:0.6)
            try store.update(photo,day:day,expected:original)
        }
        let source=store.displayPage(day),ids=Set(photos.map(\.id))
        let outside=try XCTUnwrap(source.items.firstIndex(where:{$0.id==photos[1].id}))
        XCTAssertTrue(source.items[outside].permitsAuthoredMediaOverflow)
        store.beginHistory()
        let priorUndo=store.canUndoEdit
        var invalid=source
        invalid.items[outside].at.x += 12/340
        XCTAssertTrue(invalid.fitsPaper,"Individual overflow is valid in a saved free edit")
        XCTAssertThrowsError(try store.applySelectionTransform(invalid,source:source,ids:ids,day:day))
        XCTAssertEqual(store.displayPage(day),source)
        XCTAssertEqual(store.canUndoEdit,priorUndo)
        let recovered=try PaperPairGeometry.transformed(source,ids:ids,anchor:.zero,factor:1,rotation:0,
            translation:CGSize(width:-100,height:0),allowIndependentClipping:false)
        XCTAssertTrue(JournalRecipeGeometry.contains(paper,PaperBoardGeometry.occupied(recovered.items.filter{ids.contains($0.id)})))
        XCTAssertTrue(recovered.items.filter{ids.contains($0.id)}.allSatisfy{$0.authoredPaperOverflow==nil})
        try store.applySelectionTransform(recovered,source:source,ids:ids,day:day)
        XCTAssertEqual(store.displayPage(day),recovered)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),source)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day),recovered)
    }
    func testAuthoredDecorOverflowUndoReopenBackupAndRecover() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let restoreRoot=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root);try? FileManager.default.removeItem(at:restoreRoot)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let asset=try XCTUnwrap(VectorKitBundle.supplementalAssets.first)
        let initial=try store.addDecoration(VectorKitBundle.decoration(asset,day:day),day:day)
        let paper=try XCTUnwrap(store.displayPage(day).fixedBounds)
        store.beginHistory()
        var outside=initial;outside.at.x=(paper.maxX+30)/340;outside.angle=37
        outside=PaperBoardGeometry.authoredPlacement(outside,in:paper)
        try store.update(outside,day:day,expected:initial)
        XCTAssertEqual(store.displayPage(day).items.first{$0.id==initial.id},outside)
        try store.undoEdit();XCTAssertEqual(store.displayPage(day).items.first{$0.id==initial.id},initial)
        try store.redoEdit();XCTAssertEqual(store.displayPage(day).items.first{$0.id==initial.id},outside)
        let cold=PersonalStore(root:root)
        XCTAssertEqual(cold.displayPage(day).items.first{$0.id==initial.id},outside)
        let restored=PersonalStore(root:restoreRoot);try restored.restore(cold.backup())
        XCTAssertEqual(restored.displayPage(day).items.first{$0.id==initial.id},outside)
        var returned=outside;returned.at=initial.at;returned.angle=initial.angle
        returned=PaperBoardGeometry.authoredPlacement(returned,in:paper)
        try restored.update(returned,day:day,expected:outside)
        XCTAssertEqual(restored.displayPage(day).items.first{$0.id==initial.id},initial)
    }
    func testPaperEdgeFrameStyleSharesGeometryBetweenDirectAndBatchEdits() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let fixture=UIGraphicsImageRenderer(size:CGSize(width:80,height:100)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x:0,y:0,width:80,height:100))
        }
        try store.keepPhoto(try XCTUnwrap(fixture.pngData()),day:day)
        let page=store.displayPage(day)
        let paper=try XCTUnwrap(page.fixedBounds)
        var photo=try XCTUnwrap(page.items.first(where: \.isPhoto))
        photo.photoFrameWidth=100;photo.photoFrameHeight=80
        photo.photoFrame = .original
        // Import scales the source to its initial fit. Start upright at a
        // known scale so the original frame is 1 pt inside and Polaroid crosses 4 pt.
        photo.scale=1;photo.angle=0
        photo.at=LayerPoint(x:(paper.maxX-51)/340,y:0.5)
        try store.update(photo,day:day)
        let source=store.displayPage(day)
        let before=try XCTUnwrap(source.items.first(where: \.isPhoto))
        XCTAssertNil(before.authoredPaperOverflow)
        store.beginHistory()
        var framed=before
        framed.photoFrame = .polaroid
        XCTAssertEqual(PaperBoardGeometry.occupied([before]).maxX,paper.maxX-1,accuracy:0.01)
        XCTAssertEqual(PaperBoardGeometry.occupied([framed]).maxX,paper.maxX+4,accuracy:0.01)
        try store.update(framed,day:day,expected:before)
        let direct=store.displayPage(day)
        XCTAssertTrue(try XCTUnwrap(direct.items.first(where: \.isPhoto)).permitsAuthoredMediaOverflow)
        XCTAssertEqual(direct.authoredClippedItems.map(\.id),[before.id])
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),source)

        var draft=PageStyleDraft(source:source,selected:[before.id])
        draft.edit(.photos){$0.photoFrame = .polaroid}
        XCTAssertEqual(draft.page,direct)
        XCTAssertFalse(draft.page.containsNewLayoutGeometry(from:source))
        try store.applyPageStyle(draft,day:day)
        XCTAssertEqual(store.displayPage(day),direct)
        XCTAssertThrowsError(try store.applyPageStyle(draft,day:day))

        var clear=PageStyleDraft(source:direct,selected:[])
        clear.edit(.photos){$0.photoFrame = .original}
        try store.applyPageStyle(clear,day:day)
        XCTAssertEqual(store.displayPage(day),source)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),source)
    }

    func testPageGradeRoundTripAndResetDoNotChangeLayer() throws {
        var page=PersonalPage()
        let original=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center,kind:.photo)
        page.items=[original]
        XCTAssertFalse(page.requiresEditorReader)
        page.pageGrade=ArtStudioColorGrade().adjusting(.temperature,30)
        XCTAssertTrue(page.requiresEditorReader)
        let decoded=try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(page))
        XCTAssertEqual(decoded,page)
        XCTAssertEqual(decoded.items,[original])
        page.pageGrade=ArtStudioColorGrade().nonNeutral
        XCTAssertNil(page.pageGrade)
        XCTAssertFalse(page.requiresEditorReader)
    }
    func testBatchPhotoCompareAndChannelResetPreserveOtherLayersAndGlobalGrade() {
        var first=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center,kind:.photo)
        first.photoGrade=ArtStudioColorGrade().adjusting(.temperature,30).adjusting(.contrast,20)
        first.photoFilter=JournalPhotoFilter(preset:.warm,intensity:80)
        first.photoBrightness=0.1;first.photoSaturation=0.8
        var other=first;other.id=UUID()
        var locked=first;locked.id=UUID();locked.locked=true
        var page=PersonalPage();page.items=[first,other,locked]
        page.pageGrade=ArtStudioColorGrade().adjusting(.fade,40)
        var draft=PageStyleDraft(source:page,selected:[first.id,locked.id])
        let compared=draft.photoComparisonPage
        XCTAssertNil(compared.items[0].photoGrade)
        XCTAssertNil(compared.items[0].photoFilter)
        XCTAssertNil(compared.items[0].photoBrightness)
        XCTAssertNil(compared.items[0].photoSaturation)
        XCTAssertEqual(compared.items[0].at,first.at)
        XCTAssertEqual(compared.items[1],other)
        XCTAssertEqual(compared.items[2],locked)
        XCTAssertEqual(compared.pageGrade,page.pageGrade)
        XCTAssertEqual(draft.page,page)
        XCTAssertFalse(draft.hasChanges)
        draft.resetPhotoGradeChannel(.temperature)
        XCTAssertEqual(draft.page.items[0].photoGrade?.temperature,0)
        XCTAssertEqual(draft.page.items[0].photoGrade?.contrast,20)
        XCTAssertEqual(draft.page.items[0].photoFilter,first.photoFilter)
        XCTAssertEqual(draft.page.items[1],other)
        XCTAssertEqual(draft.page.items[2],locked)
        XCTAssertEqual(draft.page.pageGrade,page.pageGrade)
    }
    func testFilterStrengthAndChannelClamps() {
        let neutral=JournalPhotoFilter(preset:.warm,intensity:0)
        XCTAssertTrue(neutral.grade.isNeutral)
        let full=JournalPhotoFilter(preset:.warm,intensity:100)
        XCTAssertEqual(full.grade,JournalPhotoFilter.Preset.warm.grade)
        XCTAssertEqual(ArtStudioColorGrade().adjusting(.brightness,200).brightness,100)
        XCTAssertEqual(ArtStudioColorGrade().adjusting(.fade,-25).fade,0)
        XCTAssertTrue(ArtStudioColorGrade().adjusting(.tint,.nan).isNeutral)
    }
    func testContourRejectsCrossingAndPreservesValidMask() {
        let square:[JournalPhotoContour.Point]=[.init(x:0,y:0),.init(x:1,y:0),.init(x:1,y:1),.init(x:0,y:1)]
        XCTAssertTrue(JournalPhotoContour(kind:.custom,points:square).valid)
        XCTAssertFalse(JournalPhotoContour(kind:.custom,points:[square[0],square[2],square[1],square[3]]).valid)
        XCTAssertFalse(JournalPhotoContour(kind:.custom,points:[square[0],square[1],square[1]]).valid)
        XCTAssertTrue(JournalPhotoContour(kind:.flower).valid)
    }
    func testIndependentPhotoFramePreservesCropAspect() {
        var layer=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center,kind:.photo)
        layer.photoAspect=1.5;layer.photoRatioLocked=false
        let frame=layer.resizingPhotoFrame(width:120,height:90)
        XCTAssertEqual(frame.photoFrameWidth,120)
        XCTAssertEqual(frame.photoFrameHeight,90)
        XCTAssertEqual(frame.effectivePhotoCrop.width*1.5/frame.effectivePhotoCrop.height,120.0/90,accuracy:0.001)
        XCTAssertEqual(frame.sticker,layer.sticker)
        XCTAssertTrue(frame.editorPropertiesValid)
    }
    func testRefinementRasterEraseRestoreAndSourceBytes() throws {
        let format=UIGraphicsImageRendererFormat();format.scale=1
        let image=UIGraphicsImageRenderer(size:CGSize(width:32,height:32),format:format).image{ctx in
            UIColor.red.setFill();ctx.fill(CGRect(x:0,y:0,width:32,height:32))
        }
        let original=image.pngData()
        let point=JournalStickerRefinement.Point(x:0.5,y:0.5)
        let erase=JournalStickerRefinement.Stroke(restore:false,radius:0.25,points:[point])
        let restore=JournalStickerRefinement.Stroke(restore:true,radius:0.25,points:[point])
        let removed=JournalStickerRefineRaster.apply(image,recipe:.init(strokes:[erase]))
        let restored=JournalStickerRefineRaster.apply(image,recipe:.init(strokes:[erase,restore]))
        func alpha(_ image:UIImage)throws->UInt8 {
            let cg=try XCTUnwrap(image.cgImage)
            let pixel=try XCTUnwrap(cg.cropping(to:CGRect(x:16,y:16,width:1,height:1)))
            var bytes=[UInt8](repeating:0,count:4)
            try bytes.withUnsafeMutableBytes{buffer in
                let context=try XCTUnwrap(CGContext(data:buffer.baseAddress,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(pixel,in:CGRect(x:0,y:0,width:1,height:1))
            }
            return bytes[3]
        }
        XCTAssertEqual(try alpha(removed),0)
        XCTAssertEqual(try alpha(restored),255)
        XCTAssertEqual(image.pngData(),original)
    }
    func testTextEffectsGeometryAndRoundTrip() throws {
        var text=PersonalLayer(sticker:"",at:.center,kind:.text,content:"Hello")
        let before=text.logicalSize()
        text.changeTextEffects{$0.padding=6;$0.stroke=1}
        XCTAssertEqual(text.logicalSize().width,before.width+14,accuracy:0.001)
        XCTAssertEqual(text.logicalSize().height,before.height+14,accuracy:0.001)
        XCTAssertTrue(text.editorPropertiesValid)
        XCTAssertEqual(try JSONDecoder().decode(PersonalLayer.self,from:JSONEncoder().encode(text)),text)
    }
    func testOriginalHeadphonesAndOriginalCatalogKeepDistinctIDs() throws {
        XCTAssertEqual(try VectorKitBundle.catalog().assets.count,187)
        let asset=try XCTUnwrap(VectorKitBundle.asset("moments-headphones-01"))
        XCTAssertNotNil(UIImage(named:asset.xcodeAssetName))
        let decoration=VectorKitBundle.decoration(asset)
        XCTAssertTrue(VectorKitBundle.valid(decoration))
        var layer=PersonalLayer(sticker:"",at:.center,kind:.decoration)
        layer.decoration=decoration
        XCTAssertTrue(layer.requiresEditorReader)
    }
    func testEmptyFramePersistsWithoutFakeMediaAndFillsInPlace() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let frame=try store.addEmptyPhotoFrame(day:day)
        XCTAssertTrue(frame.isEmptyPhotoFrame);XCTAssertFalse(frame.hasMedia)
        XCTAssertTrue(frame.sticker.isEmpty)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day).items.first,frame)
        let image=UIGraphicsImageRenderer(size:CGSize(width:64,height:40)).pngData{ctx in UIColor.red.setFill();ctx.fill(CGRect(x:0,y:0,width:64,height:40))}
        try store.replacePhoto(image,objectID:frame.id,day:day)
        let filled=try XCTUnwrap(store.displayPage(day).items.first)
        XCTAssertEqual(filled.id,frame.id)
        XCTAssertEqual(filled.at,frame.at)
        XCTAssertEqual(filled.logicalSize(),frame.logicalSize())
        XCTAssertTrue(filled.hasMedia);XCTAssertFalse(filled.isEmptyPhotoFrame)
        XCTAssertEqual(store.bytes(filled.sticker),image)
    }
    func testSharedSizePolicyClampsWithoutChangingLockedAspect() throws {
        let dimensions:[Double]=[12,13,25,60,120,190,340,679,680]
        let inputs:[Double]=[-10,0,12,25,60,120,190,340,679,680,1000]
        for w in dimensions {for h in dimensions {
            let original=EditorR6Sizing.Size(width:w,height:h)
            for request in inputs {for vertical in [false,true] {
                let locked=try XCTUnwrap(EditorR6Sizing.resize(current:original,width:vertical ? nil:request,height:vertical ? request:nil,locked:true))
                XCTAssertTrue((12...680).contains(locked.width))
                XCTAssertTrue((12...680).contains(locked.height))
                XCTAssertEqual(locked.width/locked.height,w/h,accuracy:1e-9)
                let free=try XCTUnwrap(EditorR6Sizing.resize(current:original,width:vertical ? nil:request,height:vertical ? request:nil,locked:false))
                XCTAssertEqual(vertical ? free.width:free.height,vertical ? w:h)
                XCTAssertEqual(vertical ? free.height:free.width,min(680,max(12,request)))
            }}
        }}
        XCTAssertNil(EditorR6Sizing.resize(current:.init(width:120,height:80),width:.nan,locked:true))
        XCTAssertNil(EditorR6Sizing.resize(current:.init(width:1000,height:1),locked:true))
    }
    func testDecorationRatioLockAndFreeResizeRetainAnchor() throws {
        var layer=PersonalLayer(sticker:"",at:.center,kind:.decoration)
        layer.decoration=JournalDecoration.preset(.rectangle,date:"")
        layer.angle=25
        let initial=try XCTUnwrap(layer.decoration)
        let width=max(20,min(180,initial.width*0.8))
        let locked=layer.resizingDecoration(width:width)
        // Legacy native shapes resize freely; explicitly locking keeps ratio.
        layer.decorationFreeRatio=false
        let proportional=layer.resizingDecoration(width:width)
        let p=try XCTUnwrap(proportional.decoration)
        XCTAssertEqual(p.width/p.height,initial.width/initial.height,accuracy:0.001)
        layer.decorationFreeRatio=true
        let free=layer.resizingDecoration(width:width,height:65)
        XCTAssertEqual(free.decoration?.height,65)
        XCTAssertEqual(free.decoration?.width,width)
        XCTAssertEqual(free.at,layer.anchoredLayout(free).at)
        XCTAssertEqual(free.id,layer.id)
        XCTAssertTrue(free.editorPropertiesValid)
        XCTAssertEqual(locked.decoration?.height,initial.height)
    }
    func testEditableLabelRatioLockDoesNotResetArtwork() throws {
        let asset=try XCTUnwrap(VectorKitBundle.editorAssets.first { asset in
            guard VectorKitBundle.isNativeComponent(asset) else{return false}
            var layer=PersonalLayer(sticker:"",at:.center,kind:.decoration)
            layer.decoration=VectorKitBundle.decoration(asset)
            return layer.supportsDecorationRatio
        })
        var layer=PersonalLayer(sticker:"",at:.center,kind:.decoration)
        layer.decoration=VectorKitBundle.decoration(asset)
        XCTAssertFalse(layer.freeDecorationRatio)
        XCTAssertFalse(layer.usesReflowedDecoration)
        layer.decorationFreeRatio=true
        let h=try XCTUnwrap(layer.decoration?.height)
        layer=layer.resizingDecoration(width:120,height:h<80 ? 130:60)
        XCTAssertTrue(layer.usesReflowedDecoration)
        let size=layer.logicalSize()
        layer.decorationFreeRatio=false
        XCTAssertTrue(layer.usesReflowedDecoration)
        XCTAssertEqual(layer.logicalSize(),size)
        XCTAssertEqual(try JSONDecoder().decode(PersonalLayer.self,from:JSONEncoder().encode(layer)),layer)
    }
    func testBatchTextEffectsAnchorAndPreserveUnselected() throws {
        var page=PersonalPage()
        let first=PersonalLayer(sticker:"",at:LayerPoint(x:0.4,y:0.3),kind:.text,content:"A")
        let second=PersonalLayer(sticker:"",at:LayerPoint(x:0.4,y:0.6),kind:.text,content:"B")
        page.items=[first,second]
        var draft=PageStyleDraft(source:page,selected:[first.id])
        draft.edit(.text){$0.changeTextEffects{$0.padding=6}}
        let edited=try XCTUnwrap(draft.page.items.first)
        XCTAssertEqual(edited.at,first.anchoredLayout(edited).at)
        XCTAssertEqual(draft.page.items.last,second)
        XCTAssertEqual(edited.content,first.content)
    }
    func testPageGradeRasterIdentityAndFullResolution() throws {
        let format=UIGraphicsImageRendererFormat();format.scale=1
        let image=UIGraphicsImageRenderer(size:CGSize(width:1800,height:32),format:format).image{ctx in UIColor.blue.setFill();ctx.fill(CGRect(x:0,y:0,width:1800,height:32))}
        XCTAssertTrue(try JournalGradeRaster.apply(image,grade:.init()) === image)
        let graded=try JournalGradeRaster.apply(image,grade:ArtStudioColorGrade().adjusting(.saturation,-100))
        XCTAssertEqual(graded.cgImage?.width,1800)
        XCTAssertEqual(graded.cgImage?.height,32)
        XCTAssertNotEqual(image.pngData(),graded.pngData())
    }
}
