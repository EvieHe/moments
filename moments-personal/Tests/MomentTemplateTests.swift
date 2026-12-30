import XCTest
import UIKit
@testable import MomentsPersonal

final class MomentTemplateTests: XCTestCase {
    func testLivingClipPreviewMatchesEditorCrop() throws {
        let source=page(1)
        for design in LivingPage.allCases {
            let result=try design.recipe(date:Date()).apply(to:source)
            let item=try XCTUnwrap(result.items.first)
            let clip=LivingPreviewClip(key:"fixture",bytes:Data(),poster:UIImage(),aspect:1.5,crop:item.crop)
            let preview=clip.window(frame:item.logicalSize(),paired:item.photoContour?.paired == true)
            XCTAssertEqual(preview.width,item.effectivePhotoCrop.width,accuracy:0.0001)
            XCTAssertEqual(preview.height,item.effectivePhotoCrop.height,accuracy:0.0001)
        }
    }

    @MainActor func testLivingPagesInGalleryAndRoundTrip() throws {
        let gallery = MomentTemplate.gallery()
        XCTAssertEqual(gallery.filter { $0.living != nil }.count, 7)
        XCTAssertEqual(gallery.filter { $0.cafeLife == .afternoonStill }.count, 1)
        XCTAssertEqual(gallery.filter { $0.winterLife == .goodnight }.count, 1)
        let expected = [2,2,5,1,2,1,26]
        for (i,design) in LivingPage.allCases.enumerated() {
            let recipe = try XCTUnwrap(gallery.first { $0.living == design })
            XCTAssertTrue(StudioCatalogCategory.life.includes(recipe))
            XCTAssertTrue(recipe.valid)
            XCTAssertTrue(recipe.routes([true],available:[0]).isEmpty)
            let positions = Array(0..<recipe.capacity)
            let plan = recipe.routes(Array(repeating:false,count:recipe.capacity),available:positions)
            XCTAssertEqual(positions.compactMap { plan[$0] }, positions)
            for index in positions { XCTAssertNotNil(UIImage(named:design.sample(index)),design.sample(index)) }
            for ratio in JournalPaperRatio.allCases {
                var source = page(recipe.capacity)
                source.paperRatio = ratio
                let movie = String(repeating:"a",count:64)
                source.items[0].photoMovie = movie
                let result = try recipe.apply(to:source)
                XCTAssertTrue(result.fitsPaper && result.paperGeometryValid,recipe.catalogID)
                XCTAssertEqual(result.items.count,expected[i],recipe.catalogID)
                XCTAssertEqual(result.items.filter(\.studioMedia).map(\.id),source.items.map(\.id))
                XCTAssertEqual(result.items.first?.photoMovie,movie)
                XCTAssertEqual(Set(result.items.map(\.id)).count,result.items.count)
                XCTAssertTrue(result.items.allSatisfy(\.editorPropertiesValid))
                let bytes = try JSONEncoder().encode(result)
                let reopened = try JSONDecoder().decode(PersonalPage.self,from:bytes)
                XCTAssertEqual(reopened.studio,recipe)
                XCTAssertEqual(reopened.items.map(\.decorationMotion),result.items.map(\.decorationMotion))
                let again = try recipe.apply(to:reopened)
                XCTAssertEqual(again.items.map(\.id),result.items.map(\.id))
                let captured = try MomentTemplate.capture(reopened,includeAuthored:true)
                XCTAssertTrue(captured.valid)
                XCTAssertEqual(captured.living,design)
                XCTAssertEqual(captured.capacity,recipe.capacity)
            }
        }
    }

    func testLivingPairPolarityAndSharedCrop() throws {
        for design in [LivingPage.rain,.peony] {
            let recipe = design.recipe(date:Date())
            let layer = try XCTUnwrap(try recipe.apply(to:page(1)).items.first)
            let contour = try XCTUnwrap(layer.photoContour)
            XCTAssertTrue(contour.paired)
            XCTAssertFalse(contour.positiveFirst)
            let crop = layer.effectivePhotoCrop
            XCTAssertEqual(1.5*crop.width/crop.height,2*layer.logicalAspect,accuracy:0.001)
            let frame = CGRect(x:0,y:0,width:300,height:200)
            let a = JournalRainPairMask(positive:true,kind:contour.kind).path(in:frame)
            let b = JournalRainPairMask(positive:false,kind:contour.kind).path(in:frame)
            for x in stride(from:3,through:297,by:7) {
                for y in stride(from:2,through:198,by:9) {
                    let point = CGPoint(x:x,y:y)
                    XCTAssertNotEqual(a.contains(point,eoFill:true),b.contains(point,eoFill:true))
                }
            }
        }
        XCTAssertTrue(JournalPhotoContour(kind:.rainPair).positiveFirst)
    }

    func testLivingYearAndEditedMotion() throws {
        let date = try XCTUnwrap(MomentTemplate.calendar.date(from:DateComponents(year:2027,month:4,day:12)))
        let year = LivingPage.year.recipe(date:date)
        let partial = try year.apply(to:page(3))
        XCTAssertEqual(partial.items.filter(\.studioMedia).count,3)
        XCTAssertEqual(try MomentTemplate.capture(partial).capacity,12)
        XCTAssertEqual(partial.items.compactMap(\.content).suffix(2).map { $0 },["Hello 2027","Bye 2027"])
        let recipe = LivingPage.coffee.recipe(date:date)
        var edited = try recipe.apply(to:page(1))
        edited.items[1].decorationMotion?.ringText = "午后慢一点"
        let saved = try JSONEncoder().encode(edited)
        let reopened = try JSONDecoder().decode(PersonalPage.self,from:saved)
        XCTAssertEqual(reopened.items[1].decorationMotion?.resolvedRingText,"午后慢一点")
        XCTAssertEqual(reopened.items[1].decorationMotion?.letterStyle,.orbit)
        let city = try LivingPage.city.recipe(date:date).apply(to:reopened)
        XCTAssertEqual(city.items.compactMap { $0.decorationMotion?.letterStyle }.filter { $0 == .floating }.count,4)
        XCTAssertEqual(city.items.first?.id,edited.items.first?.id)
    }

    func testCafeCatalogAndStablePortableLayers() throws {
        XCTAssertTrue(CafeLifeTemplate.assetsReady)
        let recipes=MomentTemplate.cafeCatalog()
        XCTAssertEqual(recipes.map(\.capacity),[1,4,3,4,5,4,1,1,4,1,2])
        XCTAssertEqual(Set(recipes.map(\.catalogID)).count,11)
        XCTAssertEqual(MomentTemplate.catalog().filter{$0.cafeLife != nil}.count,11)
        for recipe in recipes {
            XCTAssertTrue(recipe.valid)
            XCTAssertEqual(recipe,try JSONDecoder().decode(MomentTemplate.self,from:JSONEncoder().encode(recipe)))
            let empty=try recipe.apply(to:page(0))
            XCTAssertTrue(empty.items.allSatisfy{!$0.studioMedia})
            let applied=try recipe.apply(to:page(recipe.capacity))
            XCTAssertEqual(applied.items.filter(\.studioMedia).count,recipe.capacity)
            XCTAssertEqual(Set(applied.items.compactMap(\.studioSlotIndex)),Set(0..<recipe.capacity))
            XCTAssertEqual(recipe.generatedForeground(in:JournalPaperRatio.portrait.extent).map(\.id),recipe.generatedForeground(in:JournalPaperRatio.portrait.extent).map(\.id))
        }
        let moon=MomentTemplate(cafe:.moonNotes)
        XCTAssertEqual(moon.slot(0).frame,CGRect(x:0,y:0,width:1,height:1))
        let drops=MomentTemplate(cafe:.rainPieces)
        XCTAssertEqual(drops.capacity,1)
        XCTAssertEqual(drops.slot(0).contour?.kind,.rainPair)
        let applied=try drops.apply(to:page(1))
        let layer=try XCTUnwrap(applied.items.first(where:\.studioMedia))
        XCTAssertEqual(layer.photoContour?.kind,.rainPair)
        let crop=layer.effectivePhotoCrop
        XCTAssertEqual((crop.width/crop.height)*(layer.photoAspect ?? 1),2*layer.logicalAspect,accuracy:0.001)
    }

    func testWinterV4GeometryAndPortableDefinitions() throws {
        let recipes=MomentTemplate.winterCatalog()
        XCTAssertEqual(recipes.map(\.capacity),[2,1,2,3,1])
        XCTAssertEqual(Set(recipes.map(\.catalogID)).count,5)
        for recipe in recipes {
            XCTAssertTrue(recipe.valid)
            XCTAssertFalse(recipe.periodDriven)
            XCTAssertFalse(recipe.supportsStructureAdjustment)
            XCTAssertEqual(recipe,try JSONDecoder().decode(MomentTemplate.self,from:JSONEncoder().encode(recipe)))
            for index in 0..<recipe.capacity {
                let frame=recipe.slot(index).frame
                XCTAssertGreaterThanOrEqual(frame.minX,0)
                XCTAssertGreaterThanOrEqual(frame.minY,0)
                XCTAssertLessThanOrEqual(frame.maxX,1.000001)
                XCTAssertLessThanOrEqual(frame.maxY,1.000001)
            }
        }
        let tree=try XCTUnwrap(recipes[1].generatedForeground(in:JournalPaperRatio.portrait.extent).first)
        XCTAssertEqual(tree.decorationMotion?.systemPreset,.christmasTrace)
        XCTAssertTrue(tree.studioOrnament == true && tree.studioInstanceMember == true)
        XCTAssertTrue(recipes[1].requiresCoffeeMotionReader)
        let legacy=MomentTemplate.builtIn(.summer)
        XCTAssertNil(try JSONDecoder().decode(MomentTemplate.self,from:JSONEncoder().encode(legacy)).winterLife)
        let catalog=MomentTemplate.catalog()
        let periodTemplates=catalog.filter(\.periodDriven)
        XCTAssertEqual(periodTemplates.filter{$0.noelID==nil}.count,5)
        XCTAssertEqual(periodTemplates.filter{$0.noelID != nil}.map(\.catalogID),["noel-21"])
        XCTAssertEqual(periodTemplates.count,6)
        XCTAssertTrue(WinterLifeTemplate.assetsReady,"Every shipped winter asset must be available offline")
        XCTAssertEqual(catalog.filter{$0.winterLife != nil}.map(\.catalogID),recipes.map(\.catalogID))
        XCTAssertTrue(catalog.allSatisfy{$0.catalogID != "summer" && $0.catalogID != "coast"})
        for definition in WinterLifeTemplate.allCases { XCTAssertNotNil(UIImage(named:definition.posterName)) }
        XCTAssertNotNil(UIImage(named:WinterLifeTemplate.quietBackground))
        for id in [WinterLifeTemplate.moonAsset,WinterLifeTemplate.crescentAsset,WinterLifeTemplate.heartAsset] {
            let asset=try XCTUnwrap(VectorKitBundle.asset(id))
            XCTAssertNotNil(UIImage(named:asset.xcodeAssetName))
        }
        enum OldKind:String,Codable {case lamp,summer,coast}
        struct OldReader:Decodable {let kind:OldKind}
        XCTAssertThrowsError(try JSONDecoder().decode(OldReader.self,from:JSONEncoder().encode(recipes[0])))
    }

    func testWinterTemplateExchangeRetainsDefinition() throws {
        for recipe in MomentTemplate.winterCatalog() {
            let data=try JSONEncoder().encode(recipe)
            let reopened=try JSONDecoder().decode(MomentTemplate.self,from:data)
            XCTAssertEqual(reopened,recipe)
            XCTAssertEqual(reopened.kind,.winter)
            XCTAssertEqual(reopened.generatedForeground(in:JournalPaperRatio.portrait.extent),recipe.generatedForeground(in:JournalPaperRatio.portrait.extent))
        }
    }

    func testWinterSilverHeartMotionPreservesQuietSheen() throws {
        let quiet=JournalDecorationMotion.winterSilverHeart
        XCTAssertTrue(quiet.valid)
        XCTAssertEqual(quiet.cycleDuration,3.6,accuracy:0.0001)
        XCTAssertEqual(try JSONDecoder().decode(JournalDecorationMotion.self,from:JSONEncoder().encode(quiet)),quiet)
        let normal=JournalDecorationMotion(effect:.sparkle)
        XCTAssertEqual(normal.cycleDuration,2.5,accuracy:0.0001)
        XCTAssertNil(normal.subtleShimmer)
    }

    @MainActor
    func testWinterTemplateCapacityRoundTripRestoresParticipatingShelfOnly() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let initial=page(3)
        let ids=Set(initial.items.map(\.id))
        let narrow=MomentTemplate(winter:.winterwish)
        let wide=MomentTemplate(winter:.quiet)
        var one=try store.studioProposal(narrow,source:initial)
        XCTAssertEqual(one.items.filter(\.studioMedia).count,1)
        XCTAssertEqual(one.offPaperMedia.count,2)
        XCTAssertTrue(one.offPaperMedia.allSatisfy{$0.studioInstanceMember == true})
        var unrelated=PersonalLayer(sticker:"unrelated",at:.center,kind:.photo)
        unrelated.photoAspect=1.0
        one.items.append(unrelated)
        let three=try store.studioProposal(wide,source:one)
        XCTAssertEqual(Set(three.items.filter{$0.studioSlotIndex != nil}.map(\.id)),ids)
        XCTAssertTrue(three.offPaperMedia.isEmpty)
        XCTAssertEqual(three.items.first{$0.id==unrelated.id},unrelated)
        let again=try store.studioProposal(narrow,source:three)
        XCTAssertEqual(Set(again.retainedItems.filter(\.studioMedia).map(\.id)),ids.union([unrelated.id]))
        XCTAssertEqual(again.offPaperMedia.count,2)
    }

    func testWinterV4ApplyEmptyAndExistingMedia() throws {
        for recipe in MomentTemplate.winterCatalog() {
            let empty=try recipe.apply(to:page(0))
            XCTAssertTrue(empty.items.allSatisfy{!$0.studioMedia})
            XCTAssertEqual(empty.items.count,recipe.generatedForeground(in:JournalPaperRatio.portrait.extent).count)
            let captured=try MomentTemplate.capture(empty,includeBackground:true,includeAuthored:false)
            XCTAssertEqual(captured.winterLife,recipe.winterLife)
            XCTAssertEqual(captured.capacity,recipe.capacity)
            let source=page(recipe.capacity)
            let applied=try recipe.apply(to:source)
            XCTAssertEqual(Set(source.items.map(\.id)),Set(applied.items.filter(\.studioMedia).map(\.id)))
            XCTAssertEqual(Set(applied.items.compactMap(\.studioSlotIndex)),Set(0..<recipe.capacity))
        }
    }

    @MainActor
    func testEditorRootValueHasBoundedInlineFootprint() {
        let bytes = MemoryLayout<PersonalRoot>.stride
        print("PersonalRoot inline stride: \(bytes) bytes")
        XCTAssertLessThanOrEqual(bytes, 32 * 1024,
            "Root view copies must not carry large editor snapshots inline")
    }

    @MainActor
    func testTemplateWorkspaceDraftTransformAndStructureCommitExactPreview() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let source=store.displayPage(day)
        let date=try XCTUnwrap(MomentTemplate.calendar.date(from:DateComponents(year:2026,month:12,day:1,hour:12)))
        let recipe=MomentTemplate(calendar:JournalCalendarRecipe(kind:.quiet,date:date))
        let preview=try store.studioProposal(recipe,source:source)
        let ids=preview.editableTemplateMemberIDs
        let paper=try XCTUnwrap(preview.fixedBounds)
        let pivot=CGPoint(x:paper.midX,y:paper.midY)
        let raw=try PaperPairGeometry.transformed(preview,ids:ids,anchor:pivot,factor:0.8,rotation:0,translation:.zero,allowIndependentClipping:false)
        let moved=try store.studioTransformedPreview(raw,source:preview,ids:ids)
        var adjusted=recipe
        adjusted.calendarDefinition?.gapX=8
        let next=try store.studioAdjustedProposal(adjusted,source:moved)
        XCTAssertEqual(next.studioInstanceTransform,moved.studioInstanceTransform)
        XCTAssertEqual(store.displayPage(day),source,"Every workspace edit is zero-write until Use")
        try store.applyStudio(adjusted,day:day,expected:source,preparedPreview:next)
        let saved=store.displayPage(day)
        XCTAssertEqual(saved.studioInstanceTransform,next.studioInstanceTransform)
        XCTAssertEqual(saved.studio,adjusted)
        XCTAssertEqual(saved.items.map(\.id),next.items.map(\.id))
        for (actual,expected) in zip(saved.items,next.items) {
            XCTAssertEqual(actual.at,expected.at)
        }
    }

    private func page(_ n:Int) -> PersonalPage {
        var page = PersonalPage()
        page.paperRatio = .portrait
        page.items = (0..<n).map { i in
            var item = PersonalLayer(sticker:"secret-\(i)", at:.center)
            item.kind = .photo
            item.photoAspect = 1.5
            return item
        }
        return page
    }
    func testBlueCalendarGridIncludesFullCellsAndStableDateAnchors() throws {
        let paper=JournalPaperRatio.portrait.extent
        for (month,rows) in [(2,4),(4,5),(5,6)] {
            let date=try XCTUnwrap(MomentTemplate.calendar.date(from:DateComponents(year:2026,month:month,day:1,hour:12)))
            var definition=JournalCalendarRecipe(kind:.blue,date:date)
            definition.weekStartsSunday=true
            for gap in [0.0,6.0,12.0] {
                definition.gapX=gap;definition.gapY=gap
                let grid=try XCTUnwrap(definition.monthGrid(in:paper))
                XCTAssertEqual(grid.rows,rows)
                let slots=try XCTUnwrap(definition.slots(in:paper))
                let recipe=MomentTemplate(calendar:definition)
                let layer=try XCTUnwrap(recipe.generatedForeground(in:paper).first(where:\.isLamplightGrid))
                XCTAssertEqual(layer.decoration?.lamplightGridRows,rows)
                XCTAssertEqual(layer.at.x,grid.rect.midX/340,accuracy:0.0001)
                XCTAssertEqual(layer.at.y,grid.rect.midY/340,accuracy:0.0001)
                for (index,slot) in slots.enumerated() {
                    let ordinal=grid.offset+index
                    XCTAssertEqual(slot.labelCenter.x,grid.rect.minX+Double(ordinal%7)*grid.rect.width/7+7,accuracy:0.0001)
                    XCTAssertEqual(slot.labelCenter.y,grid.rect.minY+Double(ordinal/7)*grid.rect.height/Double(rows)+7,accuracy:0.0001)
                }
            }
        }
    }

    func testPortablePeriodTemplateKeepsTransformAndDeletedRolesWithoutPrivateContent() throws {
        let date=try XCTUnwrap(MomentTemplate.calendar.date(from:DateComponents(year:2026,month:1,day:1,hour:12)))
        let recipe=MomentTemplate(calendar:JournalCalendarRecipe(kind:.blue,date:date))
        var source=try recipe.apply(to:page(1))
        let transform=StudioInstanceTransform(x:0.1,y:0.1,factor:0.8,angle:0)
        source.items=try source.items.map{try transform.applying(to:$0)}
        source.studioInstanceTransform=transform
        let deleted=PersonalPage.stableID("studio-foreground-date-0")
        let grid=PersonalPage.stableID("studio-foreground-calendar-grid")
        source.items.removeAll{$0.id==deleted || $0.id==grid}
        source.studioForegroundTombstones=[deleted,grid]
        var authored=PersonalLayer(sticker:"",at:.center,kind:.text)
        authored.content="Private authored text"
        source.items.append(authored)
        let captured=try MomentTemplate.capture(source,includeBackground:false,includeAuthored:false)
        XCTAssertEqual(captured.initialTransform,transform)
        XCTAssertEqual(captured.hiddenForegroundRoles,[deleted,grid])
        let encoded=try JSONEncoder().encode(captured)
        XCTAssertFalse(String(decoding:encoded,as:UTF8.self).contains("Private authored text"))
        XCTAssertFalse(String(decoding:encoded,as:UTF8.self).contains("secret-0"))
        let decoded=try JSONDecoder().decode(MomentTemplate.self,from:encoded)
        let next=try XCTUnwrap(decoded.shiftedPeriod(1))
        var applied=try next.apply(to:page(1))
        applied.refreshStudioDateOpacity()
        XCTAssertEqual(applied.studioInstanceTransform,transform)
        XCTAssertFalse(applied.items.contains{$0.id==deleted || $0.id==grid})
        let retained=try XCTUnwrap(applied.items.first{$0.id==PersonalPage.stableID("studio-foreground-date-1")})
        XCTAssertEqual(retained.objectOpacity,0.9)
        let slot=next.slot(0)
        let paper=try XCTUnwrap(applied.fixedBounds)
        let expected=transform.point(LayerPoint(x:slot.frame.midX,y:slot.frame.midY*paper.height/340))
        let media=try XCTUnwrap(applied.items.first{$0.studioSlotIndex==0})
        XCTAssertEqual(media.at.x,expected.x,accuracy:0.0001)
        XCTAssertEqual(media.at.y,expected.y,accuracy:0.0001)
        let including=try MomentTemplate.capture(source,includeBackground:false,includeAuthored:true)
        XCTAssertTrue(including.fixed?.contains{$0.content=="Private authored text"}==true)
    }

    @MainActor
    func testLamplightStructureParametersPreserveDateAndGridGeometry() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Lamplight adjustment",finish:.fine)
        let recipe=MomentTemplate.builtIn(.lamp)
        try store.applyStudio(recipe,day:day)
        let source=store.displayPage(day),paper=try XCTUnwrap(source.fixedBounds)
        var changed=recipe
        changed.lampMediaSettings = .init(gapX:8,gapY:6,shape:.circle)
        let adjusted=try store.studioAdjustedProposal(changed,source:source)
        XCTAssertEqual(adjusted.items.map(\.id),source.items.map(\.id))
        for (actual,prior) in zip(adjusted.items,source.items) {
            XCTAssertEqual(actual.at.x,prior.at.x,accuracy:0.0001)
            XCTAssertEqual(actual.at.y,prior.at.y,accuracy:0.0001)
            XCTAssertEqual(actual.displayScale,prior.displayScale,accuracy:0.0001)
            XCTAssertEqual(actual.angle,prior.angle,accuracy:0.0001)
            XCTAssertEqual(actual.content,prior.content)
        }
        XCTAssertEqual(changed.generatedForeground(in:paper),recipe.generatedForeground(in:paper))
        XCTAssertEqual(changed.lamplightGrid(in:paper),recipe.lamplightGrid(in:paper))
        let original=recipe.slot(0,in:paper),slot=changed.slot(0,in:paper)
        XCTAssertEqual(slot.frame.midX,original.frame.midX,accuracy:0.0001)
        XCTAssertEqual(slot.frame.midY,original.frame.midY,accuracy:0.0001)
        XCTAssertLessThan(slot.frame.width,original.frame.width)
        XCTAssertEqual(slot.frame.width*paper.width,slot.frame.height*paper.height,accuracy:0.0001)
        try store.applyStudio(changed,day:day,metadata:true,expected:source)
        XCTAssertEqual(store.displayPage(day).studio?.lampMediaSettings,changed.lampMediaSettings)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),store.displayPage(day))
    }

    func testSavedForegroundStyleRebasesOnNewPeriodAndPrivateContentIsOptIn() throws {
        let date=try XCTUnwrap(MomentTemplate.calendar.date(from:DateComponents(year:2026,month:1,day:1,hour:12)))
        let recipe=MomentTemplate(calendar:JournalCalendarRecipe(kind:.quiet,date:date))
        var source=try recipe.apply(to:page(1))
        let id=PersonalPage.stableID("studio-foreground-date-0")
        let index=try XCTUnwrap(source.items.firstIndex{$0.id==id})
        let original=source.items[index]
        source.items[index].at.x += 0.01
        source.items[index].customInk=JournalRGB(r:0.3,g:0.2,b:0.7)
        source.items[index].content="Private note"
        let saved=try MomentTemplate.capture(source,includeBackground:false,includeAuthored:false)
        let encoded=try JSONEncoder().encode(saved)
        XCTAssertFalse(String(decoding:encoded,as:UTF8.self).contains("Private note"))
        let decoded=try JSONDecoder().decode(MomentTemplate.self,from:encoded)
        let next=try XCTUnwrap(decoded.shiftedPeriod(1))
        let base=try XCTUnwrap(recipe.shiftedPeriod(1)?.generatedForeground(in:JournalPaperRatio.portrait.extent).first{$0.id==id})
        let edited=try XCTUnwrap(next.generatedForeground(in:JournalPaperRatio.portrait.extent).first{$0.id==id})
        XCTAssertEqual(edited.at.x,base.at.x+0.01,accuracy:0.0001)
        XCTAssertEqual(edited.customInk,source.items[index].customInk)
        XCTAssertEqual(edited.content,original.content)
        XCTAssertEqual(edited.calendarLabelDate,base.calendarLabelDate)
        let optedIn=try MomentTemplate.capture(source,includeBackground:false,includeAuthored:true)
        XCTAssertEqual(optedIn.generatedForeground(in:JournalPaperRatio.portrait.extent).first{$0.id==id}?.content,"Private note")
    }

    @MainActor
    func testCalendarIncrementalFillIsBelowDateAndCreationSupports31OrderedMedia() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Calendar layers",finish:.fine)
        let date=try XCTUnwrap(MomentTemplate.calendar.date(from:DateComponents(year:2026,month:1,day:1,hour:12)))
        let recipe=MomentTemplate(calendar:JournalCalendarRecipe(kind:.quiet,date:date))
        try store.applyStudio(recipe,day:day)
        func photo(_ color:UIColor)throws->PickedPaperBackground {
            let data=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:120,height:80)).image{context in
                color.setFill();context.fill(CGRect(x:0,y:0,width:120,height:80))
            }.pngData())
            return PickedPaperBackground(still:data,movie:nil)
        }
        let red=try photo(.red),blue=try photo(.blue)
        let staged=try store.stageLayoutPhotos([red],day:day)
        let inserted=try XCTUnwrap(store.fillStudioFromStage(staged,day:day,slot:0).first)
        let page=store.displayPage(day)
        let label=try XCTUnwrap(page.items.firstIndex{$0.id==PersonalPage.stableID("studio-foreground-date-0")})
        XCTAssertLessThan(try XCTUnwrap(page.items.firstIndex{$0.id==inserted.id}),label)
        XCTAssertEqual(page.items[label].objectOpacity,0.4)
        let originals=[red]+Array(repeating:blue,count:30)
        let created=try store.createImportedPage(originals,in:.diary,automatic:false,template:recipe,mediaOrder:Array((0..<31).reversed()))
        let result=store.displayPage(created.key)
        XCTAssertEqual(result.studioOccupiedIndices.count,31)
        XCTAssertEqual(result.items.first{$0.studioSlotIndex==30}?.sticker,PersonalStore.digest(red.still))
        XCTAssertEqual(result.items.first{$0.studioSlotIndex==0}?.sticker,PersonalStore.digest(blue.still))
        XCTAssertThrowsError(try store.createImportedPage([red,blue],in:.diary,automatic:false,template:recipe,mediaOrder:[0,0]))
    }

    @MainActor
    func testTemplatePhotoStickerPhotoReplacementRetainsExactBinding() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Replace template media",finish:.fine)
        let date=try XCTUnwrap(MomentTemplate.calendar.date(from:DateComponents(year:2026,month:1,day:1,hour:12)))
        let recipe=MomentTemplate(calendar:JournalCalendarRecipe(kind:.quiet,date:date))
        try store.applyStudio(recipe,day:day)
        let data=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:120,height:80)).image{context in
            UIColor.blue.setFill();context.fill(CGRect(x:0,y:0,width:120,height:80))
        }.pngData())
        let cutout=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:80,height:80)).image{context in
            UIColor.red.setFill();context.cgContext.fillEllipse(in:CGRect(x:5,y:5,width:70,height:70))
        }.pngData())
        let key=try XCTUnwrap(store.collectCreationStickers([.sticker(.still(original:data,cutout:cutout))],scope:nil,day:PersonalDay.today).first)
        let staged=try store.stageLayoutPhotos([PickedPaperBackground(still:data,movie:nil)],day:day)
        let original=try XCTUnwrap(store.fillStudioFromStage(staged,day:day,slot:4).first)
        let target=try XCTUnwrap(store.displayPage(day).items.first{$0.id==original.id})
        try store.replaceWithCollectedSticker(key,target:target,day:day)
        let sticker=try XCTUnwrap(store.displayPage(day).items.first{$0.id==target.id})
        XCTAssertTrue(sticker.isSticker)
        XCTAssertEqual(sticker.studioSlotIndex,4)
        XCTAssertFalse(store.displayPage(day).studioVacantIndices.contains(4))
        try store.replacePhoto(data,objectID:sticker.id,day:day)
        let photo=try XCTUnwrap(store.displayPage(day).items.first{$0.id==target.id})
        XCTAssertTrue(photo.isPhoto)
        XCTAssertEqual(photo.studioSlotIndex,4)
        XCTAssertEqual(photo.at,sticker.at)
        XCTAssertFalse(store.displayPage(day).studioVacantIndices.contains(4))
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),store.displayPage(day))
    }

    func testR6YearLabelsAbovePhotosAndQuietGapIsActualGap() throws {
        let paper=JournalPaperRatio.portrait.extent
        let date=try XCTUnwrap(MomentTemplate.calendar.date(from:DateComponents(year:2026,month:4,day:1,hour:12)))
        let quiet=JournalCalendarRecipe(kind:.quiet,date:date)
        let slots=try XCTUnwrap(quiet.slots(in:paper))
        XCTAssertEqual(slots[7].frame.minY-slots[0].frame.maxY,quiet.gapY,accuracy:0.001)
        let year=JournalCalendarRecipe(kind:.year,date:date)
        let yearly=try XCTUnwrap(year.slots(in:paper))
        XCTAssertEqual(yearly.count,12)
        XCTAssertTrue(yearly.allSatisfy{$0.labelCenter.y<$0.frame.minY})
        XCTAssertEqual(yearly[0].frame.width/yearly[0].frame.height,4.0/3,accuracy:0.001)
        XCTAssertEqual(year.kind.emptyOpacity,year.kind.filledOpacity)
    }

    func testCalendarOrdinalAndSixRows() throws {
        var recipe = MomentTemplate(.lamp)
        recipe.year=2026
        recipe.month=5
        XCTAssertEqual(recipe.rows,6)
        let p = try recipe.apply(to:page(31))
        XCTAssertTrue(p.fitsPaper)
        XCTAssertEqual(p.items.last?.sticker,"secret-30")
        recipe.month=2
        XCTAssertThrowsError(try recipe.apply(to:p))
        XCTAssertEqual(p.items.filter(\.studioMedia).count,31)
        XCTAssertEqual(p.items.filter(\.isLamplightGrid).count,1)
    }
    func testCoastMaskAndMovie() throws {
        var p=page(1)
        p.items[0].photoMovie=String(repeating:"a",count:64)
        let placed=try MomentTemplate(.coast).apply(to:p)
        XCTAssertTrue(try XCTUnwrap(placed.items[0].photoContour).valid)
        XCTAssertEqual(placed.items[0].photoMovie,String(repeating:"a",count:64))
        XCTAssertTrue(placed.fitsPaper)
        XCTAssertThrowsError(try MomentTemplate(.coast).apply(to:page(2)))
    }
    @MainActor
    func testTemplateCapacityRoundTripPreservesAuthoredCropAndMediaIdentity() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let colors:[UIColor]=[.red,.blue,.green,.orange]
        let originals=try colors.map { color in
            try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:120,height:80)).image {ctx in
                color.setFill();ctx.fill(CGRect(x:0,y:0,width:120,height:80))
            }.pngData())
        }
        _=try store.keepPhotos(originals,day:day)
        let large=MomentTemplate(.summer),small=MomentTemplate(.coast)
        try store.applyStudio(large,day:day)
        for original in store.displayPage(day).items.filter(\.isPhoto) {
            var edited=original
            edited.crop=PhotoCrop(x:0.12,y:0.16,width:0.65,height:0.68)
            try store.update(edited,day:day,expected:original)
        }
        let before=store.displayPage(day),ids=Set(before.items.filter(\.isPhoto).map(\.id))
        XCTAssertEqual(ids.count,4)
        let preview=try store.studioProposal(small,source:before)
        XCTAssertEqual(preview.offPaperMedia.count,3)
        XCTAssertEqual(store.displayPage(day),before,"Preview is zero-write")
        try store.applyStudio(small,day:day,expected:before)
        let reduced=store.displayPage(day)
        XCTAssertEqual(Set(reduced.retainedItems.filter(\.isPhoto).map(\.id)),ids)
        for hidden in reduced.offPaperMedia {
            XCTAssertEqual(hidden,before.items.first(where:{$0.id==hidden.id}))
        }
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.displayPage(day),reduced)
        try reopened.applyStudio(large,day:day,expected:reduced)
        let restored=reopened.displayPage(day)
        XCTAssertTrue(restored.offPaperMedia.isEmpty)
        XCTAssertEqual(Set(restored.items.filter(\.isPhoto).map(\.id)),ids)
        for original in before.items.filter(\.isPhoto) {
            let actual=try XCTUnwrap(restored.items.first(where:{$0.id==original.id}))
            XCTAssertEqual(actual.crop,original.crop)
            XCTAssertEqual(actual.sticker,original.sticker)
            XCTAssertEqual(actual.effectivePhotoCrop,original.effectivePhotoCrop)
            XCTAssertEqual(reopened.bytes(actual.sticker),store.bytes(original.sticker))
        }
    }

    func testPortableRecipeDoesNotExportMedia() throws {
        var source=try MomentTemplate(.summer).apply(to:page(4))
        source.revealRecipe?.speed = .slow
        let data=try JSONEncoder().encode(MomentTemplate.capture(source))
        XCTAssertFalse(String(decoding:data,as:UTF8.self).contains("secret-"))
        let decoded=try JSONDecoder().decode(MomentTemplate.self,from:data)
        let result=try decoded.apply(to:page(4))
        XCTAssertEqual(result.revealRecipe?.speed,.slow)
        for (a,b) in zip(result.items,source.items) {
            XCTAssertEqual(a.at.x,b.at.x,accuracy:0.001)
            XCTAssertEqual(a.at.y,b.at.y,accuracy:0.001)
        }
    }
    func testImportWithoutChoosingTemplateKeepsFreePage() throws {
        let photo = page(1).items[0]
        var live = page(2).items[1]
        live.photoMovie = String(repeating:"a",count:64)
        let sticker = PersonalLayer(sticker:"sample-sticker",at:.center)
        for (incoming, stickers) in [([photo],false),([photo,live],false),([sticker,sticker],true)] {
            var draft = page(0)
            let imported = try draft.studioBatch(incoming,stickers:stickers,automatic:true)
            draft.items.append(contentsOf:imported)
            let reopened = try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(draft))
            XCTAssertNil(reopened.studio)
            XCTAssertNil(reopened.paperBackground)
            XCTAssertNil(reopened.paperColor)
            XCTAssertNil(reopened.revealRecipe)
            XCTAssertEqual(reopened.items.map(\.sticker),incoming.map(\.sticker))
            XCTAssertEqual(reopened.items.map(\.photoMovie),incoming.map(\.photoMovie))
        }
    }

    func testOrdinaryImportOnTemplatedPageDoesNotConsumeSlots() throws {
        let template = MomentTemplate(.coast)
        let source = try template.apply(to:page(1))
        let incoming = page(2).items
        let free = try source.studioBatch(incoming)
        XCTAssertEqual(free.map(\.id),incoming.map(\.id))
        XCTAssertThrowsError(try source.studioBatch(incoming,fillTemplate:true))
        XCTAssertEqual(source.studio,template)
        XCTAssertEqual(source.items.filter(\.studioMedia).count,1)
    }
    @MainActor
    func testStudioVacancyUsesExplicitBindingsNotFreeObjectPosition() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let recipe=MomentTemplate(.summer)
        var source=try recipe.apply(to:page(1))
        let paper=try XCTUnwrap(source.fixedBounds)
        let freeFrame=recipe.slot(1).frame
        var free=page(1).items[0]
        free.at=LayerPoint(x:freeFrame.midX,y:freeFrame.midY*paper.height/340)
        source.items.append(free)
        XCTAssertEqual(store.studioVacantSlots(in:source),[1,2,3])
        let bound=try XCTUnwrap(source.items.firstIndex(where:{$0.studioSlotIndex==0}))
        source.items[bound].at=LayerPoint(x:0.5,y:0.5)
        XCTAssertEqual(store.studioVacantSlots(in:source),[1,2,3],
                       "Moving a bound object independently must not release its slot")
        let roundTrip=try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(source))
        XCTAssertEqual(store.studioVacantSlots(in:roundTrip),[1,2,3])
        source.items[source.items.count-1].locked=true
        XCTAssertFalse(store.studioVacantSlots(in:source).contains(1),
                       "A locked obstacle must not be overwritten")
    }

    @MainActor
    func testStudioInstanceTransformPersistsAndFillsActualVacantSlot() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let data=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:120,height:80)).image{ctx in
            UIColor.blue.setFill();ctx.fill(CGRect(x:0,y:0,width:120,height:80))
        }.pngData())
        _=try store.keepPhotos([data,data],day:day)
        let recipe=MomentTemplate(.summer)
        try store.applyStudio(recipe,day:day)
        let source=store.displayPage(day),ids=source.editableTemplateMemberIDs
        XCTAssertEqual(ids.count,2)
        let next=try PaperPairGeometry.transformed(source,ids:ids,anchor:CGPoint(x:170,y:220),
            factor:0.75,rotation:0.15,translation:CGSize(width:5,height:-4),
            allowIndependentClipping:false,allowGroupRotation:true)
        try store.applySelectionTransform(next,source:source,ids:ids,day:day,wholeStudio:true)
        let saved=store.displayPage(day)
        let transform=try XCTUnwrap(saved.studioInstanceTransform)
        XCTAssertEqual(transform.factor,0.75,accuracy:0.001)
        XCTAssertNotEqual(transform.angle,0)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.displayPage(day),saved)
        let stage=try reopened.stageLayoutPhotos([PickedPaperBackground(still:data,movie:nil)],day:day)
        let filled=try XCTUnwrap(reopened.fillStudioFromStage(stage,day:day,slot:2).first)
        let paper=try XCTUnwrap(saved.fixedBounds),spec=recipe.slot(2)
        let expected=transform.point(LayerPoint(x:spec.frame.midX,y:spec.frame.midY*paper.height/340))
        XCTAssertEqual(filled.at.x,expected.x,accuracy:0.0001)
        XCTAssertEqual(filled.at.y,expected.y,accuracy:0.0001)
        XCTAssertEqual(filled.angle,spec.angle+transform.angle,accuracy:0.0001)
        XCTAssertEqual(filled.studioSlotIndex,2)
        let afterFill=reopened.displayPage(day)
        for previous in saved.items {
            XCTAssertEqual(afterFill.items.first(where:{$0.id==previous.id}),previous)
        }
        let single=try PaperPairGeometry.transformed(afterFill,ids:[filled.id],anchor:CGPoint(x:filled.at.x*340,y:filled.at.y*340),
            factor:1,rotation:0,translation:CGSize(width:2,height:2),allowIndependentClipping:false)
        try reopened.applySelectionTransform(single,source:afterFill,ids:[filled.id],day:day)
        XCTAssertEqual(reopened.displayPage(day).studioInstanceTransform,transform)
        XCTAssertEqual(reopened.studioVacantSlots(in:reopened.displayPage(day)),[3])
    }

    @MainActor
    func testStudioSlotMoveExchangesIdentityThenUsesActualVacantSlot() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let data=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:120,height:80)).image{ctx in
            UIColor.blue.setFill();ctx.fill(CGRect(x:0,y:0,width:120,height:80))
        }.pngData())
        _=try store.keepPhotos([data,data],day:day)
        let recipe=MomentTemplate(.summer)
        try store.applyStudio(recipe,day:day)
        let source=store.displayPage(day),ids=source.editableTemplateMemberIDs
        let transformed=try PaperPairGeometry.transformed(source,ids:ids,anchor:CGPoint(x:170,y:220),
            factor:0.75,rotation:0.15,translation:CGSize(width:5,height:-4),
            allowIndependentClipping:false,allowGroupRotation:true)
        try store.applySelectionTransform(transformed,source:source,ids:ids,day:day,wholeStudio:true)
        let saved=store.displayPage(day)
        let first=try XCTUnwrap(saved.items.first{$0.studioSlotIndex==0})
        let second=try XCTUnwrap(saved.items.first{$0.studioSlotIndex==1})
        let transform=try XCTUnwrap(saved.studioInstanceTransform),paper=try XCTUnwrap(saved.fixedBounds)
        let preview=try store.studioMovedMediaProposal(saved,id:first.id,to:1)
        XCTAssertEqual(store.displayPage(day),saved,"Slot preview must not write")
        XCTAssertEqual(preview.items.first{$0.id==first.id}?.studioSlotIndex,1)
        XCTAssertEqual(preview.items.first{$0.id==second.id}?.studioSlotIndex,0)
        XCTAssertEqual(preview.items.first{$0.id==first.id}?.crop,first.crop)
        try store.moveStudioMedia(first.id,to:1,day:day,expected:saved)
        XCTAssertEqual(store.displayPage(day),preview)
        XCTAssertThrowsError(try store.moveStudioMedia(first.id,to:2,day:day,expected:saved),"A stale baseline must not overwrite a later exchange")
        try store.moveStudioMedia(first.id,to:3,day:day,expected:preview)
        let reopened=PersonalStore(root:root).displayPage(day)
        let moved=try XCTUnwrap(reopened.items.first{$0.id==first.id})
        let spec=recipe.slot(3,in:paper)
        let expected=transform.point(LayerPoint(x:spec.frame.midX,y:spec.frame.midY*paper.height/340))
        XCTAssertEqual(moved.at.x,expected.x,accuracy:0.0001)
        XCTAssertEqual(moved.at.y,expected.y,accuracy:0.0001)
        XCTAssertEqual(moved.studioSlotIndex,3)
        XCTAssertEqual(moved.sticker,first.sticker)
        XCTAssertEqual(reopened.studioInstanceTransform,transform)
        XCTAssertEqual(reopened.studioVacantIndices,[1,2])
        var locked=reopened
        let i=try XCTUnwrap(locked.items.firstIndex{$0.id==second.id})
        locked.items[i].locked=true
        XCTAssertThrowsError(try store.studioMovedMediaProposal(locked,id:first.id,to:0))
    }

    @MainActor
    func testStudioPresetSwitchDoesNotAbsorbIndependentMedia() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let recipe=MomentTemplate(.summer)
        var source=try recipe.apply(to:page(2))
        var free=page(1).items[0]
        free.at=LayerPoint(x:0.5,y:0.5)
        source.items.append(free)
        let hidden=page(1).items[0]
        source.offPaperMedia.append(hidden)
        let small=MomentTemplate(.coast)
        let preview=try store.studioProposal(small,source:source)
        XCTAssertEqual(preview.items.first(where:{$0.id==free.id}),free)
        XCTAssertEqual(preview.offPaperMedia.first(where:{$0.id==hidden.id}),hidden)
        XCTAssertEqual(preview.items.filter{$0.studioSlotIndex != nil}.count,1)
        XCTAssertEqual(preview.offPaperMedia.filter{$0.studioSlotIndex != nil}.count,1)
        let restored=try store.studioProposal(recipe,source:preview)
        XCTAssertEqual(restored.items.first(where:{$0.id==free.id}),free)
        XCTAssertEqual(restored.offPaperMedia,[hidden])
        XCTAssertEqual(restored.items.filter{$0.studioSlotIndex != nil}.count,2)
    }

    @MainActor
    func testCalendarShapeRoundTripDoesNotBakeDerivedCrop() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        var source=page(1)
        let crop=PhotoCrop(x:0.1,y:0.12,width:0.78,height:0.76)
        source.items[0].crop=crop
        let id=source.items[0].id
        let square=JournalCalendarRecipe(kind:.blue,date:Date())
        let year=JournalCalendarRecipe(kind:.year,date:Date())
        let paper=try XCTUnwrap(source.fixedBounds)
        let first=try XCTUnwrap(square.slots(in:paper)?.first)
        let initial=try store.calendarProposal(square,source:source,autoFill:false,assignments:[first.key:id])
        let placed=try XCTUnwrap(initial.items.first(where:{$0.id==id}))
        XCTAssertEqual(placed.crop,crop)
        let annual=try store.calendarProposal(year,source:initial,autoFill:false,rebuilding:true)
        XCTAssertEqual(annual.items.first(where:{$0.id==id})?.crop,crop)
        let returned=try store.calendarProposal(square,source:annual,autoFill:false,rebuilding:true)
        let final=try XCTUnwrap(returned.items.first(where:{$0.id==id}))
        XCTAssertEqual(final.crop,crop)
        XCTAssertEqual(final.effectivePhotoCrop,placed.effectivePhotoCrop)
    }

    func testSavingPartialFixedTemplateKeepsEveryVacantSlot() throws {
        let original=MomentTemplate(.summer)
        var source=try original.apply(to:page(1))
        let transform=StudioInstanceTransform(x:0.12,y:0.1,factor:0.75,angle:5)
        let index=try XCTUnwrap(source.items.firstIndex(where:{$0.studioSlotIndex==0}))
        source.items[index]=try transform.applying(to:source.items[index])
        source.studioInstanceTransform=transform
        source.items.append(page(1).items[0])
        let captured=try MomentTemplate.capture(source)
        XCTAssertEqual(captured.capacity,4,"Free objects do not replace vacant template slots")
        XCTAssertEqual(captured.slots.count,4)
        let paper=try XCTUnwrap(source.fixedBounds)
        for index in 1..<original.capacity {
            let base=original.slot(index).frame
            let expected=transform.point(LayerPoint(x:base.midX,y:base.midY*paper.height/340))
            XCTAssertEqual(captured.slot(index).frame.midX,expected.x,accuracy:0.0001)
            XCTAssertEqual(captured.slot(index).frame.midY*paper.height/340,expected.y,accuracy:0.0001)
            XCTAssertEqual(captured.slot(index).angle,original.slot(index).angle+transform.angle,accuracy:0.0001)
        }
        let encoded=try JSONEncoder().encode(captured)
        XCTAssertFalse(String(decoding:encoded,as:UTF8.self).contains("secret-"))
        let decoded=try JSONDecoder().decode(MomentTemplate.self,from:encoded)
        let reused=try decoded.apply(to:page(4))
        XCTAssertEqual(reused.items.filter{$0.studioSlotIndex != nil}.count,4)
    }

    @MainActor
    func testEmptyStudioStructureMovesWithoutAddingPlaceholderLayers() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let recipe=MomentTemplate(.summer)
        try store.applyStudio(recipe,day:day)
        let original=store.displayPage(day)
        XCTAssertTrue(original.items.isEmpty)
        XCTAssertTrue(original.editableTemplateMemberIDs.isEmpty)
        let moved=try original.emptyStudioTransformed(anchor:CGPoint(x:170,y:220),
            factor:0.65,rotation:0.2,translation:CGSize(width:8,height:-12))
        XCTAssertEqual(moved.items,original.items)
        XCTAssertEqual(moved.offPaperMedia,original.offPaperMedia)
        XCTAssertNotEqual(moved.studioStructureBounds(),original.studioStructureBounds())
        try store.applySelectionTransform(moved,source:original,ids:[],day:day,wholeStudio:true)
        let reopened=PersonalStore(root:root)
        let saved=reopened.displayPage(day)
        XCTAssertEqual(saved,moved)
        let transform=try XCTUnwrap(saved.studioInstanceTransform)
        let data=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:80,height:120)).image{ctx in
            UIColor.orange.setFill();ctx.fill(CGRect(x:0,y:0,width:80,height:120))
        }.pngData())
        let stage=try reopened.stageLayoutPhotos([PickedPaperBackground(still:data,movie:nil)],day:day)
        let added=try XCTUnwrap(reopened.fillStudioFromStage(stage,day:day,slot:3).first)
        let paper=try XCTUnwrap(saved.fixedBounds),spec=recipe.slot(3)
        let expected=transform.point(LayerPoint(x:spec.frame.midX,y:spec.frame.midY*paper.height/340))
        XCTAssertEqual(added.at.x,expected.x,accuracy:0.0001)
        XCTAssertEqual(added.at.y,expected.y,accuracy:0.0001)
        XCTAssertEqual(reopened.displayPage(day).items.count,1)
        var forged=saved;forged.paperColor=JournalRGB(r:0,g:0,b:0)
        XCTAssertThrowsError(try saved.studioTransform(after:forged,ids:[]))
    }

    @MainActor
    func testCopiedCalendarKeepsSemanticDatesAndDeletedLabelsThroughPeriodChange() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Calendar copy",finish:.fine)
        let date=try XCTUnwrap(MomentTemplate.calendar.date(from:DateComponents(year:2026,month:2,day:1,hour:12)))
        let recipe=MomentTemplate(calendar:JournalCalendarRecipe(kind:.quiet,date:date))
        try store.applyStudio(recipe,day:day)
        let original=store.displayPage(day)
        let deletedID=PersonalPage.stableID("studio-foreground-date-0")
        let retainedID=PersonalPage.stableID("studio-foreground-date-1")
        XCTAssertTrue(original.items.contains(where:{$0.id==deletedID}))
        try store.remove(deletedID,day:day)
        let source=store.displayPage(day)
        let copiedDay=try store.appendBookPage(store.bookRef(day),copying:day)
        let copied=store.displayPage(copiedDay)
        XCTAssertEqual(copied.studioSemanticForegroundIDs,source.studioSemanticForegroundIDs)
        XCTAssertTrue(copied.items.contains(where:{$0.id==retainedID}))
        XCTAssertFalse(copied.items.contains(where:{$0.id==deletedID}))
        XCTAssertEqual(copied.studioForegroundTombstones,source.studioForegroundTombstones)
        let next=try XCTUnwrap(recipe.shiftedPeriod(1))
        try store.applyStudio(next,day:copiedDay,metadata:true,expected:copied)
        let changed=store.displayPage(copiedDay)
        XCTAssertFalse(changed.items.contains(where:{$0.id==deletedID}))
        XCTAssertEqual(changed.items.first(where:{$0.id==retainedID})?.calendarLabelDate,"2026-03-02")
        XCTAssertEqual(changed.items.filter{$0.calendarLabelDate != nil}.count,30)
        XCTAssertEqual(store.displayPage(day),source,"Editing a copied template must not change its source")
    }

    @MainActor
    func testReviewedStickerTemplateStageIsZeroWriteAndReplacementKeepsSlot() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Reviewed stickers",finish:.fine)
        let source=store.displayPage(day),recipe=MomentTemplate(.summer)
        let empty=try store.studioProposal(recipe,source:source)
        func png(_ color:UIColor,whole:Bool)throws->Data {
            try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:120,height:80)).image {context in
                color.setFill()
                context.fill(whole ? CGRect(x:0,y:0,width:120,height:80):CGRect(x:20,y:10,width:80,height:60))
            }.pngData())
        }
        let original=try png(.white,whole:true)
        let cutout=try png(.red,whole:false)
        let key=PersonalStore.digest(cutout)
        let media=JournalLayoutPreparedMedia.sticker(.still(original:original,cutout:cutout))
        let stage=try store.stageReviewedLayoutMedia([media],day:day)
        let assigned=try store.assigningStudioPreviewFill(stage,preview:empty,slot:3)
        let preview=try store.studioStagedProposal(recipe,staged:assigned)
        let first=try XCTUnwrap(preview.items.first(where:{$0.studioSlotIndex==3 && $0.isSticker}))
        XCTAssertEqual(first.sticker,key)
        XCTAssertEqual(store.displayPage(day),source)
        XCTAssertNil(store.bytes(key),"Staging must not create durable media")
        try store.applyStudio(recipe,day:day,expected:source,staged:assigned)
        let saved=store.displayPage(day)
        XCTAssertEqual(store.bytes(key),cutout)
        let target=try XCTUnwrap(saved.items.first(where:{$0.id==first.id}))
        let other=try png(.blue,whole:false)
        let replacement=JournalLayoutPreparedMedia.sticker(.still(original:original,cutout:other))
        try store.replaceWithReviewedSticker(replacement,target:target,day:day,expected:saved)
        let replaced=try XCTUnwrap(store.displayPage(day).items.first(where:{$0.id==target.id}))
        XCTAssertEqual(replaced.studioSlotIndex,3)
        XCTAssertEqual(replaced.at,target.at)
        XCTAssertEqual(replaced.sticker,PersonalStore.digest(other))
        XCTAssertThrowsError(try store.replaceWithReviewedSticker(media,target:target,day:day,expected:saved))
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),store.displayPage(day))
    }

    @MainActor
    func testStagedTemplateFillKeepsExplicitSlotsThroughApplication() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Template fill",finish:.fine)
        let source=store.displayPage(day)
        let recipe=MomentTemplate(.summer)
        let empty=try store.studioProposal(recipe,source:source)
        func photo(_ color:UIColor)throws->PickedPaperBackground {
            let data=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:120,height:80)).image{context in
                color.setFill();context.fill(CGRect(x:0,y:0,width:120,height:80))
            }.pngData())
            return PickedPaperBackground(still:data,movie:nil)
        }
        let first=try store.stageLayoutPhotos([photo(.red)],day:day)
        let assigned=try store.assigningStudioPreviewFill(first,preview:empty,slot:3)
        let preview=try store.studioStagedProposal(recipe,staged:assigned)
        let firstLayer=try XCTUnwrap(preview.items.first(where:{$0.studioSlotIndex==3}))
        XCTAssertEqual(preview.studioVacantIndices,[0,1,2])
        XCTAssertEqual(store.displayPage(day),source)
        let second=try store.stageLayoutPhotos([photo(.blue)],day:day,appending:assigned)
        let both=try store.assigningStudioPreviewFill(second,preview:preview,slot:0)
        let revised=try store.studioStagedProposal(recipe,staged:both)
        XCTAssertEqual(revised.items.first(where:{$0.studioSlotIndex==3}),firstLayer)
        XCTAssertEqual(revised.studioVacantIndices,[1,2])
        XCTAssertEqual(store.displayPage(day),source,"Both previews are zero-write")
        try store.applyStudio(recipe,day:day,expected:source,staged:both)
        let saved=store.displayPage(day)
        XCTAssertEqual(saved.items.first(where:{$0.studioSlotIndex==3})?.id,firstLayer.id)
        XCTAssertEqual(saved.items.first(where:{$0.studioSlotIndex==0})?.id,revised.items.first(where:{$0.studioSlotIndex==0})?.id)
        XCTAssertEqual(saved.studioVacantIndices,[1,2])
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),saved)
    }

    @MainActor
    func testTemplatePreviewSwapAndMoveCommitOnlyOnUse() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Preview swap",finish:.fine)
        let source=store.displayPage(day)
        let recipe=MomentTemplate.builtIn(.summer)
        func photo(_ color:UIColor)throws->PickedPaperBackground {
            let data=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:120,height:80)).image{context in
                color.setFill();context.fill(CGRect(x:0,y:0,width:120,height:80))
            }.pngData())
            return PickedPaperBackground(still:data,movie:nil)
        }
        let staged=try store.stageLayoutPhotos([photo(.red),photo(.blue)],day:day)
        let preview=try store.studioStagedProposal(recipe,staged:staged)
        let a=try XCTUnwrap(preview.items.first{$0.studioSlotIndex==0})
        let b=try XCTUnwrap(preview.items.first{$0.studioSlotIndex==1})
        let swapped=try store.stagingStudioPreviewMove(a.id,to:1,day:day,preview:preview,expected:source,staged:staged)
        let next=try store.studioStagedProposal(recipe,staged:swapped)
        XCTAssertEqual(next.items.first{$0.studioSlotIndex==1}?.id,a.id)
        XCTAssertEqual(next.items.first{$0.studioSlotIndex==0}?.id,b.id)
        let moved=try store.stagingStudioPreviewMove(b.id,to:3,day:day,preview:next,expected:source,staged:swapped)
        let final=try store.studioStagedProposal(recipe,staged:moved)
        XCTAssertEqual(final.items.first{$0.studioSlotIndex==3}?.id,b.id)
        XCTAssertEqual(final.studioVacantIndices,[0,2])
        XCTAssertEqual(store.displayPage(day),source)
        XCTAssertThrowsError(try store.stagingStudioPreviewMove(b.id,to:99,day:day,preview:final,expected:source,staged:moved))
        try store.applyStudio(recipe,day:day,expected:source,staged:moved)
        let saved=store.displayPage(day)
        XCTAssertEqual(saved.items.first{$0.studioSlotIndex==3}?.id,b.id)
        XCTAssertEqual(saved.items.first{$0.studioSlotIndex==1}?.id,a.id)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),saved)
    }

    @MainActor
    func testStagedCalendarFillSurvivesSmallerPeriodAndRestoresOriginalSlot() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Calendar staged fill",finish:.fine)
        let source=store.displayPage(day)
        let date=try XCTUnwrap(MomentTemplate.calendar.date(from:DateComponents(year:2026,month:1,day:1,hour:12)))
        let january=MomentTemplate(calendar:JournalCalendarRecipe(kind:.quiet,date:date))
        let february=try XCTUnwrap(january.shiftedPeriod(1))
        func photo(_ color:UIColor)throws->PickedPaperBackground {
            let data=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:120,height:80)).image{context in
                color.setFill();context.fill(CGRect(x:0,y:0,width:120,height:80))
            }.pngData())
            return PickedPaperBackground(still:data,movie:nil)
        }
        let empty=try store.studioProposal(january,source:source)
        let first=try store.stageLayoutPhotos([photo(.red)],day:day)
        let assigned=try store.assigningStudioPreviewFill(first,preview:empty,slot:30)
        let full=try store.studioStagedProposal(january,staged:assigned)
        let original=try XCTUnwrap(full.items.first{$0.studioSlotIndex==30})
        let smaller=try store.studioStagedProposal(february,staged:assigned)
        XCTAssertTrue(smaller.offPaperMedia.contains{$0.id==original.id})
        let second=try store.stageLayoutPhotos([photo(.blue)],day:day,appending:assigned)
        let both=try store.assigningStudioPreviewFill(second,preview:smaller,slot:0)
        let restored=try store.studioStagedProposal(january,staged:both)
        XCTAssertEqual(restored.items.first{$0.studioSlotIndex==30}?.id,original.id)
        XCTAssertNotNil(restored.items.first{$0.studioSlotIndex==0})
        XCTAssertEqual(store.displayPage(day),source)
        try store.applyStudio(january,day:day,expected:source,staged:both)
        let saved=store.displayPage(day)
        XCTAssertEqual(saved.items.first{$0.studioSlotIndex==30}?.id,original.id)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),saved)
    }

    @MainActor
    func testRestoredDateLabelIsNotTombstonedOnLaterPeriodExpansion() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Calendar restore",finish:.fine)
        let date=try XCTUnwrap(MomentTemplate.calendar.date(from:DateComponents(year:2026,month:1,day:1,hour:12)))
        let january=MomentTemplate(calendar:JournalCalendarRecipe(kind:.quiet,date:date))
        try store.applyStudio(january,day:day)
        let role=PersonalPage.stableID("studio-foreground-date-30")
        let page=store.displayPage(day)
        let index=try XCTUnwrap(page.items.firstIndex(where:{$0.id==role}))
        let label=page.items[index]
        try store.remove(role,day:day)
        XCTAssertTrue(store.displayPage(day).studioForegroundTombstones?.contains(role)==true)
        try store.restoreRemovedLayer(label,day:day,index:index)
        XCTAssertFalse(store.displayPage(day).studioForegroundTombstones?.contains(role)==true)
        let february=try XCTUnwrap(january.shiftedPeriod(1))
        try store.applyStudio(february,day:day,metadata:true)
        XCTAssertFalse(store.displayPage(day).items.contains(where:{$0.id==role}))
        try store.applyStudio(january,day:day,metadata:true)
        XCTAssertTrue(store.displayPage(day).items.contains(where:{$0.id==role}))
    }

    func testPageRoundTripAndIncrementalImport() throws {
        var page = try MomentTemplate(.summer).apply(to:page(0))
        let first = try page.studioBatch(self.page(1).items,fillTemplate:true)
        page.items += first
        let second = try page.studioBatch(self.page(1).items,fillTemplate:true)
        XCTAssertNotEqual(first.first?.at,second.first?.at)
        page.items += second
        let data = try JSONEncoder().encode(page)
        let reopened = try JSONDecoder().decode(PersonalPage.self,from:data)
        XCTAssertEqual(reopened.studio,page.studio)
        XCTAssertEqual(reopened.items,page.items)
        XCTAssertThrowsError(try page.studioBatch(self.page(3).items,fillTemplate:true))
    }
    func testRejectInvalidAndKeepLock() throws {
        var source=page(2)
        source.items[1].locked=true
        var recipe=MomentTemplate(.coast)
        XCTAssertEqual(try recipe.apply(to:source).items[1],source.items[1])
        recipe.month=13
        XCTAssertThrowsError(try recipe.apply(to:source))
    }
}

extension MomentTemplateTests {
    func testAuthoredElementsRoundTripWithoutPrivateMedia() throws {
        var p=try MomentTemplate(.summer).apply(to:page(2))
        var text=PersonalLayer(sticker:"",at:.center,kind:.text)
        text.content="Late summer"
        text.sourcePhoto="private-origin"
        p.items.append(text)
        p.studio?.strokes=[.init(points:[.center,.init(x:0.6,y:0.8)])]
        let data=try JSONEncoder().encode(MomentTemplate.capture(p,includeAuthored:true))
        XCTAssertFalse(String(decoding:data,as:UTF8.self).contains("private-origin"))
        XCTAssertFalse(String(decoding:try JSONEncoder().encode(MomentTemplate.capture(p,includeAuthored:false)),as:UTF8.self).contains("Late summer"))
        let recipe=try JSONDecoder().decode(MomentTemplate.self,from:data)
        let loaded=try recipe.apply(to:page(2))
        XCTAssertEqual(loaded.studio?.strokes?.count,1)
        XCTAssertEqual(loaded.allText,"Late summer")
        XCTAssertEqual(try recipe.apply(to:loaded).items.filter(\.isText).count,1)
    }

    func testRejectMediaInjectionAndDanglingBackground() throws {
        var recipe=MomentTemplate(.summer)
        recipe.fixed=page(1).items
        XCTAssertFalse(recipe.valid)
        recipe.fixed=nil
        recipe.background=PaperBackgroundAsset(still:String(repeating:"b",count:64))
        XCTAssertThrowsError(try StudioPackage(template:recipe).validate())
        recipe.strokes=[.init(points:[.center,.init(x:-1,y:0)])]
        XCTAssertFalse(recipe.valid)
    }
}

extension MomentTemplateTests {
    func testExportAndReplayTiming() {
        var recipe=MomentTemplate(.lamp).motion
        XCTAssertEqual(recipe.progress(at:0,order:1),0)
        XCTAssertGreaterThan(recipe.progress(at:0.1,order:0),recipe.progress(at:0.1,order:1))
        XCTAssertEqual(recipe.progress(at:3.9,order:30),1)
        recipe.effect = .none
        XCTAssertEqual(recipe.progress(at:0,order:3),1)
    }
}

extension MomentTemplateTests {
    func testSlotAppearanceRoundTrip() throws {
        var original = try MomentTemplate(.summer).apply(to:page(4))
        original.items[0].objectOpacity = 0.6
        original.items[0].photoBrightness = 0.12
        original.items[0].flippedX = true
        let bytes = try JSONEncoder().encode(MomentTemplate.capture(original))
        var recipe = try JSONDecoder().decode(MomentTemplate.self,from:bytes)
        let applied = try recipe.apply(to:page(4))
        XCTAssertEqual(applied.items[0].objectOpacity,0.6)
        XCTAssertEqual(applied.items[0].photoBrightness,0.12)
        XCTAssertEqual(applied.items[0].flippedX,true)
        recipe.slots[0].opacity = 2
        XCTAssertFalse(recipe.valid)
    }
}

extension MomentTemplateTests {
    func testDirectLayoutCandidatesAreCompleteAndNonOverlapping() throws {
        let paper=JournalPaperRatio.portrait.extent
        for count in 2...100 {
            let choices=JournalDirectLayout.candidates(count:count,ratio:0.75,in:paper)
            XCTAssertFalse(choices.isEmpty,"count \(count)")
            if count<=9 {XCTAssertGreaterThanOrEqual(choices.count,3)}
            for choice in choices {
                let bounds=JournalDirectLayout.fit(choice.ratio,in:paper.insetBy(dx:11.9,dy:11.9))
                let frames=choice.frames(count:count,in:bounds,gap:JournalDirectLayout.gap(for:bounds,count:count))
                XCTAssertEqual(frames.count,count)
                for (index,frame) in frames.enumerated() {
                    XCTAssertGreaterThanOrEqual(frame.minX,bounds.minX-0.01)
                    XCTAssertGreaterThanOrEqual(frame.minY,bounds.minY-0.01)
                    XCTAssertLessThanOrEqual(frame.maxX,bounds.maxX+0.01)
                    XCTAssertLessThanOrEqual(frame.maxY,bounds.maxY+0.01)
                    for peer in frames.dropFirst(index+1) {
                        XCTAssertFalse(frame.insetBy(dx:0.001,dy:0.001).intersects(peer))
                    }
                }
            }
        }
    }

    func testDirectLayoutImportAndRatioSwitchPreserveIdentity() throws {
        var source=page(0)
        var inputs=page(5).items
        inputs[0].photoMovie=String(repeating:"a",count:64)
        inputs[1].crop=PhotoCrop(x:0.1,y:0.1,width:0.8,height:0.8)
        let old=inputs
        source.items=try JournalDirectLayout.initial(inputs,on:source)
        let initial=source
        XCTAssertEqual(source.items.map(\.id),old.map(\.id))
        XCTAssertEqual(source.items.map(\.photoMovie),old.map(\.photoMovie))
        XCTAssertEqual(source.items.map(\.crop),old.map(\.crop))
        XCTAssertTrue(source.items.allSatisfy{$0.cornerFraction==0.09})
        XCTAssertEqual(Set(source.items.compactMap(\.directLayoutGroup)).count,1)
        let ids=Set(source.items.map(\.id))
        let group=source.items.first?.directLayoutGroup
        for _ in 0..<10 {
            for ratio in [1.0,1.5,0.75] {
                let choice=try XCTUnwrap(JournalDirectLayout.candidates(count:5,ratio:ratio,in:JournalPaperRatio.portrait.extent).first)
                source=try JournalDirectLayout.reflow(source,ids:ids,choice:choice)
                XCTAssertTrue(source.fitsPaper)
                XCTAssertEqual(source.paperRatio,initial.paperRatio)
                XCTAssertEqual(source.items.map(\.id),old.map(\.id))
                XCTAssertEqual(source.items.map(\.photoMovie),old.map(\.photoMovie))
                XCTAssertEqual(source.items.map(\.crop),old.map(\.crop))
                XCTAssertEqual(source.items.first?.directLayoutGroup,group)
            }
        }
        let swapped=try JournalDirectLayout.swapped(source,first:source.items[0].id,second:source.items[1].id)
        XCTAssertEqual(swapped.items.map(\.id),source.items.map(\.id))
        XCTAssertEqual(swapped.items[0].at.x,source.items[1].at.x,accuracy:0.000001)
        XCTAssertEqual(swapped.items[0].at.y,source.items[1].at.y,accuracy:0.000001)
        XCTAssertEqual(swapped.items[1].at.x,source.items[0].at.x,accuracy:0.000001)
        XCTAssertEqual(swapped.items[1].at.y,source.items[0].at.y,accuracy:0.000001)
        XCTAssertEqual(swapped.items[0].photoMovie,source.items[0].photoMovie)
        XCTAssertEqual(swapped.items[0].directLayoutOrder,source.items[1].directLayoutOrder)
        XCTAssertEqual(try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(swapped)),swapped)
    }

    func testDirectLayoutOnlyMovesExplicitMediaAndContainsSticker() throws {
        var source=page(0)
        var prior=page(1).items[0]
        prior.photoFrameWidth=30;prior.photoFrameHeight=30
        prior.at=LayerPoint(x:0.1,y:0.1)
        prior.locked=true
        source.items=[prior]
        var sticker=PersonalLayer(sticker:"transparent",at:.center)
        sticker.stickerAspect=3
        let photo=page(1).items[0]
        let incoming=try JournalDirectLayout.initial([sticker,photo],on:source)
        XCTAssertEqual(incoming[0].stickerAspect,3)
        XCTAssertEqual(incoming[0].kind,sticker.kind)
        XCTAssertEqual(incoming[0].crop,sticker.crop)
        for item in incoming {
            XCTAssertFalse(PaperBoardGeometry.occupied([item]).intersects(PaperBoardGeometry.occupied([prior])))
        }
        source.items+=incoming
        let choice=try XCTUnwrap(JournalDirectLayout.candidates(count:2,ratio:0.75,in:JournalPaperRatio.portrait.extent).first)
        let next=try JournalDirectLayout.reflow(source,ids:Set(incoming.map(\.id)),choice:choice)
        XCTAssertEqual(next.items[0],prior)
    }
}


extension MomentTemplateTests {
    func testDirectGroupTransformPreservesObjectsAndOppositeAnchor() throws {
        var source=page(0)
        source.items=try JournalDirectLayout.initial(page(5).items,on:source)
        let members=source.items.map(\.id)
        let ids=Set(members)
        // A manually edited angle must not be erased by moving the group.
        source.items[0].angle=7
        // Keep the rotated layer away from fixed-paper edges.
        source.items[0].scale=0.75
        var other=page(1).items[0]
        other.photoFrameWidth=20;other.photoFrameHeight=20
        other.at=LayerPoint(x:0.5,y:0.5);other.locked=true
        source.items.append(other)
        let initial=JournalDirectLayout.groupBounds(source,ids:ids)
        let shrunk=try JournalDirectLayout.transformGroup(source,ids:ids,factor:0.5,
            anchor:CGPoint(x:initial.minX,y:initial.minY))
        let box=JournalDirectLayout.groupBounds(shrunk,ids:ids)
        XCTAssertEqual(initial.minX,box.minX,accuracy:0.001)
        XCTAssertEqual(initial.minY,box.minY,accuracy:0.001)
        XCTAssertEqual(box.width,initial.width*0.5,accuracy:0.001)
        XCTAssertEqual(box.height,initial.height*0.5,accuracy:0.001)
        XCTAssertEqual(shrunk.items[0].angle,source.items[0].angle)
        XCTAssertEqual(shrunk.items.last,other)
        XCTAssertEqual(shrunk.items.map(\.id),source.items.map(\.id))
        for x in [0.0,0.5,1.0] {
            for y in [0.0,0.5,1.0] {
                let next=try JournalDirectLayout.positioned(shrunk,ids:ids,x:x,y:y)
                let bounds=JournalDirectLayout.groupBounds(next,ids:ids)
                let paper=try XCTUnwrap(next.fixedBounds)
                XCTAssertEqual(bounds.minX,paper.minX+(paper.width-box.width)*x,accuracy:0.001)
                XCTAssertEqual(bounds.minY,paper.minY+(paper.height-box.height)*y,accuracy:0.001)
                XCTAssertTrue(next.fitsPaper)
                XCTAssertEqual(next.items.last,other)
                for index in 0..<members.count {
                    XCTAssertEqual(next.items[index].at.x-next.items[0].at.x,shrunk.items[index].at.x-shrunk.items[0].at.x,accuracy:0.000001)
                    XCTAssertEqual(next.items[index].at.y-next.items[0].at.y,shrunk.items[index].at.y-shrunk.items[0].at.y,accuracy:0.000001)
                }
            }
        }
        XCTAssertThrowsError(try JournalDirectLayout.transformGroup(source,ids:ids.union([other.id]),factor:0.5))
    }

    func testDirectGroupStructuralParametersAndSelection() throws {
        var source=page(0)
        source.items=try JournalDirectLayout.initial(page(4).items,on:source)
        let ids=Set(source.items.map(\.id))
        let group=try XCTUnwrap(source.items.first?.directLayoutGroup)
        let a=source.items[0].id,b=source.items[1].id
        XCTAssertEqual(DirectLayoutSelection.none.tapping(a),.single(a))
        XCTAssertEqual(DirectLayoutSelection.single(a).tapping(a),.none)
        XCTAssertEqual(DirectLayoutSelection.single(a).tapping(b),.single(b))
        XCTAssertEqual(DirectLayoutSelection.layout(group).tapping(a),.single(a))
        let gap=try JournalDirectLayout.styled(source,ids:ids,parameter:.gap,value:12)
        XCTAssertTrue(gap.items.allSatisfy{$0.directLayoutGap==12})
        let margin=try JournalDirectLayout.styled(gap,ids:ids,parameter:.margin,value:28)
        XCTAssertTrue(margin.items.allSatisfy{$0.directLayoutGap==12 && $0.directLayoutMargin==28})
        let corners=try JournalDirectLayout.styled(margin,ids:ids,parameter:.corner,value:0.2)
        XCTAssertTrue(corners.items.allSatisfy{$0.cornerFraction==0.2})
        let smaller=try JournalDirectLayout.styled(corners,ids:ids,parameter:.size,value:0.5)
        XCTAssertEqual(JournalDirectLayout.sizeFraction(smaller,ids:ids),0.5,accuracy:0.001)
        XCTAssertEqual(smaller.items.map(\.id),source.items.map(\.id))
        XCTAssertEqual(smaller.items.map(\.sticker),source.items.map(\.sticker))
        XCTAssertTrue(smaller.items.allSatisfy{$0.directLayoutGroup==group})
        XCTAssertEqual(try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(smaller)),smaller)
        var copied=smaller
        copied.remapDirectLayoutGroups()
        XCTAssertNotEqual(copied.items.first?.directLayoutGroup,group)
        XCTAssertEqual(Set(copied.items.compactMap(\.directLayoutGroup)).count,1)
        XCTAssertEqual(copied.items.map(\.at),smaller.items.map(\.at))
        copied.items=Array(copied.items.prefix(1))
        copied.normalizeDirectLayoutGroups()
        XCTAssertNil(copied.items.first?.directLayoutGroup)
        XCTAssertNil(copied.items.first?.directLayoutGap)
    }
}


extension MomentTemplateTests {
    func testIndependentMediaAndWholeLayoutUseDifferentPaperEdgePolicies() throws {
        var source=page(0)
        source.items=try JournalDirectLayout.initial(page(1).items,on:source)
        let original=try XCTUnwrap(source.items.first)
        let paper=try XCTUnwrap(source.fixedBounds)
        let id=original.id
        let anchor=CGPoint(x:original.at.x*340,y:original.at.y*340)
        let target=CGPoint(x:paper.maxX-3,y:paper.midY)
        let delta=CGSize(width:target.x-anchor.x,height:target.y-anchor.y)
        let independent=try PaperPairGeometry.transformed(source,ids:[id],anchor:anchor,factor:1,
            rotation:0,translation:delta,allowIndependentClipping:true)
        let item=try XCTUnwrap(independent.items.first)
        XCTAssertEqual(item.at.x*340,target.x,accuracy:0.001)
        XCTAssertGreaterThan(PaperBoardGeometry.occupied([item]).maxX,paper.maxX)
        XCTAssertTrue(independent.fitsPaper)
        XCTAssertEqual(item.directLayoutGroup,original.directLayoutGroup)
        XCTAssertEqual(item.sticker,original.sticker)
        XCTAssertEqual(item.crop,original.crop)
        let whole=try PaperPairGeometry.transformed(source,ids:[id],anchor:anchor,factor:1,
            rotation:0,translation:delta,allowIndependentClipping:false)
        XCTAssertLessThanOrEqual(PaperBoardGeometry.occupied(whole.items).maxX,paper.maxX+0.01)
        XCTAssertNotEqual(whole.items.first?.at,item.at)
    }

    func testPhysicalPairOwnershipAndCombinedObjectTransform() throws {
        var source=page(0)
        source.items=try JournalDirectLayout.initial(page(3).items,on:source)
        let a=source.items[0].id,b=source.items[1].id,c=source.items[2].id
        source.items[2].locked=true
        let editable:Set<UUID>=[a,b]
        XCTAssertEqual(PaperPairGeometry.owner(first:a,second:a,editable:editable,group:nil,insideGroup:false),.object(a))
        XCTAssertEqual(PaperPairGeometry.owner(first:a,second:b,editable:editable,group:nil,insideGroup:false),.viewport)
        XCTAssertEqual(PaperPairGeometry.owner(first:c,second:c,editable:editable,group:nil,insideGroup:false),.viewport)
        XCTAssertEqual(PaperPairGeometry.owner(first:a,second:nil,editable:editable,group:nil,insideGroup:false),.viewport)
        XCTAssertEqual(PaperPairGeometry.owner(first:a,second:a,editable:editable,group:editable,insideGroup:true),.group(editable))
        XCTAssertEqual(PaperPairGeometry.owner(first:a,second:b,editable:editable,group:editable,insideGroup:false),.viewport)
        let original=source.items[0]
        let center=CGPoint(x:original.at.x*340,y:original.at.y*340)
        let next=try PaperPairGeometry.transformed(source,ids:[a],anchor:center,factor:0.5,rotation:0.4,translation:CGSize(width:5,height:5))
        XCTAssertEqual(next.items[0].displayScale,original.displayScale*0.5,accuracy:0.00001)
        XCTAssertEqual(next.items[0].crop,original.crop)
        XCTAssertEqual(next.items[0].angle,original.angle+PaperPairGeometry.rotation(0.4)*180/Double.pi,accuracy:0.00001)
        XCTAssertEqual(next.items[1],source.items[1])
        XCTAssertEqual(next.items[2],source.items[2])
        XCTAssertTrue(next.fitsPaper)
        XCTAssertEqual(try PaperPairGeometry.transformed(source,ids:[a],anchor:center,factor:1,rotation:0,translation:.zero),source)
        XCTAssertThrowsError(try PaperPairGeometry.transformed(source,ids:[c],anchor:center,factor:1.2,rotation:0,translation:.zero))
        let group=try PaperPairGeometry.transformed(source,ids:editable,anchor:center,factor:0.5,rotation:1,translation:.zero)
        XCTAssertEqual(group.items[0].angle,source.items[0].angle)
        XCTAssertEqual(group.items[1].angle,source.items[1].angle)
        XCTAssertEqual(group.items[2],source.items[2])
        XCTAssertEqual(group.items[1].at.x-group.items[0].at.x,(source.items[1].at.x-source.items[0].at.x)*0.5,accuracy:0.00001)
    }

    @MainActor func testLamplightPeriodKeepsAuthoredPlacementAndDeletedGrid() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        var recipe=MomentTemplate(.lamp);recipe.year=2026;recipe.month=5
        var source=try recipe.apply(to:page(31))
        source.items.removeAll(where:\.isLamplightGrid)
        let member=try XCTUnwrap(source.items.firstIndex(where:{$0.studioSlotIndex==0}))
        source.items[member].scale=0.75
        let authored=source.items[member]
        let ids=Set(source.items.filter(\.hasMedia).map(\.id))
        recipe.month=2
        let feb=try store.studioProposal(recipe,source:source,preserveLamplightGrid:true)
        XCTAssertFalse(feb.items.contains(where:\.isLamplightGrid))
        XCTAssertEqual(feb.items.first(where:{$0.id==authored.id}),authored)
        XCTAssertEqual(feb.offPaperMedia.count,3)
        XCTAssertEqual(Set(feb.retainedItems.filter(\.hasMedia).map(\.id)),ids)
        recipe.month=5
        let restored=try store.studioProposal(recipe,source:feb,preserveLamplightGrid:true)
        XCTAssertEqual(Set(restored.items.filter(\.hasMedia).map(\.id)),ids)
        XCTAssertTrue(restored.offPaperMedia.isEmpty)
        XCTAssertFalse(restored.items.contains(where:\.isLamplightGrid))
        XCTAssertEqual(restored.items.first(where:{$0.id==authored.id}),authored)
        let reapplied=try store.studioProposal(recipe,source:restored)
        XCTAssertTrue(reapplied.items.contains(where:\.isLamplightGrid))
    }
}


extension MomentTemplateTests {
    @MainActor func testDirectEditAtomicFailureRetryHistoryAndBackup() throws {
        let fm=FileManager.default
        let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        let restoredRoot=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? fm.removeItem(at:root);try? fm.removeItem(at:restoredRoot)}
        let store=PersonalStore(root:root)
        let day="2026-12-13"
        let photos=[UIColor.red,UIColor.blue].map {color in
            UIGraphicsImageRenderer(size:CGSize(width:60,height:80)).pngData {context in
                context.cgContext.setFillColor(color.cgColor);context.cgContext.fill(CGRect(x:0,y:0,width:60,height:80))
            }
        }
        store.beginHistory()
        let added=try store.keepPhotos(photos,day:day,automatic:true)
        XCTAssertEqual(added.count,2)
        let source=store.displayPage(day),ids=Set(added.map(\.id))
        let revision=store.manifestRevision
        let next=try JournalDirectLayout.styled(source,ids:ids,parameter:.size,value:0.5)
        XCTAssertNotEqual(next,source)
        let manifest=root.appendingPathComponent("Notebook.json")
        let parked=root.appendingPathComponent("Notebook.parked")
        try fm.moveItem(at:manifest,to:parked)
        try fm.createDirectory(at:manifest,withIntermediateDirectories:false)
        XCTAssertThrowsError(try store.applySelectionTransform(next,source:source,ids:ids,day:day))
        XCTAssertEqual(store.displayPage(day),source)
        XCTAssertEqual(store.manifestRevision,revision)
        try fm.removeItem(at:manifest)
        try fm.moveItem(at:parked,to:manifest)
        try store.applySelectionTransform(next,source:source,ids:ids,day:day)
        let saved=store.displayPage(day)
        XCTAssertEqual(saved.items.map(\.at),next.items.map(\.at))
        XCTAssertEqual(store.manifestRevision,revision+1)
        XCTAssertThrowsError(try store.applySelectionTransform(next,source:source,ids:ids,day:day))
        try store.applySelectionTransform(saved,source:saved,ids:ids,day:day)
        XCTAssertEqual(store.manifestRevision,revision+1)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),source)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day),saved)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.displayPage(day),saved)
        let restored=PersonalStore(root:restoredRoot)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.displayPage(day),saved)
        for layer in saved.items {XCTAssertNotNil(restored.bytes(layer.sticker))}
    }

    func testDirectLayoutMetadataRepairIsIdempotentAndPreservesLegacyGeometry() throws {
        let legacy=page(3)
        var copy=legacy
        copy.normalizeDirectLayoutGroups()
        XCTAssertEqual(copy,legacy)
        var grouped=legacy
        grouped.items=try JournalDirectLayout.initial(legacy.items,on:page(0))
        grouped.items[1].directLayoutOrder=grouped.items[0].directLayoutOrder
        let original=grouped.items
        grouped.normalizeDirectLayoutGroups()
        XCTAssertEqual(Set(grouped.items.compactMap(\.directLayoutOrder)).count,3)
        XCTAssertEqual(grouped.items.map(\.at),original.map(\.at))
        XCTAssertEqual(grouped.items.map(\.sticker),original.map(\.sticker))
        let normalized=grouped
        grouped.normalizeDirectLayoutGroups()
        XCTAssertEqual(grouped,normalized)
        grouped.items[0].directLayoutGap = .infinity
        grouped.normalizeDirectLayoutGroups()
        XCTAssertNil(grouped.items[0].directLayoutGroup)
        XCTAssertEqual(grouped.items[0].at,original[0].at)
    }
}


extension MomentTemplateTests {
    func testDirectLayoutPartialSelectionCreatesIndependentGroup() throws {
        var source=page(4)
        source.items=try JournalDirectLayout.initial(source.items,on:page(0))
        let originalGroup=try XCTUnwrap(source.items[0].directLayoutGroup)
        let selected=Set(source.items.prefix(2).map(\.id))
        let choice=try XCTUnwrap(JournalDirectLayout.candidates(count:2,ratio:0.75,in:JournalPaperRatio.portrait.extent).first)
        var next=try JournalDirectLayout.reflow(source,ids:selected,choice:choice)
        next.normalizeDirectLayoutGroups()
        let newGroup=try XCTUnwrap(next.items[0].directLayoutGroup)
        XCTAssertNotEqual(newGroup,originalGroup)
        XCTAssertEqual(next.items[1].directLayoutGroup,newGroup)
        // Moving a selected subset leaves the other objects visually intact.
        // A four-slot recipe and the corresponding authored four-slot
        // frame can no longer describe the two objects left in that group.
        let remainderBefore=Array(source.items.suffix(2))
        let remainderAfter=Array(next.items.suffix(2))
        XCTAssertEqual(remainderAfter.count,remainderBefore.count)
        for (before,after) in zip(remainderBefore,remainderAfter) {
            let previousRecipe=try XCTUnwrap(JournalDirectLayout.choice(before.directLayoutChoice))
            XCTAssertEqual(previousRecipe.recipe?.count,4)
            XCTAssertNotNil(before.directLayoutOuterBounds)
            XCTAssertEqual(after.directLayoutChoice,JournalDirectLayout.Choice(pattern:.balanced,ratio:previousRecipe.ratio).id)
            XCTAssertNil(after.directLayoutOuterBounds)
            var unchanged=after
            unchanged.directLayoutChoice=before.directLayoutChoice
            unchanged.directLayoutOuterBounds=before.directLayoutOuterBounds
            XCTAssertEqual(unchanged,before,"Unselected objects must retain all authored attributes and membership")
        }
        XCTAssertEqual(Set(JournalDirectLayout.members(next,group:newGroup).map(\.id)),selected)
        XCTAssertEqual(Set(JournalDirectLayout.members(next,group:originalGroup).map(\.id)),Set(source.items.suffix(2).map(\.id)))
        XCTAssertEqual(next.items.map(\.id),source.items.map(\.id))
    }
}


extension MomentTemplateTests {
    func testReviewDenseStickerAndPhotoScaleUseSameGeometry() throws {
        var source=page(0)
        var sticker=PersonalLayer(sticker:"dense",at:LayerPoint(x:0.2,y:0.3))
        sticker.stickerAspect=1.5;sticker.templateStickerBaseEdge=48;sticker.scale=0.25
        let group=UUID()
        sticker.directLayoutGroup=group;sticker.directLayoutChoice="balanced:7500";sticker.directLayoutOrder=0
        var photo=page(1).items[0]
        photo.at=LayerPoint(x:0.65,y:0.6);photo.photoFrameWidth=80;photo.photoFrameHeight=100;photo.scale=1
        photo.directLayoutGroup=group;photo.directLayoutChoice=sticker.directLayoutChoice;photo.directLayoutOrder=1
        source.items=[sticker,photo]
        let ids=Set(source.items.map(\.id)),box=JournalDirectLayout.groupBounds(source,ids:ids)
        let anchor=CGPoint(x:box.midX,y:box.midY)
        let direct=try PaperPairGeometry.transformed(source,ids:ids,anchor:anchor,factor:0.5,rotation:0,translation:.zero)
        let slider=try JournalDirectLayout.styled(source,ids:ids,parameter:.size,value:JournalDirectLayout.sizeFraction(source,ids:ids)*0.5)
        for (a,b) in zip(direct.items,slider.items) {
            XCTAssertEqual(a.at.x,b.at.x,accuracy:0.000001)
            XCTAssertEqual(a.at.y,b.at.y,accuracy:0.000001)
            XCTAssertEqual(a.logicalSize().width,b.logicalSize().width,accuracy:0.001)
            XCTAssertEqual(a.logicalSize().height,b.logicalSize().height,accuracy:0.001)
            XCTAssertEqual(a.id,b.id)
        }
        XCTAssertEqual(direct.items[0].logicalSize().width,sticker.logicalSize().width*0.5,accuracy:0.001)
        XCTAssertEqual(direct.items[0].displayScale,0.25)
        XCTAssertEqual(direct.items[0].sticker,sticker.sticker)
        let restored=try JournalDirectLayout.transformGroup(direct,ids:ids,factor:2,anchor:anchor)
        XCTAssertEqual(restored.items[0].logicalSize().width,sticker.logicalSize().width,accuracy:0.001)
        XCTAssertEqual(restored.items[1].at.x,photo.at.x,accuracy:0.00001)
    }

    func testReviewShapeRecoveryAndRotatedSlotSwap() throws {
        var source=page(0)
        source.items=try JournalDirectLayout.initial(page(4).items,on:source)
        let ids=Set(source.items.map(\.id))
        let round=try JournalDirectLayout.styled(source,ids:ids,parameter:.shape,value:2)
        let natural=try JournalDirectLayout.styled(round,ids:ids,parameter:.shape,value:0)
        // Returning to the rectangle in fixed Cover mode must restore its slot,
        // not switch the group to free layout or contain by changing shape.
        XCTAssertTrue(source.items.contains { abs($0.photoContentWidth/$0.photoContentHeight-($0.photoAspect ?? 1))>0.001 })
        XCTAssertEqual(natural.items.map(\.id),source.items.map(\.id))
        XCTAssertEqual(natural.items.map(\.at),source.items.map(\.at))
        for (before,after) in zip(source.items,natural.items) {
            XCTAssertEqual(after.logicalSize().width,before.logicalSize().width,accuracy:0.001)
            XCTAssertEqual(after.logicalSize().height,before.logicalSize().height,accuracy:0.001)
        }
        XCTAssertEqual(natural.items.map(\.crop),source.items.map(\.crop))
        let contained=try JournalDirectLayout.settingContain(source,ids:ids,contain:true,groupDefault:true)
        let containedRound=try JournalDirectLayout.styled(contained,ids:ids,parameter:.shape,value:2)
        let containedRectangle=try JournalDirectLayout.styled(containedRound,ids:ids,parameter:.shape,value:0)
        for (before,after) in zip(contained.items,containedRectangle.items) {
            XCTAssertEqual(after.photoContentWidth/after.photoContentHeight,after.photoAspect ?? 1,accuracy:0.001)
            XCTAssertEqual(after.logicalSize().width,before.logicalSize().width,accuracy:0.001)
            XCTAssertEqual(after.logicalSize().height,before.logicalSize().height,accuracy:0.001)
            XCTAssertEqual(after.crop,before.crop)
            XCTAssertEqual(after.id,before.id)
        }
        // Avoid fixed-paper clipping of rotated frames in this fixture.
        source=try JournalDirectLayout.transformGroup(source,ids:ids,factor:0.6)
        source.items[1].angle=20
        let target=source.items[1],old=source.items[0]
        let swapped=try JournalDirectLayout.swapped(source,first:old.id,second:target.id)
        XCTAssertEqual(swapped.items[0].angle,target.angle)
        XCTAssertEqual(swapped.items[0].at.x,target.at.x,accuracy:0.00001)
        XCTAssertEqual(swapped.items[0].at.y,target.at.y,accuracy:0.00001)
        XCTAssertEqual(swapped.items[0].logicalSize().width,target.logicalSize().width,accuracy:0.001)
        XCTAssertEqual(swapped.items[0].logicalSize().height,target.logicalSize().height,accuracy:0.001)
        XCTAssertEqual(swapped.items[0].sticker,old.sticker)
    }

    func testReviewLockedGroupStructuralChangesAndMetadataRepair() throws {
        var source=page(0)
        source.items=try JournalDirectLayout.initial(page(4).items,on:source)
        source.items[0].locked=true
        let ids=Set(source.items.dropFirst().map(\.id))
        XCTAssertThrowsError(try JournalDirectLayout.styled(source,ids:ids,parameter:.gap,value:10))
        let moved=try JournalDirectLayout.transformGroup(source,ids:ids,factor:0.5)
        XCTAssertEqual(moved.items[0],source.items[0])
        source.items[1].directLayoutGap=23
        source.items[2].directLayoutMargin=25
        let geometry=source.items.map(\.at)
        source.normalizeDirectLayoutGroups()
        XCTAssertEqual(Set(source.items.compactMap(\.directLayoutGap)).count,1)
        XCTAssertEqual(Set(source.items.compactMap(\.directLayoutMargin)).count,1)
        XCTAssertEqual(source.items.map(\.at),geometry)
        let repaired=source
        source.normalizeDirectLayoutGroups()
        XCTAssertEqual(source,repaired)
    }
}

extension MomentTemplateTests {
    func testDirectLayoutRejectsNonFiniteAndExtremeGeometry() throws {
        let paper=JournalPaperRatio.portrait.extent
        for ratio in [Double.nan,Double.infinity,-1,0,Double.greatestFiniteMagnitude] {
            XCTAssertTrue(JournalDirectLayout.candidates(count:5,ratio:ratio,in:paper).isEmpty)
            XCTAssertEqual(JournalDirectLayout.Choice(pattern:.balanced,ratio:ratio).id,"balanced:invalid")
        }
        XCTAssertTrue(JournalDirectLayout.frames(count:5,pattern:.balanced,in:CGRect(x:0,y:0,width:CGFloat.infinity,height:100),gap:1).isEmpty)
        XCTAssertTrue(JournalDirectLayout.frames(count:5,pattern:.balanced,in:paper,gap:CGFloat.nan).isEmpty)
        var source=page(0)
        source.items=try JournalDirectLayout.initial(page(4).items,on:source)
        let ids=Set(source.items.map(\.id))
        XCTAssertThrowsError(try JournalDirectLayout.styled(source,ids:ids,parameter:.shape,value:Double.greatestFiniteMagnitude))
        XCTAssertThrowsError(try JournalDirectLayout.styled(source,ids:ids,parameter:.shape,value:Double.nan))
    }
}

extension MomentTemplateTests {
    func testR3SingletonAndSlotCropPreserveFrameAndIdentity() throws {
        var source=page(0)
        source.items=try JournalDirectLayout.initial(page(1).items,on:source)
        let original=try XCTUnwrap(source.items.first)
        XCTAssertEqual(JournalDirectLayout.choice(original.directLayoutChoice)?.recipeID,"L01-01")
        source.normalizeDirectLayoutGroups()
        XCTAssertNotNil(source.items[0].directLayoutGroup)
        let cropped=try JournalDirectLayout.slotCrop(source,id:original.id,anchor:CGPoint(x:0.5,y:0.5),zoom:1.4,translation:.zero)
        XCTAssertEqual(cropped.items[0].id,original.id)
        XCTAssertEqual(cropped.items[0].at,original.at)
        XCTAssertEqual(cropped.items[0].logicalSize(),original.logicalSize())
        XCTAssertNotEqual(cropped.items[0].crop,original.crop)
    }

    func testR3SwapContainedStickerKeepsPhotoSlotBudget() throws {
        var source=page(0)
        var sticker=PersonalLayer(sticker:"transparent",at:.center)
        sticker.stickerAspect=3
        let photo=page(1).items[0]
        let recipe=try XCTUnwrap(DirectLayoutCatalog.byID["L02-01"])
        let choice=JournalDirectLayout.Choice(pattern:.balanced,ratio:recipe.ratio,recipeID:recipe.id)
        let bounds=JournalDirectLayout.fit(choice.ratio,in:JournalPaperRatio.portrait.extent.insetBy(dx:13.6,dy:13.6))
        source.items=try JournalDirectLayout.arranged([sticker,photo],choice:choice,in:bounds,group:UUID(),initial:true)
        let prior=source.items[0],size=prior.logicalSize()
        let fit=try XCTUnwrap(prior.directLayoutSlotFit)
        let swapped=try JournalDirectLayout.swapped(source,first:sticker.id,second:photo.id)
        XCTAssertEqual(swapped.items[1].logicalSize().width,size.width*fit.width,accuracy:0.03)
        XCTAssertEqual(swapped.items[1].logicalSize().height,size.height*fit.height,accuracy:0.03)
        XCTAssertEqual(swapped.items.map(\.id),source.items.map(\.id))
    }
}


// MF-20261213-LAYOUT U01–U05: keep authored geometry, media identity and
// persistence distinct from the temporary UI preview.
extension MomentTemplateTests {
    func testDirectWhitespaceOuterFrameSurvivesParameterRoundTripAndSwap() throws {
        var source=page(0)
        source.items=try JournalDirectLayout.initial(page(4).items,on:source)
        let ids=Set(source.items.map(\.id))
        let recipe=try XCTUnwrap(DirectLayoutCatalog.byID["L04-02"])
        let choice=JournalDirectLayout.Choice(pattern:.balanced,ratio:recipe.ratio,recipeID:recipe.id)
        let applied=try JournalDirectLayout.reflow(source,ids:ids,choice:choice)
        let initial=try XCTUnwrap(applied.items.first?.directLayoutOuterBounds)
        XCTAssertTrue(applied.items.allSatisfy{$0.directLayoutOuterBounds==initial})
        let initialGap=try XCTUnwrap(applied.items.first?.directLayoutGap)
        let initialMargin=try XCTUnwrap(applied.items.first?.directLayoutMargin)
        let gap=try JournalDirectLayout.styled(applied,ids:ids,parameter:.gap,value:2)
        let margin=try JournalDirectLayout.styled(gap,ids:ids,parameter:.margin,value:18)
        let restoredMargin=try JournalDirectLayout.styled(margin,ids:ids,parameter:.margin,value:initialMargin)
        let restored=try JournalDirectLayout.styled(restoredMargin,ids:ids,parameter:.gap,value:initialGap)
        let final=try XCTUnwrap(restored.items.first?.directLayoutOuterBounds)
        XCTAssertEqual(initial.width,final.width,accuracy:0.01)
        XCTAssertEqual(initial.height,final.height,accuracy:0.01)
        XCTAssertEqual(initial.midX,final.midX,accuracy:0.01)
        XCTAssertEqual(initial.midY,final.midY,accuracy:0.01)
        for (a,b) in zip(applied.items,restored.items) {
            XCTAssertEqual(a.at.x,b.at.x,accuracy:0.001)
            XCTAssertEqual(a.at.y,b.at.y,accuracy:0.001)
            XCTAssertEqual(a.id,b.id)
        }
        let swapped=try JournalDirectLayout.swapped(restored,first:restored.items[0].id,second:restored.items[1].id)
        XCTAssertTrue(swapped.items.allSatisfy{$0.directLayoutOuterBounds==final})
        XCTAssertEqual(try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(swapped)),swapped)
    }

    func testDirectExpansionPreservesGroupAndUnrelatedMedia() throws {
        var source=page(0)
        source.items=try JournalDirectLayout.initial(page(2).items,on:source)
        let group=try XCTUnwrap(source.items[0].directLayoutGroup)
        let previous=source.items
        var locked=page(1).items[0]
        locked.photoFrameWidth=20;locked.photoFrameHeight=20
        locked.at=LayerPoint(x:0.5,y:0.5);locked.locked=true
        source.items.append(locked)
        var new=page(1).items[0]
        new.photoMovie=String(repeating:"a",count:64)
        let expanded=try JournalDirectLayout.expanded(source,group:group,incoming:[new])
        XCTAssertEqual(expanded.items.count,4)
        XCTAssertEqual(expanded.items[2],locked)
        XCTAssertEqual(expanded.items.last?.photoMovie,new.photoMovie)
        XCTAssertEqual(expanded.items.filter{$0.directLayoutGroup==group}.count,3)
        XCTAssertEqual(Array(expanded.items.prefix(2)).map(\.id),previous.map(\.id))
        XCTAssertEqual(expanded.items.last?.id,new.id)
        XCTAssertTrue(expanded.fitsPaper)
        XCTAssertThrowsError(try JournalDirectLayout.expanded(source,group:group,incoming:page(11).items))
    }

    func testDirectRecommendationWithoutExactPaperRatioIsRanked() throws {
        let items=page(8).items
        let paper=CGRect(x:0,y:0,width:340,height:500)
        let ranked=JournalDirectLayout.preferred(items,in:paper,ratio:Double(paper.width/paper.height))
        let recommended=try XCTUnwrap(JournalDirectLayout.recommended(items,in:paper))
        XCTAssertEqual(recommended,try XCTUnwrap(ranked.first))
        XCTAssertFalse(ranked.isEmpty)
        XCTAssertFalse(ranked.contains{$0.recipe?.isWhitespace==true})
    }
}


extension MomentTemplateTests {
    func testDirectOuterBoundsTracksWholeGroupScale() throws {
        var source=page(0)
        source.items=try JournalDirectLayout.initial(page(4).items,on:source)
        let ids=Set(source.items.map(\.id))
        let original=try XCTUnwrap(source.items.first?.directLayoutOuterBounds)
        let scaled=try JournalDirectLayout.transformGroup(source,ids:ids,factor:0.75)
        let bounds=try XCTUnwrap(scaled.items.first?.directLayoutOuterBounds)
        XCTAssertEqual(bounds.width,original.width*0.75,accuracy:0.01)
        XCTAssertEqual(bounds.height,original.height*0.75,accuracy:0.01)
        XCTAssertTrue(scaled.items.allSatisfy{$0.directLayoutOuterBounds==bounds})
        XCTAssertEqual(scaled.items.map(\.id),source.items.map(\.id))
    }
}


extension MomentTemplateTests {
    func testLittlePawsCatalogAndPortableAppearance() throws {
        XCTAssertTrue(PetLifeTemplate.assetsReady)
        let recipes=MomentTemplate.petCatalog()
        XCTAssertEqual(recipes.count,10)
        XCTAssertEqual(Set(recipes.map(\.catalogID)).count,10)
        XCTAssertEqual(recipes.map(\.capacity),[1,1,1,1,1,1,12,1,1,12])
        XCTAssertEqual(recipes.filter{$0.catalogID=="pet-busy-day"}.count,1)
        XCTAssertEqual(MomentTemplate.catalog().filter{$0.petLife != nil}.count,10)
        XCTAssertEqual(MomentTemplate.catalog().filter{$0.cafeLife != nil}.count,11)
        for recipe in recipes {
            XCTAssertTrue(recipe.valid)
            XCTAssertEqual(recipe,try JSONDecoder().decode(MomentTemplate.self,from:JSONEncoder().encode(recipe)))
            let empty=try recipe.apply(to:page(0))
            XCTAssertFalse(empty.items.contains(where:\.studioMedia))
            XCTAssertEqual(empty.paperMaterial,recipe.paperMaterial)
            let roles=recipe.generatedForeground(in:JournalPaperRatio.portrait.extent).map(\.id)
            XCTAssertEqual(Set(roles).count,roles.count)
            XCTAssertEqual(roles,recipe.generatedForeground(in:JournalPaperRatio.portrait.extent).map(\.id))
        }
        let issue=MomentTemplate(pet:.issue)
        XCTAssertEqual(issue.slot(0).frame,CGRect(x:0,y:0,width:1,height:1))
        XCTAssertNil(issue.paperMaterial)
    }

    @MainActor
    func testLittlePawsRawStickerFillAndReplacementKeepsCurrentStyle() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Pet appearance",finish:.fine)
        let recipe=MomentTemplate(pet:.peek)
        let source=store.displayPage(day)
        let preview=try store.studioProposal(recipe,source:source)
        func png(_ color:UIColor,_ size:CGSize)throws->Data {
            try XCTUnwrap(UIGraphicsImageRenderer(size:size).image { context in
                color.setFill()
                context.cgContext.fillEllipse(in:CGRect(origin:.zero,size:size).insetBy(dx:5,dy:5))
            }.pngData())
        }
        let original=try png(.white,CGSize(width:100,height:100))
        let first=try png(.red,CGSize(width:80,height:60))
        let other=try png(.blue,CGSize(width:60,height:100))
        let staged=try store.stageReviewedLayoutMedia([.sticker(.still(original:original,cutout:first))],day:day)
        let assigned=try store.assigningStudioPreviewFill(staged,preview:preview,slot:0)
        try store.applyStudio(recipe,day:day,expected:source,staged:assigned)
        let saved=store.displayPage(day)
        let target=try XCTUnwrap(saved.items.first{$0.isSticker && $0.studioSlotIndex==0})
        XCTAssertEqual(target.displayEdge,recipe.slot(0).outline)
        XCTAssertEqual(target.edgeWidth,recipe.slot(0).outlineWidth)
        XCTAssertEqual(target.customEdge,recipe.slot(0).outlineColor)
        XCTAssertEqual(target.stickerFilter,recipe.slot(0).stickerFilter)
        try store.replaceWithReviewedSticker(.sticker(.still(original:original,cutout:other)),target:target,day:day,expected:saved)
        let replaced=try XCTUnwrap(store.displayPage(day).items.first{$0.id==target.id})
        XCTAssertEqual(replaced.studioSlotIndex,0)
        XCTAssertEqual(replaced.at,target.at)
        XCTAssertEqual(replaced.angle,target.angle)
        XCTAssertEqual(replaced.edgeWidth,target.edgeWidth)
        XCTAssertEqual(replaced.customEdge,target.customEdge)
        XCTAssertEqual(replaced.stickerFilter,target.stickerFilter)
        XCTAssertEqual(replaced.sticker,PersonalStore.digest(other))
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),store.displayPage(day))
    }
}

extension MomentTemplateTests {
    func testBusyDayIndependentClockAndUnifiedTitle() throws {
        let recipe=MomentTemplate(pet:.busyDay)
        XCTAssertTrue(recipe.valid)
        XCTAssertEqual(recipe.capacity,12)
        let definition=PetLifeTemplate.busyDay
        let titles=definition.labels.filter{["a very","busy","day"].contains($0.value)}
        XCTAssertEqual(titles.count,3)
        XCTAssertEqual(Set(titles.map(\.font)),Set([PetLifeTemplate.busyTitleFont]))
        XCTAssertTrue(JournalFontCatalog.isInstalled(PetLifeTemplate.busyTitleFont))
        XCTAssertEqual(Set(definition.labels.compactMap{Int($0.value)}),Set(1...12))
        let foreground=recipe.generatedForeground(in:JournalPaperRatio.portrait.extent)
        XCTAssertEqual(foreground.filter(\.isDecoration).count,4)
        XCTAssertEqual(foreground.filter(\.isText).count,15)
        XCTAssertEqual(Set(foreground.map(\.id)).count,19)
        for i in 0..<12 {
            XCTAssertEqual(recipe.slot(i).outline,.white)
            XCTAssertEqual(recipe.slot(i).outlineWidth,2)
        }
        let empty=try recipe.apply(to:page(0))
        XCTAssertFalse(empty.items.contains(where:\.studioMedia))
        XCTAssertEqual(empty.paperMaterial,recipe.paperMaterial)
        let applied=try recipe.apply(to:page(12))
        XCTAssertEqual(Set(applied.items.filter(\.studioMedia).compactMap(\.studioSlotIndex)),Set(0..<12))
        XCTAssertEqual(recipe,try JSONDecoder().decode(MomentTemplate.self,from:JSONEncoder().encode(recipe)))
    }
}
