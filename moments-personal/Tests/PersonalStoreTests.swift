import XCTest
import Combine
import UIKit
@testable import MomentsPersonal

@MainActor
final class PersonalStoreTests: XCTestCase {
    func testR7BuiltInThemesOnlyChangeSpace() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        try store.theme(.rose)
        let key=try store.createBook(name:"Existing",finish:.rough)
        var cover=NotebookCoverAppearance();cover.source = .solid;cover.color=SpacePalette.rgb("#738C81")
        try store.setNotebookCoverAppearance(cover,for:store.bookRef(key))
        try store.setSpatialMotion(false)
        try store.setDefaultPaper(finish:.frosted,color:SpacePalette.rgb("#E7E4DD"))
        let before=store.notebook
        XCTAssertEqual(BuiltInSpaceThemes.all.count,6)
        for theme in BuiltInSpaceThemes.all {
            try store.applySpaceTheme(theme.id)
            XCTAssertEqual(store.notebook.currentSpaceTheme,theme.snapshot)
            XCTAssertEqual(store.notebook.theme,before.theme)
            XCTAssertEqual(store.notebook.pages,before.pages)
            XCTAssertEqual(store.notebook.books,before.books)
            XCTAssertEqual(store.notebook.notebookCoverAppearances,before.notebookCoverAppearances)
            XCTAssertEqual(store.notebook.defaultFinish,before.defaultFinish)
            XCTAssertEqual(store.notebook.defaultPaperColor,before.defaultPaperColor)
            XCTAssertEqual(store.notebook.homeAppearance?.motion,false)
            XCTAssertFalse(store.notebook.spaceThemeDirty)
            let encoded=try JSONEncoder().encode(theme.snapshot)
            let json=try XCTUnwrap(JSONSerialization.jsonObject(with:encoded) as? [String:Any])
            XCTAssertEqual(Set(json.keys),Set(["palette","home","library"]))
            let home=try XCTUnwrap(json["home"] as? [String:Any])
            XCTAssertNil(home["motion"])
        }
    }

    func testR7PersonalThemeLifecycleRetainsPhotosAcrossCleanupAndRestore() throws {
        let root=directory(),restoredRoot=directory()
        defer {for url in [root,restoredRoot] {try? FileManager.default.removeItem(at:url)}}
        let store=PersonalStore(root:root)
        try store.applySpaceTheme("builtin.forest")
        let bytes=try png(.blue)
        let imported=try store.importHomeAppearancePhoto(bytes,draft:store.notebook.homeAppearance ?? HomeAppearance())
        let asset=try XCTUnwrap(imported.photo)
        let saved=store.notebook.currentSpaceTheme
        let id=try store.saveSpaceTheme("My forest")
        var changed=saved;changed.home.panel=0.7;changed.palette.accent=SpacePalette.rgb("#123456")
        try store.editSpaceTheme(changed)
        XCTAssertTrue(store.notebook.spaceThemeDirty)
        XCTAssertEqual(store.notebook.selectedSpaceTheme?.snapshot,saved)
        try store.updateSelectedSpaceTheme()
        XCTAssertFalse(store.notebook.spaceThemeDirty)
        try store.renameSpaceTheme(id,name:"Evening")
        let duplicate=try store.saveSpaceTheme("Copy",snapshot:saved,select:false)
        XCTAssertEqual(store.notebook.activeSpaceThemeID,id)
        try store.applySpaceTheme("builtin.ivory")
        _=try store.cleanUnusedMedia()
        XCTAssertEqual(store.bytes(asset.still),bytes)
        try store.applySpaceTheme(duplicate)
        XCTAssertEqual(store.notebook.currentSpaceTheme,saved)
        try store.deleteSpaceTheme(duplicate)
        XCTAssertEqual(store.notebook.currentSpaceTheme,saved)
        XCTAssertNil(store.notebook.activeSpaceThemeID)
        let cold=PersonalStore(root:root)
        XCTAssertNil(cold.openingError)
        XCTAssertEqual(cold.notebook.currentSpaceTheme,saved)
        let restored=PersonalStore(root:restoredRoot)
        try restored.restore(store.backup())
        try restored.applySpaceTheme(id)
        XCTAssertEqual(restored.notebook.currentSpaceTheme,changed)
        XCTAssertEqual(restored.bytes(asset.still),bytes)
        XCTAssertEqual(restored.notebook.selectedSpaceTheme?.name,"Evening")
    }

    func testUnifiedExperienceWarmPaperDefaultIsNonDestructive() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        XCTAssertFalse(store.hasVisibleContent(PersonalDay.today))
        let draft=try store.beginCreationDraft(in:.diary,day:PersonalDay.today)
        let page=store.displayPage(draft)
        XCTAssertEqual(page.paperColor,CreationPaperAppearance.warmIvory)
        XCTAssertEqual(page.paperMaterial,CreationPaperAppearance.material(for:.fine))
        XCTAssertFalse(page.hasContent)
        store.cancelCreationDraft(draft)
        XCTAssertFalse(store.hasVisibleContent(PersonalDay.today))
        try store.setDefaultPaper(finish:.fine,color:nil)
        let explicit=try store.beginCreationDraft(in:.diary,day:PersonalDay.today)
        XCTAssertEqual(store.displayPage(explicit).paperColor,CreationPaperAppearance.warmIvory)
        store.cancelCreationDraft(explicit)
        XCTAssertEqual(CreationPaperAppearance.palette.count,6)
    }

    func testR7DefaultPaperDoesNotRewritePagesOrCreateCalendarRecords() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let oldKey=try store.createBook(name:"Old",finish:.fine)
        let oldPage=store.displayPage(oldKey)
        let color=SpacePalette.rgb("#D9E1CF")
        try store.setDefaultPaper(finish:.rough,color:color)
        XCTAssertEqual(store.displayPage(oldKey),oldPage)
        XCTAssertFalse(store.hasVisibleContent(PersonalDay.today))
        let draft=try store.beginCreationDraft(in:.diary,day:PersonalDay.today)
        XCTAssertEqual(store.displayPage(draft).paperColor,color)
        XCTAssertEqual(store.displayPage(draft).finish,.rough)
        store.cancelCreationDraft(draft)
        let key=try store.appendBookPage(.diary)
        let page=store.displayPage(key)
        XCTAssertEqual(page.paperColor,color)
        XCTAssertEqual(page.paperMaterial,CreationPaperAppearance.material(for:.rough))
        XCTAssertFalse(page.hasContent)
        try store.setDefaultPaper(finish:.fine,color:nil)
        XCTAssertEqual(store.displayPage(key),page)
    }

    func testR7InvalidThemeDoesNotChangeCurrentSpace() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        try store.applySpaceTheme("builtin.blue")
        let before=store.notebook
        var invalid=before.currentSpaceTheme;invalid.home.panel=1.5
        XCTAssertThrowsError(try store.editSpaceTheme(invalid))
        XCTAssertEqual(store.notebook,before)
        XCTAssertThrowsError(try store.applySpaceTheme("unknown"))
        XCTAssertEqual(store.notebook,before)
    }

    func testSpatialAppearanceBackgroundsRemainIndependentAndReusableAfterRestore() throws {
        let root=directory(),restoredRoot=directory()
        defer { for url in [root,restoredRoot] {try? FileManager.default.removeItem(at:url)} }
        let store=PersonalStore(root:root)
        let red=try png(.red),blue=try png(.blue)
        var home=try store.importHomeAppearancePhoto(red,draft:HomeAppearance())
        home.calendarPanelOpacity=0.37;home.calendarDayOpacity=0.21;home.calendarDayShape = .circle
        try store.setHomeAppearance(home)
        let library=try store.importHomeAppearancePhoto(blue,draft:HomeAppearance(),library:true)
        XCTAssertEqual(store.notebook.homeAppearance,home)
        XCTAssertEqual(store.notebook.libraryAppearance,library)
        let redAsset=try XCTUnwrap(home.photo),blueAsset=try XCTUnwrap(library.photo)
        _=try store.importHomeAppearancePhoto(red,draft:home,library:true)
        XCTAssertEqual(Set(store.reusableAppearancePhotos),Set([redAsset,blueAsset]))
        var plain=home;plain.source = .solid;plain.photo=nil
        try store.setHomeAppearance(plain)
        _=try store.cleanUnusedMedia()
        XCTAssertEqual(store.bytes(blueAsset.still),blue)
        XCTAssertEqual(store.bytes(redAsset.still),red)
        let cold=PersonalStore(root:root)
        XCTAssertNil(cold.openingError)
        XCTAssertEqual(cold.notebook.homeAppearance,plain)
        XCTAssertEqual(cold.notebook.libraryAppearance?.photo,redAsset)
        XCTAssertEqual(Set(cold.reusableAppearancePhotos),Set([redAsset,blueAsset]))
        let restored=PersonalStore(root:restoredRoot)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.notebook.homeAppearance,plain)
        XCTAssertEqual(restored.notebook.libraryAppearance,cold.notebook.libraryAppearance)
        XCTAssertEqual(restored.bytes(blueAsset.still),blue)
        XCTAssertEqual(Set(restored.reusableAppearancePhotos),Set([redAsset,blueAsset]))
    }

    func testSpatialAppearanceDecodesLegacyFieldsAndValidatesNewParameters() throws {
        var legacy=HomeAppearance();legacy.calendar = .soft
        let encoded=try JSONEncoder().encode(legacy)
        let decoded=try JSONDecoder().decode(HomeAppearance.self,from:encoded)
        XCTAssertEqual(decoded.panelOpacity,0)
        XCTAssertEqual(decoded.dayOpacity,0.21)
        XCTAssertEqual(decoded.dayShape,.rounded)
        XCTAssertTrue(decoded.valid)
        var next=decoded;next.calendarDayOpacity=1.2
        XCTAssertFalse(next.valid)
        next.calendarDayOpacity=0.3;next.calendarPanelOpacity = .nan
        XCTAssertFalse(next.valid)
    }

    func testPhotoDecorationMasksRoundTripCancelCopyReplaceAndArchive() throws {
        let root=directory(),restoredRoot=directory(),archiveRoot=directory()
        let file=directory().appendingPathExtension("momentsarchive")
        defer {for url in [root,restoredRoot,archiveRoot,file] {try? FileManager.default.removeItem(at:url)}}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let original=try png(.red),replacement=try png(.blue)
        let photo=try XCTUnwrap(store.keepPhotos([original],day:day).first)
        let decor=try store.addDecoration(.preset(.rectangle,date:""),day:day)
        let erase=JournalTextMaskStroke(points:[.init(x:0,y:0),.init(x:12,y:5)],radius:9,hardness:1,restore:false)
        store.beginHistory()
        let checkpoint=store.textSessionCheckpoint(photo.id,day:day)
        var masked=photo;masked.elementMask=[erase]
        try store.update(masked,day:day,expected:photo)
        XCTAssertEqual(store.displayPage(day).items.first{$0.id==photo.id}?.elementMask,[erase])
        try store.undoEdit()
        XCTAssertNil(store.displayPage(day).items.first{$0.id==photo.id}?.elementMask)
        try store.redoEdit()
        var decorated=decor;decorated.elementMask=[erase]
        try store.update(decorated,day:day,expected:decor)
        let current=try XCTUnwrap(store.displayPage(day).items.first{$0.id==photo.id})
        try store.discardTextSession(checkpoint,expected:current,allowArtwork:true)
        XCTAssertNil(store.displayPage(day).items.first{$0.id==photo.id}?.elementMask)
        XCTAssertEqual(store.displayPage(day).items.first{$0.id==decor.id}?.elementMask,[erase])
        let restoredPhoto=try XCTUnwrap(store.displayPage(day).items.first{$0.id==photo.id})
        masked=restoredPhoto;masked.elementMask=[erase];masked.angle=12;masked.scale=0.8
        try store.update(masked,day:day,expected:restoredPhoto)
        let copy=try store.duplicateLayer(decorated,day:day)
        XCTAssertEqual(copy.elementMask,[erase]);XCTAssertNotEqual(copy.id,decor.id)
        var cleared=copy;cleared.elementMask=nil
        try store.update(cleared,day:day,expected:copy)
        XCTAssertEqual(store.displayPage(day).items.first{$0.id==decor.id}?.elementMask,[erase])
        try store.remove(copy.id,day:day)
        let saved=store.displayPage(day)
        XCTAssertEqual(store.bytes(photo.sticker),original)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),saved)
        store.endHistory()
        let backup=try store.backup()
        let restored=PersonalStore(root:restoredRoot);try restored.restore(backup)
        XCTAssertEqual(restored.displayPage(day),saved)
        let (snapshot,media)=try store.archiveSnapshot()
        try PersonalArchive.export(snapshot,mediaDirectory:media,to:file)
        let archiveStore=PersonalStore(root:archiveRoot)
        guard case .archive(let payload)=try PersonalArchive.read(file,stagingIn:archiveRoot.appendingPathComponent("Media")) else{return XCTFail("Expected masked archive")}
        try archiveStore.commitArchive(payload)
        XCTAssertEqual(archiveStore.displayPage(day),saved)
        let work=try store.workSelection(pageKeys:[day])
        XCTAssertEqual(work.manifest.version,5);XCTAssertEqual(work.manifest.minimumReader,5)
        XCTAssertEqual(work.manifest.pages.first?.page.items.filter{$0.elementMask != nil}.count,2)
        let fixed=try XCTUnwrap(decorated.studioFixed(at:.center))
        XCTAssertEqual(fixed.elementMask,[erase])
        var empty=photo;empty.sticker="";empty.emptyPhotoFrame=true;empty.elementMask=[erase]
        XCTAssertFalse(empty.editorPropertiesValid)
        store.beginHistory()
        try store.replacePhoto(replacement,objectID:photo.id,day:day)
        XCTAssertNil(store.displayPage(day).items.first{$0.id==photo.id}?.elementMask)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),saved)
        XCTAssertEqual(store.bytes(photo.sticker),original)
    }


    func testMaterialsPersistWithoutChangingMediaOrGeometry() throws {
        let root=directory(),restoredRoot=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root);try? FileManager.default.removeItem(at:restoredRoot)}
        let store=PersonalStore(root:root)
        let data=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:80,height:60)).image{ctx in
            UIColor.red.setFill();ctx.fill(CGRect(x:0,y:0,width:80,height:60))
        }.pngData())
        let prepared=JournalLayoutPreparedMedia.sticker(.still(original:data,cutout:data))
        let ids=try store.collectCreationStickers([prepared],scope:nil,day:day)
        let key=try XCTUnwrap(ids.first)
        let result=try store.createImportedPage([],in:.diary,automatic:false,stickerIDs:[key,key])
        let pageKey=result.key,baseline=store.displayPage(pageKey)
        let target=try XCTUnwrap(baseline.items.first)
        var edited=target;edited.material=JournalMaterial(preset:.linen,strength:0.6)
        store.beginHistory()
        try store.update(edited,day:pageKey,expected:target)
        let after=store.displayPage(pageKey)
        XCTAssertEqual(after.items.first?.material,edited.material)
        XCTAssertNil(after.items.last?.material)
        XCTAssertEqual(after.items.first?.logicalSize(),target.logicalSize())
        XCTAssertEqual(after.items.first?.at,target.at)
        XCTAssertEqual(store.bytes(key),data)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(pageKey),baseline)
        try store.redoEdit()
        var paper=PageStyleDraft(source:store.displayPage(pageKey),selected:[])
        paper.material(JournalMaterial(preset:.watercolor,strength:0.4))
        try store.applyPageStyle(paper,day:pageKey)
        let saved=store.displayPage(pageKey)
        XCTAssertEqual(saved.paperMaterial?.preset,.watercolor)
        XCTAssertEqual(saved.items,after.items)
        XCTAssertEqual(PersonalStore(root:root).displayPage(pageKey),saved)
        let restored=PersonalStore(root:restoredRoot)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.displayPage(pageKey),saved)
        var lockedDraft=PageStyleDraft(source:saved,selected:[target.id])
        lockedDraft.material(.init(preset:.gloss))
        XCTAssertEqual(lockedDraft.page,saved)
        let blank=PersonalPage()
        XCTAssertNil(try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(blank)).paperMaterial)
    }

    func testStickerEraserIsInstanceLocalAndSurvivesTransformAndUndo() throws {
        let root=directory(), day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let image=UIGraphicsImageRenderer(size:CGSize(width:60,height:40)).image{ ctx in
            UIColor.red.setFill();ctx.fill(CGRect(x:0,y:0,width:60,height:40))
        }
        let data=try XCTUnwrap(image.pngData())
        let prepared=JournalLayoutPreparedMedia.sticker(.still(original:data,cutout:data))
        let ids=try store.collectCreationStickers([prepared],scope:nil,day:day)
        let key=try XCTUnwrap(ids.first)
        let result=try store.createImportedPage([],in:.diary,automatic:false,stickerIDs:[key,key])
        let pageKey=result.key
        let baseline=store.displayPage(pageKey)
        let target=try XCTUnwrap(baseline.items.first)
        let stroke=JournalTextMaskStroke(points:[.init(x:12,y:0)],radius:10,hardness:1,restore:false)
        var edited=target;edited.stickerMask=[stroke]
        store.beginHistory()
        try store.update(edited,day:pageKey,expected:target)
        let masked=store.displayPage(pageKey)
        XCTAssertEqual(masked.items.first?.stickerMask,[stroke])
        XCTAssertNil(masked.items.last?.stickerMask)
        XCTAssertEqual(store.bytes(key),data)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(pageKey),baseline)
        try store.redoEdit()
        let current=try XCTUnwrap(store.displayPage(pageKey).items.first)
        var transformed=current;transformed.scale=1.5;transformed.angle=90;transformed.flippedX=true
        let point=transformed.eraserLocalPoint(CGPoint(x:0,y:18),center:.zero,unit:1)
        // A new free sticker occupies 40% of the 340-point paper, not the
        // historical 32%. Mask coordinates remain in the 108.8-point basis.
        XCTAssertEqual(target.logicalSize().width,136,accuracy:0.001)
        XCTAssertEqual(point.x,-9.6,accuracy:0.001)
        XCTAssertEqual(point.y,0,accuracy:0.001)
        let roundTrip=JournalEraserFeedback.point(point,target:transformed,center:.zero,unit:1)
        XCTAssertEqual(roundTrip.x,0,accuracy:0.001)
        XCTAssertEqual(roundTrip.y,18,accuracy:0.001)
        try store.update(transformed,day:pageKey,expected:current)
        XCTAssertEqual(PersonalStore(root:root).displayPage(pageKey).items.first?.stickerMask,[stroke])
        var restored=try XCTUnwrap(store.displayPage(pageKey).items.first)
        let previous=restored;restored.eraserHistory=nil
        try store.update(restored,day:pageKey,expected:previous)
        XCTAssertNil(store.displayPage(pageKey).items.first?.stickerMask)
    }

    func testErasedTextSurvivesStyleTransformUndoColdOpenAndBackup() throws {
        let root = directory(), restoredRoot = directory(), day = PersonalDay.today
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: restoredRoot)
        }
        let store = PersonalStore(root: root)
        var draft = PersonalLayer(sticker: "", at: .center, kind: .text)
        draft.explicitTextLines = true
        let title = try XCTUnwrap(store.commitTextInput(draft, text: "Title", creating: true, day: day))
        store.beginHistory()
        let erase = JournalTextMaskStroke(points: [.init(x: 0, y: 0)], radius: 400, hardness: 1, restore: false)
        var masked = title
        masked.textMask = [erase]
        try store.update(masked, day: day, expected: title)
        let erasedPage = store.displayPage(day)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day).items.first { $0.id == title.id }?.textMask, nil)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day), erasedPage)

        let previous = try XCTUnwrap(erasedPage.items.first { $0.id == title.id })
        var styled = JournalTextPreset.paperLabel.apply(to: previous)
        styled.at = .init(x: 0.55, y: 0.6)
        styled.angle = 25
        styled.scale = 1.3
        styled.alignment = .trailing
        try store.update(styled, day: day, expected: previous)
        let savedStyle = try XCTUnwrap(store.displayPage(day).items.first { $0.id == title.id })
        let updated = try XCTUnwrap(store.commitTextInput(savedStyle, text: "A new title\n第二行", creating: false, day: day))
        XCTAssertEqual(updated.textMask, [erase])
        let saved = store.displayPage(day)
        let cold = PersonalStore(root: root)
        XCTAssertEqual(cold.displayPage(day), saved)
        let restored = PersonalStore(root: restoredRoot)
        try restored.restore(cold.backup())
        XCTAssertEqual(restored.displayPage(day), saved)

        var reinstated = updated
        var restore = erase
        restore.restore = true
        reinstated.textMask = [erase, restore]
        try restored.update(reinstated, day: day, expected: updated)
        let recovered = restored.displayPage(day)
        XCTAssertEqual(recovered.items.first { $0.id == title.id }?.textMask, [erase, restore])
        let erased = try JournalExport.render(day: day, page: saved, theme: .coffee, images: [:])
        let visible = try JournalExport.render(day: day, page: recovered, theme: .coffee, images: [:])
        XCTAssertNotEqual(try XCTUnwrap(erased.pngData()), try XCTUnwrap(visible.pngData()))
    }

    func testLocalDamagedMaskRecoversTextAndPreservesOriginalManifest() throws {
        let root = directory()
        let day = PersonalDay.today
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root)
        var draft = PersonalLayer(sticker: "", at: .center, kind: .text)
        draft.explicitTextLines = true
        let title = try XCTUnwrap(store.commitTextInput(draft, text: "Restore this title", creating: true, day: day))
        let manifest = root.appendingPathComponent("Notebook.json")
        let data = try Data(contentsOf: manifest)
        var notebook = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var pages = try XCTUnwrap(notebook["pages"] as? [String: [String: Any]])
        var page = try XCTUnwrap(pages[day])
        var objects = try XCTUnwrap(page["items"] as? [[String: Any]])
        let index = try XCTUnwrap(objects.firstIndex { $0["kind"] as? String == "text" })
        objects[index]["textMask"] = [["radius": "damaged"]]
        page["items"] = objects
        pages[day] = page
        notebook["pages"] = pages
        let damaged = try JSONSerialization.data(withJSONObject: notebook)
        try damaged.write(to: manifest, options: .atomic)

        let reopened = PersonalStore(root: root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.displayPage(day).items.first { $0.id == title.id }, title)
        XCTAssertTrue(reopened.consumeTextMaskRecoveryNotice())
        XCTAssertFalse(reopened.consumeTextMaskRecoveryNotice())
        XCTAssertEqual(try Data(contentsOf: manifest), damaged)
        let preserved = root.appendingPathComponent("Notebook-mask-recovery-" + PersonalStore.digest(damaged) + ".json")
        XCTAssertEqual(try Data(contentsOf: preserved), damaged)
    }

    func testFourPhotoLayoutThenTextInputPreservesMediaAndPage() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let images=try [UIColor.red,.blue,.green,.yellow].map{try png($0)}
        let photos=try store.keepPhotos(images,day:day)
        XCTAssertEqual(photos.count,4)
        let source=store.displayPage(day)
        let layout=try JournalFixedLayout.generate(source,ratio:.portrait)
        try store.applyAutoLayout(layout,source:source,day:day,markLayout:true)
        let before=store.displayPage(day)
        var draft=PersonalLayer(sticker:"",at:.center,kind:.text)
        draft.content="";draft.explicitTextLines=true;draft.primaryNote=false
        let title=try XCTUnwrap(store.commitTextInput(draft,text:"今天\nLittle moments",creating:true,day:day))
        XCTAssertEqual(store.displayPage(day).items.filter(\.isPhoto),before.items.filter(\.isPhoto))
        XCTAssertEqual(store.displayPage(day).paperRatio,before.paperRatio)
        XCTAssertEqual(store.displayPage(day).items.last?.id,title.id)
        let edited=try XCTUnwrap(store.commitTextInput(title,text:"今天的生活\nLittle moments",creating:false,day:day))
        XCTAssertEqual(edited.at,title.at)
        XCTAssertEqual(store.displayPage(day).items.filter(\.isPhoto),before.items.filter(\.isPhoto))
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),store.displayPage(day))
    }

    func testKeyboardCommitRetainsEntireTextObjectAndRejectsStaleOrBlankEdits() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        var draft=PersonalLayer(sticker:"",at:.center,kind:.text)
        draft.content="";draft.explicitTextLines=true;draft.primaryNote=false
        let empty=store.notebook
        XCTAssertNil(try store.commitTextInput(draft,text:" \n ",creating:true,day:day))
        XCTAssertEqual(store.notebook,empty)
        var original=try XCTUnwrap(store.commitTextInput(draft,text:"Original",creating:true,day:day))
        let baseline=original
        original.angle=23;original.scale=0.8;original.bold=true
        original.textBackground=JournalRGB(r:0.4,g:0.5,b:0.6)
        original.textMask=[JournalTextMaskStroke(points:[LayerPoint(x:1,y:2)],radius:3,hardness:0.5,restore:false)]
        try store.update(original,day:day,expected:baseline)
        original=try XCTUnwrap(store.displayPage(day).items.first(where:{$0.id==original.id}))
        store.beginHistory()
        let checkpoint=store.textSessionCheckpoint(original.id,day:day)
        let text="今天 é 👩‍👩‍👧‍👦\nLittle moments\n"
        let edited=try XCTUnwrap(store.commitTextInput(original,text:text,creating:false,day:day))
        var expected=original;expected.content=text
        XCTAssertEqual(edited,expected)
        XCTAssertEqual(try store.commitTextInput(edited,text:" ",creating:false,day:day),edited)
        XCTAssertThrowsError(try store.commitTextInput(original,text:"Stale",creating:false,day:day))
        XCTAssertEqual(store.displayPage(day).items.first(where:{$0.id==edited.id}),edited)
        try store.discardTextSession(checkpoint,expected:edited)
        XCTAssertEqual(store.displayPage(day).items.first(where:{$0.id==original.id}),original)
    }

    func testFirstTextPlacementPrefersClearGapWithoutChangingMedia() throws {
        var page=PersonalPage();page.paperRatio = .portrait
        let paper=try XCTUnwrap(page.fixedBounds)
        var occupied=PersonalLayer(sticker:"fixture",at:LayerPoint(x:0.5,y:Double(paper.midY)/340),kind:.sticker)
        occupied.scale=1
        page.items=[occupied]
        var title=PersonalLayer(sticker:"",at:.center,kind:.text)
        title.content="Hi";title.explicitTextLines=true
        let placed=page.initialTextPlacement(title)
        XCTAssertFalse(PaperBoardGeometry.occupied([occupied]).intersects(PaperBoardGeometry.occupied([placed])))
        XCTAssertTrue(paper.contains(PaperBoardGeometry.occupied([placed])))
        XCTAssertEqual(page.items,[occupied])
    }

    func testDiscardTextSessionRestoresPriorHistoryAndLeavesOtherObjects() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        var text=PersonalLayer(sticker:"",at:.center,kind:.text)
        text.content="First";text.explicitTextLines=true;text.primaryNote=false
        try store.editIndependentText(text,day:day,index:0)
        let original=try XCTUnwrap(store.displayPage(day).items.first(where:{$0.id==text.id}))
        store.beginHistory()
        let checkpoint=store.textSessionCheckpoint(original.id,day:day)
        var edited=original
        edited.content="Second";edited.bold=true
        try store.update(edited,day:day,expected:original)
        let current=try XCTUnwrap(store.displayPage(day).items.first(where:{$0.id==text.id}))
        try store.discardTextSession(checkpoint,expected:current)
        XCTAssertEqual(store.displayPage(day).items.first(where:{$0.id==text.id}),original)
        XCTAssertFalse(store.canUndoEdit)
        XCTAssertFalse(store.canRedoEdit)

        let secondCheckpoint=store.textSessionCheckpoint(original.id,day:day)
        try store.update(edited,day:day,expected:original)
        var other=PersonalLayer(sticker:"",at:LayerPoint(x:0.5,y:0.7),kind:.text)
        other.content="Other";other.explicitTextLines=true;other.primaryNote=false
        try store.editIndependentText(other,day:day,index:1)
        let otherBefore=store.displayPage(day).items.first(where:{$0.id==other.id})
        let editedCurrent=try XCTUnwrap(store.displayPage(day).items.first(where:{$0.id==text.id}))
        try store.discardTextSession(secondCheckpoint,expected:editedCurrent)
        XCTAssertEqual(store.displayPage(day).items.first(where:{$0.id==text.id}),original)
        XCTAssertEqual(store.displayPage(day).items.first(where:{$0.id==other.id}),otherBefore)
        XCTAssertTrue(store.canUndoEdit)
    }

    func testDiscardCopiedTextSessionRemovesCopiesAndRestoresOriginalWithoutTouchingOtherText() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        var original=PersonalLayer(sticker:"",at:.center,kind:.text)
        original.content="Original";original.explicitTextLines=true;original.primaryNote=false
        try store.editIndependentText(original,day:day,index:0)
        original=try XCTUnwrap(store.displayPage(day).items.first(where:{$0.id==original.id}))
        store.beginHistory()
        var session=store.textSessionCheckpoint(original.id,day:day)
        var edited=original
        edited.bold=true;edited.content="Edited"
        try store.update(edited,day:day,expected:original)
        let first=try store.duplicateLayer(edited,day:day)
        session=session.followingDuplicate(first.id)
        let second=try store.duplicateLayer(first,day:day)
        session=session.followingDuplicate(second.id)
        var other=PersonalLayer(sticker:"",at:LayerPoint(x:0.4,y:0.8),kind:.text)
        other.content="Unrelated";other.explicitTextLines=true;other.primaryNote=false
        try store.editIndependentText(other,day:day,index:3)
        let otherBefore=store.displayPage(day).items.first(where:{$0.id==other.id})
        let current=try XCTUnwrap(store.displayPage(day).items.first(where:{$0.id==second.id}))
        try store.discardTextSession(session,expected:current)
        let page=store.displayPage(day)
        XCTAssertEqual(page.items.first(where:{$0.id==original.id}),original)
        XCTAssertNil(page.items.first(where:{$0.id==first.id}))
        XCTAssertNil(page.items.first(where:{$0.id==second.id}))
        XCTAssertEqual(page.items.first(where:{$0.id==other.id}),otherBefore)
        XCTAssertTrue(store.canUndoEdit)
    }

    func testTextStyleWriteFailurePreservesHistoryAndCanRetryExactlyOnce() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        var original=PersonalLayer(sticker:"",at:.center,kind:.text)
        original.content="Title";original.explicitTextLines=true
        try store.editIndependentText(original,day:day,index:0)
        original=try XCTUnwrap(store.displayPage(day).items.first)
        store.beginHistory()
        var styled=original
        styled.bold=true;styled.italic=true;styled.underlined=true;styled.struckThrough=true
        styled.fontSize=32;styled.customInk=JournalRGB(r:0.1,g:0.3,b:0.6)
        styled.changeTextEffects{$0.glyphOpacity=0.4;$0.opacity=0.2}
        let manifest=root.appendingPathComponent("Notebook.json")
        let saved=root.appendingPathComponent("Notebook.saved")
        let fm=FileManager.default
        try fm.moveItem(at:manifest,to:saved)
        try fm.createDirectory(at:manifest,withIntermediateDirectories:false)
        try Data([1]).write(to:manifest.appendingPathComponent("block-write"))
        let revision=store.manifestRevision
        XCTAssertThrowsError(try store.update(styled,day:day,expected:original))
        XCTAssertEqual(store.manifestRevision,revision)
        XCTAssertEqual(store.displayPage(day).items,[original])
        XCTAssertFalse(store.canUndoEdit)
        try fm.removeItem(at:manifest)
        try fm.moveItem(at:saved,to:manifest)
        try store.update(styled,day:day,expected:original)
        var persisted=styled
        persisted.localStyleProperties=(original.localStyleProperties ?? []).union([.textColor])
        XCTAssertEqual(store.displayPage(day).items,[persisted])
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day).items,[original])
        XCTAssertFalse(store.canUndoEdit)
        try store.redoEdit()
        XCTAssertEqual(PersonalStore(root:root).displayPage(day).items,[persisted])
    }

    func testTextCopyUndoRedoAndDeletePreserveDistinctMasksAndSessionTarget() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let stroke=JournalTextMaskStroke(points:[.center],radius:5,hardness:1,restore:false)
        var original=PersonalLayer(sticker:"",at:.center,kind:.text)
        original.content="Text";original.explicitTextLines=true;original.textMask=[stroke]
        try store.editIndependentText(original,day:day,index:0)
        original=try XCTUnwrap(store.displayPage(day).items.first)
        store.beginHistory()
        let checkpoint=store.textSessionCheckpoint(original.id,day:day)
        let copy=try store.duplicateLayer(original,day:day)
        let copySession=checkpoint.followingDuplicate(copy.id)
        XCTAssertNotEqual(copy.id,original.id)
        XCTAssertEqual(copy.textMask,original.textMask)
        try store.undoEdit()
        XCTAssertEqual(copySession.withPresentTarget(in:store.displayPage(day))?.id,original.id)
        try store.redoEdit()
        XCTAssertEqual(copySession.withPresentTarget(in:store.displayPage(day))?.id,copy.id)
        var edited=copy;edited.textMask=nil
        try store.update(edited,day:day,expected:copy)
        try store.remove(copy.id,day:day)
        XCTAssertEqual(store.displayPage(day).items,[original])
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day).items,[original,edited])
    }

    func testIndependentMediaClipsAtPaperEdgeWithoutLosingTransformOrResources() throws {
        let root=directory(),restoredRoot=directory(),day=PersonalDay.today
        defer {for url in [root,restoredRoot] {try? FileManager.default.removeItem(at:url)}}
        let store=PersonalStore(root:root)
        let photos=try store.keepPhotos([png(.blue)],day:day)
        let photo=try XCTUnwrap(photos.first)
        let sticker=try store.place(png(.red),original:nil,day:day,at:.center).layer
        let baseline=store.displayPage(day)
        let bounds=try XCTUnwrap(baseline.fixedBounds)
        let photoOriginal=try XCTUnwrap(baseline.items.first(where:{$0.id==photo.id}))
        let stickerOriginal=try XCTUnwrap(baseline.items.first(where:{$0.id==sticker.id}))
        store.beginHistory()
        var p=photoOriginal;p.at=LayerPoint(x:0.98,y:0.90);p.angle=37
        try store.update(p,day:day,expected:photoOriginal)
        var t=stickerOriginal;t.at=LayerPoint(x:0.04,y:0.06);t.angle=43
        try store.update(t,day:day,expected:stickerOriginal)
        let clipped=store.displayPage(day)
        XCTAssertTrue(clipped.fitsPaper)
        XCTAssertGreaterThan(PaperBoardGeometry.occupied([p]).maxX,bounds.maxX)
        XCTAssertLessThan(PaperBoardGeometry.occupied([t]).minX,bounds.minX)
        XCTAssertEqual(clipped.items.first(where:{$0.id==p.id})?.at,p.at)
        XCTAssertEqual(clipped.items.first(where:{$0.id==t.id})?.angle,t.angle)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),clipped)
        let restored=PersonalStore(root:restoredRoot)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.displayPage(day),clipped)
        XCTAssertEqual(restored.bytes(p.sticker),store.bytes(p.sticker))
        XCTAssertEqual(restored.bytes(t.sticker),store.bytes(t.sticker))
        // Free media may be fully outside the paper but remain recoverable.
        let persisted=try XCTUnwrap(clipped.items.first(where:{$0.id==t.id}))
        var outside=persisted;outside.at.x = -0.6
        try store.update(outside,day:day,expected:persisted)
        let hidden=store.displayPage(day)
        let retained=try XCTUnwrap(hidden.items.first(where:{$0.id==t.id}))
        XCTAssertTrue(retained.permitsAuthoredMediaOverflow)
        XCTAssertEqual(retained.at,outside.at)
        XCTAssertTrue(hidden.authoredClippedItems.contains(where:{$0.id==t.id}))
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),hidden)
        var lost=retained;lost.at.x = -100
        XCTAssertThrowsError(try store.update(lost,day:day,expected:retained))
        XCTAssertEqual(store.displayPage(day),hidden)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),clipped)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day).items.first(where:{$0.id==t.id}),stickerOriginal)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),baseline)
    }

    func testExplicitTitlePartiallyOutsidePaperPersistsAndUndoRestoresPosition() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        var item=PersonalLayer(sticker:"",at:.center,kind:.text)
        item.content="Little moments";item.explicitTextLines=true;item.primaryNote=false
        try store.editIndependentText(item,day:day,index:0)
        let original=try XCTUnwrap(store.displayPage(day).items.first(where:{$0.id==item.id}))
        store.beginHistory()
        var clipped=original
        clipped.at.x=0.98;clipped.angle=35;clipped.scale=1.6
        try store.update(clipped,day:day,expected:original)
        let page=store.displayPage(day),bounds=try XCTUnwrap(page.fixedBounds)
        XCTAssertTrue(page.fitsPaper)
        XCTAssertGreaterThan(PaperBoardGeometry.occupied([clipped]).maxX,bounds.maxX)
        XCTAssertEqual(page.items.first(where:{$0.id==item.id})?.at,clipped.at)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.displayPage(day).items.first(where:{$0.id==item.id})?.at,clipped.at)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day).items.first(where:{$0.id==item.id}),original)
    }

    func testDiscardNewTextSessionLeavesNoProvisionalObject() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        store.beginHistory()
        let before=store.notebook
        var text=PersonalLayer(sticker:"",at:.center,kind:.text)
        text.content="New";text.explicitTextLines=true;text.primaryNote=false
        let checkpoint=store.textSessionCheckpoint(text.id,day:day)
        try store.editIndependentText(text,day:day,index:0)
        let current=try XCTUnwrap(store.displayPage(day).items.first(where:{$0.id==text.id}))
        try store.discardTextSession(checkpoint,expected:current)
        XCTAssertEqual(store.notebook,before)
        XCTAssertFalse(store.canUndoEdit)
        XCTAssertFalse(store.canRedoEdit)
    }

    func testNewExtractionCreatesDailyRecordWithoutImplicitCollectionOrDuplicate() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let original=try png(.red),cutout=try png(.blue)
        let prepared=JournalLayoutPreparedMedia.sticker(.still(original:original,cutout:cutout))
        let created=try store.createImportedPage([],in:.diary,day:day,automatic:false,extracted:[prepared])
        XCTAssertEqual(store.dailyRecords(day).count,1)
        XCTAssertEqual(store.dailyRibbonRecords(day).first?.asset,PersonalStore.digest(cutout))
        XCTAssertTrue(store.notebook.stickers.isEmpty)
        XCTAssertNotNil(store.dailySticker(PersonalStore.digest(cutout)))
        XCTAssertEqual(store.displayPage(created.key).layers.count,1)
        _=try store.createImportedPage([],in:.diary,day:day,automatic:false,extracted:[prepared])
        XCTAssertEqual(store.dailyRecords(day).count,1)
        XCTAssertEqual(PersonalStore(root:root).dailyRecords(day),store.dailyRecords(day))
        _=try store.collectCreationStickers([prepared],scope:nil,day:day)
        XCTAssertNotNil(store.notebook.stickers[PersonalStore.digest(cutout)])
        XCTAssertEqual(store.dailyRecords(day).count,1)
    }

    func testRecordedTemplateMediaGesturesPersistOnceAndRejectStaleEnds() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let red=try png(.red),blue=try png(.blue)
        let sticker=JournalLayoutPreparedMedia.sticker(.still(original:red,cutout:red))
        let ids=try store.collectCreationStickers([sticker],scope:nil,day:day)
        let pet=try store.createImportedPage([],in:.diary,automatic:false,
            template:MomentTemplate(pet:.trouble),stickerIDs:ids)
        let photos=[red,blue].map {PickedPaperBackground(still:$0,movie:nil)}
        let night=try store.createImportedPage(photos,in:.diary,automatic:false,
            template:MomentTemplate(winter:.goodnight))
        for key in [pet.key,night.key] {
            let before=store.displayPage(key)
            let media=before.items.filter { key==pet.key ? $0.isSticker:$0.isPhoto }
            XCTAssertEqual(media.count,key==pet.key ? 1:2)
            let old=try XCTUnwrap(media.last)
            var revised=old
            if key==pet.key {
                revised.scale=old.displayScale*0.91
            } else {
                revised=old.studioPhotoReframe(delta:CGSize(width:14,height:5),
                    frame:CGSize(width:120,height:180),zoom:1.2)
            }
            XCTAssertNotEqual(old,revised)
            store.beginHistory()
            try store.update(revised,day:key,expected:old)
            let after=store.displayPage(key)
            XCTAssertNotEqual(after,before)
            XCTAssertThrowsError(try store.update(revised,day:key,expected:old))
            try store.undoEdit()
            XCTAssertEqual(store.displayPage(key),before)
            XCTAssertFalse(store.canUndoEdit)
            try store.redoEdit()
            XCTAssertEqual(store.displayPage(key),after)
            store.endHistory()
            XCTAssertEqual(PersonalStore(root:root).displayPage(key),after)
        }
    }

    func testStudioPhotoReframePreservesAuthoredFrame() throws {
        var layer=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center,kind:.photo)
        layer.studioSlotIndex=0;layer.photoAspect=2
        layer.photoFrameWidth=240;layer.photoFrameHeight=240
        let next=layer.studioPhotoReframe(delta:CGSize(width:36,height:0),frame:CGSize(width:240,height:240),zoom:1.2)
        XCTAssertTrue(try XCTUnwrap(next.crop).valid)
        XCTAssertNotEqual(next.crop,layer.crop)
        var expected=layer;expected.crop=next.crop
        XCTAssertEqual(next,expected)
        layer.studioSlotIndex=nil
        XCTAssertEqual(layer.studioPhotoReframe(delta:CGSize(width:36,height:0),frame:CGSize(width:240,height:240)),layer)
    }

    func testImportCreatesIndependentDiaryPagesWithStableMixedMedia() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        _=try store.keepPhotos([png(.green)],day:day,automatic:true)
        let original=store.displayPage(day)
        let a=try png(.red),b=try png(.blue)
        let movie=Data([0,0,0,8,102,116,121,112,0,0,0,8,109,111,111,118,0,0,0,9,109,100,97,116,1])
        let selected:[PickedPaperBackground]=[.init(still:a,movie:nil),.init(still:b,movie:movie)]
        let first=try store.createImportedPage(selected,in:.diary,day:day)
        let second=try store.createImportedPage(selected,in:.diary,day:day)
        XCTAssertNotEqual(first.key,second.key)
        XCTAssertEqual(store.displayPage(day),original)
        XCTAssertEqual(store.notebook.pageNames?[first.key],day)
        XCTAssertEqual(store.pageKeys(.diary).prefix(2),[second.key,first.key][...])
        XCTAssertEqual(first.layers.map(\.sticker),[PersonalStore.digest(a),PersonalStore.digest(b)])
        XCTAssertEqual(first.layers.last?.photoMovie,PersonalStore.digest(movie))
        XCTAssertTrue(store.displayPage(first.key).fitsPaper)
        XCTAssertEqual(Set(first.layers.map(\.id)).intersection(Set(second.layers.map(\.id))),[])
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.displayPage(first.key),store.displayPage(first.key))
        XCTAssertEqual(reopened.bytes(PersonalStore.digest(movie)),movie)
    }

    func testImportNewNotebookIsAtomicAndRespectsPaperRatio() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let ratio=try XCTUnwrap(JournalPaperRatio.allCases.first{$0 != .newNotebook})
        let book=JournalBook(name:"Trip",finish:.fine,paperRatio:ratio)
        let before=store.notebook
        let a=try png(.red)
        XCTAssertThrowsError(try store.createImportedPage([.init(still:a,movie:nil),.init(still:Data(),movie:nil)],
            in:.custom(book.id),newBook:book))
        XCTAssertEqual(store.notebook,before)
        XCTAssertNil(store.bytes(PersonalStore.digest(a)))
        let made=try store.createImportedPage([.init(still:a,movie:nil)],in:.custom(book.id),newBook:book)
        XCTAssertEqual(store.pageKeys(.custom(book.id)),[made.key])
        XCTAssertEqual(store.displayPage(made.key).paperRatio,ratio)
        let saved=store.notebook
        XCTAssertThrowsError(try store.createImportedPage([.init(still:a,movie:nil)],in:.custom(book.id),newBook:book))
        XCTAssertEqual(store.notebook,saved)
        let missing=UUID()
        XCTAssertThrowsError(try store.createImportedPage([.init(still:a,movie:nil)],in:.custom(missing)))
        XCTAssertEqual(store.notebook,saved)
    }


    func testStagedEmptyLayoutLibraryMediaDoesNotCreatePageUntilAtomicApply() async throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        var keys:[String]=[]
        let colors:[UIColor]=[.red,.blue,.yellow,.green]
        for color in colors {
            let bitmap=try XCTUnwrap(UIImage(data:try png(color))?.cgImage)
            keys.append(try await store.collectSticker(bitmap:bitmap,original:nil,key:nil,day:day,collection:nil))
        }
        let original=store.notebook
        XCTAssertNil(original.pages[day])
        store.beginHistory()
        let prior=try store.stageLayoutMedia(keys,day:day)
        XCTAssertEqual(prior.baseline.items,[])
        XCTAssertEqual(prior.source.paperRatio,.story)
        XCTAssertEqual(prior.source.items.map(\.sticker),keys)
        XCTAssertEqual(prior.source.items.map(\.id),prior.source.items.map(\.id))
        XCTAssertEqual(store.notebook,original,"Picking library objects must not create a journal or update usage")
        XCTAssertFalse(store.canUndoEdit)

        let staged=try store.stageLayoutMedia(keys,day:day)
        var options=JournalFixedLayout.Options()
        options.composition = .cluster
        options.recipe=JournalRecipeGeometry.Settings()
        try store.applyLayoutRecipe(options,source:staged.source,day:day,staged:staged)
        let result=store.displayPage(day)
        XCTAssertEqual(result.items.filter(\.hasMedia).map(\.id),staged.source.items.map(\.id))
        XCTAssertTrue(result.fitsPaper)
        XCTAssertTrue(keys.allSatisfy{store.notebook.stickers[$0]?.lastUsed != nil})
        try store.undoEdit()
        XCTAssertEqual(store.notebook,original,"One undo restores both paper and library recency")
        XCTAssertFalse(store.canUndoEdit)

        let recipe=JournalCalendarRecipe(kind:.blue,date:.now)
        let bounds=try XCTUnwrap(prior.source.fixedBounds)
        let slots=try XCTUnwrap(recipe.slots(in:bounds))
        let assignments=Dictionary(uniqueKeysWithValues:zip(slots.map(\.key),prior.source.items.map(\.id)))
        try store.applyCalendarRecipe(recipe,source:prior.source,day:day,autoFill:false,assignments:assignments,staged:prior)
        XCTAssertEqual(Set(store.displayPage(day).items.filter(\.hasMedia).map(\.id)),Set(prior.source.items.map(\.id)))
        XCTAssertThrowsError(try store.applyLayoutRecipe(options,source:prior.source,day:day,staged:prior),
                             "A stale staged source cannot overwrite the saved journal")
        try store.undoEdit()
        XCTAssertEqual(store.notebook,original)
    }

    func testLayoutDraftCanAppendLibraryAndExternalMediaInSelectionOrder() async throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let bitmap=try XCTUnwrap(UIImage(data:try png(.green))?.cgImage)
        let key=try await store.collectSticker(bitmap:bitmap,original:nil,key:nil,day:day,collection:nil)
        let photo=try png(.red),live=try png(.blue)
        let movie=Data([0,0,0,8,102,116,121,112,0,0,0,8,109,111,111,118,0,0,0,9,109,100,97,116,1])
        var dynamicMovie=movie;dynamicMovie[dynamicMovie.count-1]=2
        let frame=try png(.purple)
        _=try store.keepDynamicStickers([.init(frames:[frame,try png(.yellow)],still:try png(.brown),movie:dynamicMovie,fps:2)],
            day:day,insertIntoPage:false,recordDaily:false)
        let dynamicKey=PersonalStore.digest(frame)
        let before=store.notebook
        let first=try store.stageLayoutPhotos([.init(still:photo,movie:nil)],day:day)
        let second=try store.stageLayoutMedia([key],day:day,appending:first)
        let third=try store.stageLayoutPhotos([.init(still:live,movie:movie)],day:day,appending:second)
        let fourth=try store.stageLayoutMedia([dynamicKey],day:day,appending:third)
        XCTAssertEqual(Array(fourth.source.items.map(\.id).prefix(3)),third.source.items.map(\.id))
        XCTAssertEqual(fourth.source.items.map(\.sticker),[PersonalStore.digest(photo),key,PersonalStore.digest(live),dynamicKey])
        XCTAssertEqual(fourth.source.items[2].photoMovie,PersonalStore.digest(movie))
        XCTAssertNotNil(fourth.source.items[3].dynamicSticker)
        XCTAssertEqual(store.notebook,before)
        XCTAssertNil(store.bytes(PersonalStore.digest(photo)))
        XCTAssertNil(store.bytes(PersonalStore.digest(movie)))
        store.beginHistory()
        var options=JournalFixedLayout.Options()
        options.composition = .cluster
        options.recipe=JournalRecipeGeometry.Settings()
        options.recipe?.clusterColumns=2
        let swap=try XCTUnwrap(JournalFixedLayout.swapDraftOrder(options,source:fourth.source,first:fourth.source.items[0].id,second:fourth.source.items[3].id))
        XCTAssertEqual(swap.selectedOrder,[fourth.source.items[3].id,fourth.source.items[1].id,fourth.source.items[2].id,fourth.source.items[0].id])
        let cluster=try JournalFixedLayout.arrange(fourth.source,ratio:try XCTUnwrap(fourth.source.paperRatio),options:swap)
        XCTAssertEqual(store.notebook,before)
        try store.applyLayoutRecipe(swap,source:fourth.source,day:day,staged:fourth)
        XCTAssertEqual(store.displayPage(day).items.map(\.id),fourth.source.items.map(\.id))
        XCTAssertEqual(store.displayPage(day).items,cluster.items)
        XCTAssertEqual(store.bytes(PersonalStore.digest(movie)),movie)
        try store.undoEdit()
        XCTAssertEqual(store.notebook,before)
        XCTAssertFalse(store.canUndoEdit)
        // The same four-resource draft now exercises the calendar path.
        let recipe=JournalCalendarRecipe(kind:.quiet,date:.now)
        let slots=try XCTUnwrap(recipe.slots(in:try XCTUnwrap(fourth.source.fixedBounds)))
        let original=Dictionary(uniqueKeysWithValues:zip(slots.map(\.key),fourth.source.items.map(\.id)))
        let swapped=PersonalStore.calendarDraftAssignments(original,moving:fourth.source.items[0].id,to:slots[1].key)
        let moved=PersonalStore.calendarDraftAssignments(swapped,moving:fourth.source.items[3].id,to:slots[4].key)
        let seed=UUID()
        let preview=try store.calendarProposal(recipe,source:fourth.source,autoFill:false,draftID:seed,assignments:moved)
        XCTAssertEqual(Set(preview.items.filter(\.hasMedia).map(\.id)),Set(fourth.source.items.map(\.id)))
        XCTAssertEqual(preview.items.first{$0.id==fourth.source.items[0].id}?.calendarSlotDate,slots[1].key)
        XCTAssertEqual(preview.items.first{$0.id==fourth.source.items[1].id}?.calendarSlotDate,slots[0].key)
        let dynamic=try XCTUnwrap(preview.items.first{$0.id==fourth.source.items[3].id})
        XCTAssertEqual(dynamic.calendarSlotDate,slots[4].key)
        XCTAssertEqual(dynamic.dynamicSticker,fourth.source.items[3].dynamicSticker)
        XCTAssertEqual(PersonalStore.calendarDraftSlot(at:dynamic.at,in:preview,excluding:UUID()),slots[4].key)
        XCTAssertEqual(store.notebook,before)
        try store.applyCalendarRecipe(recipe,source:fourth.source,day:day,autoFill:false,draftID:seed,assignments:moved,staged:fourth)
        XCTAssertEqual(store.displayPage(day),preview)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),preview)
        try store.undoEdit()
        XCTAssertEqual(store.notebook,before)
        // Apply a fresh ordinary layout, then test all four media through
        // large → small → cold start and backup → large without losing IDs.
        try store.applyLayoutRecipe(swap,source:fourth.source,day:day,staged:fourth)
        let large=MomentTemplate(.summer),small=MomentTemplate(.coast)
        try store.applyStudio(large,day:day)
        let all=store.displayPage(day).studioMediaCandidates
        XCTAssertEqual(all.count,4)
        try store.applyStudio(small,day:day)
        let collapsed=store.displayPage(day)
        XCTAssertEqual(collapsed.offPaperMedia.count,3)
        let cold=PersonalStore(root:root)
        XCTAssertEqual(cold.displayPage(day),collapsed)
        _=try cold.cleanUnusedMedia()
        let backupRoot=directory()
        defer {try? FileManager.default.removeItem(at:backupRoot)}
        let restored=PersonalStore(root:backupRoot)
        try restored.restore(cold.backup())
        try restored.applyStudio(large,day:day)
        let expanded=restored.displayPage(day)
        XCTAssertTrue(expanded.offPaperMedia.isEmpty)
        for old in all {
            let current=try XCTUnwrap(expanded.items.first{$0.id==old.id})
            XCTAssertEqual(current.sticker,old.sticker)
            XCTAssertEqual(current.photoMovie,old.photoMovie)
            XCTAssertEqual(current.dynamicSticker,old.dynamicSticker)
            XCTAssertEqual(current.resolvedLocalStyle,old.resolvedLocalStyle)
            XCTAssertNotNil(restored.bytes(current.sticker))
            if let movie=current.photoMovie {XCTAssertNotNil(restored.bytes(movie))}
            if let dynamic=current.dynamicSticker {
                XCTAssertTrue(dynamic.frames.allSatisfy{restored.bytes($0) != nil})
            }
        }
    }

    func testStagedLayoutRebasePreservesPendingIDsAndNewSavedArtwork() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let data=try png(.purple)
        let staged=try store.stageLayoutPhotos([.init(still:data,movie:nil)],day:day)
        let pending=try XCTUnwrap(staged.source.items.first)
        let text=try store.addText("A newer saved caption",day:day)
        let actual=store.displayPage(day)
        let rebased=try store.rebaseLayoutStage(staged,day:day)
        XCTAssertEqual(rebased.baseline,actual)
        XCTAssertEqual(rebased.source.items.last,pending)
        XCTAssertEqual(rebased.source.items.first,text)
        XCTAssertNil(store.bytes(pending.sticker))
        XCTAssertEqual(store.displayPage(day),actual)
        var options=JournalFixedLayout.Options()
        options.composition = .cluster;options.recipe=JournalRecipeGeometry.Settings()
        options.recipe?.clusterColumns=1
        XCTAssertThrowsError(try store.applyLayoutRecipe(options,source:staged.source,day:day,staged:staged))
        try store.applyLayoutRecipe(options,source:rebased.source,day:day,staged:rebased)
        XCTAssertEqual(store.displayPage(day).items.first{$0.id==text.id},text)
        XCTAssertNotNil(store.displayPage(day).items.first{$0.id==pending.id})
    }

    func testStagedStaticAndLiveLayoutFilesRollbackAndRetryWithSameIDs() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let before=store.notebook
        let still=try png(.red),liveStill=try png(.blue)
        // Storage fixture: valid ISO atom framing, not a playback/decoder fixture.
        let movie=Data([0,0,0,8,102,116,121,112,0,0,0,8,109,111,111,118,0,0,0,9,109,100,97,116,1])
        XCTAssertTrue(PaperBackgroundAsset.validMovie(movie))
        let staged=try store.stageLayoutPhotos([.init(still:still,movie:nil),.init(still:liveStill,movie:movie)],day:day)
        let ids=staged.source.items.map(\.id)
        let keys=[still,liveStill,movie].map{PersonalStore.digest($0)}
        XCTAssertEqual(staged.source.items.map(\.sticker),Array(keys.prefix(2)))
        XCTAssertEqual(staged.source.items.last?.photoMovie,keys.last)
        XCTAssertNotNil(staged.previewImage(keys[0]))
        XCTAssertNotNil(staged.previewImage(keys[1]))
        XCTAssertEqual(store.notebook,before)
        XCTAssertTrue(keys.allSatisfy{store.bytes($0)==nil})
        store.beginHistory()
        var options=JournalFixedLayout.Options()
        options.composition = .cluster
        options.recipe=JournalRecipeGeometry.Settings()
        let invalidManifest=root.appendingPathComponent("Notebook.json",isDirectory:true)
        try FileManager.default.createDirectory(at:invalidManifest,withIntermediateDirectories:false)
        XCTAssertThrowsError(try store.applyLayoutRecipe(options,source:staged.source,day:day,staged:staged))
        XCTAssertEqual(store.notebook,before)
        XCTAssertFalse(store.canUndoEdit)
        XCTAssertTrue(keys.allSatisfy{store.bytes($0)==nil},"Failed manifest write must clean every new file")
        try FileManager.default.removeItem(at:invalidManifest)
        let occupied=root.appendingPathComponent("Media",isDirectory:true).appendingPathComponent(keys[2],isDirectory:true)
        try FileManager.default.createDirectory(at:occupied,withIntermediateDirectories:false)
        XCTAssertThrowsError(try store.applyLayoutRecipe(options,source:staged.source,day:day,staged:staged))
        XCTAssertEqual(store.notebook,before)
        XCTAssertTrue(FileManager.default.fileExists(atPath:occupied.path))
        XCTAssertTrue(keys.prefix(2).allSatisfy{store.bytes($0)==nil})
        try FileManager.default.removeItem(at:occupied)
        try store.applyLayoutRecipe(options,source:staged.source,day:day,staged:staged)
        let applied=store.displayPage(day)
        XCTAssertEqual(applied.items.map(\.id),ids)
        XCTAssertEqual(applied.items.last?.photoMovie,keys.last)
        XCTAssertEqual(keys.map{store.bytes($0)},[still,liveStill,movie].map(Optional.some))
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),applied)
        try store.undoEdit()
        XCTAssertEqual(store.notebook,before)
        XCTAssertFalse(store.canUndoEdit)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day),applied)
    }

    func testDraftCameraLiveUsesChosenAspectWithoutWritingOriginal() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let still=try png(.blue)
        let movie=Data([0,0,0,8,102,116,121,112,0,0,0,8,109,111,111,118,0,0,0,9,109,100,97,116,1])
        let pair=PickedPaperBackground(still:still,movie:movie)
        let staged=try store.stageLayoutPhotos([pair],day:day,cameraAspect:.wide)
        let layer=try XCTUnwrap(staged.source.items.last)
        let window=try XCTUnwrap(JournalCameraAspect.wide.window(source:try XCTUnwrap(layer.photoAspect)))
        XCTAssertEqual(layer.crop,PhotoCrop(x:window.minX,y:window.minY,width:window.width,height:window.height))
        XCTAssertEqual(layer.photoMovie,PersonalStore.digest(movie))
        XCTAssertNil(store.bytes(layer.sticker))
        XCTAssertNil(store.bytes(PersonalStore.digest(movie)))
        let ordinary=try store.stageLayoutPhotos([pair],day:day)
        XCTAssertNil(ordinary.source.items.last?.crop)
    }

    func testDraftCameraStillUsesChosenAspectWithoutWritingOriginal() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let still=try png(.blue)
        let pair=PickedPaperBackground(still:still,movie:nil)
        let staged=try store.stageLayoutPhotos([pair],day:day,cameraAspect:.wide)
        let layer=try XCTUnwrap(staged.source.items.last)
        let window=try XCTUnwrap(JournalCameraAspect.wide.window(source:try XCTUnwrap(layer.photoAspect)))
        XCTAssertEqual(layer.crop,PhotoCrop(x:window.minX,y:window.minY,width:window.width,height:window.height))
        XCTAssertEqual(layer.sticker,PersonalStore.digest(still))
        XCTAssertNil(layer.photoMovie)
        XCTAssertNil(store.bytes(layer.sticker))
        XCTAssertNil(try store.stageLayoutPhotos([pair],day:day).source.items.last?.crop)
    }

    func testOrderedDraftImportRetainsOriginalSelectionAfterFirstItemRetry() throws {
        let a=try png(.red),b=try png(.blue),c=try png(.green)
        let movie=Data([0,0,0,8,102,116,121,112,0,0,0,8,109,111,111,118,0,0,0,9,109,100,97,116,1])
        for live in [false,true] {
            var pending=PersonalStore.OrderedLayoutImport()
            XCTAssertTrue(pending.insert(.init(still:b,movie:live ? movie:nil),at:1))
            XCTAssertTrue(pending.insert(.init(still:c,movie:live ? movie:nil),at:2))
            XCTAssertEqual(pending.ordered.map(\.still),[b,c])
            XCTAssertTrue(pending.insert(.init(still:a,movie:live ? movie:nil),at:0))
            XCTAssertEqual(pending.ordered.map(\.still),[a,b,c])
            XCTAssertFalse(pending.insert(.init(still:c,movie:nil),at:0))
            XCTAssertEqual(pending.ordered.map(\.still),[a,b,c])
        }
    }

    func testMonthNavigationRetainsDeletedGridAndExplicitPresetRestoresIt() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let lamp=MomentTemplate(.lamp)
        try store.applyStudio(lamp,day:day)
        let grid=try XCTUnwrap(store.displayPage(day).items.first(where:\.isLamplightGrid))
        try store.remove(grid.id,day:day)
        let deleted=store.displayPage(day)
        var next=lamp
        let nextDate=try XCTUnwrap(MomentTemplate.calendar.date(byAdding:.month,value:1,to:lamp.first))
        next.year=MomentTemplate.calendar.component(.year,from:nextDate)
        next.month=MomentTemplate.calendar.component(.month,from:nextDate)
        let preview=try store.studioProposal(next,source:deleted,preserveLamplightGrid:true)
        XCTAssertFalse(preview.items.contains(where:\.isLamplightGrid))
        XCTAssertEqual(store.displayPage(day),deleted)
        try store.applyStudio(next,day:day,expected:deleted,preserveLamplightGrid:true)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),preview)
        var reapply=next;reapply.lamplightGridIncluded=true
        try store.applyStudio(reapply,day:day)
        XCTAssertEqual(store.displayPage(day).items.filter(\.isLamplightGrid).count,1)
    }

    func testImportedStudioPreviewIsZeroWriteAndApplyIsOneUndo() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let original=store.notebook
        let baseline=store.displayPage(day)
        let data=try png(.orange)
        let asset=PaperBackgroundAsset(still:PersonalStore.digest(data),movie:nil)
        var recipe=MomentTemplate(.coast)
        recipe.background=asset;recipe.color=nil
        let package=StudioPackage(template:recipe,still:data)
        store.beginHistory()
        XCTAssertNotNil(try store.previewStudioPackage(package))
        let proposed=try store.studioProposal(recipe,source:baseline)
        XCTAssertEqual(proposed.paperBackground,asset)
        XCTAssertNil(store.bytes(asset.still))
        XCTAssertEqual(store.notebook,original)
        XCTAssertFalse(store.canUndoEdit)
        var invalid=package;invalid.still=try png(.blue)
        XCTAssertThrowsError(try store.previewStudioPackage(invalid))
        XCTAssertThrowsError(try store.applyStudio(recipe,day:day,expected:baseline,importedPackage:invalid))
        XCTAssertEqual(store.notebook,original)
        XCTAssertNil(store.bytes(asset.still))
        let invalidManifest=root.appendingPathComponent("Notebook.json",isDirectory:true)
        try FileManager.default.createDirectory(at:invalidManifest,withIntermediateDirectories:false)
        XCTAssertThrowsError(try store.applyStudio(recipe,day:day,expected:baseline,importedPackage:package))
        XCTAssertEqual(store.notebook,original)
        XCTAssertFalse(store.canUndoEdit)
        XCTAssertNil(store.bytes(asset.still))
        try FileManager.default.removeItem(at:invalidManifest)
        try store.applyStudio(recipe,day:day,expected:baseline,importedPackage:package)
        XCTAssertEqual(store.displayPage(day),proposed)
        XCTAssertEqual(store.bytes(asset.still),data)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),proposed)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),baseline)
        XCTAssertFalse(store.canUndoEdit)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day),proposed)
    }

    func testStudioOverflowKeepsFourItemsAcrossPreviewUndoColdStartAndArchive() throws {
        let root=directory(), backupRoot=directory(), archiveRoot=directory()
        let file=directory().appendingPathExtension("momentsarchive")
        defer {for url in [root,backupRoot,archiveRoot,file] {try? FileManager.default.removeItem(at:url)}}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let colors:[UIColor]=[.red,.blue,.green,.yellow]
        let photos=try store.keepPhotos(colors.map{try png($0)},day:day)
        XCTAssertEqual(photos.count,4)
        let large=MomentTemplate(.summer), small=MomentTemplate(.coast)
        try store.applyStudio(large,day:day)
        let note=try store.addText("Handwritten caption is mine",day:day)
        let base=store.displayPage(day)
        store.beginHistory()
        let smallPreview=try store.studioProposal(small,source:base,keeping:Set([photos[2].id]))
        XCTAssertEqual(smallPreview.items.filter(\.hasMedia).map(\.id),[photos[2].id])
        let expectedHidden=base.studioMediaCandidates.filter{$0.id != photos[2].id}
        XCTAssertEqual(smallPreview.offPaperMedia,expectedHidden)
        XCTAssertEqual(smallPreview.items.first{$0.id==note.id},base.items.first{$0.id==note.id})
        XCTAssertEqual(try store.studioProposal(large,source:base),base)
        XCTAssertEqual(store.displayPage(day),base)
        XCTAssertFalse(store.canUndoEdit)
        try store.applyStudio(small,day:day,keeping:Set([photos[2].id]),expected:base)
        let applied=store.displayPage(day)
        XCTAssertEqual(applied,smallPreview)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),base)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day),applied)
        store.endHistory()

        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.displayPage(day).offPaperMedia,expectedHidden)
        _ = try reopened.cleanUnusedMedia()
        for item in expectedHidden {XCTAssertNotNil(reopened.bytes(item.sticker))}
        let backup=try reopened.backup()
        let body=try XCTUnwrap(JSONSerialization.jsonObject(with:backup) as? [String:Any])
        XCTAssertEqual(body["version"] as? Int,9)
        let backupStore=PersonalStore(root:backupRoot)
        try backupStore.restore(backup)
        XCTAssertEqual(backupStore.displayPage(day),applied)

        let (snapshot,media)=try reopened.archiveSnapshot()
        try PersonalArchive.export(snapshot,mediaDirectory:media,to:file)
        XCTAssertTrue(try Data(contentsOf:file).starts(with:PersonalArchive.offPaperMagic))
        let archiveStore=PersonalStore(root:archiveRoot)
        guard case .archive(let payload)=try PersonalArchive.read(file,stagingIn:archiveRoot.appendingPathComponent("Media")) else {
            return XCTFail("Expected framed archive")
        }
        try archiveStore.commitArchive(payload)
        XCTAssertEqual(archiveStore.displayPage(day),applied)
        let exchange=try archiveStore.workSelection(pageKeys:[day])
        XCTAssertEqual(exchange.manifest.pages.first?.page.offPaperMedia,[])
        XCTAssertNil(exchange.manifest.pages.first?.page.studioMediaOrder)
        let exportedTemplate=try JSONEncoder().encode(MomentTemplate.capture(applied))
        for photo in photos {
            XCTAssertFalse(String(decoding:exportedTemplate,as:UTF8.self).contains(photo.sticker))
        }

        try archiveStore.applyStudio(large,day:day,expected:applied)
        let expanded=archiveStore.displayPage(day)
        XCTAssertTrue(expanded.offPaperMedia.isEmpty)
        XCTAssertEqual(expanded.studioMediaCandidates.map(\.id),photos.map(\.id))
        XCTAssertEqual(Set(expanded.items.filter(\.hasMedia).map(\.sticker)),Set(photos.map(\.sticker)))
        XCTAssertThrowsError(try archiveStore.applyStudio(small,day:day,expected:applied))
        XCTAssertEqual(archiveStore.displayPage(day),expanded,"A stale preview must not change the newer page")
    }

    func testDailyRibbonInteriorPublicationAndCenteredFocus() {
        XCTAssertEqual(DailyRibbonGeometry.visibleLeading(-500,extent:1500,cell:100),DailyRibbonGeometry.visibleLeading(-600,extent:1500,cell:100))
        XCTAssertEqual(DailyRibbonGeometry.visibleLeading(-1495,extent:1500,cell:100),-1495)
        for gap in [CGFloat(4),10,20] {
            let a=DailyRibbonGeometry.focusedPose(center:180,viewport:360,cell:100,gap:gap,height:140)
            let b=DailyRibbonGeometry.focusedPose(center:180+100+gap,viewport:360,cell:100,gap:gap,height:140)
            XCTAssertGreaterThan(a.scale,1)
            XCTAssertLessThanOrEqual(a.scale*100,132)
            XCTAssertLessThan((a.scale+b.scale)*50,100+gap)
        }
    }

    func testEmptySummerFirstFillRetriesFourOriginalsAndReopensInOrder() throws {
        let root=directory(),fm=FileManager.default
        defer {try? fm.removeItem(at:root)}
        let store=PersonalStore(root:root),recipe=MomentTemplate(.summer)
        let before=store.notebook
        let key=try store.beginCreationDraft(in:.diary,day:PersonalDay.today,template:recipe)
        let original=store.displayPage(key)
        let data=try [UIColor.red,.blue,.green,.orange].map{try png($0)}
        let hashes=data.map{PersonalStore.digest($0)}
        let stage=try store.stageLayoutPhotos(data.map{.init(still:$0,movie:nil)},day:key)
        store.beginHistory()
        XCTAssertEqual(store.notebook,before)
        XCTAssertEqual(store.studioVacantSlots(in:original).count,4)

        let revision=store.manifestRevision
        let marker=root.appendingPathComponent("PendingImportedMedia.json")
        let blocked=root.appendingPathComponent("Notebook.json",isDirectory:true)
        try fm.createDirectory(at:blocked,withIntermediateDirectories:false)
        try Data([1]).write(to:blocked.appendingPathComponent("block-write"))
        XCTAssertThrowsError(try store.fillStudioFromStage(stage,day:key))
        XCTAssertEqual(store.notebook,before)
        XCTAssertTrue(store.isCreationDraft(key))
        XCTAssertFalse(store.canUndoEdit)
        XCTAssertEqual(store.manifestRevision,revision)
        XCTAssertFalse(fm.fileExists(atPath:marker.path))
        XCTAssertTrue(hashes.allSatisfy{store.bytes($0)==nil && store.cachedThumbnail($0,tier:.detail)==nil})
        try fm.removeItem(at:blocked)

        let filled=try store.fillStudioFromStage(stage,day:key)
        XCTAssertEqual(filled.map(\.sticker),hashes)
        XCTAssertEqual(filled.map(\.id),stage.source.items.suffix(4).map(\.id))
        XCTAssertFalse(store.isCreationDraft(key))
        XCTAssertEqual(store.manifestRevision,revision+1)
        XCTAssertFalse(fm.fileExists(atPath:marker.path))
        XCTAssertTrue(hashes.allSatisfy{store.cachedThumbnail($0,tier:.detail) != nil})
        let committed=store.displayPage(key)
        XCTAssertEqual(PersonalStore(root:root).notebook.pages[key],committed)
        XCTAssertThrowsError(try store.fillStudioFromStage(stage,day:key))
        XCTAssertEqual(store.manifestRevision,revision+1)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(key),original)
        XCTAssertFalse(store.canUndoEdit)
        try store.redoEdit()
        let reopened=PersonalStore(root:root)
        XCTAssertTrue(reopened.canOpen(key))
        let page=reopened.displayPage(key)
        XCTAssertEqual(page.studio,original.studio)
        XCTAssertEqual(page,committed)
        XCTAssertTrue(reopened.studioVacantSlots(in:page).isEmpty)
        let photos=page.items.filter{$0.isPhoto}.sorted{($0.studioSlotIndex ?? -1)<($1.studioSlotIndex ?? -1)}
        XCTAssertEqual(photos.map(\.sticker),hashes)
        for (hash,bytes) in zip(hashes,data) {XCTAssertEqual(reopened.bytes(hash),bytes)}
    }

    func testCancelledTemplatePreviewCannotWriteIntoAnotherDraft() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),recipe=MomentTemplate(.summer)
        let before=store.notebook
        let key=try store.beginCreationDraft(in:.diary,day:PersonalDay.today,template:recipe)
        let data=try png(.red)
        let stage=try store.stageLayoutPhotos([.init(still:data,movie:nil)],day:key)
        let preview=store.displayPage(key)
        let assigned=try store.assigningStudioPreviewFill(stage,preview:preview,slot:2)
        let proposed=try store.studioFilledPreview(assigned,preview:preview,slot:2)
        XCTAssertEqual(store.studioVacantSlots(in:proposed).count,3)
        XCTAssertEqual(store.notebook,before)
        store.cancelCreationDraft(key)
        let next=try store.beginCreationDraft(in:.diary,day:PersonalDay.today,template:recipe)
        XCTAssertThrowsError(try store.fillStudioFromStage(stage,day:key))
        XCTAssertThrowsError(try store.fillStudioFromStage(stage,day:next))
        XCTAssertTrue(store.isCreationDraft(next))
        XCTAssertNil(store.bytes(PersonalStore.digest(data)))
        XCTAssertEqual(store.notebook,before)
    }

    func testExplicitTemplateFillUsesActualVacanciesAndDoesNotMoveExistingMedia() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        _=try store.keepPhotos([try png(.red)],day:day)
        try store.applyStudio(MomentTemplate(.summer),day:day)
        let base=store.displayPage(day),before=store.notebook
        let vacant=store.studioVacantSlots(in:base).count
        XCTAssertEqual(vacant,3)
        let data=try png(.green)
        let stage=try store.stageLayoutPhotos([.init(still:data,movie:nil)],day:day)
        XCTAssertEqual(store.notebook,before)
        XCTAssertNil(store.bytes(PersonalStore.digest(data)))
        store.beginHistory()
        let filled=try store.fillStudioFromStage(stage,day:day)
        XCTAssertEqual(filled.count,1)
        XCTAssertEqual(store.studioVacantSlots(in:store.displayPage(day)).count,vacant-1)
        for item in base.items {XCTAssertEqual(store.displayPage(day).items.first{$0.id==item.id},item)}
        XCTAssertThrowsError(try store.fillStudioFromStage(stage,day:day))
        try store.undoEdit()
        XCTAssertEqual(store.notebook,before)
        XCTAssertFalse(store.canUndoEdit)
    }

    func testOffPaperDropKeepsIdentityAndRejectsStalePage() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        _=try store.keepPhotos([try png(.red),try png(.blue)],day:day)
        try store.applyStudio(MomentTemplate(.coast),day:day)
        let baseline=store.displayPage(day)
        let item=try XCTUnwrap(baseline.offPaperMedia.first)
        _=try store.addText("A later edit",day:day)
        let current=store.displayPage(day)
        XCTAssertThrowsError(try store.restoreOffPaperMedia(item.id,day:day,at:.center,expected:baseline))
        XCTAssertEqual(store.displayPage(day),current)
        store.beginHistory()
        let restored=try store.restoreOffPaperMedia(item.id,day:day,at:LayerPoint(x:0.5,y:0.6),expected:current)
        XCTAssertEqual(restored.id,item.id)
        XCTAssertEqual(restored.sticker,item.sticker)
        XCTAssertEqual(restored.crop,item.crop)
        XCTAssertEqual(restored.resolvedLocalStyle,item.resolvedLocalStyle)
        XCTAssertFalse(store.displayPage(day).offPaperMedia.contains{$0.id==item.id})
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),current)
        XCTAssertFalse(store.canUndoEdit)
    }

    func testStudioRestoreOffPaperKeepsCurrentArtworkAndOneStepUndo() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        _ = try store.keepPhotos([try png(.red),try png(.blue),try png(.green)],day:day)
        let large=MomentTemplate(.summer), small=MomentTemplate(.coast)
        try store.applyStudio(small,day:day)
        let collapsed=store.displayPage(day)
        let held=try XCTUnwrap(collapsed.offPaperMedia.first)
        XCTAssertThrowsError(try store.fillStudioFromOffPaper([held.id],day:day),
                             "A full one-slot preset cannot overwrite a visible photo")
        XCTAssertEqual(store.displayPage(day),collapsed)
        store.beginHistory()
        let restored=try store.restoreOffPaperMedia(held.id,day:day)
        // Free restore intentionally detaches the layer from its previous
        // template/calendar membership; every artwork property must survive.
        var expectedRestored=held
        expectedRestored.studioSlotIndex=nil;expectedRestored.studioInstanceMember=nil
        expectedRestored.calendarSlotDate=nil;expectedRestored.calendarGeometryEdited=nil
        XCTAssertEqual(restored,expectedRestored)
        let onPaper=store.displayPage(day)
        for before in collapsed.items {
            XCTAssertEqual(onPaper.items.first(where:{$0.id==before.id}),before)
        }
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),collapsed)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day),onPaper)

        try store.applyStudio(large,day:day,keeping:Set([restored.id]))
        let incomplete=store.displayPage(day)
        let another=try XCTUnwrap(incomplete.offPaperMedia.first)
        try store.fillStudioFromOffPaper([another.id],day:day)
        let filled=store.displayPage(day)
        for before in incomplete.items {
            XCTAssertEqual(filled.items.first(where:{$0.id==before.id}),before)
        }
        XCTAssertTrue(filled.items.contains{$0.id==another.id})
        XCTAssertFalse(filled.offPaperMedia.contains{$0.id==another.id})
    }

    func testOffPaperMovieAndStickerFramesRemainReferencedInTrash() throws {
        let image=String(repeating:"a",count:64),movie=String(repeating:"b",count:64)
        let sticker=String(repeating:"c",count:64),frame=String(repeating:"d",count:64)
        var photo=PersonalLayer(sticker:image,at:.center,kind:.photo)
        photo.photoMovie=movie
        var dynamic=PersonalLayer(sticker:sticker,at:.center,kind:.sticker)
        dynamic.dynamicSticker=JournalDynamicSticker(frames:[sticker,frame],fps:2,sourceMovie:movie)
        var page=PersonalPage()
        page.offPaperMedia=[photo,dynamic]
        var notebook=PersonalNotebook()
        notebook.deletedPages=[PersonalDay.today:page]
        XCTAssertEqual(PersonalStore.referencedKeys(notebook),Set([image,movie,sticker,frame]))
        XCTAssertEqual(PersonalStore.paperMovieKeys(notebook),Set([movie]))
        XCTAssertTrue(notebook.requiresOffPaperReader)
        try PersonalStore.validateNotebook(notebook)
    }


    func testLayoutPreviewMovesAsAGroupButAppliedObjectsEditIndependently() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        _ = try store.keepPhotos([try png(.red),try png(.blue)],day:day)
        _ = try store.addText("Unrelated",day:day)
        let source=store.displayPage(day)
        let (ratio,paper)=(try XCTUnwrap(source.paperRatio),try XCTUnwrap(source.fixedBounds))
        var options=JournalFixedLayout.Options()
        let base=try JournalFixedLayout.arrange(source,ratio:ratio,options:options)
        let baseMedia=base.items.filter(\.hasMedia)
        let box=PaperBoardGeometry.occupied(baseMedia)
        let upward=box.minY-paper.minY,downward=paper.maxY-box.maxY
        let shift=upward>downward ? -min(12,upward):min(12,downward)
        XCTAssertGreaterThan(abs(shift),0)
        options.translation.height=shift
        let moved=try JournalFixedLayout.arrange(source,ratio:ratio,options:options)
        for (a,b) in zip(baseMedia,moved.items.filter(\.hasMedia)) {
            XCTAssertEqual(a.id,b.id)
            XCTAssertEqual(a.at.y+Double(shift)/340,b.at.y,accuracy:0.001)
            XCTAssertEqual(a.at.x,b.at.x,accuracy:0.001)
            XCTAssertEqual(a.scale,b.scale)
        }
        XCTAssertEqual(base.items.filter(\.isText),moved.items.filter(\.isText))
        XCTAssertEqual(store.displayPage(day),source,"Preview must not write")
        try store.applyAutoLayout(moved,source:source,day:day,markLayout:true)
        let committed=store.displayPage(day)
        XCTAssertEqual(committed.layoutApplied,true)
        let media=committed.items.filter(\.hasMedia)
        var first=try XCTUnwrap(media.first)
        first.flippedX = true
        try store.update(first,day:day)
        XCTAssertEqual(store.displayPage(day).items.first(where:{$0.id==first.id})?.flippedX,true)
        XCTAssertEqual(store.displayPage(day).items.filter(\.hasMedia).last,media.last)
    }

    func testCalendarDraftAssignmentSwapsAndMovesWithoutMutatingBaseline() throws {
        let first=UUID(),second=UUID(),third=UUID()
        let original=["a":first,"b":second,"c":third]
        let swapped=PersonalStore.calendarDraftAssignments(original,moving:first,to:"b")
        XCTAssertEqual(swapped,["a":second,"b":first,"c":third])
        let moved=PersonalStore.calendarDraftAssignments(swapped,moving:first,to:"d")
        XCTAssertEqual(moved,["a":second,"c":third,"d":first])
        XCTAssertEqual(Set(moved.values),Set(original.values))
        XCTAssertEqual(PersonalStore.calendarDraftAssignments(moved,moving:first,to:"d"),moved)
        XCTAssertEqual(original,["a":first,"b":second,"c":third])
    }

    func testCalendarPeriodChangePreservesVisualSlotsAndDetachedMedia() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let photos=try store.keepPhotos([try png(.red),try png(.blue)],day:day)
        XCTAssertEqual(photos.count,2)
        let first=try XCTUnwrap(photos.first),last=try XCTUnwrap(photos.last)
        let source=store.displayPage(day)
        let paper=try XCTUnwrap(source.fixedBounds)
        let utc=try XCTUnwrap(TimeZone(secondsFromGMT:0))
        let januaryDate=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-01-15T12:00:00Z"))
        let februaryDate=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-02-15T12:00:00Z"))
        let january=JournalCalendarRecipe(kind:.blue,date:januaryDate,timeZone:utc)
        let february=JournalCalendarRecipe(kind:.blue,date:februaryDate,timeZone:utc)
        let januarySlots=try XCTUnwrap(january.slots(in:paper))
        let februarySlots=try XCTUnwrap(february.slots(in:paper))
        XCTAssertEqual(januarySlots.count,31)
        XCTAssertEqual(februarySlots.count,28)
        let januaryPage=try store.calendarProposal(january,source:source,autoFill:false,
            assignments:[januarySlots[0].key:first.id,januarySlots[30].key:last.id])
        let februaryPage=try store.calendarProposal(february,source:januaryPage,autoFill:false,rebuilding:true)
        let matched=try XCTUnwrap(februaryPage.items.first{$0.id==first.id})
        let detached=try XCTUnwrap(februaryPage.offPaperMedia.first{$0.id==last.id})
        XCTAssertEqual(matched.calendarSlotDate,februarySlots[0].key)
        XCTAssertEqual(matched.sticker,first.sticker)
        XCTAssertEqual(detached,januaryPage.items.first{$0.id==last.id})
        XCTAssertEqual(detached.sticker,last.sticker)
        XCTAssertFalse(februaryPage.items.contains{$0.id==last.id})
        XCTAssertEqual(februaryPage.retainedItems.filter{$0.id==last.id}.count,1)
        let expanded=try store.calendarProposal(january,source:februaryPage,autoFill:false,rebuilding:true)
        XCTAssertTrue(expanded.offPaperMedia.isEmpty)
        XCTAssertEqual(expanded.items.first{$0.id==last.id}?.sticker,last.sticker)
        XCTAssertEqual(expanded.retainedItems.filter{$0.id==last.id}.count,1)
        XCTAssertEqual(store.displayPage(day),source,"Preview must not mutate the stored page")
        let explicit=try store.calendarProposal(february,source:source,autoFill:false,
            assignments:[februarySlots[0].key:first.id],overflowIDs:[last.id])
        XCTAssertEqual(explicit.offPaperMedia,[last])
        XCTAssertFalse(explicit.items.contains{$0.id==last.id})
        XCTAssertThrowsError(try store.calendarProposal(february,source:source,autoFill:false,
            assignments:[februarySlots[0].key:first.id],overflowIDs:[first.id]))
    }

    func testRotationControlBoundsFiniteLegacyValuesWithoutChangingTransform() {
        var layer=PersonalLayer(sticker:"",at:.center)
        for value in [0.0,45,-45,721,-721,1e20,-1e20,Double.greatestFiniteMagnitude] {
            layer.angle=value
            XCTAssertEqual(layer.rotationControlAngle,value.truncatingRemainder(dividingBy:360))
            XCTAssertLessThan(abs(layer.rotationControlAngle),360)
            XCTAssertEqual(layer.angle,value)
            _ = Int(layer.rotationControlAngle)
        }
        layer.angle = .infinity
        XCTAssertEqual(layer.rotationControlAngle,0)
    }

    func testLegacyBackupRepairsExistingCorruptContentAddressedMedia() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let original=try png(.red)
        let layer=try store.place(original,original:nil,day:day,at:.center).layer
        let expected=store.page(day)
        let backup=try store.backup()
        let path=root.appendingPathComponent("Media").appendingPathComponent(layer.sticker)
        let corrupt=Data([0,1,2,3])
        try corrupt.write(to:path,options:.atomic)
        XCTAssertEqual(store.bytes(layer.sticker),corrupt)
        try store.restore(backup)
        XCTAssertEqual(store.bytes(layer.sticker),original)
        XCTAssertEqual(store.page(day),expected)
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.bytes(layer.sticker),original)
        XCTAssertEqual(reopened.page(day),expected)
    }

    func testFixedPaperDenseBatchRetainsAllMediaWithoutMovingAuthoredObjects() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        let note = try store.addText("Existing note", day: day)
        let images = try (0..<12).map { i in
            try png(UIColor(hue: CGFloat(i)/12, saturation: 0.8, brightness: 0.85, alpha: 1))
        }
        let added = try store.keepPhotos(images, day: day)
        let page = store.page(day)
        XCTAssertEqual(added.count, 12)
        XCTAssertTrue(added.allSatisfy { $0.isPhoto && $0.angle == 0 },
                      "New photo imports must be upright while preserving positions and original bytes")
        XCTAssertTrue(page.items.filter(\.isPhoto).allSatisfy { $0.angle == 0 })
        XCTAssertEqual(Set(added.map(\.id)).count, 12)
        XCTAssertEqual(page.items.first, note)
        XCTAssertTrue(page.fitsPaper)
        XCTAssertEqual(page.paperRatio, .story)
        XCTAssertEqual(added.map { store.bytes($0.sticker) }, images.map { Optional($0) })
        // r6 F20: deliberately overlap imported media instead of searching
        // free rectangles; protect all authored objects and original bytes.
        let bounds=PaperBoardGeometry.occupied(added)
        let paper=try XCTUnwrap(page.fixedBounds)
        XCTAssertEqual(bounds.midX,paper.midX,accuracy:12)
        XCTAssertEqual(bounds.midY,paper.midY,accuracy:12)
        XCTAssertTrue(PaperBoardGeometry.occupied([added[0]]).intersects(PaperBoardGeometry.occupied([added[1]])))
        XCTAssertEqual(PersonalStore(root: root).page(day), page)
    }

    func testFixedLayoutAfterCommittedArtRetainsBytesAndUndo() throws {
        let root=directory(),temp=directory()
        defer { for url in [root,temp] { try? FileManager.default.removeItem(at:url) } }
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        let store=PersonalStore(root:root),day=PersonalDay.today
        let first=try store.place(png(.red),original:nil,day:day,at:.center).layer
        let second=try store.place(png(.blue),original:nil,day:day,at:LayerPoint(x:0.7,y:0.85)).layer
        let before=store.displayPage(day),recipe=StickerArtRecipe(style:.gouache,tone:.forest)
        let output=try StickerArtRenderer.renderSync(try XCTUnwrap(store.bytes(first.sticker)),recipe:recipe,maxEdge:480)
        let url=temp.appendingPathComponent("art.png")
        try output.write(to:url)
        store.beginHistory()
        try store.applyCanvasArt(source:before,day:day,selected:[first.id],recipe:recipe,rendered:[first.sticker:url])
        let art=store.displayPage(day)
        let artwork=try XCTUnwrap(art.items.first)
        XCTAssertEqual(artwork.artOriginal,first.sticker)
        XCTAssertEqual(store.bytes(artwork.sticker),output)
        XCTAssertEqual(art.items.last,second)
        let layout=try JournalFixedLayout.generate(art,ratio:.portrait)
        try store.applyAutoLayout(layout,source:art,day:day)
        let after=store.displayPage(day)
        XCTAssertEqual(after.items.map(\.id),art.items.map(\.id))
        XCTAssertEqual(after.items.first?.artOriginal,first.sticker)
        XCTAssertEqual(after.items.first?.sticker,artwork.sticker)
        XCTAssertEqual(store.bytes(artwork.sticker),output)
        XCTAssertTrue(after.fitsPaper)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),art)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),before)
    }

    func testFixedPaperTextUsesFreeSpaceAndPreservesExistingMedia() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        let media = try png(.red)
        let original = try store.place(media, original: nil, day: day,
                                       at: LayerPoint(x: 0.5, y: 1.15)).layer
        let requestedBottom = store.page(day).nextPosition(size: CGSize(width: 100, height: 34)).y
        XCTAssertGreaterThan(requestedBottom, 1.15, "Fixture must exercise placement after a low sticker")
        let note = try store.addText("Hi", day: day)
        let page = store.page(day)
        XCTAssertEqual(page.paperRatio, .story)
        XCTAssertTrue(page.fitsPaper)
        XCTAssertEqual(page.layers, [original], "Adding text must not move an existing sticker")
        XCTAssertEqual(note.at.x,0.5,accuracy:0.02)
        XCTAssertEqual(note.at.y,Double(JournalPaperRatio.story.extent.midY/340),accuracy:0.02)
        XCTAssertEqual(PersonalStore(root: root).page(day), page)
        XCTAssertEqual(store.bytes(original.sticker), media)
    }

    func testPaperArtworkPreservesEveryFixedRatioAndItsObjects() throws {
        for ratio in JournalPaperRatio.allCases {
            var page=PersonalPage()
            page.paperRatio=ratio
            page.items=[PersonalLayer(sticker:"",at:.center,kind:.text,content:"Keep me")]
            var draft=PageStyleDraft(source:page,selected:[])
            for background in [CompositionPaperStyle.Background.ocean,.forest] {
                draft.paperArtwork(background)
                let paper=try XCTUnwrap(draft.page.compositionPaper)
                XCTAssertEqual(paper.background,background)
                XCTAssertEqual(paper.ratio.rawValue,ratio.rawValue)
                XCTAssertTrue(draft.page.paperGeometryValid)
                XCTAssertEqual(draft.page.items,page.items)
            }
        }
    }

    func testNightBatchPaperArtworkRoundTripAndUndo() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let key=try store.createBook(name:"Paper",finish:.fine)
        store.beginHistory()
        var draft=PageStyleDraft(source:store.displayPage(key),selected:[])
        draft.paperArtwork(.ocean)
        try store.applyPageStyle(draft,day:key)
        XCTAssertEqual(store.page(key).paperRatio,.story)
        XCTAssertEqual(store.page(key).compositionPaper?.background,.ocean)
        XCTAssertEqual(store.page(key).boardExtent(),JournalPaperRatio.story.extent)
        var color=PageStyleDraft(source:store.displayPage(key),selected:[])
        color.background(JournalRGB(r:0.1,g:0.3,b:0.8))
        try store.applyPageStyle(color,day:key)
        XCTAssertNil(store.page(key).compositionPaper)
        try store.undoEdit()
        XCTAssertEqual(store.page(key).compositionPaper?.background,.ocean)
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.page(key).compositionPaper?.background,.ocean)
    }

    func testNightBatchListStyleResetDoesNotMutatePlacement() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.appendBookPage(.diary)
        let layer=try store.place(png(.red),original:nil,day:day,at:.center).layer
        let key=try XCTUnwrap(store.notebook.stickers.keys.first)
        let original=store.displayPage(day)
        try store.setCollectionBackdrop(key,backdrop:.sage)
        try store.saveCollectionOutline(key,appearance:WorkStickerAppearance(pattern:.solid,thickness:4))
        XCTAssertEqual(store.dailySticker(key)?.listBackdrop,.sage)
        XCTAssertEqual(store.displayPage(day),original)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.dailySticker(key)?.listBackdrop,.sage)
        try reopened.resetCollectionListStyle(key)
        XCTAssertNil(reopened.dailySticker(key)?.listBackdrop)
        XCTAssertNil(reopened.dailySticker(key)?.receivedAppearance)
        XCTAssertEqual(reopened.displayPage(day).items.first?.id,layer.id)
        XCTAssertEqual(reopened.displayPage(day),original)
    }

    func testNightBatchIndependentDiaryPagesAndSoftDelete() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let first=try store.appendBookPage(.diary)
        let second=try store.appendBookPage(.diary)
        XCTAssertNotEqual(first,second)
        XCTAssertEqual(store.bookRef(first),.diary)
        XCTAssertEqual(store.pageKeys(.diary),[second,first])
        XCTAssertTrue(store.books.isEmpty)
        XCTAssertEqual(store.page(first).paperRatio,.story)
        XCTAssertEqual(store.page(second).paperRatio,.story)
        try store.deletePage(second)
        XCTAssertEqual(store.pageKeys(.diary),[first])
        XCTAssertFalse(store.canOpen(second))
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.pageKeys(.diary),[first])
        try reopened.restorePage(second)
        XCTAssertEqual(reopened.pageKeys(.diary),[second,first])
    }

    func testNightBatchFixedLayoutRetainsIdentityAndRelativeScale() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.appendBookPage(.diary)
        let a=try store.place(png(.red),original:nil,day:day,at:LayerPoint(x:0.3,y:0.3)).layer
        var b=try store.place(png(.blue),original:nil,day:day,at:LayerPoint(x:0.7,y:0.8)).layer
        b.scale=0.75
        try store.update(b,day:day)
        let source=store.displayPage(day)
        let result=try JournalFixedLayout.generate(source,ratio:.portrait)
        XCTAssertEqual(result.items.map(\.id),source.items.map(\.id))
        XCTAssertTrue(result.fitsPaper)
        let bounds=result.items.map{PaperBoardGeometry.occupied([$0])}
        XCTAssertFalse(bounds[0].intersects(bounds[1]))
        XCTAssertEqual(result.items[0].displayScale/result.items[1].displayScale,
                       source.items[0].displayScale/source.items[1].displayScale,accuracy:0.001)
        XCTAssertEqual(result.items.first?.id,a.id)
        try store.applyAutoLayout(result,source:source,day:day)
        XCTAssertEqual(store.displayPage(day),result)
    }


    func testHeroPhotoShapesApplyIndependentlyAndSurviveRebuild() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let originals=[try png(.red),try png(.blue)]
        let photos=try store.keepPhotos(originals,day:day)
        let source=store.displayPage(day)
        var shared=JournalRecipeGeometry.Settings()
        shared.shape = .circle
        var options=JournalFixedLayout.Options()
        options.composition = .hero
        options.photoStyle=shared
        options.individualPhotoShapes[photos[0].id] = .star
        store.beginHistory()
        try store.applyStyledAutoLayout(options,source:source,day:day)
        let saved=PersonalStore(root:root).page(day)
        XCTAssertEqual(saved.items.map(\.id),source.items.map(\.id))
        XCTAssertEqual(saved.items.map(\.displayPhotoShape),[.star,.circle])
        XCTAssertEqual(saved.items[0].layoutPhotoShapePinned,true)
        XCTAssertEqual(saved.items.map {store.bytes($0.sticker)},originals.map {Optional($0)})
        XCTAssertTrue(saved.fitsPaper)
        options.individualPhotoShapes=[:]
        options.photoStyle?.shape = .square
        let rebuilt=try JournalFixedLayout.arrange(saved,ratio:.portrait,options:options)
        XCTAssertEqual(rebuilt.items.map(\.displayPhotoShape),[.star,.square])
        options.releaseIndividualPhotoShapes.insert(photos[0].id)
        let inherited=try JournalFixedLayout.arrange(saved,ratio:.portrait,options:options)
        XCTAssertEqual(inherited.items.map(\.displayPhotoShape),[.square,.square])
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),source)
    }

    func testApprovedBookRatiosInheritAndPersist() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        for ratio in [JournalPaperRatio.story,.square,.portrait] {
            let first=try store.createBook(name:"Ratio "+ratio.rawValue,finish:.fine,ratio:ratio)
            let next=try store.appendBookPage(store.bookRef(first))
            XCTAssertEqual(store.page(first).paperRatio,ratio)
            XCTAssertEqual(store.page(next).paperRatio,ratio)
            let reopened=PersonalStore(root:root)
            XCTAssertEqual(reopened.page(next).paperRatio,ratio)
            XCTAssertEqual(reopened.supportsFullScreenPaging(reopened.bookRef(next)),ratio == .story)
        }
    }

    func testApprovedHorizontalFirstSweepIntent() {
        let start=CGPoint(x:40,y:40)
        XCTAssertEqual(StickerSweepIntent.classify(from:start,to:CGPoint(x:42,y:43)),.undecided)
        XCTAssertEqual(StickerSweepIntent.classify(from:start,to:CGPoint(x:70,y:43)),.selecting)
        XCTAssertEqual(StickerSweepIntent.classify(from:start,to:CGPoint(x:43,y:70)),.scrolling)
        XCTAssertEqual(StickerSweepIntent.classify(from:start,to:CGPoint(x:70,y:70)),.scrolling)
    }

    func testApprovedBatchOutlineIsAtomicAndDoesNotChangePage() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let first=try store.place(png(.red),original:nil,day:day,at:.center).layer
        let second=try store.place(png(.blue),original:nil,day:day,at:LayerPoint(x:0.2,y:0.2)).layer
        try store.saveCollectionOutline(first.sticker,appearance:WorkStickerAppearance(pattern:.solid,thickness:3))
        let before=store.displayPage(day)
        var patch=StickerOutlinePatch();patch.thickness=5
        let request=BatchStickerOutlineRequest(assets:[first.sticker,second.sticker])
        try store.applyBatchOutline(request,patch:patch,defaultWidth:2)
        XCTAssertEqual(store.dailySticker(first.sticker)?.receivedAppearance?.thickness,5)
        XCTAssertEqual(store.dailySticker(second.sticker)?.receivedAppearance?.thickness,5)
        XCTAssertEqual(store.displayPage(day),before)
        let snapshot=store.notebook
        XCTAssertThrowsError(try store.applyBatchOutline(BatchStickerOutlineRequest(assets:[first.sticker,"missing"]),patch:patch,defaultWidth:2))
        XCTAssertEqual(store.notebook,snapshot)
        XCTAssertEqual(PersonalStore(root:root).dailySticker(first.sticker)?.receivedAppearance?.thickness,5)
    }

    func testBackgroundImportKeepsPickerKindAndRejectsStillInLiveMode() async throws {
        let still=try png(.red)
        let provider=NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier:"public.png",visibility:.all) { completion in
            completion(still,nil)
            return nil
        }
        let request=PaperBackgroundImportRequest(day:"page-a",kind:.photo)
        XCTAssertEqual(request.kind,.photo)
        XCTAssertNotEqual(request.id,PaperBackgroundImportRequest(day:"page-a",kind:.live).id)
        let loaded=try await PaperBackgroundLoader.load(provider,kind:request.kind)
        XCTAssertEqual(loaded.still,still)
        XCTAssertNil(loaded.movie)
        do {
            _ = try await PaperBackgroundLoader.load(provider,kind:.live)
            XCTFail("A still image must not silently satisfy the Live picker")
        } catch PersonalStorageError.invalid {
            // Correct; the ordinary photo fallback must not run for Live.
        }
    }

    func testApprovedPaperBackgroundPermanentLibraryAndUndo() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=try store.createBook(name:"Background",finish:.fine)
        store.beginHistory()
        let data=try png(.orange)
        let picked = PickedPaperBackground(still: data, movie: nil)
        let framed = PaperBackgroundFraming(zoom: 2, x: 0.25, y: -0.5)
        XCTAssertThrowsError(try store.importPaperBackground(picked, day: day,
            framing: PaperBackgroundFraming(zoom: 5)))
        XCTAssertTrue(store.paperBackgroundAssets.isEmpty)
        XCTAssertNil(store.page(day).paperBackground)
        let asset=try store.importPaperBackground(picked,day:day,framing:framed)
        XCTAssertEqual(store.page(day).paperBackground,asset)
        XCTAssertEqual(store.page(day).backgroundFraming,framed)
        XCTAssertEqual(store.paperBackgroundAssets,[asset])
        XCTAssertEqual(store.bytes(asset.still),data)
        try store.undoEdit()
        XCTAssertNil(store.page(day).paperBackground)
        XCTAssertNil(store.page(day).backgroundFraming)
        XCTAssertEqual(store.paperBackgroundAssets,[asset])
        try store.redoEdit()
        XCTAssertEqual(PersonalStore(root:root).page(day).paperBackground,asset)
        XCTAssertEqual(PersonalStore(root:root).page(day).backgroundFraming,framed)
        XCTAssertEqual(PersonalStore(root:root).paperBackgroundAssets,[asset])
        XCTAssertFalse(PaperBackgroundAsset.validMovie(Data(repeating:0,count:40)))
    }

    func testBackgroundFramingFailedSaveRetainsSourceAndRetriesOnce() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let asset=try store.importPaperBackground(PickedPaperBackground(still:png(.orange),movie:nil),day:day)
        let source=store.displayPage(day)
        store.beginHistory()
        let target=PaperBackgroundFraming(zoom:2,x:0.3,y:-0.4)
        var draft=PageStyleDraft(source:source,selected:[])
        draft.frameBackground(target)
        let manifest=root.appendingPathComponent("Notebook.json"),saved=root.appendingPathComponent("Notebook.saved")
        let fm=FileManager.default
        try fm.moveItem(at:manifest,to:saved)
        try fm.createDirectory(at:manifest,withIntermediateDirectories:false)
        try Data([1]).write(to:manifest.appendingPathComponent("block-write"))
        let revision=store.manifestRevision
        XCTAssertThrowsError(try store.applyPageStyle(draft,day:day))
        XCTAssertEqual(store.manifestRevision,revision)
        XCTAssertEqual(store.displayPage(day),source)
        XCTAssertEqual(draft.page.backgroundFraming,target)
        XCTAssertFalse(store.canUndoEdit)
        try fm.removeItem(at:manifest);try fm.moveItem(at:saved,to:manifest)
        try store.applyPageStyle(draft,day:day)
        XCTAssertEqual(store.displayPage(day).paperBackground,asset)
        XCTAssertEqual(store.displayPage(day).backgroundFraming,target)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),source)
        XCTAssertFalse(store.canUndoEdit)
        try store.redoEdit()
        XCTAssertEqual(PersonalStore(root:root).displayPage(day).backgroundFraming,target)
    }

    func testBackgroundAndLiveReplacementRejectCorruptMediaWithoutChangingPage() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let original=try png(.red),incoming=try png(.green)
        let photo=try XCTUnwrap(store.keepPhotos([original],day:day).first)
        let movie=Data([0,0,0,8,102,116,121,112,0,0,0,8,109,111,111,118,0,0,0,9,109,100,97,116,1])
        let key=PersonalStore.digest(movie)
        let occupied=root.appendingPathComponent("Media").appendingPathComponent(key)
        try Data([1,2,3]).write(to:occupied)
        let before=store.notebook
        store.beginHistory()
        let picked=PickedPaperBackground(still:incoming,movie:movie)
        XCTAssertThrowsError(try store.importPaperBackground(picked,day:day))
        XCTAssertThrowsError(try store.keepLivePhotos([picked],day:day))
        XCTAssertThrowsError(try store.replacePhoto(incoming,objectID:photo.id,day:day,movie:movie))
        XCTAssertEqual(store.notebook,before)
        XCTAssertFalse(store.canUndoEdit)
        XCTAssertNil(store.bytes(PersonalStore.digest(incoming)))
        XCTAssertEqual(store.bytes(key),Data([1,2,3]))
        try FileManager.default.removeItem(at:occupied)
        let saved=try store.importPaperBackground(picked,day:day)
        XCTAssertNotNil(store.cachedThumbnail(saved.still,tier:.detail),
            "A saved Live background must have a still available before video decoding")
        XCTAssertEqual(store.paperBackgroundAssets.count,1)
        XCTAssertEqual(store.bytes(key),movie)
        try store.undoEdit()
        XCTAssertNil(store.displayPage(day).paperBackground)
        XCTAssertEqual(store.paperBackgroundAssets.count,1)
        XCTAssertFalse(store.canUndoEdit)
    }

    func testPaperBackgroundRemovalProtectsActiveDeletedAndHistoryPages() throws {
        let root=directory()
        defer{try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        try store.draft("Keep paper",day:day);try store.finish(day)
        let data=try png(.orange)
        let asset=try store.importPaperBackground(PickedPaperBackground(still:data,movie:nil),day:day)
        XCTAssertThrowsError(try store.removePaperBackground(asset))
        try store.deletePage(day)
        XCTAssertThrowsError(try store.removePaperBackground(asset))
        try store.restorePage(day)
        store.beginHistory()
        var reset=PageStyleDraft(source:store.displayPage(day),selected:[])
        reset.background(nil)
        try store.applyPageStyle(reset,day:day)
        XCTAssertNil(store.page(day).paperBackground)
        XCTAssertThrowsError(try store.removePaperBackground(asset))
        try store.undoEdit()
        XCTAssertEqual(store.page(day).paperBackground,asset)
        try store.redoEdit()
        store.endHistory()
        try store.removePaperBackground(asset)
        XCTAssertTrue(store.paperBackgroundAssets.isEmpty)
        XCTAssertEqual(store.bytes(asset.still),data,"Library removal must not immediately destroy media")
        XCTAssertTrue(PersonalStore(root:root).paperBackgroundAssets.isEmpty)
    }

    func testR6GradeBackupArchiveAndStaticWorkRoundTrip() throws {
        let root=directory(),restoredRoot=directory(),archiveRoot=directory()
        let file=directory().appendingPathExtension("momentsarchive")
        defer{for url in [root,restoredRoot,archiveRoot,file]{try? FileManager.default.removeItem(at:url)}}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let original=try png(.blue)
        var photo=try XCTUnwrap(store.keepPhotos([original],day:day).first)
        photo.photoGrade=ArtStudioColorGrade().adjusting(.temperature,23)
        photo.photoFilter=JournalPhotoFilter(preset:.warm,intensity:70)
        try store.update(photo,day:day)
        store.beginHistory()
        let before=store.displayPage(day)
        var grade=PageStyleDraft(source:before,selected:[])
        grade.grade(ArtStudioColorGrade().adjusting(.fade,30))
        try store.applyPageStyle(grade,day:day)
        let committed=store.displayPage(day)
        XCTAssertEqual(committed.items,before.items)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),before)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day),committed)
        store.endHistory()
        let restored=PersonalStore(root:restoredRoot)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.notebook,store.notebook)
        XCTAssertEqual(restored.bytes(photo.sticker),original)
        let (snapshot,media)=try store.archiveSnapshot()
        try PersonalArchive.export(snapshot,mediaDirectory:media,to:file)
        let archiveStore=PersonalStore(root:archiveRoot)
        guard case .archive(let payload)=try PersonalArchive.read(file,stagingIn:archiveRoot.appendingPathComponent("Media")) else{return XCTFail("Expected archive")}
        try archiveStore.commitArchive(payload)
        XCTAssertEqual(archiveStore.notebook,snapshot)
        XCTAssertEqual(archiveStore.bytes(photo.sticker),original)
        let work=try store.workSelection(pageKeys:[day])
        XCTAssertEqual(work.manifest.version,4)
        XCTAssertEqual(work.manifest.pages.first?.page.pageGrade,committed.pageGrade)
        XCTAssertEqual(work.manifest.pages.first?.page.items.first?.photoGrade,photo.photoGrade)
        XCTAssertEqual(work.manifest.pages.first?.page.items.first?.photoFilter,photo.photoFilter)
        XCTAssertEqual(work.manifest.pages.first?.page.items.first?.sticker,photo.sticker)
    }

    func testDuplicateDynamicImportKeepsTwoPlacementsButOneDailyRecord() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        var movie=Data()
        func atom(_ type:String,payload:[UInt8]=[]) {
            let size=UInt32(payload.count+8)
            movie.append(UInt8((size>>24)&0xff));movie.append(UInt8((size>>16)&0xff))
            movie.append(UInt8((size>>8)&0xff));movie.append(UInt8(size&0xff))
            movie.append(contentsOf:type.utf8);movie.append(contentsOf:payload)
        }
        atom("ftyp");atom("moov");atom("mdat",payload:[0])
        XCTAssertTrue(PaperBackgroundAsset.validMovie(movie))
        let still=try png(.brown),frames=[try png(.red),try png(.blue)]
        let result=DynamicStickerResult(frames:frames,still:still,movie:movie,fps:2)
        let movieKey=PersonalStore.digest(movie)
        let occupied=root.appendingPathComponent("Media").appendingPathComponent(movieKey)
        try Data([1,2,3]).write(to:occupied)
        let before=store.notebook
        XCTAssertThrowsError(try store.keepDynamicStickers([result,result],day:day))
        XCTAssertEqual(store.notebook,before)
        XCTAssertEqual(store.bytes(movieKey),Data([1,2,3]))
        XCTAssertNil(store.bytes(PersonalStore.digest(frames[0])))
        try FileManager.default.removeItem(at:occupied)
        let added=try store.keepDynamicStickers([result,result],day:day)
        XCTAssertEqual(added.count,2,"An explicit duplicate import creates two placements")
        XCTAssertEqual(store.displayPage(day).items.filter{$0.dynamicSticker != nil}.count,2)
        XCTAssertEqual(store.dailyRecords(day).count,1,"The same source is represented once in the daily collection")
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.displayPage(day),store.displayPage(day))
        XCTAssertEqual(reopened.dailyRecords(day).map{$0.id},store.dailyRecords(day).map{$0.id})
    }

    func testMixedExtractedLayoutKeepsSourceOrderMotionAndRejectsStaleCommit() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let baseline=store.displayPage(day)
        let movie=Data([0,0,0,8,102,116,121,112,0,0,0,8,109,111,111,118,0,0,0,9,109,100,97,116,1])
        let a=try png(.red),b=try png(.blue),c=try png(.green)
        let sourceA=try png(.brown),sourceB=try png(.yellow),sourceC=try png(.purple)
        let prepared:[JournalLayoutPreparedSticker]=[
            .still(original:sourceA,cutout:a),
            .motion(.init(frames:[b,try png(.cyan)],still:sourceB,movie:movie,fps:2)),
            .still(original:sourceC,cutout:c)
        ]
        store.beginHistory()
        let added=try store.commitImportedLayoutStickers(prepared,day:day,group:nil,expected:baseline)
        XCTAssertEqual(added.count,3)
        let page=store.displayPage(day)
        let group=try XCTUnwrap(added.first?.directLayoutGroup)
        let members=JournalDirectLayout.members(page,group:group)
        XCTAssertEqual(members.sorted{($0.directLayoutOrder ?? 0)<($1.directLayoutOrder ?? 0)}.map(\.sticker),
                       [a,b,c].map(PersonalStore.digest))
        XCTAssertEqual(members.filter{$0.dynamicSticker != nil}.count,1)
        let animated=try XCTUnwrap(members.first(where:{$0.dynamicSticker != nil}))
        XCTAssertEqual(animated.dynamicSticker?.sourceMovie,PersonalStore.digest(movie))
        XCTAssertEqual(store.bytes(PersonalStore.digest(movie)),movie)
        XCTAssertEqual(store.bytes(PersonalStore.digest(sourceB)),sourceB)
        XCTAssertThrowsError(try store.commitImportedLayoutStickers(prepared,day:day,group:group,expected:baseline))
        XCTAssertEqual(store.displayPage(day),page)
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.displayPage(day),page)
        XCTAssertEqual(reopened.bytes(PersonalStore.digest(movie)),movie)
    }

    func testExplicitOriginalFallbackAndExtractedStickerCommitTogetherWithUndo() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),baseline=store.displayPage(day)
        let red=try png(.red),blue=try png(.blue),green=try png(.green)
        store.beginHistory()
        let added=try store.commitImportedLayoutMedia([.sticker(.still(original:green,cutout:red)),
            .photo(.init(still:blue,movie:nil))],day:day,group:nil,expected:baseline)
        let committed=store.displayPage(day)
        XCTAssertEqual(added.count,2)
        XCTAssertEqual(added.map(\.sticker),[red,blue].map(PersonalStore.digest))
        XCTAssertEqual(added.map(\.isPhoto),[false,true])
        XCTAssertEqual(Set(added.compactMap(\.directLayoutGroup)).count,1)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day).items,baseline.items)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day),committed)
    }

    func testInvalidOriginalFallbackDoesNotWritePartialMixedBatch() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),baseline=store.displayPage(day)
        let original=try png(.green),cutout=try png(.red)
        let input:[JournalLayoutPreparedMedia]=[
            .sticker(.still(original:original,cutout:cutout)),
            .photo(.init(still:Data([0,1,2]),movie:nil))
        ]
        store.beginHistory()
        XCTAssertThrowsError(try store.commitImportedLayoutMedia(input,day:day,group:nil,expected:baseline))
        XCTAssertEqual(store.displayPage(day),baseline)
        XCTAssertNil(store.bytes(PersonalStore.digest(cutout)))
        XCTAssertNil(store.bytes(PersonalStore.digest(original)))
        XCTAssertFalse(store.canUndoEdit)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),baseline)
    }

    func testInvalidExtractedBatchDoesNotWritePartialPage() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),baseline=store.displayPage(day)
        let source=try png(.red),cutout=try png(.blue)
        let input:[JournalLayoutPreparedSticker]=[.still(original:source,cutout:cutout),.still(original:source,cutout:Data([0,1,2]))]
        XCTAssertThrowsError(try store.commitImportedLayoutStickers(input,day:day,group:nil,expected:baseline))
        XCTAssertEqual(store.displayPage(day),baseline)
        XCTAssertNil(store.bytes(PersonalStore.digest(cutout)))
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),baseline)
    }

    func testDynamicStickerProbeMatchesSubjectNotInstanceNumber() {
        let previous=CGRect(x:0.1,y:0.1,width:0.5,height:0.5)
        let near=CGRect(x:0.15,y:0.1,width:0.5,height:0.5)
        let far=CGRect(x:0.8,y:0.8,width:0.1,height:0.1)
        XCTAssertEqual(DynamicStickerFeasibility.matching([far,near],previous:previous),1)
        XCTAssertNil(DynamicStickerFeasibility.matching([far],previous:previous))
        XCTAssertEqual(DynamicStickerFeasibility.overlap(previous,previous),1)
    }

    func testNightBatchNewNotebookHasFixedPortraitPages() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        XCTAssertEqual(store.displayPage(PersonalDay.today).paperRatio,.story)
        let first=try store.createBook(name:"New",finish:.fine)
        let second=try store.appendBookPage(store.bookRef(first))
        XCTAssertEqual(store.page(first).paperRatio,.story)
        XCTAssertEqual(store.page(second).paperRatio,.story)
    }

    func testStoryDiaryDraftImportMixedSizesAndFullscreenEligibility() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        XCTAssertFalse(store.supportsFullScreenPaging(.diary))
        let key=try store.beginCreationDraft(in:.diary,day:PersonalDay.today)
        XCTAssertEqual(store.page(key).paperRatio,.story)
        try store.saveCreationDraft(key)
        XCTAssertTrue(store.supportsFullScreenPaging(.diary))
        let photo=try png(.blue)
        let imported=try store.createImportedPage([.init(still:photo,movie:nil)],in:.diary)
        XCTAssertEqual(store.page(imported.key).paperRatio,.story)
        XCTAssertTrue(store.supportsFullScreenPaging(.diary))
        let other=try store.appendBookPage(.diary)
        try store.applyPageRatio(.portrait,day:other)
        XCTAssertFalse(store.supportsFullScreenPaging(.diary))
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.page(other).paperRatio,.portrait)
        XCTAssertEqual(reopened.page(imported.key).paperRatio,.story)
        XCTAssertFalse(reopened.supportsFullScreenPaging(.diary))
        try reopened.deletePage(other)
        XCTAssertTrue(reopened.supportsFullScreenPaging(.diary))
    }

    func testDailyPreviewWindowPrioritizesSelectedAndBoundsMemory() {
        XCTAssertEqual(DailyPreviewWindow.indices(count:0,selected:0),[])
        XCTAssertEqual(DailyPreviewWindow.indices(count:1,selected:0),[0])
        XCTAssertEqual(DailyPreviewWindow.indices(count:12,selected:0),[0,1])
        XCTAssertEqual(DailyPreviewWindow.indices(count:12,selected:5),[5,4,6])
        XCTAssertEqual(DailyPreviewWindow.indices(count:12,selected:11),[11,10])
        XCTAssertEqual(DailyPreviewWindow.indices(count:12,selected:12),[])
        for selected in 0..<100 {
            let window=DailyPreviewWindow.indices(count:100,selected:selected)
            XCTAssertEqual(window.first,selected)
            XCTAssertLessThanOrEqual(window.count,3)
            XCTAssertEqual(Set(window).count,window.count)
            XCTAssertTrue(window.allSatisfy{(0..<100).contains($0)})
        }
    }

    private func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    private func png(_ color: UIColor) throws -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { renderer in
            color.setFill()
            renderer.cgContext.fill(CGRect(x: 3, y: 3, width: 18, height: 18))
        }
        return try XCTUnwrap(image.pngData())
    }

    func testCompositionApplyUndoReloadAndPreserveManualEdits() async throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let red=try store.place(png(.red),original:nil,day:day,at:.center).layer
        var blue=try store.place(png(.blue),original:nil,day:day,at:LayerPoint(x:0.5,y:0.45)).layer
        blue.locked=true
        try store.update(blue,day:day)
        try store.draft("Manual note",day:day)
        try store.finish(day)
        store.endHistory();store.beginHistory()
        let source=store.displayPage(day),notebook=store.notebook
        let metrics=try await JournalCompositionV3.prepare(source,store:store)
        let proposal=try JournalCompositionV3.proposal(source:source,day:day,metrics:metrics,style:nil,
            preset:.littleThings,paper:CompositionPaperStyle.preset(.littleThings))
        XCTAssertEqual(store.notebook,notebook,"Preview must not write")
        XCTAssertEqual(proposal.items.first(where:{$0.id==blue.id}),source.items.first(where:{$0.id==blue.id}))
        XCTAssertEqual(proposal.items.filter(\.hasMedia).map(\.id),source.items.filter(\.hasMedia).map(\.id))
        XCTAssertTrue(proposal.items.contains{$0.compositionGenerated==true})
        XCTAssertEqual(proposal.items.first(where:{$0.id==red.id})?.sticker,red.sticker)
        try store.applyComposition(proposal,source:source,day:day)
        let applied=store.displayPage(day)
        XCTAssertEqual(applied,proposal)
        XCTAssertThrowsError(try store.applyComposition(proposal,source:source,day:day))
        XCTAssertEqual(store.displayPage(day),applied)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),source)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day),applied)
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.displayPage(day),applied)
        var generated=try XCTUnwrap(applied.items.first(where:{$0.compositionGenerated==true && $0.isText}))
        generated.content="My title"
        try store.update(generated,day:day)
        let edited=store.displayPage(day)
        XCTAssertNotEqual(edited.items.first(where:{$0.id==generated.id})?.compositionGenerated,true)
        let next=try JournalCompositionV3.proposal(source:edited,day:day,metrics:metrics,style:nil,
            preset:.foodDiary,paper:CompositionPaperStyle.preset(.foodDiary))
        XCTAssertEqual(next.items.first(where:{$0.id==generated.id})?.content,"My title")
        let beforeRecipe=try XCTUnwrap(edited.items.first(where:{$0.id==red.id}))
        let afterRecipe=try XCTUnwrap(next.items.first(where:{$0.id==red.id}))
        XCTAssertEqual(afterRecipe.resolvedLocalStyle,beforeRecipe.resolvedLocalStyle)
        try store.applyComposition(next,source:edited,day:day)
        XCTAssertEqual(store.displayPage(day),next)
    }

    func testCompositionAsyncPreviewAndBackupVersion() async throws {
        let root=directory(),receiverRoot=directory()
        defer {try? FileManager.default.removeItem(at:root);try? FileManager.default.removeItem(at:receiverRoot)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        for color in [UIColor.red,.blue,.green,.orange] {
            _=try store.place(png(color),original:nil,day:day,at:.center)
        }
        let source=store.displayPage(day),metrics=try await JournalCompositionV3.prepare(source,store:store)
        let paper=CompositionPaperStyle.preset(.slowDays)
        let synchronous=try JournalCompositionV3.proposal(source:source,day:day,metrics:metrics,style:nil,preset:.slowDays,paper:paper,decorations:false)
        let asynchronous=try await JournalCompositionV3.previewProposal(source:source,day:day,metrics:metrics,style:nil,preset:.slowDays,paper:paper,decorations:false)
        XCTAssertEqual(asynchronous,synchronous)
        XCTAssertEqual(store.displayPage(day),source)
        try store.applyComposition(asynchronous,source:source,day:day)
        let data=try store.backup(),backup=try JSONDecoder().decode(PersonalBackup.self,from:data)
        XCTAssertTrue(backup.notebook.requiresEditorReader)
        XCTAssertEqual(backup.version,8)
        XCTAssertEqual(PersonalArchive.compositionMagic,Data("MOMENTS6\n".utf8))
        let receiver=PersonalStore(root:receiverRoot)
        let unsupported=try JSONEncoder().encode(PersonalBackup(version:4,notebook:backup.notebook,media:backup.media))
        XCTAssertThrowsError(try receiver.restore(unsupported),"Composition fields must not be accepted under a v4 envelope")
        try receiver.restore(data)
        XCTAssertEqual(receiver.displayPage(day),asynchronous)
        let selection=try store.workSelection(pageKeys:[day])
        XCTAssertEqual(selection.manifest.version,4)
        XCTAssertEqual(selection.manifest.minimumReader,4)
        XCTAssertFalse(MomentsSchema.acceptsWork(3,minimumReader:3,extendedPage:true,editor:true))
    }

    func testLibraryOnlyBatchDoesNotWriteJournalAndPreservesExistingMetadata() async throws {
        let root=directory(),workspace=directory()
        defer { try? FileManager.default.removeItem(at:root);try? FileManager.default.removeItem(at:workspace) }
        try FileManager.default.createDirectory(at:workspace,withIntermediateDirectories:true)
        let store=PersonalStore(root:root)
        let day=PersonalDay.today
        let a=try store.createCollection(name:"A"),b=try store.createCollection(name:"B")
        let redBytes=try png(.red),originalBytes=try png(.brown)
        let placed=try store.place(redBytes,original:originalBytes,day:day,at:.center)
        let key=placed.layer.sticker
        try store.renameSticker(key,name:"Original name")
        try store.assignCollection([key],to:a)
        store.endHistory()
        let before=store.notebook
        let original=workspace.appendingPathComponent("original"),red=workspace.appendingPathComponent("red.png"),blue=workspace.appendingPathComponent("blue.png")
        try png(.white).write(to:original);try redBytes.write(to:red);try png(.blue).write(to:blue)
        let source=JournalBatchSource(original:original,cutouts:[red,blue,red])
        let receipt=try await store.collectExtractedBatch([source,source],day:day,workspace:workspace,collection:b)
        XCTAssertEqual(receipt.processed,2)
        XCTAssertEqual(receipt.collected,1)
        XCTAssertTrue(receipt.layers.isEmpty)
        XCTAssertEqual(store.notebook.pages,before.pages)
        XCTAssertEqual(store.notebook.drafts,before.drafts)
        XCTAssertFalse(store.canUndoEdit)
        let originalSticker=try XCTUnwrap(store.notebook.stickers[key])
        XCTAssertEqual(originalSticker.collectionID,b)
        XCTAssertEqual(originalSticker.name,"Original name")
        XCTAssertEqual(originalSticker.sourcePhoto,before.stickers[key]?.sourcePhoto)
        XCTAssertEqual(originalSticker.lastUsed,before.stickers[key]?.lastUsed)
        let added=try XCTUnwrap(store.notebook.stickers.values.first { $0.id != key })
        XCTAssertEqual(added.collectionID,b)
        XCTAssertNil(added.lastUsed)
        XCTAssertEqual(store.bytes(try XCTUnwrap(added.sourcePhoto)),try Data(contentsOf:original))
        XCTAssertEqual(PersonalStore(root:root).notebook,store.notebook)
        let all=try await store.collectExtractedBatch([source],day:day,workspace:workspace,collection:nil)
        XCTAssertEqual(all.collected,0)
        XCTAssertEqual(store.notebook.stickers[key]?.collectionID,b)
        _=try await store.collectExtractedBatch([source],day:day,workspace:workspace,collection:nil,assignDefault:true)
        XCTAssertTrue(store.notebook.stickers.values.allSatisfy { $0.collectionID==nil })
        try store.assignCollection([key],to:a)
        _=try await store.collectSticker(bitmap:nil,original:nil,key:key,day:day,collection:nil,assignDefault:true)
        XCTAssertNil(store.notebook.stickers[key]?.collectionID)
        XCTAssertEqual(store.notebook.pages,before.pages)
    }

    func testDailyBatchRecoveryRetriesOnlyFailedAndEmptySourcesInOriginalOrder() {
        var recovery=DailyBatchRecovery()
        recovery.foundNoSubject(3)
        recovery.didFail(1)
        recovery.foundNoSubject(1)
        recovery.foundNoSubject(3)
        recovery.didFail(4)
        XCTAssertEqual(recovery.retryIndices,[1,3,4])
        XCTAssertEqual(recovery.failed,[1,4])
        XCTAssertEqual(recovery.empty,[3])
        let captured=Date(timeIntervalSince1970:1_700_000_000)
        let draft=DailyCaptureDraft(day:PersonalDay.today,cameraData:Data([1,2,3]),capturedAt:captured)
        XCTAssertNil(draft.retryDraft(indices:[2]))
        let retry=draft.retryDraft(indices:[0,0])
        XCTAssertEqual(retry?.count,1)
        XCTAssertEqual(retry?.day,draft.day)
        XCTAssertEqual(retry?.capturedAt,captured)
        XCTAssertEqual(retry?.cameraData,draft.cameraData)
        XCTAssertNotEqual(retry?.id,draft.id)
    }

    func testDailyReferencesDeduplicateBySourceAndDayPreserveMediaAndGenerateExplicitly() async throws {
        let root = directory(), workspace = directory(), restoredRoot = directory()
        defer { for url in [root, workspace, restoredRoot] { try? FileManager.default.removeItem(at: url) } }
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        let store = PersonalStore(root: root)
        let day = PersonalDay.today
        let previous = PersonalDay.key(try XCTUnwrap(PersonalDay.calendar.date(byAdding: .day, value: -1, to: .now)))
        let original = workspace.appendingPathComponent("original"), cutout = workspace.appendingPathComponent("cutout")
        try png(.white).write(to: original); try png(.red).write(to: cutout)
        let source = JournalBatchSource(original: original, cutouts: [cutout,cutout],
            metadata: DailyPhotoMetadata(capturedAt: Date(timeIntervalSince1970: 1_700_000_000)))
        let first = try await store.collectExtractedBatch([source], day: day, workspace: workspace, collection: nil, recordDaily: true)
        XCTAssertEqual(first.dailyAdded,1); XCTAssertTrue(store.notebook.pages.isEmpty)
        // A fresh workspace mirrors the real retry session.
        try FileManager.default.removeItem(at: workspace.appendingPathComponent("hashed"))
        let retry = try await store.collectExtractedBatch([source], day: day, workspace: workspace, collection: nil, recordDaily: true)
        XCTAssertEqual(retry.dailyAdded,0)
        try FileManager.default.removeItem(at: workspace.appendingPathComponent("hashed"))
        let earlier = try await store.collectExtractedBatch([source], day: previous, workspace: workspace, collection: nil, recordDaily: true)
        XCTAssertEqual(earlier.dailyAdded,1)
        XCTAssertEqual(store.nearestDailyDate(previous,direction:1),day)
        XCTAssertEqual(store.nearestDailyDate(day,direction:-1),previous)
        XCTAssertNil(store.nearestDailyDate(day,direction:1))
        XCTAssertNil(store.nearestDailyDate(previous,direction:-1))
        XCTAssertEqual(store.notebook.stickers.count,1)
        XCTAssertEqual(store.dailyRecords(day).first?.metadata.capturedAt, source.metadata?.capturedAt)
        XCTAssertTrue(store.notebook.pages.isEmpty)
        let record = try XCTUnwrap(store.dailyRecords(day).first)
        try store.setDailyPlace(record.id,name:"Shenzhen")
        XCTAssertEqual(store.dailyRecords(day).first?.metadata.place,"Shenzhen")
        XCTAssertNil(store.dailyRecords(previous).first?.metadata.place)
        let captureBackup=try store.backup()
        XCTAssertEqual(try JSONDecoder().decode(PersonalBackup.self,from:captureBackup).version,4)
        try store.createDailyJournal(day, ids: [record.id])
        let dailyBackup=try JSONDecoder().decode(PersonalBackup.self,from:store.backup())
        XCTAssertTrue(dailyBackup.notebook.requiresEditorReader)
        XCTAssertEqual(dailyBackup.version,8)
        XCTAssertEqual(store.page(day).paperRatio,.story)
        try store.setDailyPlace(record.id,name:"",removeLocation:true)
        XCTAssertNil(store.dailyRecords(day).first?.metadata.place)
        XCTAssertEqual(store.page(day).layers.count,1)
        XCTAssertThrowsError(try store.createDailyJournal(day, ids: []))
        XCTAssertEqual(store.page(day).layers.count,1)
        let originalDiary=store.page(day)
        let bookFirst=try store.createBook(name:"Daily works",finish:.fine)
        guard case .notebook(let bookID,_)?=PageRef(key:bookFirst) else {return XCTFail("Expected notebook")}
        let beforeInvalid=store.notebook
        XCTAssertThrowsError(try store.createDailyJournal(day,ids:[UUID()],bookID:bookID))
        XCTAssertThrowsError(try store.createDailyJournal(day,ids:[record.id],bookID:UUID()))
        XCTAssertEqual(store.notebook,beforeInvalid)
        let generated=try store.createDailyJournal(day,ids:[record.id],bookID:bookID)
        XCTAssertNotEqual(generated,bookFirst)
        XCTAssertEqual(store.pageKeys(.custom(bookID)).count,2)
        XCTAssertEqual(store.page(generated).paperRatio,.story)
        XCTAssertEqual(store.page(generated).layers.count,1)
        XCTAssertNotEqual(store.page(generated).layers.first?.id,originalDiary.layers.first?.id)
        XCTAssertEqual(store.page(day),originalDiary)
        let appearance=WorkStickerAppearance(pattern:.dash,color:JournalRGB(r:0.3,g:0.5,b:0.4),thickness:4,gap:2)
        try store.saveCollectionOutline(record.asset,appearance:appearance)
        try store.removeSticker(record.asset)
        XCTAssertNil(store.notebook.stickers[record.asset])
        XCTAssertEqual(store.dailySticker(record.asset)?.receivedAppearance,appearance)
        // Daily-only detail edits must not implicitly restore the collection
        // or modify any of the already committed page snapshots.
        try store.resetCollectionListStyle(record.asset)
        XCTAssertNil(store.dailySticker(record.asset)?.receivedAppearance)
        XCTAssertNil(store.dailySticker(record.asset)?.listBackdrop)
        XCTAssertNil(store.notebook.stickers[record.asset])
        try store.setCollectionBackdrop(record.asset,backdrop:.sage)
        try store.saveCollectionOutline(record.asset,appearance:appearance)
        try store.saveSharePreferences(record.asset,preferences:.init())
        try store.saveStickerSourceFraming(record.asset,framing:.initial)
        XCTAssertEqual(store.dailySticker(record.asset)?.listBackdrop,.sage)
        XCTAssertEqual(store.dailySticker(record.asset)?.receivedAppearance,appearance)
        XCTAssertNil(store.notebook.stickers[record.asset])
        XCTAssertEqual(store.page(day),originalDiary)
        XCTAssertEqual(store.page(generated).layers.count,1)
        XCTAssertThrowsError(try store.resetCollectionListStyle("nonexistent"))
        XCTAssertEqual(try store.workSelection(stickerIDs:[record.asset]).manifest.stickers.first?.appearance,appearance)
        XCTAssertEqual(store.dailyRecords(day).count,1)
        XCTAssertTrue(PersonalStore.referencedKeys(store.notebook).contains(record.asset))
        let restored = PersonalStore(root: restoredRoot)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.dailyRecords(day),store.dailyRecords(day))
        XCTAssertEqual(restored.dailySticker(record.asset)?.receivedAppearance,appearance)
        XCTAssertEqual(restored.dailySticker(record.asset)?.listBackdrop,.sage)
        XCTAssertNil(restored.notebook.stickers[record.asset])
        XCTAssertEqual(try restored.restoreDailySticker(record.asset).receivedAppearance,appearance)
        XCTAssertEqual(restored.notebook.stickers[record.asset]?.listBackdrop,.sage)
        XCTAssertNil(restored.notebook.retainedDailyStickers?[record.asset])
        try restored.removeDailyRecords([record.id])
        XCTAssertTrue(restored.dailyRecords(day).isEmpty)
        XCTAssertEqual(restored.page(day).layers.count,1)
        XCTAssertEqual(restored.dailyRecords(previous).count,1)
    }

    func testLibraryOnlyBatchInvalidDestinationAndCancelAreAtomic() async throws {
        let root=directory(),workspace=directory()
        defer { try? FileManager.default.removeItem(at:root);try? FileManager.default.removeItem(at:workspace) }
        try FileManager.default.createDirectory(at:workspace,withIntermediateDirectories:true)
        let store=PersonalStore(root:root)
        let original=workspace.appendingPathComponent("original"),red=workspace.appendingPathComponent("red.png")
        try png(.white).write(to:original);try png(.red).write(to:red)
        let source=JournalBatchSource(original:original,cutouts:[red])
        let before=store.notebook
        do {
            _=try await store.collectExtractedBatch([source],day:PersonalDay.today,workspace:workspace,collection:UUID())
            XCTFail("Unknown collection cannot commit")
        } catch {}
        let invalid=JournalBatchSource(original:original,cutouts:[red,workspace.appendingPathComponent("missing")])
        do {
            _=try await store.collectExtractedBatch([invalid],day:PersonalDay.today,workspace:workspace,collection:nil)
            XCTFail("Partial media cannot commit")
        } catch {}
        let task=Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await store.collectExtractedBatch([source],day:PersonalDay.today,workspace:workspace,collection:nil)
        }
        do { _=try await task.value;XCTFail("Cancelled collection cannot commit") }
        catch is CancellationError {}
        XCTAssertEqual(store.notebook,before)
        XCTAssertEqual(PersonalStore(root:root).notebook,before)
        let collected=try await store.collectExtractedBatch([source],day:PersonalDay.today,workspace:workspace,collection:nil)
        XCTAssertEqual(collected.processed,1)
        XCTAssertEqual(collected.collected,1)
        XCTAssertTrue(collected.layers.isEmpty)
        XCTAssertTrue(store.notebook.pages.isEmpty)
        XCTAssertTrue(store.notebook.drafts.isEmpty)
        XCTAssertEqual(store.notebook.stickers.count,1)
        XCTAssertEqual(PersonalStore(root:root).notebook,store.notebook)
    }

    func testSweepSegmentAcrossRowsAndReverseDoesNotToggleTwice() {
        let frames=["a":CGRect(x:0,y:0,width:40,height:40),"b":CGRect(x:50,y:0,width:40,height:40),
                    "c":CGRect(x:100,y:0,width:40,height:40),"d":CGRect(x:100,y:50,width:40,height:40),
                    "e":CGRect(x:100,y:100,width:40,height:40),"off":CGRect(x:100,y:180,width:40,height:40)]
        let visible=CGRect(x:0,y:0,width:150,height:150)
        var sweep=StickerSweepSession(initial:["existing"],start:"a")
        sweep.traverse(from:CGPoint(x:20,y:20),to:CGPoint(x:120,y:20),frames:frames,viewport:visible)
        sweep.traverse(from:CGPoint(x:120,y:20),to:CGPoint(x:120,y:200),frames:frames,viewport:visible)
        sweep.traverse(from:CGPoint(x:120,y:120),to:CGPoint(x:120,y:20),frames:frames,viewport:visible)
        XCTAssertEqual(sweep.selected,["existing","a","b","c","d","e"])
        var remove=StickerSweepSession(initial:sweep.selected,start:"e")
        remove.traverse(from:CGPoint(x:120,y:120),to:CGPoint(x:120,y:20),frames:frames,viewport:visible)
        remove.traverse(from:CGPoint(x:120,y:20),to:CGPoint(x:20,y:20),frames:frames,viewport:visible)
        XCTAssertEqual(remove.selected,["existing"])
    }

    func testSweepRefreshNewVisibleFrameAndCancelRestoresInitialSelection() {
        let sweep=StickerSweepController()
        sweep.viewport=CGRect(x:0,y:0,width:120,height:100)
        _=sweep.updateFrames(["one":CGRect(x:0,y:40,width:60,height:60)])
        XCTAssertEqual(sweep.begin(CGPoint(x:30,y:80),selected:["previous"]),["previous","one"])
        XCTAssertEqual(sweep.updateFrames(["two":CGRect(x:0,y:45,width:60,height:55)]),["previous","one","two"])
        XCTAssertEqual(sweep.cancel(),["previous"])
        XCTAssertTrue(sweep.suppressTap)
        sweep.freshTouch()
        XCTAssertFalse(sweep.suppressTap)
        XCTAssertFalse(sweep.active)
    }

    func testSweepReverseUsesTouchDownIdentityDuringFrameRefresh() {
        let sweep=StickerSweepController()
        sweep.viewport=CGRect(x:0,y:0,width:120,height:100)
        let a=CGRect(x:0,y:0,width:45,height:45),b=CGRect(x:55,y:0,width:45,height:45)
        _=sweep.updateFrames(["a":a,"b":b])
        let start=CGPoint(x:75,y:20)
        let key=sweep.key(at:start)
        XCTAssertEqual(key,"b")
        // The first tile's position changes before threshold crossing.
        _=sweep.updateFrames(["a":b,"b":a])
        XCTAssertEqual(sweep.begin(start,selected:["a","b"],startKey:key),["a"])
        XCTAssertEqual(sweep.move(CGPoint(x:20,y:20)),[])
        sweep.finish()
        XCTAssertFalse(sweep.active)
    }

    func testVirtualDefaultDoesNotMatchNamedCollectionsAndTimeSortIsStable() {
        let named=UUID(),scope=StickerLibraryScope.defaultID
        XCTAssertTrue(StickerLibraryScope.matches(nil,scope:scope))
        XCTAssertFalse(StickerLibraryScope.matches(named,scope:scope))
        XCTAssertTrue(StickerLibraryScope.matches(named,scope:nil))
        let older=PersonalSticker(id:"b",sourcePhoto:nil,day:PersonalDay.today,created:Date(timeIntervalSince1970:1))
        let newer=PersonalSticker(id:"a",sourcePhoto:nil,day:PersonalDay.today,created:Date(timeIntervalSince1970:2))
        let tied=PersonalSticker(id:"c",sourcePhoto:nil,day:PersonalDay.today,created:newer.created)
        XCTAssertEqual([tied,older,newer].sorted { StickerLibraryScope.ordered($0,$1,oldestFirst:false) }.map(\.id),["a","c","b"])
        XCTAssertEqual([tied,older,newer].sorted { StickerLibraryScope.ordered($0,$1,oldestFirst:true) }.map(\.id),["b","a","c"])
    }

    func testExtractedBatchAtomicDedupAndUndoKeepsLibrary() async throws {
        let root = directory(), workspace = directory()
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: workspace) }
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        let store = PersonalStore(root: root)
        let day = try store.createBook(name: "Batch", finish: .fine)
        let original = workspace.appendingPathComponent("original")
        let red = workspace.appendingPathComponent("red.png")
        let blue = workspace.appendingPathComponent("blue.png")
        try png(.white).write(to: original)
        let redBytes = try png(.red)
        try redBytes.write(to: red)
        try png(.blue).write(to: blue)
        let previous = try store.place(redBytes, original: png(.brown), day: day, at: .center)
        try store.renameSticker(previous.layer.sticker, name: "Preserve")
        let before = store.notebook
        store.beginHistory()
        let invalid = JournalBatchSource(original: original, cutouts: [red, workspace.appendingPathComponent("missing")])
        do {
            _ = try await store.placeExtractedBatch([invalid], day: day, workspace: workspace)
            XCTFail("Invalid batch must not commit")
        } catch {}
        XCTAssertEqual(store.notebook, before)
        let valid = JournalBatchSource(original: original, cutouts: [red, blue, red])
        let receipt = try await store.placeExtractedBatch([valid, valid], day: day, workspace: workspace)
        XCTAssertEqual(receipt.layers.count, 2)
        XCTAssertEqual(receipt.collected, 1)
        XCTAssertEqual(store.page(day).layers.count, 3)
        XCTAssertEqual(store.notebook.stickers.count, 2)
        XCTAssertEqual(store.notebook.stickers[previous.layer.sticker]?.name, "Preserve")
        XCTAssertTrue(receipt.layers.allSatisfy { $0.sourcePhoto != nil })
        XCTAssertEqual(Set(receipt.layers.map(\.id)).count, 2)
        XCTAssertTrue(store.canUndoEdit)
        try store.undoEdit()
        XCTAssertEqual(store.page(day).layers, before.pages[day]?.layers ?? [])
        XCTAssertEqual(store.notebook.stickers.count, 2)
        try store.redoEdit()
        XCTAssertEqual(store.page(day).layers.count, 3)
        let reopened = PersonalStore(root: root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.page(day).layers.count, 3)
        XCTAssertEqual(reopened.notebook.stickers.count, 2)
    }

    func testBatchExtractionInvalidInputAndCancelledCommitLeaveJournalUnchanged() async throws {
        let root = directory(), workspace = directory()
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: workspace) }
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        let store = PersonalStore(root: root)
        let day = try store.createBook(name: "Vision failure", finish: .fine)
        let before = store.notebook
        do {
            _ = try await JournalSubjectLiftService.extractAll(Data([0, 1, 2]), into: workspace.appendingPathComponent("invalid"))
            XCTFail("Malformed photo must fail before any commit")
        } catch JournalLiftError.invalidPhoto {}
        XCTAssertEqual(store.notebook, before)
        let original = workspace.appendingPathComponent("original")
        let cutout = workspace.appendingPathComponent("cutout.png")
        try png(.white).write(to: original)
        try png(.red).write(to: cutout)
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await store.placeExtractedBatch([JournalBatchSource(original: original, cutouts: [cutout])], day: day, workspace: workspace)
        }
        do {
            _ = try await task.value
            XCTFail("A cancelled batch must not commit")
        } catch is CancellationError {}
        XCTAssertEqual(store.notebook, before)
        XCTAssertEqual(PersonalStore(root: root).notebook, before)
    }

    func testDistinctBatchSourcesKeepTheirOriginalsAcrossRestart() async throws {
        let root = directory(), workspace = directory()
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: workspace) }
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        let store = PersonalStore(root: root)
        let day = try store.createBook(name: "Two sources", finish: .fine)
        let a = workspace.appendingPathComponent("a"), b = workspace.appendingPathComponent("b")
        let red = workspace.appendingPathComponent("red.png"), blue = workspace.appendingPathComponent("blue.png")
        let aBytes = try png(.white), bBytes = try png(.brown)
        try aBytes.write(to: a); try bBytes.write(to: b)
        try png(.red).write(to: red); try png(.blue).write(to: blue)
        store.beginHistory()
        let receipt = try await store.placeExtractedBatch([
            JournalBatchSource(original: a, cutouts: [red]),
            JournalBatchSource(original: b, cutouts: [blue])
        ], day: day, workspace: workspace)
        XCTAssertEqual(receipt.layers.count, 2)
        XCTAssertEqual(receipt.collected, 2)
        XCTAssertEqual(store.notebook.stickers.count, 2)
        let reopened = PersonalStore(root: root)
        XCTAssertEqual(reopened.page(day).layers.count, 2)
        XCTAssertTrue(reopened.page(day).photos.isEmpty, "No raw photo is placed by Add stickers")
        let sourceBytes = try reopened.page(day).layers.map { try XCTUnwrap(reopened.bytes(try XCTUnwrap($0.sourcePhoto))) }
        XCTAssertEqual(Set(sourceBytes), Set([aBytes, bBytes]))
        try store.undoEdit()
        XCTAssertTrue(store.page(day).layers.isEmpty)
        XCTAssertEqual(store.notebook.stickers.count, 2)
    }

    func testCustomBooksShareEditorStoreAndKeepDailyDateIndexSeparate() throws {
        let root = directory(), other = directory()
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: other) }
        let store = PersonalStore(root: root)
        let today = PersonalDay.today
        try store.draft("Daily original", day: today)
        try store.finish(today)
        let key = try store.createBook(name: "Coffee days", finish: .rough)
        let book = store.bookRef(key)
        XCTAssertTrue(PageRef.isCustom(key))
        XCTAssertEqual(store.visibleDays, [today])
        XCTAssertEqual(store.pageKeys(book), [key])
        XCTAssertFalse(store.page(key).hasContent)
        try store.draft("Espresso", day: key)
        try store.finish(key)
        let placed = try store.place(png(.brown), original: png(.white), day: key, at: .center)
        let second = try store.appendBookPage(book, copying: key)
        try store.renamePage(second, name: "Favorites")
        try store.reorderPage(second, delta: -1)
        XCTAssertEqual(store.pageKeys(book), [second, key])
        XCTAssertEqual(store.pageLabel(second), "Favorites")
        XCTAssertEqual(store.page(second).layers.first?.sticker, placed.layer.sticker)
        XCTAssertNotEqual(store.page(second).layers.first?.id, placed.layer.id)
        try store.deletePage(key)
        XCTAssertEqual(store.pageKeys(book), [second])
        try PersonalStore.validateNotebook(store.notebook)
        let reopened = PersonalStore(root: root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.text(today), "Daily original")
        XCTAssertEqual(reopened.pageKeys(book), [second])
        try reopened.restorePage(key)
        XCTAssertEqual(reopened.pageKeys(book), [second, key])
        guard case .custom(let id) = book else { return XCTFail("Expected custom book") }
        try reopened.archiveBook(id, archived: true)
        XCTAssertTrue(reopened.books.isEmpty)
        XCTAssertFalse(reopened.canOpen(key))
        let restored = PersonalStore(root: other)
        try restored.restore(reopened.backup())
        XCTAssertEqual(restored.archivedBooks.first?.id, id)
        try restored.archiveBook(id, archived: false)
        XCTAssertEqual(restored.pageKeys(book), [second, key])
        XCTAssertEqual(restored.text(key), "Espresso")
        XCTAssertNotNil(restored.bytes(placed.layer.sticker))
        XCTAssertEqual(restored.visibleDays, [today])
        XCTAssertThrowsError(try restored.draft("Invalid", day: PageRef.notebook(bookID: UUID(), pageID: UUID()).key))
    }

    func testNamedNotebookWithBlankSecondPageReopensAfterJump() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root)
        let first = try store.createBook(name: "Coffee days", finish: .fine)
        let ref = store.bookRef(first)
        try store.draft("Espresso", day: first)
        try store.finish(first)
        let second = try store.appendBookPage(ref)
        try store.finish(second)
        try store.rememberPage(first)
        try PersonalStore.validateNotebook(store.notebook)
        let reopened = PersonalStore(root: root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.bookName(ref), "Coffee days")
        XCTAssertEqual(reopened.pageKeys(ref), [first, second])
        XCTAssertEqual(reopened.lastPage(ref), first)
        XCTAssertEqual(reopened.text(first), "Espresso")
        XCTAssertFalse(reopened.displayPage(second).hasContent)
        XCTAssertTrue(reopened.canOpen(second))
    }

    func testWholePageMovePreservesIdentityMediaAndSourceOrigin() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root)
        let key = try store.createBook(name: "First", finish: .rough)
        let other = try store.createBook(name: "Second", finish: .fine)
        guard case .custom(let id) = store.bookRef(other) else { return XCTFail("Expected book") }
        let placement = try store.place(png(.brown), original: png(.white), day: key, at: .center)
        try store.renamePage(key, name: "Favorite")
        let original = store.displayPage(key)
        let moved = try store.moveBookPage(key, to: id)
        XCTAssertFalse(store.canOpen(key))
        XCTAssertTrue(store.canOpen(moved))
        XCTAssertEqual(store.pageLabel(moved), "Favorite")
        XCTAssertEqual(store.displayPage(moved), original)
        XCTAssertEqual(store.notebook.stickers[placement.layer.sticker]?.day, moved)
        XCTAssertEqual(store.pageKeys(.custom(id)), [other, moved])
        try PersonalStore.validateNotebook(store.notebook)
        XCTAssertNil(PersonalStore(root: root).openingError)
    }

    func testNotebookDensityClampsAndChoosesVisiblePinchFocus() {
        XCTAssertEqual(NotebookDensity.next(1, magnification: 1.5), 1)
        XCTAssertEqual(NotebookDensity.next(2, magnification: 0.7), 3)
        XCTAssertEqual(NotebookDensity.next(4, magnification: 0.6), 4)
        XCTAssertEqual(NotebookDensity.next(3, magnification: 1.3), 2)
        XCTAssertEqual(NotebookDensity.next(3, magnification: 1.0), 3)
        let frames = ["a": CGRect(x: 0, y: 0, width: 90, height: 120),
                      "b": CGRect(x: 100, y: 0, width: 90, height: 120),
                      "offscreen": CGRect(x: 0, y: 500, width: 90, height: 120)]
        XCTAssertEqual(NotebookDensity.focalKey(frames, point: CGPoint(x: 150, y: 50),
                                                viewport: CGRect(x: 0, y: 0, width: 200, height: 300)), "b")
    }

    func testNotebookPinchPreviewAndThumbnailTier() {
        XCTAssertEqual(NotebookDensity.next(2, magnification: .nan), 2)
        XCTAssertEqual(NotebookDensity.next(3, magnification: 0), 3)
        XCTAssertEqual(NotebookDensity.feedbackScale(2, magnification: 1), 1)
        XCTAssertEqual(NotebookDensity.feedbackScale(2, magnification: 4), 1.16, accuracy: 0.001)
        XCTAssertEqual(NotebookDensity.feedbackScale(4, magnification: 0.1), 0.965, accuracy: 0.001)
        let frames = ["wide": CGRect(x: 0, y: 0, width: 180, height: 100),
                      "narrow": CGRect(x: 184, y: 0, width: 12, height: 100)]
        XCTAssertEqual(NotebookDensity.focalKey(frames, point: CGPoint(x: 179, y: 50),
            viewport: CGRect(x: 0, y: 0, width: 200, height: 100)), "wide")
        XCTAssertTrue(NotebookDensity.usesSmallPreview(logicalSize: CGSize(width: 100, height: 150),
            boardUnit: 0.8, displayScale: 1))
        XCTAssertFalse(NotebookDensity.usesSmallPreview(logicalSize: CGSize(width: 100, height: 150),
            boardUnit: 0.8, displayScale: 3))
    }

    func testNotebookSearchRetainsRawDateAndPerBookPageNumbers() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root)
        let today = PersonalDay.today
        try store.draft("Daily coffee", day: today)
        try store.finish(today)
        let first = try store.createBook(name: "Coffee", finish: .fine)
        let second = try store.appendBookPage(store.bookRef(first))
        let other = try store.createBook(name: "Travel", finish: .fine)
        XCTAssertEqual(store.searchDays(today), [today])
        XCTAssertEqual(Set(store.searchDays("Page 1")), Set([first, other]))
        XCTAssertEqual(store.searchDays("Page 2"), [second])
        try store.renamePage(second, name: "Espresso")
        XCTAssertEqual(store.searchDays("Espresso"), [second])
    }

    func testBookNavigationLabelsAndEmptyDiaryAnchor() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root)
        try store.rememberPage(PersonalDay.today)
        XCTAssertNil(store.notebook.diaryLastPage)
        let first = try store.createBook(name: "Travel", finish: .fine)
        let second = try store.appendBookPage(store.bookRef(first))
        try store.renamePage(second, name: "Mountains")
        try store.reorderPage(second, delta: -1)
        let keys = store.pageKeys(store.bookRef(first))
        XCTAssertEqual(keys, [second, first])
        XCTAssertEqual(store.browserLabels(keys), [second: "Mountains", first: "Page 2"])
        try store.rememberPage(first)
        XCTAssertEqual(PersonalStore(root: root).lastPage(store.bookRef(first)), first)
        XCTAssertTrue(store.visibleDays.isEmpty)
    }

    func testCustomBlankPageAndPendingPlacementSurviveRestart() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root)
        let key = try store.createBook(name: "Travel", finish: .fine)
        let empty = try store.appendBookPage(store.bookRef(key))
        let pending = try store.preparePending(id: UUID(), data: png(.red), original: png(.blue), key: nil, day: key, point: .center)
        let reopened = PersonalStore(root: root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.pendingPlacement, pending)
        _ = try reopened.commitPending(pending)
        XCTAssertTrue(reopened.page(key).hasContent)
        XCTAssertTrue(reopened.pageKeys(reopened.bookRef(key)).contains(empty))
        XCTAssertFalse(reopened.page(empty).hasContent)
        try reopened.deletePage(empty)
        try reopened.restorePage(empty)
        XCTAssertTrue(reopened.pageKeys(reopened.bookRef(key)).contains(empty))
    }

    func testStickerFramingPersistsWithoutMutatingSourceOrJournal() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root)
        let day = PersonalDay.today
        let source = try png(.brown)
        let placement = try store.place(png(.red), original: source, day: day, at: .center)
        let key = placement.layer.sticker
        let before = store.page(day)
        let framing = StickerSourceFraming(zoom: 1.8, x: -0.35, y: 0.6)
        try store.saveStickerSourceFraming(key, framing: framing)
        let reopened = PersonalStore(root: root)
        XCTAssertEqual(reopened.notebook.stickers[key]?.sourceFraming, framing)
        XCTAssertEqual(reopened.page(day), before)
        XCTAssertEqual(reopened.bytes(PersonalStore.digest(source)), source)
        XCTAssertThrowsError(try reopened.saveStickerSourceFraming(key, framing: .init(zoom: 4)))
        XCTAssertEqual(reopened.notebook.stickers[key]?.sourceFraming, framing)
        let target = directory()
        defer { try? FileManager.default.removeItem(at: target) }
        let restored = PersonalStore(root: target)
        try restored.restore(reopened.backup())
        XCTAssertEqual(restored.notebook.stickers[key]?.sourceFraming, framing)
    }

    func testDraftSameDayPhotosAndTwoPrecisePlacementsSurviveRestart() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let today = PersonalDay.today
        let store = PersonalStore(root: root)
        let source = try png(.brown)
        try store.draft("First line\nSecond line", day: today)
        XCTAssertTrue(store.notebook.pages.isEmpty)
        XCTAssertEqual(PersonalStore(root: root).text(today), "First line\nSecond line")
        try store.keepPhoto(source, day: today)
        try store.keepPhoto(source, day: today)
        let first = try store.place(png(.red), original: source, day: today, at: LayerPoint(x: 0.25, y: 0.4))
        let second = try store.place(png(.blue), original: source, day: today, at: LayerPoint(x: 0.65, y: 0.7))
        let reopened = PersonalStore(root: root)
        XCTAssertEqual(reopened.notebook.pages.count, 1)
        XCTAssertEqual(reopened.page(today).photos.count, 1)
        XCTAssertEqual(reopened.page(today).text, "First line\nSecond line")
        XCTAssertEqual(reopened.page(today).layers, [first.layer, second.layer])
        XCTAssertEqual(reopened.notebook.stickers.count, 2)
    }

    func testCrossDateReuseUndoAndRemoveCollection() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root)
        let today = PersonalDay.today
        let past = "2024-10-01"
        let data = try png(.red)
        let first = try store.place(data, original: nil, day: today, at: .center)
        let second = try store.place(data, original: nil, day: past, at: .center)
        XCTAssertNotEqual(first.layer.id, second.layer.id)
        XCTAssertEqual(first.layer.sticker, second.layer.sticker)
        XCTAssertEqual(store.notebook.stickers.count, 1)
        try store.undo(second)
        XCTAssertNil(store.notebook.pages[past])
        XCTAssertNotNil(store.notebook.stickers[first.layer.sticker])
        try store.removeSticker(first.layer.sticker)
        XCTAssertTrue(store.notebook.stickers.isEmpty)
        XCTAssertNotNil(store.image(first.layer.sticker))
        XCTAssertEqual(store.page(today).layers, [first.layer])
        try store.remove(first.layer.id, day: today)
        XCTAssertTrue(store.notebook.pages.isEmpty)
    }

    func testBrowseStickerCacheInvalidatesOnCanonicalMutations() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day=PersonalDay.today
        let a=try store.place(png(.red),original:nil,day:day,at:.center).layer.sticker
        let b=try store.place(png(.blue),original:nil,day:day,at:.center).layer.sticker
        let group=try store.createCollection(name:"Cafe")
        func items(_ scope:UUID?=nil,_ query:String="")->[String] {
            store.libraryStickerItems(scope:scope,query:query,recent:false,oldestFirst:false).map(\.id)
        }
        XCTAssertEqual(Set(items()),Set([a,b]))
        XCTAssertTrue(items(group).isEmpty)
        XCTAssertTrue(store.libraryStickerSamples(group).isEmpty)
        try store.assignCollection([a],to:group)
        XCTAssertEqual(items(group),[a])
        XCTAssertEqual(store.libraryStickerSamples(group).map(\.id),[a])
        XCTAssertTrue(items(nil,"Espresso").isEmpty)
        try store.renameSticker(a,name:"Espresso")
        XCTAssertEqual(items(nil,"Espresso"),[a])
        try store.deleteCollection(group)
        XCTAssertTrue(items(group).isEmpty)
        XCTAssertTrue(store.libraryStickerSamples(group).isEmpty)
        XCTAssertEqual(Set(items()),Set([a,b]))
        try store.removeSticker(b)
        XCTAssertEqual(items(),[a])
    }

    func testNamedCollectionSurvivesRestartAndDeletionOnlyUnfiles() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root)
        let day = PersonalDay.today
        let placed = try store.place(png(.red), original: nil, day: day, at: .center)
        let id = try store.createCollection(name: "Cafe")
        try store.assignCollection([placed.layer.sticker], to: id)
        let reopened = PersonalStore(root: root)
        XCTAssertEqual(reopened.collections.first?.name, "Cafe")
        XCTAssertEqual(reopened.notebook.stickers[placed.layer.sticker]?.collectionID, id)
        try reopened.renameCollection(id, name: "Coffee")
        XCTAssertEqual(reopened.collections.first?.name, "Coffee")
        try reopened.deleteCollection(id)
        XCTAssertTrue(reopened.collections.isEmpty)
        XCTAssertNil(reopened.notebook.stickers[placed.layer.sticker]?.collectionID)
        XCTAssertNotNil(reopened.notebook.stickers[placed.layer.sticker])
        XCTAssertEqual(reopened.page(day).layers, [placed.layer])
        XCTAssertNotNil(reopened.image(placed.layer.sticker))
    }

    func testFirstDropUndoClearsEmptyPageAndDoesNotTouchOtherDates() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root)
        let today = PersonalDay.today
        let past = "2024-10-01"
        try store.draft("Keep this draft", day: past)
        let placement = try store.place(png(.red), original: nil, day: today, at: .center)
        try store.undo(placement)
        try store.undo(placement)
        XCTAssertNil(store.notebook.pages[today])
        XCTAssertTrue(store.notebook.stickers.isEmpty)
        XCTAssertEqual(store.text(past), "Keep this draft")
    }

    func testBackupRoundTripPreservesRotationPositionSourcePaperAndTheme() throws {
        let first = directory(), second = directory()
        defer { try? FileManager.default.removeItem(at: first); try? FileManager.default.removeItem(at: second) }
        let source = PersonalStore(root: first), destination = PersonalStore(root: second)
        let day = PersonalDay.today
        try source.theme(.moss)
        try source.paper(.rough, day: day)
        XCTAssertTrue(source.notebook.pages.isEmpty)
        try source.draft("A paper with room", day: day)
        let original = try png(.brown)
        try source.keepPhoto(original, day: day)
        var layer = try source.place(png(.green), original: original, day: day, at: .center).layer
        // Keep the rotated sticker fully inside the approved fixed 3:4 page.
        layer.at = LayerPoint(x: 0.65, y: 0.45)
        layer.angle = 45
        layer.whiteEdge = false
        try source.update(layer, day: day)
        try destination.restore(source.backup())
        XCTAssertEqual(destination.notebook, source.notebook)
        XCTAssertEqual(destination.page(day).finish, .rough)
        XCTAssertNotNil(destination.image(layer.sticker))
        XCTAssertThrowsError(try destination.restore(Data("{}".utf8)))
        // A persisted single-layer style adjustment records its authored scope.
        layer.localStyleProperties = [.stickerEdge]
        XCTAssertEqual(PersonalStore(root: second).page(day).layers, [layer])
    }

    func testFailedWriteCanBeRetriedAndOperationIDDoesNotDuplicate() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root)
        let invalidManifest = root.appendingPathComponent("Notebook.json", isDirectory: true)
        try FileManager.default.createDirectory(at: invalidManifest, withIntermediateDirectories: false)
        let id = UUID(), day = PersonalDay.today, data = try png(.blue)
        XCTAssertThrowsError(try store.place(data, original: nil, day: day, at: .center, id: id))
        XCTAssertTrue(store.notebook.pages.isEmpty)
        XCTAssertTrue(store.notebook.stickers.isEmpty)
        try FileManager.default.removeItem(at: invalidManifest)
        _ = try store.place(data, original: nil, day: day, at: .center, id: id)
        _ = try store.place(data, original: nil, day: day, at: .center, id: id)
        XCTAssertEqual(store.page(day).layers.map(\.id), [id])
        XCTAssertEqual(store.notebook.stickers.count, 1)
    }

    func testHistoricalDraftIsVisibleAfterRestartWithoutCreatingBlankPages() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root)
        let past = "2024-10-05", empty = "2024-10-06"
        try store.draft("A memory to finish", day: past)
        try store.draft("  ", day: empty)
        let reopened = PersonalStore(root: root)
        XCTAssertTrue(reopened.notebook.pages.isEmpty)
        XCTAssertEqual(reopened.visibleDays, [past])
        XCTAssertTrue(reopened.hasVisibleContent(past))
        XCTAssertFalse(reopened.hasVisibleContent(empty))
        try reopened.finish(past)
        XCTAssertEqual(reopened.visibleDays, [past])
        XCTAssertEqual(reopened.page(past).text, "A memory to finish")
    }

    func testUndoRemovalRestoresOnlyInstanceAndOriginalStackingOrder() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        var first = try store.place(png(.red), original: nil, day: day, at: .center).layer
        first.angle = 45
        first.whiteEdge = false
        try store.update(first, day: day)
        let second = try store.place(png(.blue), original: nil, day: day, at: .center).layer
        try store.remove(first.id, day: day)
        try store.draft("Keep this edit", day: day)
        try store.restoreRemovedLayer(first, day: day, index: 0)
        try store.restoreRemovedLayer(first, day: day, index: 0)
        let reopened = PersonalStore(root: root)
        XCTAssertEqual(reopened.page(day).layers, [first, second])
        XCTAssertEqual(reopened.text(day), "Keep this edit")
    }

    func testTemporarySelectedMediaTransformDoesNotRepackOrMoveLockedPeers() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let photos=try store.keepPhotos([try png(.red),try png(.blue),try png(.green)],day:day)
        var locked=photos[2];locked.locked=true
        try store.update(locked,day:day)
        let before=store.displayPage(day),ids=Set(photos.prefix(2).map(\.id))
        let proposed=try JournalFixedLayout.transformDraft(before,ids:ids,translation:.zero,rotation:12,scale:0.85)
        XCTAssertNotEqual(proposed,before)
        XCTAssertEqual(proposed.items[2],locked)
        store.beginHistory()
        try store.applySelectionTransform(proposed,source:before,ids:ids,day:day)
        XCTAssertEqual(store.displayPage(day),proposed)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),proposed)
        XCTAssertThrowsError(try store.applySelectionTransform(proposed,source:before,ids:ids,day:day))
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),before)
        XCTAssertFalse(store.canUndoEdit)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day),proposed)
    }

    func testNavigationAnchorUsesCompactJournalWithoutContentInvalidation() throws {
        let root=directory()
        defer{try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let first=try store.createBook(name:"Travel",finish:.fine)
        let ref=store.bookRef(first)
        _=try store.appendBookPage(ref)
        let revision=store.contentRevision,manifestRevision=store.manifestRevision
        var publications=0
        let subscription=store.objectWillChange.sink{publications+=1}
        defer {subscription.cancel()}
        let manifest=root.appendingPathComponent("Notebook.json")
        let bytes=try Data(contentsOf:manifest)
        try store.rememberPage(first)
        XCTAssertEqual(publications,0,"Navigation is durable but not a document redraw")
        XCTAssertEqual(store.manifestRevision,manifestRevision+1)
        XCTAssertEqual(store.contentRevision,revision)
        XCTAssertEqual(store.lastPage(ref),first)
        XCTAssertEqual(try Data(contentsOf:manifest),bytes)
        let journal=try JSONDecoder().decode(JournalPageEditLog.self,from:Data(contentsOf:root.appendingPathComponent("NotebookPageEdits.json")))
        XCTAssertTrue(journal.pages.isEmpty)
        XCTAssertEqual(PersonalStore(root:root).lastPage(ref),first)
        try store.theme(.rose)
        XCTAssertGreaterThan(publications,0,"Real document changes still invalidate observers")
    }

    func testPageEditJournalReplaysAndOldCheckpointCannotResurrectUndo() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let original=try store.place(png(.red),original:nil,day:day,at:.center).layer
        store.endHistory();store.beginHistory()
        let manifest=root.appendingPathComponent("Notebook.json")
        let log=root.appendingPathComponent("NotebookPageEdits.json")
        let checkpoint=try Data(contentsOf:manifest)
        var moved=original;moved.at=LayerPoint(x:0.4,y:0.6)
        try store.update(moved,day:day,expected:original)
        XCTAssertEqual(try Data(contentsOf:manifest),checkpoint,"One page edit must not encode/rewrite the base manifest")
        let journal=try Data(contentsOf:log)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),store.displayPage(day))
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day).items,[original])
        // Simulate crash after checkpoint rename but before journal cleanup.
        try journal.write(to:log,options:.atomic)
        let reopened=PersonalStore(root:root)
        XCTAssertNil(reopened.openingError)
        XCTAssertEqual(reopened.displayPage(day).items,[original])
    }

    func testPageEditJournalRejectsAnExternallyReplacedCheckpoint() throws {
        let root=directory(),day=PersonalDay.today
        defer{try? FileManager.default.removeItem(at:root)}
        let originalStore=PersonalStore(root:root)
        let original=try originalStore.place(png(.red),original:nil,day:day,at:.center).layer
        let replacement=PersonalStore(root:root)
        try replacement.theme(.moss)
        var moved=original;moved.at=LayerPoint(x:0.4,y:0.6)
        let revision=originalStore.manifestRevision
        XCTAssertThrowsError(try originalStore.update(moved,day:day,expected:original))
        XCTAssertEqual(originalStore.manifestRevision,revision)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.notebook.theme,.moss)
        XCTAssertEqual(reopened.displayPage(day).items,[original])
    }

    func testPageEditJournalFailureDoesNotAcknowledgeOrChangeHistory() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let original=try store.place(png(.red),original:nil,day:day,at:.center).layer
        store.endHistory();store.beginHistory()
        let log=root.appendingPathComponent("NotebookPageEdits.json")
        try FileManager.default.createDirectory(at:log,withIntermediateDirectories:false)
        try Data([1]).write(to:log.appendingPathComponent("blocked"))
        var moved=original;moved.at=LayerPoint(x:0.42,y:0.58)
        let revision=store.manifestRevision
        XCTAssertThrowsError(try store.update(moved,day:day,expected:original))
        XCTAssertEqual(store.manifestRevision,revision)
        XCTAssertEqual(store.displayPage(day).items,[original])
        XCTAssertFalse(store.canUndoEdit)
        try FileManager.default.removeItem(at:log)
        try store.update(moved,day:day,expected:original)
        XCTAssertTrue(store.canUndoEdit)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),store.displayPage(day))
    }

    func testIdlePageCheckpointCompactsWithoutPublishingOrChangingHistory() async throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let original=try store.place(png(.red),original:nil,day:day,at:.center).layer
        store.endHistory();store.beginHistory()
        var moved=original;moved.at=LayerPoint(x:0.46,y:0.56)
        try store.update(moved,day:day,expected:original)
        let revision=store.manifestRevision
        let log=root.appendingPathComponent("NotebookPageEdits.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath:log.path))
        for _ in 0..<80 where FileManager.default.fileExists(atPath:log.path) {
            try await Task.sleep(for:.milliseconds(100))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath:log.path))
        XCTAssertEqual(store.manifestRevision,revision)
        XCTAssertTrue(store.canUndoEdit)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),store.displayPage(day))
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day).items,[original])
    }

    func testSelectedStickerMoveOnlyChangesOnePlacementAndPersistsEachUndo() throws {
        let root=directory()
        defer { try? FileManager.default.removeItem(at:root) }
        let store=PersonalStore(root:root),day=PersonalDay.today
        let bytes=try png(.red),original=try png(.brown)
        let first=try store.place(bytes,original:original,day:day,at:.center).layer
        let second=try store.place(bytes,original:original,day:day,at:LayerPoint(x:0.8,y:0.8)).layer
        store.endHistory();store.beginHistory()
        let library=store.notebook.stickers
        var moved=first
        // A selected-object edit remains inside the fixed page; off-paper
        // gesture clamping is exercised by the pending-placement tests.
        moved.at=LayerPoint(x:0.35,y:0.65)
        try store.update(moved,day:day)
        XCTAssertEqual(PersonalStore(root:root).page(day).layers,[moved,second])
        XCTAssertEqual(store.notebook.stickers,library)
        XCTAssertEqual(store.bytes(first.sticker),bytes)
        XCTAssertEqual(store.bytes(try XCTUnwrap(first.sourcePhoto)),original)
        try store.undoEdit()
        XCTAssertEqual(PersonalStore(root:root).page(day).layers,[first,second])
        XCTAssertFalse(store.canUndoEdit)
        try store.redoEdit()
        XCTAssertEqual(PersonalStore(root:root).page(day).layers,[moved,second])
    }

    func testStickerStyleAndTransformSurviveRestartAndBackup() throws {
        let root = directory(), dest = directory()
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: dest) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        var layer = try store.place(png(.red), original: nil, day: day, at: .center).layer
        layer.scale = 1.7
        layer.angle = 37
        layer.edge = .cream
        layer.edgeWidth = 5
        layer.shadow = false
        try store.update(layer, day: day)
        layer.localStyleProperties = [.stickerEdge, .stickerEdgeWidth, .stickerShadow]
        let reopened = PersonalStore(root: root)
        XCTAssertEqual(reopened.page(day).layers, [layer])
        let restored = PersonalStore(root: dest)
        try restored.restore(reopened.backup())
        XCTAssertEqual(restored.page(day).layers, [layer])
    }

    func testLegacyLayerDecodesWithSafeDefaults() throws {
        let id = UUID()
        let old = ["id": id.uuidString, "sticker": String(repeating: "a", count: 64),
                   "at": ["x": 0.5, "y": 0.5], "angle": 15, "whiteEdge": false] as [String: Any]
        let layer = try JSONDecoder().decode(PersonalLayer.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertEqual(layer.id, id)
        XCTAssertEqual(layer.displayScale, 1)
        XCTAssertEqual(layer.displayEdge, .original)
        XCTAssertTrue(layer.displayShadow)
    }

    func testLibraryManagementSearchAndBatchArePersistent() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today, old = "2024-10-05"
        let first = try store.place(png(.red), original: nil, day: day, at: .center).layer
        let second = try store.place(png(.blue), original: nil, day: day, at: .center).layer
        try store.renameSticker(first.sticker, name: "Coffee")
        let batch = try store.reuseBatch([first.sticker, second.sticker], day: old)
        XCTAssertEqual(batch.count, 2)
        XCTAssertNotEqual(batch[0].at, batch[1].at)
        XCTAssertThrowsError(try store.reuseBatch([first.sticker, "missing"], day: old))
        XCTAssertEqual(store.page(old).layers.count, 2)
        try store.draft("coffee afternoon", day: old)
        XCTAssertEqual(store.searchDays("afternoon"), [old])
        XCTAssertEqual(store.usageDays(first.sticker), [day, old])
        try store.removeStickers([first.sticker, second.sticker])
        let reopened = PersonalStore(root: root)
        XCTAssertTrue(reopened.notebook.stickers.isEmpty)
        XCTAssertEqual(reopened.page(old).layers, batch)
        XCTAssertNotNil(reopened.image(first.sticker))
    }

    func testDeletedPageAndRepresentativeAndDefaultPaperSurviveBackup() throws {
        let root = directory(), dest = directory()
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: dest) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        try store.defaultPaper(.rough)
        let a = try store.place(png(.red), original: nil, day: day, at: .center).layer
        let b = try store.place(png(.blue), original: nil, day: day, at: .center).layer
        try store.representative(day, id: b.id)
        XCTAssertEqual(store.representativeLayer(day), b)
        XCTAssertEqual(store.page(day).finish, .rough)
        try store.deletePage(day)
        XCTAssertFalse(store.hasVisibleContent(day))
        XCTAssertEqual(store.notebook.deletedPages?[day]?.layers, [a,b])
        let restored = PersonalStore(root: dest)
        try restored.restore(store.backup())
        try restored.restorePage(day)
        XCTAssertEqual(restored.representativeLayer(day), b)
        XCTAssertEqual(restored.page(day).finish, .rough)
        XCTAssertNotNil(restored.image(a.sticker))
    }

    func testDuplicateArrangeTransferAndLockPersist() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today, old = "2024-10-04"
        var a = try store.place(png(.red), original: nil, day: day, at: .center).layer
        a.locked = true; try store.update(a, day: day)
        let b = try store.duplicateLayer(a, day: day)
        XCTAssertNotEqual(a.id, b.id)
        XCTAssertEqual(b.locked, false)
        try store.arrangeLayer(b.id, day: day, offset: -1)
        XCTAssertEqual(store.page(day).layers, [b,a])
        try store.transferLayer(b.id, from: day, to: old, moving: false)
        XCTAssertEqual(store.page(day).layers.count, 2)
        XCTAssertNotEqual(store.page(old).layers.first?.id, b.id)
        try store.transferLayer(a.id, from: day, to: old, moving: true)
        let reopened = PersonalStore(root: root)
        XCTAssertEqual(reopened.page(day).layers, [b])
        XCTAssertEqual(reopened.page(old).layers.last, a)
    }

    func testUnifiedObjectsPreserveOriginalsOrderAndGeometry() throws {
        let root = directory(), dest = directory()
        // Create both isolated fixture roots before store initialization; report
        // filesystem setup errors at their source rather than during restore.
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: dest) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        try store.draft("First memory", day: day)
        // Preserve objects across independent fixed pages; a Diary page is
        // never silently expanded into the retired infinite paper.
        let photoDay = try store.appendBookPage(.diary)
        let added = try store.keepPhotos([png(.blue), png(.green)], day: photoDay)
        XCTAssertEqual(added.count, 2)
        let note = try store.addText("另一条回忆", day: day)
        let sticker = try store.place(png(.red), original: nil, day: day, at: .center).layer
        let before = store.page(day)
        XCTAssertEqual(before.items.count, 3)
        XCTAssertEqual(before.paperRatio, .story)
        XCTAssertEqual(store.page(photoDay).paperRatio, .story)
        XCTAssertEqual(before.layers, [sticker])
        XCTAssertEqual(before.photos.count, 0)
        XCTAssertEqual(store.page(photoDay).photos.count, 2)
        var photo = added[0]
        photo.crop = PhotoCrop(x: 0.1, y: 0.2, width: 0.7, height: 0.7)
        photo.photoFrame = .polaroid
        photo.angle = 23; photo.scale = 1.2
        photo.at = try XCTUnwrap(store.page(photoDay).clampedFixedPosition(for: photo, near: photo.at))
        try store.update(photo, day: photoDay)
        XCTAssertTrue(store.page(photoDay).fitsPaper)
        try store.arrangeLayer(note.id, day: day, offset: 5)
        let restored = PersonalStore(root: dest)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.page(day), store.page(day))
        XCTAssertEqual(restored.page(photoDay), store.page(photoDay))
        XCTAssertEqual(restored.bytes(photo.sticker), store.bytes(photo.sticker))
        XCTAssertEqual(restored.page(day).items.first(where: { $0.id == sticker.id })?.at, sticker.at)
        XCTAssertEqual(restored.page(day).items.last?.id, note.id)
        XCTAssertTrue(restored.searchDays("另一条").contains(day))
    }

    func testLegacyPageMigratesEveryKindWithStableIDs() throws {
        let old = """
        {"text":"Old note","photos":["abc"],"layers":[{"id":"00000000-0000-0000-0000-000000000001","sticker":"def","at":{"x":0.5,"y":0.5},"angle":0,"whiteEdge":true}],"finish":"Fine paper"}
        """
        let first = try JSONDecoder().decode(PersonalPage.self, from: Data(old.utf8))
        let second = try JSONDecoder().decode(PersonalPage.self, from: Data(old.utf8))
        XCTAssertEqual(first, second)
        XCTAssertEqual(first.items.map(\.objectKind), [.text, .sticker, .photo])
        XCTAssertEqual(first.text, "Old note")
        XCTAssertEqual(first.photos, ["abc"])
        XCTAssertEqual(first.layers.first?.id.uuidString, "00000000-0000-0000-0000-000000000001")
        XCTAssertEqual(try JSONDecoder().decode(PersonalPage.self, from: JSONEncoder().encode(first)), first)
    }

    func testHistoryGroupsTypingAndRestoresCrossDateCommands() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today, old = "2024-10-01"
        try store.draft("Unrelated", day: old)
        store.beginHistory()
        try store.draft("A", day: day)
        try store.draft("AB", day: day)
        XCTAssertTrue(store.canUndoEdit)
        try store.undoEdit()
        XCTAssertEqual(store.text(day), "")
        XCTAssertEqual(store.text(old), "Unrelated")
        try store.redoEdit()
        XCTAssertEqual(store.text(day), "AB")
        let layer = try store.place(png(.green), original: nil, day: day, at: .center).layer
        try store.transferLayer(layer.id, from: day, to: old, moving: true)
        XCTAssertTrue(store.page(day).layers.isEmpty)
        try store.undoEdit()
        XCTAssertEqual(store.page(day).layers, [layer])
        XCTAssertTrue(store.page(old).layers.isEmpty)
        try store.redoEdit()
        XCTAssertEqual(store.page(old).layers, [layer])
        try store.undoEdit()
        _ = try store.addText("New edit", day: day)
        XCTAssertFalse(store.canRedoEdit)
        store.endHistory()
        XCTAssertFalse(store.canUndoEdit)
        XCTAssertEqual(PersonalStore(root: root).page(day), store.page(day))
    }

    func testTwentyNativeMediaCommitsReportSimulatorLatency() async throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        let original = try png(.brown)
        var samples: [Double] = []
        for index in 0..<20 {
            let format = UIGraphicsImageRendererFormat(); format.scale = 1
            let image = UIGraphicsImageRenderer(size: CGSize(width: 512, height: 512), format: format).image { ctx in
                UIColor(hue: CGFloat(index) / 20, saturation: 0.8, brightness: 0.8, alpha: 1).setFill()
                ctx.cgContext.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
            }
            let bitmap = try XCTUnwrap(image.cgImage)
            let start = ProcessInfo.processInfo.systemUptime
            let pending = try await store.preparePendingAsync(id: UUID(), bitmap: bitmap, original: original,
                key: nil, day: day, point: LayerPoint(x: 0.5, y: Double(index) / 2))
            _ = try store.commitPending(pending)
            samples.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
        }
        XCTAssertEqual(PersonalStore(root: root).page(day).layers.count, 20)
        let p50 = try XCTUnwrap(JournalTrace.percentile(samples, 0.5))
        let p95 = try XCTUnwrap(JournalTrace.percentile(samples, 0.95))
        print("PERF synthetic_512px_media_commit n=20 p50_ms=\(p50) p95_ms=\(p95)")
    }

    func testStickerAspectAndBackgroundPaperPreviewRemainStableAfterRestart() async throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let bitmap = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 100), format: format).image { ctx in
            UIColor.red.setFill(); ctx.cgContext.fill(CGRect(x: 0, y: 0, width: 300, height: 100))
        }
        let data = try XCTUnwrap(bitmap.pngData())
        let receipt = try store.place(data, original: nil, day: day, at: .center)
        XCTAssertEqual(try XCTUnwrap(receipt.layer.stickerAspect), 3, accuracy: 0.001)
        XCTAssertEqual(receipt.layer.logicalSize().width, 136, accuracy: 0.001)
        XCTAssertEqual(receipt.layer.logicalSize().height, 136.0 / 3, accuracy: 0.001)
        let reopened = PersonalStore(root: root)
        XCTAssertNil(reopened.cachedPaperImage(receipt.layer.sticker))
        let loaded = await reopened.paperImage(receipt.layer.sticker)
        XCTAssertNotNil(loaded)
        XCTAssertNotNil(reopened.cachedPaperImage(receipt.layer.sticker))
        XCTAssertEqual(reopened.page(day).layers.first, receipt.layer)
        XCTAssertEqual(reopened.bytes(receipt.layer.sticker), data)
    }

    func testAsyncMediaStagingHasDurablePendingBeforeCommitAndStableRetryID() async throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        let original = try png(.brown)
        let bitmap = try XCTUnwrap(UIImage(data: try png(.red))?.cgImage)
        let id = UUID(), point = LayerPoint(x: -0.7, y: 1.8)
        let pending = try await store.preparePendingAsync(id: id, bitmap: bitmap, original: original,
                                                          key: nil, day: day, point: point)
        XCTAssertTrue(store.page(day).items.isEmpty)
        XCTAssertEqual(store.pendingPlacement, pending)
        let again = try await store.preparePendingAsync(id: id, bitmap: nil, original: nil,
                                                        key: nil, day: day, point: point)
        XCTAssertEqual(again, pending)
        let reopened = PersonalStore(root: root)
        XCTAssertEqual(reopened.pendingPlacement, pending)
        let receipt = try reopened.commitPending(pending)
        XCTAssertEqual(receipt.layer.id, id)
        // A pending gesture retains the requested coordinate, but fixed-paper
        // commit must bound the final placement without losing media or ID.
        XCTAssertEqual(pending.point, point)
        XCTAssertNotEqual(receipt.layer.at, point)
        XCTAssertTrue(reopened.page(day).fitsPaper)
        XCTAssertEqual(PersonalStore(root: root).page(day).layers.first?.at, receipt.layer.at)
        XCTAssertEqual(reopened.bytes(try XCTUnwrap(receipt.layer.sourcePhoto)), original)
        XCTAssertEqual(reopened.page(day).layers.count, 1)
        XCTAssertNil(PersonalStore(root: root).pendingPlacement)
    }

    func testExpandedSignedBoardPlacementSurvivesPendingUndoAndArchive() throws {
        let root = directory(), restoredRoot = directory()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: restoredRoot)
        }
        let day = PersonalDay.today, store = PersonalStore(root: root)
        let original = try png(.brown), image = try png(.red)
        let first = try store.place(image, original: original, day: day, at: .center).layer
        let point = LayerPoint(x: -2.25, y: 4.75)
        let id = UUID()
        let pending = try store.preparePending(id: id, data: nil, original: nil, key: first.sticker, day: day, point: point)
        let reopened = PersonalStore(root: root)
        reopened.beginHistory()
        let receipt = try reopened.commitPending(pending)
        // A signed out-of-paper request is clamped on a new fixed 3:4 page;
        // the committed coordinate, not the impossible request, is durable.
        let fittedPoint = receipt.layer.at
        XCTAssertNotEqual(fittedPoint, point)
        XCTAssertTrue(reopened.page(day).fitsPaper)
        XCTAssertEqual(PersonalStore(root: root).page(day).layers.last?.at, fittedPoint)
        XCTAssertEqual(reopened.page(day).layers.first, first)
        try reopened.undoEdit()
        XCTAssertEqual(reopened.page(day).layers, [first])
        try reopened.redoEdit()
        XCTAssertEqual(reopened.page(day).layers.last?.at, fittedPoint)
        let restored = PersonalStore(root: restoredRoot)
        try restored.restore(reopened.backup())
        XCTAssertEqual(restored.page(day).layers, reopened.page(day).layers)
        XCTAssertEqual(restored.bytes(first.sticker), image)
        XCTAssertEqual(restored.bytes(try XCTUnwrap(first.sourcePhoto)), original)
        XCTAssertThrowsError(try reopened.preparePending(id: UUID(), data: nil, original: nil, key: first.sticker,
                                                         day: day, point: LayerPoint(x: 1001, y: 0)))
    }

    func testCorruptPlacementMediaNeverCommitsAndCanRetrySameID() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),fm=FileManager.default
        let data=try png(.red),original=try png(.brown)
        let key=PersonalStore.digest(data),originalKey=PersonalStore.digest(original)
        let media=root.appendingPathComponent("Media")
        let target=media.appendingPathComponent(key),source=media.appendingPathComponent(originalKey)
        let corrupt=try png(.blue),id=UUID()
        try corrupt.write(to:target)
        let before=store.notebook
        XCTAssertThrowsError(try store.place(data,original:original,day:day,at:.center))
        XCTAssertThrowsError(try store.preparePending(id:id,data:data,original:original,key:nil,day:day,point:.center))
        XCTAssertEqual(store.notebook,before)
        XCTAssertNil(store.pendingPlacement)
        XCTAssertEqual(try Data(contentsOf:target),corrupt)
        try fm.removeItem(at:target)
        let pending=try store.preparePending(id:id,data:data,original:original,key:nil,day:day,point:.center)
        try corrupt.write(to:source,options:.atomic)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.pendingPlacement,pending)
        XCTAssertThrowsError(try reopened.commitPending(pending))
        XCTAssertEqual(reopened.notebook,before)
        XCTAssertEqual(reopened.pendingPlacement,pending)
        try original.write(to:source,options:.atomic)
        let receipt=try reopened.commitPending(pending)
        XCTAssertEqual(receipt.layer.id,id)
        XCTAssertNil(reopened.pendingPlacement)
        try corrupt.write(to:target,options:.atomic)
        let saved=reopened.notebook
        XCTAssertThrowsError(try reopened.reuse(key,day:day,at:.center))
        XCTAssertEqual(reopened.notebook,saved)
    }

    func testPendingPlacementSurvivesProcessRestartAndCommitsOnce() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = PersonalStore(root: root), day = PersonalDay.today
        let id = UUID(), data = try png(.red), original = try png(.brown)
        let pending = try first.preparePending(id: id, data: data, original: original, key: nil, day: day, point: .center)
        XCTAssertTrue(first.page(day).layers.isEmpty)
        let reopened = PersonalStore(root: root)
        XCTAssertEqual(reopened.pendingPlacement, pending)
        let receipt = try reopened.commitPending(pending)
        XCTAssertEqual(receipt.layer.id, id)
        XCTAssertNotNil(receipt.layer.sourcePhoto)
        let after = PersonalStore(root: root)
        XCTAssertNil(after.pendingPlacement)
        XCTAssertEqual(after.page(day).layers.count, 1)
        // Simulate death after the manifest commit but before sidecar removal.
        try JSONEncoder().encode(pending).write(to: root.appendingPathComponent("PendingPlacement.json"))
        let recovered = PersonalStore(root: root)
        XCTAssertNil(recovered.pendingPlacement)
        XCTAssertEqual(recovered.page(day).layers.count, 1)
    }

    func testMediaCleanupPreservesDeletedPagesAndSharedSources() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        let deleted = try store.place(png(.red), original: png(.brown), day: day, at: .center).layer
        let orphan = try store.place(png(.blue), original: nil, day: day, at: .center).layer
        try store.remove(orphan.id, day: day); try store.removeSticker(orphan.sticker)
        try store.removeSticker(deleted.sticker)
        try store.deletePage(day)
        XCTAssertGreaterThan(try store.cleanUnusedMedia(), 0)
        XCTAssertNil(store.bytes(orphan.sticker))
        XCTAssertNotNil(store.bytes(deleted.sticker))
        XCTAssertNotNil(store.bytes(try XCTUnwrap(deleted.sourcePhoto)))
        try store.restorePage(day)
        XCTAssertEqual(store.page(day).layers, [deleted])
        try store.timeView(true)
        XCTAssertEqual(PersonalStore(root: root).notebook.timeTimeline, true)
    }

    func testRestoreDeletedJournalToEmptyDatePreservesBothAndRejectsOccupiedDestination() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root)
        let original = "2024-10-04", target = "2024-10-03"
        try store.draft("Older memory", day: original)
        let sticker = try store.place(png(.red), original: png(.blue), day: original, at: .center).layer
        try store.deletePage(original)
        try store.draft("New memory", day: original)
        let before = store.notebook
        XCTAssertThrowsError(try store.restorePage(original))
        XCTAssertEqual(store.notebook, before)
        try store.restorePage(original, to: target)
        XCTAssertEqual(store.displayPage(original).allText, "New memory")
        XCTAssertEqual(store.displayPage(target).allText, "Older memory")
        XCTAssertEqual(store.displayPage(target).layers, [sticker])
        XCTAssertNil(store.notebook.deletedPages?[original])
        let reopened = PersonalStore(root: root)
        XCTAssertEqual(reopened.notebook, store.notebook)
    }

    func testSharedPaletteStrictHEXAndBoundedRecents() throws {
        let color=try XCTUnwrap(JournalColorPalette.parse("#AABBCC"))
        XCTAssertEqual(JournalColorPalette.hex(color),"#AABBCC")
        for value in ["#AA#BBC","12345","abcdefg","-12345","##123456"] {
            XCTAssertNil(JournalColorPalette.parse(value))
        }
        var data=Data()
        for value in ["#112233","#223344","#334455","#445566","#556677"] {
            data=JournalColorPalette.remember(try XCTUnwrap(JournalColorPalette.parse(value)),in:data)
        }
        let recents=try JSONDecoder().decode([JournalRGB].self,from:data)
        XCTAssertEqual(recents.count,4)
        XCTAssertEqual(JournalColorPalette.hex(try XCTUnwrap(recents.first)),"#556677")
        data=JournalColorPalette.remember(try XCTUnwrap(recents.last),in:data)
        XCTAssertEqual(try JSONDecoder().decode([JournalRGB].self,from:data).count,4)
    }

    func testJournalExportResolutionBudgetAndActualPixelWidth() throws {
        XCTAssertEqual(JournalExport.renderScale(logicalHeight:600)*390,2160,accuracy:0.01)
        let tall:CGFloat=12000, scale=JournalExport.renderScale(logicalHeight:tall)
        XCTAssertLessThanOrEqual(tall*scale,12000.001)
        XCTAssertLessThanOrEqual(390*tall*scale*scale,24_000_001)
        let image=try JournalExport.render(day:PersonalDay.today,page:PersonalPage(),theme:.coffee,images:[:])
        XCTAssertEqual(image.cgImage?.width,2160)
    }

    func testSocialCardPlanIncludesEverySourceRowAndRespectsBudget() throws {
        for template in [JournalShareTemplate.square,.portrait] {
            for size in [(2160,1600),(1080,12000),(360,12000),(600,900)] {
                let plan=try JournalSocialCards.plan(sourceWidth:size.0,sourceHeight:size.1,template:template,brand:true)
                XCTAssertEqual(plan.slices.first?.lowerBound,0)
                XCTAssertEqual(plan.slices.last?.upperBound,size.1)
                XCTAssertEqual(plan.slices.reduce(0){$0+$1.count},size.1)
                for (a,b) in zip(plan.slices,plan.slices.dropFirst()) { XCTAssertEqual(a.upperBound,b.lowerBound) }
                XCTAssertLessThanOrEqual(plan.width*plan.height*plan.slices.count,24_000_000)
                XCTAssertEqual(Double(plan.height)/Double(plan.width),Double(template.ratio),accuracy:0.01)
            }
        }
        let image=UIGraphicsImageRenderer(size:CGSize(width:200,height:600)).image { c in
            UIColor.red.setFill();c.fill(CGRect(x:0,y:0,width:200,height:600))
        }
        let cards=try JournalSocialCards.render(image,template:.square,brand:false)
        XCTAssertGreaterThan(cards.count,1)
        XCTAssertTrue(cards.allSatisfy { $0.cgImage?.width == $0.cgImage?.height })
    }

    func testSingleStickerPNGPreservesOriginalPixelsAbovePreviewDecodeLimit() throws {
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        let source=UIGraphicsImageRenderer(size:CGSize(width:5000,height:1000),format:format).image {context in
            UIColor.systemPink.setFill();context.fill(CGRect(x:0,y:0,width:5000,height:1000))
            context.cgContext.clear(CGRect(x:2400,y:400,width:200,height:200))
        }
        let bytes=try XCTUnwrap(source.pngData())
        let decoded=try StickerShareExport.decodeOriginalPixels(bytes)
        XCTAssertEqual(decoded.cgImage?.width,5000)
        XCTAssertEqual(decoded.cgImage?.height,1000)
        let exported=try StickerShareExport.singleStickerPNG(bytes,style:.transparent)
        XCTAssertTrue(WorkPackageCodec.pixelOnlyPNG(exported))
        let result=try XCTUnwrap(UIImage(data:exported)?.cgImage)
        XCTAssertEqual(result.width,5000)
        XCTAssertEqual(result.height,1000)
        XCTAssertEqual(exported,try WorkPackageCodec.canonicalEncodedPNG(bytes))
    }

    func testBatchImageExportKeepsRawBytesAndExcludesOriginals() async throws {
        let root=directory()
        defer { try? FileManager.default.removeItem(at:root) }
        let store=PersonalStore(root:root)
        let a=try store.place(png(.red),original:png(.blue),day:PersonalDay.today,at:.center).layer
        let b=try store.place(png(.green),original:nil,day:PersonalDay.today,at:.center).layer
        let before=store.notebook
        let selection=try store.workSelection(stickerIDs:[a.sticker,b.sticker])
        let output=try await BatchStickerImageExport.make(selection,format:.original,root:root)
        let urls=[output.url]+output.additionalURLs
        XCTAssertEqual(urls.count,2)
        for (url,key) in zip(urls,[a.sticker,b.sticker]) {
            let original=try XCTUnwrap(store.bytes(key))
            let exported=try Data(contentsOf:url)
            XCTAssertEqual(exported,try WorkPackageCodec.canonicalEncodedPNG(original))
            XCTAssertTrue(WorkPackageCodec.pixelOnlyPNG(exported))
            XCTAssertEqual(UIImage(data:exported)?.size,UIImage(data:original)?.size)
            if WorkPackageCodec.pixelOnlyPNG(original) {XCTAssertEqual(exported,original)}
        }
        XCTAssertEqual(store.notebook,before)
        let outlined=try await BatchStickerImageExport.make(selection,format:.outline,root:root)
        XCTAssertEqual(outlined.additionalURLs.count,1)
        XCTAssertNotNil(UIImage(data:try Data(contentsOf:outlined.url)))
        XCTAssertEqual(store.notebook,before)
    }

    func testExportProducesPNGAndPDFWithJournalContent() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        try store.draft("A real journal", day: day); try store.finish(day)
        let rendered = try JournalExport.render(day: day, page: store.page(day), theme: .coffee, images: [:])
        let png = try JournalExport.make(day: day, image: rendered, pdf: false)
        let pdf = try JournalExport.make(day: day, image: rendered, pdf: true)
        defer { try? FileManager.default.removeItem(at: png.deletingLastPathComponent()); try? FileManager.default.removeItem(at: pdf.deletingLastPathComponent()) }
        XCTAssertNotNil(UIImage(data: try Data(contentsOf: png)))
        XCTAssertEqual(String(data: try Data(contentsOf: pdf).prefix(4), encoding: .ascii), "%PDF")
    }

    func testArchiveRoundTripValidatesMediaAndRejectsCorruptionWithoutReplacingNotebook() throws {
        let sourceRoot = directory(), destRoot = directory()
        let file = directory().appendingPathExtension("momentsarchive")
        defer {
            try? FileManager.default.removeItem(at: sourceRoot); try? FileManager.default.removeItem(at: destRoot)
            try? FileManager.default.removeItem(at: file)
        }
        let source = PersonalStore(root: sourceRoot), day = PersonalDay.today
        try source.draft("Original", day: day)
        let sticker = try source.place(png(.red), original: png(.brown), day: day, at: .center).layer
        // Photos live on two recoverable fixed 3:4 Diary pages rather
        // than silently extending the already occupied source paper.
        let greenDay = try source.appendBookPage(.diary)
        let blueDay = try source.appendBookPage(.diary)
        let green = try XCTUnwrap(source.keepPhotos([png(.green)], day: greenDay).first)
        let blue = try XCTUnwrap(source.keepPhotos([png(.blue)], day: blueDay).first)
        try source.deletePage(day)
        let (snapshot, media) = try source.archiveSnapshot()
        try PersonalArchive.export(snapshot, mediaDirectory: media, to: file)
        let dest = PersonalStore(root: destRoot)
        try dest.draft("Keep until verified", day: day)
        let destMedia = destRoot.appendingPathComponent("Media")
        guard case .archive(let restored) = try PersonalArchive.read(file, stagingIn: destMedia) else {
            return XCTFail("Expected a framed archive")
        }
        try dest.commitArchive(restored)
        XCTAssertEqual(dest.notebook, snapshot)
        XCTAssertNotNil(dest.bytes(sticker.sticker))
        XCTAssertNotNil(dest.bytes(green.sticker))
        XCTAssertNotNil(dest.bytes(blue.sticker))
        XCTAssertEqual(dest.page(greenDay).photos, [green.sticker])
        XCTAssertEqual(dest.page(blueDay).photos, [blue.sticker])
        let before = dest.notebook
        var corrupted = try Data(contentsOf: file)
        corrupted[corrupted.count-1] ^= 0xFF
        try corrupted.write(to: file)
        XCTAssertThrowsError(try PersonalArchive.read(file, stagingIn: destMedia))
        XCTAssertEqual(dest.notebook, before)
        try dest.restorePage(day)
        XCTAssertEqual(dest.page(day).layers, [sticker])
    }

    func testFitTextIsIndependentAndKeepsFixedPaperAndUndo() throws {
        let root=directory(),day=PersonalDay.today
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        var text=try store.addText("A short caption",day:day)
        // This regression deliberately exercises the persisted legacy fixed-width mode.
        text.explicitTextLines=nil;text.autoTextWidth=false;text.textWidth=280
        let page=store.displayPage(day)
        text.at=try XCTUnwrap(page.clampedFixedPosition(for:text,near:.center))
        try store.update(text,day:day)
        let baseline=store.displayPage(day)
        store.beginHistory()
        try store.fitTextToContent(text.id,day:day)
        let fitted=try XCTUnwrap(store.displayPage(day).items.first{$0.id==text.id})
        XCTAssertEqual(fitted.content,text.content)
        XCTAssertEqual(fitted.autoTextWidth,true)
        XCTAssertLessThan(fitted.noteWidth,text.noteWidth)
        XCTAssertTrue(store.displayPage(day).fitsPaper)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),store.displayPage(day))
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),baseline)
        XCTAssertFalse(store.canUndoEdit)
    }

    func testIndependentInlineTextPersistsEachEditAndGroupsUndo() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        let original = try store.addText("First", day: day)
        store.beginHistory()
        try store.editIndependentText(original.reflowingText("Fi"), day: day, index: 0)
        XCTAssertEqual(PersonalStore(root: root).page(day).items.first?.content, "Fi")
        try store.editIndependentText(original.reflowingText(""), day: day, index: 0)
        XCTAssertTrue(PersonalStore(root: root).page(day).items.isEmpty)
        try store.editIndependentText(original.reflowingText("New text"), day: day, index: 0)
        XCTAssertEqual(PersonalStore(root: root).page(day).items.first?.id, original.id)
        store.closeDraftGroup()
        try store.undoEdit()
        XCTAssertEqual(store.page(day).items, [original])
        try store.redoEdit()
        XCTAssertEqual(store.page(day).items.first?.content, "New text")
    }

    func testNewSecondNoteUndoRedoColdReloadPreservesBothObjects() throws {
        let root=directory()
        defer { try? FileManager.default.removeItem(at:root) }
        let store=PersonalStore(root:root),day=PersonalDay.today
        try store.draft("First line of the day",day:day)
        try store.finish(day)
        let original=store.page(day)
        XCTAssertEqual(original.items.count,1)
        store.beginHistory();store.closeDraftGroup()
        var note=PersonalLayer(sticker:"",at:.center,kind:.text)
        note.primaryNote=false;note.content="";note.autoTextWidth=true
        note.at=original.nextPosition(size:note.logicalSize(),topIfEmpty:true)
        note.at.x=(30+note.logicalSize().width/2)/340
        let expected="Second note"
        for count in 1...expected.count {
            note=note.reflowingText(String(expected.prefix(count)))
            try store.editIndependentText(note,day:day,index:1)
        }
        try store.editIndependentText(note.reflowingText(expected),day:day,index:1)
        store.closeDraftGroup()
        let both=store.page(day)
        XCTAssertEqual(both.items.map(\.content),["First line of the day","Second note"])
        XCTAssertEqual(PersonalStore(root:root).page(day),both)
        try store.undoEdit()
        XCTAssertEqual(store.page(day),original)
        try store.redoEdit()
        XCTAssertEqual(store.page(day),both)
        try store.finish(day);store.endHistory()
        XCTAssertEqual(PersonalStore(root:root).page(day),both)
    }

    func testTextMeasurementUsesGlyphsAndPreservesRotatedTopAnchor() throws {
        let narrow = JournalTextMetrics.height(text: String(repeating: "i", count: 80), width: 140,
                                                size: 18, typeface: .system, bold: false)
        let wide = JournalTextMetrics.height(text: String(repeating: "W", count: 80), width: 140,
                                              size: 18, typeface: .system, bold: false)
        XCTAssertGreaterThan(wide, narrow)
        let one = JournalTextMetrics.height(text: "你好，世界", width: 140, size: 18, typeface: .system, bold: false)
        let lines = JournalTextMetrics.height(text: "你好，世界\n第二行\n", width: 140, size: 18, typeface: .system, bold: false)
        XCTAssertGreaterThan(lines, one)
        var layer = PersonalLayer(sticker: "", at: .center, kind: .text)
        layer.content = "Hello"; layer.angle = 37; layer.textWidth = 140
        func top(_ item: PersonalLayer) -> CGPoint {
            let h = item.logicalSize().height / 2
            let a = CGFloat(item.angle) * CGFloat.pi / 180
            let dx: CGFloat = h * sin(a)
            let dy: CGFloat = h * cos(a)
            return CGPoint(x: CGFloat(item.at.x) * 340 + dx, y: CGFloat(item.at.y) * 340 - dy)
        }
        let revised = layer.reflowingText(String(repeating: "中文 English ", count: 25))
        XCTAssertEqual(top(layer).x, top(revised).x, accuracy: 0.001)
        XCTAssertEqual(top(layer).y, top(revised).y, accuracy: 0.001)
    }

    func testTextReflowKeepsTopAndWidthHandleKeepsLeadingCorner() throws {
        var layer = PersonalLayer(sticker: "", at: .center, kind: .text)
        layer.content = "First"
        layer.textWidth = 180
        let originalTop = layer.at.y * 340 - layer.logicalSize().height / 2
        let longer = layer.reflowingText(String(repeating: "中文 mixed words ", count: 25))
        XCTAssertGreaterThan(longer.logicalSize().height, layer.logicalSize().height)
        XCTAssertEqual(longer.at.y * 340 - longer.logicalSize().height / 2, originalTop, accuracy: 0.001)
        let revised = longer.reflowingWidth(100)
        XCTAssertEqual(revised.noteWidth, 100)
        XCTAssertEqual(revised.displayScale, longer.displayScale)
        XCTAssertEqual(revised.at.x * 340 - revised.logicalSize().width / 2,
                       longer.at.x * 340 - longer.logicalSize().width / 2, accuracy: 0.001)
        XCTAssertEqual(revised.at.y * 340 - revised.logicalSize().height / 2,
                       longer.at.y * 340 - longer.logicalSize().height / 2, accuracy: 0.001)
        XCTAssertEqual(revised.reflowingWidth(-10).noteWidth, 36)
        XCTAssertEqual(revised.reflowingWidth(1000).noteWidth, 320)
    }

    func testV3DockCapacityReservesOriginalSourceAndFullTouchTargets() {
        for width in [320.0,375,390,430] {
            for source in [false,true] {
                let slots = EditorV3Geometry.dockSlots(width:width,hasSource:source)
                XCTAssertGreaterThanOrEqual(slots,4)
                XCTAssertLessThanOrEqual(Double(slots*44+30+(source ? 44 : 0)),width)
            }
        }
    }

    func testV3InitialPrimaryStylePersistsAndStickerStyleDoesNotCopyIdentity() throws {
        let root=directory(); defer { try? FileManager.default.removeItem(at:root) }
        let store=PersonalStore(root:root), day=PersonalDay.today
        var template=PersonalLayer(sticker:"",at:LayerPoint(x:0.25,y:0.15),kind:.text)
        template.primaryNote=true; template.autoTextWidth=true; template.typeface = .serif
        template.customInk=JournalRGB(r:0.2,g:0.4,b:0.6)
        try store.draft("Hi",day:day,template:template)
        try store.draft("Hi again",day:day)
        try store.finish(day)
        let note=try XCTUnwrap(PersonalStore(root:root).displayPage(day).items.first)
        XCTAssertEqual(note.typeface,.serif)
        XCTAssertEqual(note.customInk,template.customInk)
        XCTAssertEqual(note.content,"Hi again")
        let target=PersonalLayer(sticker:"target",at:.center)
        var style=PersonalLayer(sticker:"source",at:LayerPoint(x:0.1,y:0.1))
        style.edge = .cream; style.objectOpacity=0.5; style.angle=23
        let copy=target.applyingStickerAppearance(style)
        XCTAssertEqual(copy.id,target.id)
        XCTAssertEqual(copy.sticker,target.sticker)
        XCTAssertEqual(copy.at,target.at)
        XCTAssertEqual(copy.angle,target.angle)
        XCTAssertEqual(copy.edge,.cream)
        XCTAssertEqual(copy.objectOpacity,0.5)
    }

    func testV3AutoTextWidthAndLegacyWidthPreserveAnchor() throws {
        var layer = PersonalLayer(sticker:"",at:.center,kind:.text)
        layer.content = "Hi"
        XCTAssertEqual(layer.noteWidth,280)
        layer.autoTextWidth = true
        XCTAssertLessThan(layer.noteWidth,80)
        layer.angle = 41
        let next = layer.reflowingText(String(repeating:"中文 W 🙂 ",count:80))
        XCTAssertEqual(next.noteWidth,280)
        func corner(_ item:PersonalLayer) -> CGPoint {
            let size=item.logicalSize()
            let a = CGFloat(item.angle) * CGFloat.pi / 180
            let c: CGFloat = cos(a)
            let s: CGFloat = sin(a)
            return CGPoint(x: CGFloat(item.at.x) * 340 - size.width/2*c + size.height/2*s,
                           y: CGFloat(item.at.y) * 340 - size.width/2*s - size.height/2*c)
        }
        XCTAssertEqual(corner(layer).x,corner(next).x,accuracy:0.001)
        XCTAssertEqual(corner(layer).y,corner(next).y,accuracy:0.001)
        let manual=next.reflowingWidth(125)
        XCTAssertEqual(manual.autoTextWidth,false)
        XCTAssertEqual(manual.reflowingText("x").noteWidth,125)
        XCTAssertLessThan(next.reflowingText("x").noteWidth,80)
        let decoded=try JSONDecoder().decode(PersonalLayer.self,from:JSONEncoder().encode(manual))
        XCTAssertEqual(decoded,manual)
    }

    func testV3PhotoShapeAndStyleSurviveUndoRestartAndBackup() throws {
        let root=directory(); defer { try? FileManager.default.removeItem(at:root) }
        let store=PersonalStore(root:root), day=PersonalDay.today
        let data=try png(.red)
        let original=try XCTUnwrap(store.keepPhotos([data],day:day).first)
        store.beginHistory()
        var shaped=original
        shaped.photoShape = .star; shaped.cornerFraction=0.33
        shaped.photoSaturation=0.5; shaped.objectOpacity=0.8
        shaped.photoBorderWidth=4.5; shaped.photoBorderColor=JournalRGB(r:0.2,g:0.4,b:0.6)
        try store.update(shaped,day:day)
        // Nonrectangular shapes do not author a corner radius.
        shaped.localStyleProperties = [.photoShape, .photoOpacity, .photoBorderWidth, .photoBorderColor]
        XCTAssertEqual(store.displayPage(day).items.first,shaped)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day).items.first,original)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day).items.first,shaped)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.displayPage(day).items.first,shaped)
        XCTAssertEqual(reopened.bytes(original.sticker),data)
        let target=directory(); defer { try? FileManager.default.removeItem(at:target) }
        let restored=PersonalStore(root:target)
        try restored.restore(reopened.backup())
        XCTAssertEqual(restored.displayPage(day).items.first,shaped)
    }

    func testV3ReplacementPreservesPlacementShapeAndVisibleAspect() throws {
        let root=directory(); defer { try? FileManager.default.removeItem(at:root) }
        let store=PersonalStore(root:root), day=PersonalDay.today
        func image(_ size:CGSize)->Data {
            UIGraphicsImageRenderer(size:size).pngData { c in
                UIColor.red.setFill(); c.cgContext.fill(CGRect(origin:.zero,size:size))
            }
        }
        let before=try XCTUnwrap(store.keepPhotos([image(CGSize(width:240,height:120))],day:day).first)
        var photo=before
        photo.crop=PhotoCrop(x:0.2,y:0.1,width:0.6,height:0.7)
        photo.angle=18; photo.photoBorderWidth=3; photo.photoFrame = .white
        try store.update(photo,day:day)
        photo.localStyleProperties = [.photoBorderWidth]
        store.beginHistory()
        let newData=image(CGSize(width:100,height:300))
        try store.replacePhoto(newData,objectID:photo.id,day:day)
        let replaced=try XCTUnwrap(store.displayPage(day).items.first)
        XCTAssertEqual(replaced.id,photo.id)
        XCTAssertEqual(replaced.at,photo.at)
        XCTAssertEqual(replaced.angle,photo.angle)
        XCTAssertEqual(replaced.photoBorderWidth,photo.photoBorderWidth)
        XCTAssertEqual(replaced.photoFrame,photo.photoFrame)
        XCTAssertEqual(replaced.logicalAspect,photo.logicalAspect,accuracy:0.00001)
        XCTAssertEqual(store.bytes(replaced.sticker),newData)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day).items.first,photo)
    }

    func testV3ExtremeAspectCropPersistsAndPanPreservesSquare() throws {
        for aspect in [0.01,100.0] {
            let rect=try XCTUnwrap(EditorV3Geometry.presetWindow(CGRect(x:0,y:0,width:1,height:1),sourceAspect:aspect,targetAspect:1))
            let crop=PhotoCrop(x:rect.minX,y:rect.minY,width:rect.width,height:rect.height)
            XCTAssertTrue(crop.valid)
            let moved=EditorV3Geometry.reframe(rect,dx:0.3,dy:-0.3,zoom:1.8,minimum:EditorV3Geometry.minimumCropDimension)
            let final=PhotoCrop(x:moved.minX,y:moved.minY,width:moved.width,height:moved.height)
            XCTAssertTrue(final.valid)
            XCTAssertEqual(aspect*moved.width/moved.height,1,accuracy:0.00001)
            var photo=PersonalLayer(sticker:"photo",at:.center,kind:.photo)
            photo.photoAspect=aspect; photo.crop=final
            XCTAssertEqual(photo.logicalAspect,1,accuracy:0.00001)
            XCTAssertEqual(try JSONDecoder().decode(PersonalLayer.self,from:JSONEncoder().encode(photo)),photo)
        }
    }

    func testDirectCropGeometryClampsAndKeepsOppositeCorner() throws {
        let crop = PhotoCrop(x: 0.2, y: 0.2, width: 0.6, height: 0.6)
        let resized = crop.resizing(.topLeft, dx: 0.15, dy: -0.4)
        XCTAssertTrue(resized.valid)
        XCTAssertEqual(resized.x + resized.width, 0.8, accuracy: 0.00001)
        XCTAssertEqual(resized.y + resized.height, 0.8, accuracy: 0.00001)
        XCTAssertEqual(resized.y, 0)
        let tiny = crop.resizing(.bottomRight, dx: -2, dy: -2)
        XCTAssertTrue(tiny.valid)
        XCTAssertEqual(tiny.width, 0.1, accuracy: 0.00001)
        XCTAssertEqual(tiny.height, 0.1, accuracy: 0.00001)
        let shifted = crop.translated(dx: 1, dy: -1)
        XCTAssertTrue(shifted.valid)
        XCTAssertEqual(shifted.x, 0.4, accuracy: 0.00001)
        XCTAssertEqual(shifted.y, 0)
        XCTAssertEqual(shifted.width, crop.width)
    }

    func testAutoLayoutAtomicIdentityLockedAndUndo() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        try store.draft("A quiet afternoon and coffee.", day: day)
        try store.finish(day)
        let a = try store.place(png(.red), original: png(.white), day: day, at: .center)
        _ = try store.place(png(.blue), original: png(.black), day: day, at: .center)
        var locked = a.layer
        locked.locked = true
        try store.update(locked, day: day)
        let source = store.displayPage(day)
        store.beginHistory()
        // The approved layout is the single fixed-page flow, not the retired
        // independent template modes. Identity and locked content are strict.
        let proposed = try JournalFixedLayout.generate(source, ratio: .portrait)
        XCTAssertEqual(proposed.items.map(\.id), source.items.map(\.id))
        XCTAssertEqual(proposed.items.first(where: { $0.id == locked.id }), locked)
        XCTAssertTrue(proposed.fitsPaper)
        XCTAssertEqual(store.displayPage(day), source, "Preview must not mutate storage")
        var tampered=proposed
        tampered.elementStyleDefaults = source.elementStyleDefaults == nil ? [:] : nil
        XCTAssertThrowsError(try store.applyAutoLayout(tampered,source:source,day:day))
        tampered=proposed;tampered.lamplightGridManaged = !(source.lamplightGridManaged ?? false)
        XCTAssertThrowsError(try store.applyAutoLayout(tampered,source:source,day:day))
        tampered=proposed;tampered.layoutApplied = !(source.layoutApplied ?? false)
        XCTAssertThrowsError(try store.applyAutoLayout(tampered,source:source,day:day))
        XCTAssertEqual(store.displayPage(day),source)
        XCTAssertEqual(PersonalStore(root:root).displayPage(day),source)
        try store.applyAutoLayout(proposed, source: source, day: day)
        XCTAssertEqual(store.displayPage(day), proposed)
        XCTAssertEqual(PersonalStore(root: root).displayPage(day), proposed)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day), source)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day), proposed)
        XCTAssertThrowsError(try store.applyAutoLayout(proposed, source: source, day: day))
    }

    func testLongExportSplitRetainsEveryRasterRow() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 701)).image { context in
            UIColor.red.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 100, height: 701))
        }
        let parts = try JournalExport.split(image)
        XCTAssertGreaterThan(parts.count, 1)
        let raster = try XCTUnwrap(image.cgImage)
        XCTAssertEqual(parts.compactMap { $0.cgImage?.height }.reduce(0, +), raster.height)
        XCTAssertTrue(parts.allSatisfy { $0.cgImage?.width == raster.width })
    }

    func testLongBatchRowsStayMultiColumnAndPreserveExisting() throws {
        let page = PersonalPage()
        let incoming = (0..<37).map { index -> PersonalLayer in
            var layer = PersonalLayer(sticker: "test-\(index)", at: .center)
            layer.stickerAspect = index.isMultiple(of: 3) ? 0.7 : 1.2
            return layer
        }
        let result = try page.arrangedBatch(incoming, columns: 3)
        XCTAssertEqual(result.map(\.id), incoming.map(\.id))
        let frames = result.map { item -> CGRect in
            let size = item.logicalSize()
            return CGRect(x: item.at.x * 340 - size.width / 2, y: item.at.y * 340 - size.height / 2,
                          width: size.width, height: size.height)
        }
        XCTAssertTrue(frames.allSatisfy { $0.minX >= 15.9 && $0.maxX <= 324.1 })
        for i in frames.indices {
            for j in frames.indices where j > i { XCTAssertFalse(frames[i].intersects(frames[j])) }
        }
        let counts = Dictionary(grouping: frames, by: { Int(($0.minY * 100).rounded()) }).values.map(\.count)
        XCTAssertTrue(counts.allSatisfy { $0 >= 2 && $0 <= 3 })
        var occupied = page
        occupied.items = result
        let next = try occupied.arrangedBatch(incoming, columns: 3)
        XCTAssertTrue(next.allSatisfy { item in
            let minY = item.at.y * 340 - item.logicalSize().height / 2
            return minY > (frames.map(\.maxY).max() ?? 0)
        })
        XCTAssertEqual(occupied.items, result)
    }

    func testMultiPhotoRowsKeepPriorContentAndRestoreExactly() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today
        try store.draft("Existing note", day: day)
        try store.finish(day)
        let before = store.notebook
        let existing = store.page(day).items
        func image(_ color: UIColor, _ size: CGSize) throws -> Data {
            let bitmap = UIGraphicsImageRenderer(size: size).image { context in
                color.setFill(); context.cgContext.fill(CGRect(origin: .zero, size: size))
            }
            return try XCTUnwrap(bitmap.pngData())
        }
        let photos = try [image(.red, CGSize(width: 90, height: 120)),
                          image(.blue, CGSize(width: 80, height: 110)),
                          image(.green, CGSize(width: 160, height: 90))]
        // CI proved 24 images can fit after the approved incoming-only
        // scale search. Use a batch whose minimum non-overlapping area
        // mathematically exceeds the paper, preserving the atomic overflow gate.
        // r6 F20 makes overlap intentional but caps one static import at 30.
        let overflowCount = 31
        let oversized = try (0..<overflowCount).map { index in
            try image(UIColor(hue: CGFloat(index)/CGFloat(overflowCount), saturation: 0.85, brightness: 0.8, alpha: 1),
                      CGSize(width: 90, height: 120))
        }
        XCTAssertEqual(Set(oversized.map(PersonalStore.digest)).count, oversized.count, "Overflow inputs must be distinct")
        store.beginHistory()

        // A fixed 3:4 page cannot silently grow to accept an oversized
        // batch. The original note, order, library, and undo stack survive.
        XCTAssertThrowsError(try store.keepPhotos(oversized, day: day)) { error in
            guard case PersonalStorageError.paperOverflow = error else {
                return XCTFail("Expected a capacity error, received: \(error)")
            }
        }
        XCTAssertEqual(store.notebook, before)
        XCTAssertEqual(store.page(day).items, existing)
        XCTAssertFalse(store.canUndoEdit)

        // Recovery is an independent Diary page, not moving/deleting the
        // original content. All bytes remain available after a restart.
        let next = try store.appendBookPage(.diary)
        let placed = try store.keepPhotos([photos[0]], day: next)
        XCTAssertEqual(placed.count, 1)
        XCTAssertEqual(store.page(day).items, existing)
        XCTAssertEqual(store.page(next).items, placed)
        XCTAssertTrue(store.page(next).fitsPaper)
        XCTAssertEqual(store.bytes(try XCTUnwrap(placed.first?.sticker)), photos[0])
        let reopened = PersonalStore(root: root)
        XCTAssertEqual(reopened.page(day).items, existing)
        XCTAssertEqual(reopened.page(next).items, placed)
    }

    func testPaperChoiceIsIndependentFromThemeAndUndoable() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PersonalStore(root: root), day = PersonalDay.today, past = "2024-10-05"
        try store.draft("Existing", day: past); try store.finish(past)
        try store.defaultPaper(.rough)
        try store.draft("Today", day: day); try store.finish(day)
        XCTAssertEqual(store.page(day).finish, .rough)
        XCTAssertEqual(store.page(past).finish, .fine)
        try store.theme(.moss)
        store.beginHistory()
        try store.paper(.frosted, day: day)
        XCTAssertEqual(store.page(day).finish, .frosted)
        XCTAssertEqual(store.notebook.theme, .moss)
        try store.undoEdit()
        XCTAssertEqual(store.page(day).finish, .rough)
        try store.redoEdit()
        XCTAssertEqual(PersonalStore(root: root).page(day).finish, .frosted)
        XCTAssertEqual(store.page(past).finish, .fine)
    }

    func testLegacyPhotoGeometryKeepsOriginalAspectAndBytes() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 60)).image { context in
            UIColor.brown.setFill(); context.cgContext.fill(CGRect(x: 0, y: 0, width: 120, height: 60))
        }
        let data = try XCTUnwrap(image.pngData()), key = PersonalStore.digest(data)
        let day = PersonalDay.today
        let old: [String: Any] = ["version": 1, "notebook": [
            "pages": [day: ["text": "", "photos": [key], "layers": [], "finish": "Fine paper"]],
            "drafts": [:], "theme": "Coffee", "stickers": [:]
        ], "media": [key: data.base64EncodedString()]]
        let store = PersonalStore(root: root)
        try store.restore(JSONSerialization.data(withJSONObject: old))
        let photo = try XCTUnwrap(store.page(day).items.first)
        XCTAssertEqual(photo.photoAspect ?? 0, 2, accuracy: 0.01)
        XCTAssertEqual(photo.logicalSize().width / photo.logicalSize().height, 2, accuracy: 0.01)
        XCTAssertEqual(store.bytes(key), data)
        XCTAssertEqual(PersonalStore(root: root).page(day), store.page(day))
        var framed = photo
        framed.photoFrame = .polaroid
        let size = framed.logicalSize(), padding = framed.photoPadding
        XCTAssertEqual((size.width - 2*padding.side)/(size.height-padding.side-padding.bottom), 2, accuracy: 0.01)
    }

    func testNotebook365DaysAnd1000PlacementsRoundTrip() throws {
        let root = directory(), dest = directory(), archive = directory()
        defer { for url in [root, dest, archive] { try? FileManager.default.removeItem(at: url) } }
        let store = PersonalStore(root: root), day = PersonalDay.today
        let asset = try store.place(png(.green), original: png(.brown), day: day, at: .center).layer
        var notebook = store.notebook
        notebook.pages = [:]
        let calendar = PersonalDay.calendar
        for index in 0..<365 {
            let date = try XCTUnwrap(calendar.date(byAdding: .day, value: -index, to: Date()))
            let key = PersonalDay.key(date)
            var page = PersonalPage()
            page.text = "Memory \(index)"
            for n in 0..<(index < 270 ? 3 : 2) {
                var item = asset; item.id = UUID(); item.at = LayerPoint(x: 0.5, y: Double(n+1)/2)
                page.items.append(item)
            }
            notebook.pages[key] = page
        }
        XCTAssertEqual(notebook.pages.count, 365)
        XCTAssertEqual(notebook.pages.values.reduce(0) { $0 + $1.layers.count }, 1000)
        let (_, media) = try store.archiveSnapshot()
        let started = Date()
        try store.commitArchive(notebook)
        XCTAssertEqual(store.searchDays("Memory 364").count, 1)
        try PersonalArchive.export(notebook, mediaDirectory: media, to: archive)
        let restored = PersonalStore(root: dest)
        guard case .archive(let decoded) = try PersonalArchive.read(archive, stagingIn: dest.appendingPathComponent("Media")) else {
            return XCTFail("Expected archive")
        }
        try restored.commitArchive(decoded)
        XCTAssertEqual(restored.notebook, notebook)
        print("365-day/1000-placement shared-media fixture: \(Date().timeIntervalSince(started))s")
    }

    func testStreamedArchiveExceedsLegacy180MBLimit() throws {
        // Independently encoded 2048x2048 noise PNGs are real valid images,
        // not padding bytes appended to a tiny fixture.
        let root = directory(), dest = directory(), archive = directory()
        defer { for url in [root, dest, archive] { try? FileManager.default.removeItem(at: url) } }
        let store = PersonalStore(root: root)
        let started = Date()
        var total: Int = 0
        var keys: [String] = []
        let side = 2048
        for index in 0..<20 {
            if total > 190_000_000 { break }
            try autoreleasepool {
                var pixels = Data(count: side * side * 4)
                var state = UInt32(index + 1) &* 0x9E3779B9
                pixels.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
                    let words = raw.bindMemory(to: UInt32.self)
                    for i in words.indices {
                        state ^= state << 13
                        state ^= state >> 17
                        state ^= state << 5
                        words[i] = state
                    }
                }
                let provider = try XCTUnwrap(CGDataProvider(data: pixels as CFData))
                let bitmap = try XCTUnwrap(CGImage(width: side, height: side, bitsPerComponent: 8,
                    bitsPerPixel: 32, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                    provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
                let data = try XCTUnwrap(UIImage(cgImage: bitmap).pngData())
                let date = try XCTUnwrap(PersonalDay.calendar.date(byAdding: .day, value: -index, to: Date()))
                try store.keepPhoto(data, day: PersonalDay.key(date))
                keys.append(PersonalStore.digest(data))
                total += data.count
            }
        }
        XCTAssertGreaterThan(total, 180_000_000)
        XCTAssertEqual(Set(keys).count, keys.count)
        let (snapshot, media) = try store.archiveSnapshot()
        try PersonalArchive.export(snapshot, mediaDirectory: media, to: archive)
        let size = try XCTUnwrap(archive.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        XCTAssertGreaterThan(size, 180_000_000)
        let restored = PersonalStore(root: dest)
        guard case .archive(let decoded) = try PersonalArchive.read(archive, stagingIn: dest.appendingPathComponent("Media")) else {
            return XCTFail("Expected archive")
        }
        try restored.commitArchive(decoded)
        XCTAssertEqual(restored.notebook, snapshot)
        for key in keys {
            try autoreleasepool {
                let data = try XCTUnwrap(restored.bytes(key))
                XCTAssertEqual(PersonalStore.digest(data), key)
            }
        }
        print("Large archive bytes=\(size), images=\(keys.count), elapsed=\(Date().timeIntervalSince(started))s")
    }

    func testValidCanvasPositionClampsAtEdgesWithoutChangingAspect() {
        let canvas = CGRect(x: 10, y: 20, width: 300, height: 340)
        let result = LayerPoint.at(CGPoint(x: 289, y: 30), in: canvas, size: CGSize(width: 120, height: 50))
        XCTAssertEqual(result.x, 0.8, accuracy: 0.001)
        XCTAssertEqual(result.y, 25.0 / 340, accuracy: 0.001)
        XCTAssertEqual(PersonalCapture.fit(CGSize(width: 200, height: 80), max: 100), CGSize(width: 100, height: 40))
    }
    func testV31DecorationRoundTripNoMediaAndUndo() throws {
        let root=directory(), destination=directory()
        // Create both isolated fixture roots before store initialization; report
        // filesystem setup errors at their source rather than during restore.
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at:root); try? FileManager.default.removeItem(at:destination) }
        let store=PersonalStore(root:root), day=PersonalDay.today
        for kind in JournalDecorationKind.allCases {
            var object=try store.addDecoration(.preset(kind,date:day),day:day)
            object.decoration?.width=155; object.decoration?.stroke=2.5
            object.at = try XCTUnwrap(store.page(day).clampedFixedPosition(for: object, near: object.at))
            try store.update(object,day:day)
            XCTAssertTrue(store.page(day).fitsPaper)
            XCTAssertEqual(store.page(day).items.last,object)
            XCTAssertTrue(object.decoration?.valid == true)
        }
        XCTAssertTrue(PersonalStore.referencedKeys(store.notebook).isEmpty)
        XCTAssertTrue(store.page(day).layers.isEmpty)
        XCTAssertNil(store.representativeLayer(day))
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.page(day),store.page(day))
        let restored=PersonalStore(root:destination)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.page(day),store.page(day))
        let first=try XCTUnwrap(restored.page(day).items.first)
        let copy=try restored.duplicateLayer(first,day:day)
        XCTAssertNotEqual(copy.id,first.id)
        try restored.remove(copy.id,day:day)
        try restored.restoreRemovedLayer(copy,day:day,index:0)
        XCTAssertEqual(restored.page(day).items.first,copy)
    }
    func testVectorKitLayerIdentityTintAndBackup() throws {
        let root=directory(), destination=directory()
        // Create both isolated fixture roots before store initialization; report
        // filesystem setup errors at their source rather than during restore.
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at:root); try? FileManager.default.removeItem(at:destination) }
        let store=PersonalStore(root:root), day=PersonalDay.today
        let asset=try XCTUnwrap(VectorKitBundle.asset("a-06"))
        var layer=try store.addDecoration(VectorKitBundle.decoration(asset),day:day)
        XCTAssertTrue(layer.isDecoration)
        XCTAssertFalse(layer.hasMedia)
        XCTAssertEqual(layer.decoration?.kitAssetID,"a-06")
        XCTAssertNil(store.representativeLayer(day))
        layer.scale=1.5; layer.angle=24
        layer.decoration?.kitTint=JournalRGB(r:0.2,g:0.4,b:0.6)
        layer.at = try XCTUnwrap(store.page(day).clampedFixedPosition(for: layer, near: layer.at))
        try store.update(layer,day:day)
        XCTAssertTrue(store.page(day).fitsPaper)
        XCTAssertEqual(PersonalStore(root:root).page(day).items,[layer])
        let restored=PersonalStore(root:destination)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.page(day).items,[layer])
        XCTAssertTrue(PersonalStore.referencedKeys(store.notebook).isEmpty)
        var invalid=layer
        invalid.decoration?.kitAssetID="a-99"
        invalid.decoration?.kitTint=nil
        XCTAssertThrowsError(try store.update(invalid,day:day))
        XCTAssertEqual(store.page(day).items,[layer])
        let copy=try store.duplicateLayer(layer,day:day)
        XCTAssertNotEqual(copy.id,layer.id)
        XCTAssertEqual(copy.decoration,layer.decoration)
        try store.remove(copy.id,day:day)
        XCTAssertEqual(store.page(day).items,[layer])
    }
    func testCompactTemplateTextNeverWrapsIntoRuleAtRenderScale() async throws {
        let root=directory()
        defer { try? FileManager.default.removeItem(at:root) }
        let store=PersonalStore(root:root),day=PersonalDay.today
        let sticker=try store.place(png(.brown),original:nil,day:"2024-10-05",at:.center).layer
        let request=JournalTemplateRequest(day:day,source:store.displayPage(day),keys:[sticker.sticker],initialTemplate:"compression")
        let proposal=try await store.prepareVectorTemplate(request,templateID:"compression")
        let footer=try XCTUnwrap(proposal.page.items.first { $0.content=="Little things worth keeping." })
        let rule=try XCTUnwrap(proposal.page.items.filter { $0.decoration?.kitAssetID=="c-42" }.max { $0.at.y<$1.at.y })
        func bounds(_ item:PersonalLayer)->CGRect {
            let s=item.logicalSize()
            return CGRect(x:item.at.x*340-s.width/2,y:item.at.y*340-s.height/2,width:s.width,height:s.height)
        }
        XCTAssertLessThan(bounds(footer).maxY,bounds(rule).minY,"Footer must clear the lower rule")
        let labels=proposal.page.items.filter { $0.templateCompactText==true }
        for item in labels {
            let lines=(item.content ?? "").components(separatedBy:"\n").count
            for unit in [CGFloat(0.4),1,2,4] {
                let logical=item.logicalSize()
                let size=CGSize(width:logical.width*unit,height:logical.height*unit)
                let ink=JournalCompactTextArt.inkLines(layer:item,size:size,unit:unit)
                XCTAssertEqual(ink.count,lines)
                for line in ink {
                    XCTAssertTrue(CGRect(origin:.zero,size:size).insetBy(dx:-0.0001,dy:-0.0001).contains(line.rect))
                }
            }
        }
        var multi=footer
        multi.content="A little space for myself.\nA few things worth keeping."
        let size=multi.logicalSize()
        let ink=JournalCompactTextArt.inkLines(layer:multi,size:size,unit:1)
        XCTAssertEqual(ink.count,2)
        if ink.count==2 { XCTAssertLessThanOrEqual(ink[0].rect.maxY,ink[1].rect.minY) }
    }

    func testSourceLabelInkBoundsAndEditedUnicodeFit() throws {
        let catalog=try VectorKitBundle.catalog()
        let assets=catalog.assets.filter { KitLabelTypography.source[$0.id] != nil }
        XCTAssertEqual(assets.count,44)
        for asset in assets {
            let metrics=try XCTUnwrap(KitLabelTypography.source[asset.id])
            XCTAssertTrue(VectorKitBundle.isNativeComponent(asset))
            let original=VectorKitBundle.defaultComponentText(asset)
            let color=KitComponentSpec.rgb(0x191919)
            for (text,isOriginal) in [(original,true),("今天的 Moments / A little longer",false)] {
                let line=metrics.line(text,color:color)
                let fit=try XCTUnwrap(metrics.fitted(line,isOriginal:isOriginal),asset.id)
                XCTAssertGreaterThan(fit.scale,0)
                XCTAssertLessThanOrEqual(fit.bounds.width*fit.scale,(isOriginal ? metrics.width:metrics.editableWidth)+0.00001)
                XCTAssertLessThanOrEqual(fit.bounds.height*fit.scale,metrics.height+0.00001)
                let native=VectorKitBundle.decoration(asset)
                XCTAssertTrue(VectorKitBundle.valid(native))
            }
        }
    }

    func testNativeKitComponentFieldsAndRoundTrip() throws {
        let root=directory(), destination=directory()
        defer { try? FileManager.default.removeItem(at:root); try? FileManager.default.removeItem(at:destination) }
        let store=PersonalStore(root:root)
        // Large galleries must span recoverable fixed pages rather than
        // implicitly expanding a 3:4 page or dropping a native component.
        var day=try store.appendBookPage(.diary)
        var pagesByAsset:[String:String]=[:]
        let catalog=try VectorKitBundle.catalog()
        let native=catalog.assets.filter(VectorKitBundle.isNativeComponent)
        XCTAssertEqual(native.count,69)
        XCTAssertEqual(Set(native.map(\.id)),Set(KitComponentSpec.specs.keys))
        for asset in native {
            let original=VectorKitBundle.decoration(asset,day:day)
            let spec=try XCTUnwrap(original.kitComponentSpec)
            XCTAssertEqual(spec.fields,asset.editableFields)
            XCTAssertTrue(VectorKitBundle.valid(original),asset.id)
            let beforeInsert=store.notebook
            var layer:PersonalLayer
            do {
                layer=try store.addDecoration(original,day:day)
            } catch PersonalStorageError.paperOverflow {
                // The failed insertion must be atomic; make an independent
                // Diary page and retry the exact same component unchanged.
                XCTAssertEqual(store.notebook,beforeInsert,asset.id)
                day=try store.appendBookPage(.diary)
                layer=try store.addDecoration(original,day:day)
            }
            pagesByAsset[asset.id]=day
            if var data=layer.decoration?.kitData {
                for key in data.strings.keys {
                    if key=="startDate" { data.strings[key]="2024-02-29" }
                    else if key=="endDate" { data.strings[key]="2024-03-06" }
                    else { data.strings[key]="Edited" }
                }
                if data.scalar != nil { data.scalar=spec.family == .count ? 7.5 : 0.62 }
                if data.flags != nil { data.flags=[true,false,true,false,true,false,true] }
                if data.items != nil { data.items=[KitChecklistItem(text:"Read",checked:true),KitChecklistItem(text:"Walk"),KitChecklistItem(text:"Write",checked:true)] }
                XCTAssertTrue(data.valid(for:spec),asset.id)
                layer.decoration?.kitData=data
            } else if spec.family == .palette {
                layer.decoration?.kitColors=[KitComponentSpec.rgb(0xff0000),KitComponentSpec.rgb(0x00ff00),KitComponentSpec.rgb(0x0000ff)]
            } else if spec.textKind == "date" {
                layer.decoration?.kitText="2024-02-29"
            } else if spec.textKind == "number" {
                layer.decoration?.kitText="123"
            } else { layer.decoration?.kitText="今天的 Moments" }
            if spec.colorEditable {
                layer.decoration?.color=KitComponentSpec.rgb(0x24372a)
                layer.decoration?.kitBackground=KitComponentSpec.rgb(0xf4e8d9)
            }
            try store.update(layer,day:day)
            XCTAssertEqual(store.page(day).items.last,layer,asset.id)
        }
        let source=store.notebook
        XCTAssertEqual(source.pages.values.flatMap(\.items).filter(\.isDecoration).count,69)
        XCTAssertEqual(pagesByAsset.count,69)
        XCTAssertTrue(source.pages.values.allSatisfy(\.fitsPaper))
        XCTAssertEqual(PersonalStore(root:root).notebook,source)
        let restored=PersonalStore(root:destination)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.notebook,source)
        for id in ["a-12","a-31","e-09","a-20","b-05","b-08","b-09","c-19"] {
            let assetDay=try XCTUnwrap(pagesByAsset[id])
            var invalid=try XCTUnwrap(source.pages[assetDay]?.items.first { $0.decoration?.kitAssetID==id })
            if id=="a-12" { invalid.decoration?.kitText="abc" }
            if id=="a-31" { invalid.decoration?.kitText="2026-02-29" }
            if id=="e-09" { invalid.decoration?.kitColors=[] }
            if id=="a-20" { invalid.decoration?.kitData?.scalar=1.5 }
            if id=="b-05" { invalid.decoration?.kitData?.strings["endDate"]="2020-01-01" }
            if id=="b-08" { invalid.decoration?.kitData?.flags=[] }
            if id=="b-09" { invalid.decoration?.kitData?.items=[] }
            if id=="c-19" { invalid.decoration?.kitData?.strings["url"]="https://example.invalid" }
            XCTAssertThrowsError(try store.update(invalid,day:assetDay))
        }
        XCTAssertEqual(store.notebook,source)
    }
    func testOptionalKitPhotoLayoutsAtomicNativePhotos() throws {
        func checked<T>(_ phase:String,_ operation:() throws ->T)throws->T {
            do {print("KIT_LAYOUT_PHASE \(phase) start");let result=try operation();print("KIT_LAYOUT_PHASE \(phase) success");return result}
            catch {XCTFail("Kit photo layout phase [\(phase)] failed: \(error)");throw error}
        }
        let root=directory(),destination=directory()
        defer { try? FileManager.default.removeItem(at:root);try? FileManager.default.removeItem(at:destination) }
        let store=PersonalStore(root:root),day=PersonalDay.today
        // Keep the original constrained 3:4 case explicit after the notebook
        // default moved to 9:16. On a tall page d-10 can fit at full scale.
        let added=try checked("addText"){try store.addText("Keep me",day:day)}
        try store.applyPageRatio(.portrait,day:day)
        XCTAssertEqual(store.displayPage(day).paperRatio,.portrait)
        let existing=try XCTUnwrap(store.displayPage(day).items.first{$0.id==added.id})
        XCTAssertEqual(existing.content,added.content)
        let source=store.displayPage(day),before=store.notebook
        let assets=try checked("catalog"){try VectorKitBundle.catalog()}.assets.filter { $0.kind=="layout" }
        XCTAssertEqual(assets.count,10)
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=true
        let sizes=[CGSize(width:160,height:100),CGSize(width:90,height:190),CGSize(width:110,height:110)]
        let data=try sizes.enumerated().map { i,size in
            try XCTUnwrap(UIGraphicsImageRenderer(size:size,format:format).image { _ in
                [UIColor.red,.blue,.green][i].setFill()
                UIRectFill(CGRect(origin:.zero,size:size))
            }.pngData())
        }
        for asset in assets {
            let layout=try XCTUnwrap(asset.layout)
            let request=KitPhotoLayoutRequest(day:day,source:source)
            let proposal=try checked("preview-\(asset.id)"){try store.prepareKitPhotoLayout(request,layoutID:asset.id,data:Array(data.prefix(layout.slots.count)))}
            XCTAssertEqual(store.notebook,before)
            XCTAssertEqual(proposal.page.items.first,existing)
            let photos=Array(proposal.page.items.dropFirst(source.items.count))
            XCTAssertEqual(photos.count,layout.slots.count)
            XCTAssertTrue(proposal.page.fitsPaper,"Every preview must be committable on the fixed paper")
            let nominal=layout.frames(width:280)
            let factor=try XCTUnwrap(photos.first).logicalSize().width / (try XCTUnwrap(nominal.first)).width
            XCTAssertGreaterThan(factor,0)
            XCTAssertLessThanOrEqual(factor,1.00001)
            if asset.id=="d-10" {
                XCTAssertLessThan(factor,1,"The tall layout needs to fit below the existing text")
            }
            for (i,photo) in photos.enumerated() {
                XCTAssertTrue(photo.isPhoto)
                XCTAssertEqual(photo.sticker,PersonalStore.digest(data[i]))
                XCTAssertNil(store.bytes(photo.sticker),"Preview must not stage media")
                let size=photo.logicalSize()
                XCTAssertEqual(size.width,nominal[i].width*factor,accuracy:0.00001)
                XCTAssertEqual(size.height,nominal[i].height*factor,accuracy:0.00001)
                XCTAssertTrue(photo.normalizedCrop.valid)
            }
        }
        let request=KitPhotoLayoutRequest(day:day,source:source)
        let proposal=try checked("final-preview"){try store.prepareKitPhotoLayout(request,layoutID:"d-10",data:data)}
        store.beginHistory()
        try checked("apply"){try store.applyKitPhotoLayout(proposal)}
        XCTAssertEqual(store.page(day),proposal.page)
        XCTAssertThrowsError(try store.applyKitPhotoLayout(proposal))
        for media in proposal.records { XCTAssertEqual(store.bytes(media.key),media.bytes) }
        let restored=PersonalStore(root:destination)
        let backup=try checked("backup"){try store.backup()}
        try checked("restore"){try restored.restore(backup)}
        XCTAssertEqual(restored.page(day),proposal.page)
        let original=try XCTUnwrap(store.page(day).items.last)
        var changed=original;changed.angle=15
        try checked("update"){try store.update(changed,day:day)}
        XCTAssertEqual(store.page(day).items.last,changed)
        try checked("undo"){try store.undoEdit()}
        XCTAssertEqual(store.page(day),proposal.page)
        try checked("undo-layout"){try store.undoEdit()}
        XCTAssertEqual(store.notebook,before)
    }

    func testKitPhotoLayoutRejectsCorruptSlotAndRollsBackStagedMedia() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let original=try store.addText("Keep me",day:day)
        let source=store.displayPage(day),before=store.notebook
        let data=try [png(.red),png(.blue),png(.green)]
        let request=KitPhotoLayoutRequest(day:day,source:source)
        let proposal=try store.prepareKitPhotoLayout(request,layoutID:"d-10",data:data)
        let first=try XCTUnwrap(proposal.records.first)
        let last=try XCTUnwrap(proposal.records.last)
        XCTAssertNotEqual(first.key,last.key)
        let invalidRecord=KitPhotoLayoutMedia(key:last.key,bytes:Data([0,1,2]),aspect:last.aspect)
        let invalid=KitPhotoLayoutProposal(request:request,layoutID:proposal.layoutID,
            records:Array(proposal.records.dropLast())+[invalidRecord],page:proposal.page,images:proposal.images)
        store.beginHistory()
        XCTAssertThrowsError(try store.applyKitPhotoLayout(invalid))
        XCTAssertEqual(store.notebook,before)
        XCTAssertFalse(store.canUndoEdit)
        for record in proposal.records {XCTAssertNil(store.bytes(record.key))}
        // Deterministic late-slot storage conflict: the first valid slot is
        // staged before this conflict, and must be rolled back without
        // deleting an object that already existed at the destination.
        let media=root.appendingPathComponent("Media",isDirectory:true)
        let occupied=media.appendingPathComponent(last.key,isDirectory:true)
        try FileManager.default.createDirectory(at:occupied,withIntermediateDirectories:false)
        XCTAssertThrowsError(try store.applyKitPhotoLayout(proposal))
        XCTAssertEqual(store.notebook,before)
        XCTAssertFalse(store.canUndoEdit)
        for record in proposal.records.dropLast() {
            XCTAssertFalse(FileManager.default.fileExists(atPath:media.appendingPathComponent(record.key).path))
        }
        var isDirectory:ObjCBool=false
        XCTAssertTrue(FileManager.default.fileExists(atPath:occupied.path,isDirectory:&isDirectory))
        XCTAssertTrue(isDirectory.boolValue)
        try FileManager.default.removeItem(at:occupied)
        try store.applyKitPhotoLayout(proposal)
        XCTAssertEqual(store.page(day).items.first,original)
        XCTAssertEqual(store.page(day),proposal.page)
        XCTAssertTrue(store.canUndoEdit)
        for record in proposal.records {XCTAssertEqual(store.bytes(record.key),record.bytes)}
        XCTAssertEqual(PersonalStore(root:root).page(day),proposal.page)
        try store.undoEdit()
        XCTAssertEqual(store.notebook,before)
    }

    func testTemplateAlphaTrimPreservesOriginalAndExportGeometry() async throws {
        let root=directory(),destination=directory()
        defer { try? FileManager.default.removeItem(at:root);try? FileManager.default.removeItem(at:destination) }
        let store=PersonalStore(root:root)
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:200,height:160),format:format).image { ctx in
            UIColor.red.setFill();ctx.cgContext.fill(CGRect(x:20,y:40,width:60,height:30))
            UIColor.blue.withAlphaComponent(0.02).setFill();ctx.cgContext.fill(CGRect(x:80,y:69,width:1,height:1))
        }
        let bytes=try XCTUnwrap(image.pngData())
        let original=try store.place(bytes,original:nil,day:"2024-10-05",at:.center).layer
        let day=PersonalDay.today,source=store.displayPage(day)
        let req=JournalTemplateRequest(day:day,source:source,keys:[original.sticker],initialTemplate:"compression")
        let proposal=try await store.prepareVectorTemplate(req,templateID:"compression")
        let placed=try XCTUnwrap(proposal.page.layers.first)
        let trim=try XCTUnwrap(placed.templateStickerTrim)
        XCTAssertEqual(trim.x,0.1,accuracy:1e-6)
        XCTAssertEqual(trim.y,0.25,accuracy:1e-6)
        XCTAssertEqual(trim.width,61.0/200,accuracy:1e-6)
        XCTAssertEqual(trim.height,30.0/160,accuracy:1e-6)
        XCTAssertEqual(try XCTUnwrap(placed.stickerAspect),61.0/30,accuracy:1e-6)
        let display=try XCTUnwrap(JournalStickerAlpha.crop(image,trim:trim)?.cgImage)
        XCTAssertEqual(display.width,61);XCTAssertEqual(display.height,30)
        let exported=try store.exportTrimmedSticker(placed,maximum:2160)
        XCTAssertEqual(exported.cgImage?.width,61);XCTAssertEqual(exported.cgImage?.height,30)
        XCTAssertEqual(UIImage(cgImage:display).pngData(),exported.pngData())
        try store.applyVectorTemplate(proposal)
        XCTAssertEqual(store.bytes(original.sticker),bytes)
        XCTAssertEqual(store.page("2024-10-05").layers,[original])
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.page(day),proposal.page)
        let restored=PersonalStore(root:destination)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.page(day),proposal.page)
        let export1=try JournalExport.render(day:day,page:proposal.page,theme:.coffee,images:[:],trimmedImages:[placed.id:exported])
        let export2=try JournalExport.render(day:day,page:restored.page(day),theme:.coffee,images:[:],
            trimmedImages:[placed.id:try restored.exportTrimmedSticker(placed,maximum:2160)])
        XCTAssertEqual(export1.cgImage?.width,export2.cgImage?.width)
        XCTAssertEqual(export1.pngData(),export2.pngData())
        var invalid=placed
        invalid.templateStickerTrim=TemplateStickerTrim(x:0.8,y:0,width:0.5,height:1)
        var invalidBook=store.notebook
        invalidBook.pages[day]?.items=proposal.page.items.map { $0.id==placed.id ? invalid:$0 }
        XCTAssertThrowsError(try PersonalStore.validateNotebook(invalidBook))
    }

    func testVectorTemplatePreviewApplyUndoAndStaleGuard() async throws {
        let root=directory(), destination=directory()
        // Create both isolated fixture roots before store initialization; report
        // filesystem setup errors at their source rather than during restore.
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at:root); try? FileManager.default.removeItem(at:destination) }
        let store=PersonalStore(root:root), day=PersonalDay.today, sourceDay="2024-10-05"
        var keys:[String]=[]
        for i in 0..<30 {
            let hue=CGFloat(i)/30
            // Source items belong to the sticker library, not thirty synthetic
            // placements on one bounded journal page.
            let data=try png(UIColor(hue:hue,saturation:0.9,brightness:0.8,alpha:1))
            let bitmap=try XCTUnwrap(UIImage(data:data)?.cgImage)
            let key=try await store.collectSticker(bitmap:bitmap,original:nil,key:nil,day:sourceDay,collection:nil)
            keys.append(key)
        }
        XCTAssertEqual(Set(keys).count,30)
        XCTAssertTrue(store.notebook.pages.isEmpty, "Library source fixtures must not create journal pages")
        let existing=try store.addText("Keep my note",day:day)
        // Retained legacy renderer, not the retired new-page template route.
        XCTAssertEqual(store.page(day).paperRatio,.story)
        try store.applyPageRatio(nil,day:day)
        XCTAssertNil(store.page(day).paperRatio)
        let before=store.notebook
        let source=store.displayPage(day)
        for id in ["compression","objects","food-notes"] {
            for n in [1,3,6,9,12,15,30] {
                let selected=Array(keys.prefix(n))
                let request=JournalTemplateRequest(day:day,source:source,keys:selected,initialTemplate:id)
                let p=try await store.prepareVectorTemplate(request,templateID:id)
                XCTAssertEqual(store.notebook,before,"Preview must not write")
                XCTAssertEqual(p.page.items.first,existing)
                XCTAssertEqual(Array(p.page.items.dropFirst(source.items.count)).filter(\.isSticker).map(\.sticker),selected)
                XCTAssertTrue(p.page.items.contains { $0.decoration?.kitAssetID=="e-09" && $0.decoration?.kind == .kitComponent })
                // Derive the complete text sequence from the frozen original JSON,
                // including the confirmed COMPRESSION/12 title C1 (not MOMENTS / date).
                let config=try VectorKitBundle.template(id)
                let capacity=config.maxStickersPerPage
                var expectedTexts:[String]=[]
                for start in stride(from:0,to:n,by:capacity) {
                    let count=min(capacity,n-start)
                    let variant=try XCTUnwrap(config.variants[String(count)])
                    let variables=["date":day,"pageNumber":String(start/capacity+1),
                                   "startDate":sourceDay,"endDate":sourceDay,"count":String(count)]
                    for element in variant.elements {
                        guard var text=element.text else { continue }
                        for (key,value) in variables { text=text.replacingOccurrences(of:"{{"+key+"}}",with:value) }
                        expectedTexts.append(text)
                    }
                }
                let actualTexts=p.page.items.dropFirst(source.items.count).filter(\.isText).compactMap(\.content)
                XCTAssertEqual(actualTexts,expectedTexts,"Original text content/order: \(id) / \(n)")
                XCTAssertFalse(p.page.items.contains { $0.content?.contains("{{")==true })
                XCTAssertTrue(p.page.items.filter { $0.isText && $0.id != existing.id }.allSatisfy { $0.templateCompactText == true })
                if id == "compression", n == 12 {
                    let rules=p.page.items.compactMap(\.decoration).filter { $0.kitAssetID=="c-42" }
                    XCTAssertTrue(rules.contains { $0.height < 2 && $0.kitStretchRule == true && $0.valid })
                    XCTAssertTrue(p.page.layers.contains { $0.templateStickerBaseEdge != nil })
                }
            }
        }
        let request=JournalTemplateRequest(day:day,source:source,keys:Array(keys.prefix(3)),initialTemplate:"compression")
        let proposal=try await store.prepareVectorTemplate(request,templateID:"compression")
        store.beginHistory()
        try store.applyVectorTemplate(proposal)
        XCTAssertEqual(store.page(day),proposal.page)
        XCTAssertEqual(PersonalStore(root:root).page(day),proposal.page)
        let restored=PersonalStore(root:destination)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.page(day),proposal.page)
        XCTAssertThrowsError(try store.applyVectorTemplate(proposal))
        try store.undoEdit()
        XCTAssertEqual(store.notebook,before)
    }
    func testV31FontOutlineAndFrameCodable() throws {
        var object=PersonalLayer(sticker:"",at:.center,kind:.text)
        object.fontPostScriptName="PingFangSC-Regular"; object.content="时光 Aa"
        XCTAssertEqual(try JSONDecoder().decode(PersonalLayer.self,from:JSONEncoder().encode(object)),object)
        var sticker=PersonalLayer(sticker:"sticker",at:.center)
        sticker.outlinePattern = .dot; sticker.outlineGap=6; sticker.edgeWidth=3
        XCTAssertEqual(try JSONDecoder().decode(PersonalLayer.self,from:JSONEncoder().encode(sticker)),sticker)
        for frame in PhotoFrameStyle.selectable {
            var photo=PersonalLayer(sticker:"photo",at:.center,kind:.photo)
            photo.photoFrame=frame
            XCTAssertEqual(try JSONDecoder().decode(PersonalLayer.self,from:JSONEncoder().encode(photo)),photo)
        }
    }


    func testObjectAtlasPreviewApplyAndReopen() async throws {
        let root=directory()
        defer { try? FileManager.default.removeItem(at:root) }
        let store=PersonalStore(root:root), day=PersonalDay.today
        var keys:[String]=[]
        for i in 0..<9 {
            let size=CGSize(width:60+10*i,height:100)
            let image=UIGraphicsImageRenderer(size:size).image { c in
                UIColor(hue:CGFloat(i)/9,saturation:0.8,brightness:0.7,alpha:1).setFill()
                c.cgContext.fillEllipse(in:CGRect(x:5,y:8,width:size.width-10,height:size.height-16))
            }
            let data=try XCTUnwrap(image.pngData())
            let shape=try XCTUnwrap(ObjectAtlasShapeReader.read(data))
            XCTAssertGreaterThan(shape.coverage,0.1)
            XCTAssertLessThan(shape.coverage,0.9)
            let bitmap=try XCTUnwrap(UIImage(data:data)?.cgImage)
            let key=try await store.collectSticker(bitmap:bitmap,original:nil,key:nil,day:"2024-10-05",collection:nil)
            keys.append(key)
        }
        XCTAssertTrue(store.notebook.pages.isEmpty, "Atlas fixture imports must remain library-only")
        let old=try store.addText("Preserve this",day:day)
        let before=store.notebook
        let source=store.displayPage(day)
        let request=JournalTemplateRequest(day:day,source:source,keys:keys,initialTemplate:ObjectAtlasPlanner.id)
        let first=try await store.prepareVectorTemplate(request,templateID:ObjectAtlasPlanner.id)
        let proposal=try await store.prepareVectorTemplate(request,templateID:ObjectAtlasPlanner.id,atlasVariant:1)
        XCTAssertEqual(first.page.items.dropFirst(source.items.count).map(\.sticker),keys)
        XCTAssertEqual(store.notebook,before)
        XCTAssertEqual(proposal.page.items.first,old)
        XCTAssertTrue(first.page.fitsPaper)
        XCTAssertTrue(proposal.page.fitsPaper)
        let layers=Array(proposal.page.items.dropFirst(source.items.count))
        XCTAssertEqual(layers.map(\.sticker),keys)
        XCTAssertTrue(layers.allSatisfy { $0.isSticker && $0.displayEdge == .white && $0.displayEdgeWidth==1 && !$0.displayShadow })
        store.beginHistory()
        try store.applyVectorTemplate(proposal)
        XCTAssertEqual(PersonalStore(root:root).page(day),proposal.page)
        XCTAssertThrowsError(try store.applyVectorTemplate(proposal))
        try store.undoEdit()
        XCTAssertEqual(store.notebook,before)
    }

    func testVectorAtlasArtStableSelectionAtomicAppendAndUndo() async throws {
        let root=directory(),temp=directory(),restoredRoot=directory()
        defer {for folder in [root,temp,restoredRoot] {try? FileManager.default.removeItem(at:folder)}}
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        let store=PersonalStore(root:root),day=PersonalDay.today
        let first=try store.place(png(.red),original:nil,day:"2024-10-05",at:.center).layer
        let second=try store.place(png(.blue),original:nil,day:"2024-10-05",at:.center).layer
        let existing=try store.reuse(first.sticker,day:day,at:.center).layer
        let source=store.displayPage(day),before=store.notebook
        let request=JournalTemplateRequest(day:day,source:source,keys:[first.sticker,second.sticker],initialTemplate:"compression")
        let editorial=try await store.prepareVectorTemplate(request,templateID:"compression")
        let atlas=try await store.prepareVectorTemplate(request,templateID:ObjectAtlasPlanner.id)
        let shuffled=try await store.prepareVectorTemplate(request,templateID:ObjectAtlasPlanner.id,atlasVariant:1)
        let layers=Array(atlas.page.items.dropFirst(source.items.count).filter(\.isSticker))
        XCTAssertEqual(editorial.page.items.dropFirst(source.items.count).filter(\.isSticker).map(\.id),layers.map(\.id))
        XCTAssertEqual(shuffled.page.items.dropFirst(source.items.count).filter(\.isSticker).map(\.id),layers.map(\.id))
        let recipe=StickerArtRecipe(style:.gouache,tone:.forest)
        let rendered=try StickerArtRenderer.renderSync(try XCTUnwrap(store.bytes(first.sticker)),recipe:recipe,maxEdge:480)
        let url=temp.appendingPathComponent("art.png")
        try rendered.write(to:url)
        store.beginHistory()
        XCTAssertThrowsError(try store.applyVectorTemplate(atlas,selected:[existing.id],recipe:recipe,rendered:[first.sticker:url]))
        XCTAssertThrowsError(try store.applyVectorTemplate(atlas,selected:[layers[0].id,layers[1].id],recipe:recipe,rendered:[first.sticker:url]))
        XCTAssertEqual(store.notebook,before)
        try store.applyVectorTemplate(atlas,selected:[layers[0].id],recipe:recipe,rendered:[first.sticker:url])
        var expected=atlas.page
        let index=try XCTUnwrap(expected.items.firstIndex(where:{$0.id==layers[0].id}))
        expected.items[index].sticker=PersonalStore.digest(rendered)
        expected.items[index].artOriginal=first.sticker
        XCTAssertEqual(store.displayPage(day),expected)
        XCTAssertEqual(store.displayPage(day).items.first,existing)
        let restored=PersonalStore(root:restoredRoot)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.displayPage(day),expected)
        try store.undoEdit()
        XCTAssertEqual(store.notebook,before)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day),expected)
    }

    func testCanvasArtSelectionUndoRestoreAndBackup() throws {
        let root=directory(),destination=directory(),temp=directory()
        defer {for folder in [root,destination,temp] {try? FileManager.default.removeItem(at:folder)}}
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        let store=PersonalStore(root:root),day=PersonalDay.today
        let first=try store.place(png(.red),original:nil,day:day,at:.center).layer
        let second=try store.reuse(first.sticker,day:day,at:LayerPoint(x:0.6,y:1.2)).layer
        var locked=try store.place(png(.blue),original:nil,day:day,at:LayerPoint(x:0.3,y:1.5)).layer
        locked.locked=true;try store.update(locked,day:day)
        _=try store.addText("Unchanged",day:day)
        let before=store.displayPage(day),initial=store.notebook
        let input=try XCTUnwrap(store.bytes(first.sticker))
        let output=try StickerArtRenderer.renderSync(input,recipe:.init(),maxEdge:480)
        let url=temp.appendingPathComponent("art.png");try output.write(to:url)
        store.beginHistory()
        XCTAssertThrowsError(try store.applyCanvasArt(source:before,day:day,selected:[locked.id],recipe:.init(),rendered:[locked.sticker:url]))
        XCTAssertEqual(store.notebook,initial)
        try store.applyCanvasArt(source:before,day:day,selected:[first.id,second.id],recipe:.init(),rendered:[first.sticker:url])
        let after=store.displayPage(day)
        XCTAssertEqual(after.items.map(\.id),before.items.map(\.id))
        for (old,new) in zip(before.items,after.items) {
            if [first.id,second.id].contains(old.id) {
                var expected=old;expected.sticker=PersonalStore.digest(output);expected.artOriginal=old.sticker
                XCTAssertEqual(new,expected)
            } else {XCTAssertEqual(old,new)}
        }
        XCTAssertEqual(store.notebook.stickers,initial.stickers)
        XCTAssertEqual(try XCTUnwrap(store.bytes(first.sticker)),input)
        XCTAssertThrowsError(try store.applyCanvasArt(source:before,day:day,selected:[first.id],recipe:nil,rendered:[:]))
        let restored=PersonalStore(root:destination)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.displayPage(day),after)
        XCTAssertEqual(restored.bytes(first.sticker),input)
        try store.undoEdit();XCTAssertEqual(store.displayPage(day),before)
        try store.redoEdit();XCTAssertEqual(store.displayPage(day),after)
        try store.applyCanvasArt(source:after,day:day,selected:[first.id,second.id],recipe:nil,rendered:[:])
        XCTAssertEqual(store.displayPage(day),before)
    }

    func testArtLibraryVariantsAtomicDedupOriginalRetentionAndReuse() async throws {
        let root=directory(),temp=directory(),destination=directory()
        defer {for folder in [root,temp,destination] {try? FileManager.default.removeItem(at:folder)}}
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        let store=PersonalStore(root:root),day=PersonalDay.today
        let first=try store.place(png(.red),original:nil,day:day,at:.center).layer
        let second=try store.place(png(.blue),original:nil,day:day,at:.center).layer
        let records=try [first,second].map{try XCTUnwrap(store.notebook.stickers[$0.sticker])}
        let recipe=StickerArtRecipe()
        var files:[String:URL]=[:]
        for record in records {
            let output=try await store.renderStickerArt(origin:record.id,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge)
            let url=temp.appendingPathComponent(record.id);try output.write(to:url);files[record.id]=url
        }
        let before=store.notebook
        XCTAssertThrowsError(try store.collectArtVariants(records,recipe:recipe,rendered:[first.sticker:try XCTUnwrap(files[first.sticker])]))
        XCTAssertEqual(store.notebook,before)
        let keys=try store.collectArtVariants(records,recipe:recipe,rendered:files)
        XCTAssertEqual(keys.count,2)
        XCTAssertEqual(store.notebook.stickers.count,4)
        XCTAssertEqual(try store.collectArtVariants(records,recipe:recipe,rendered:files),keys)
        XCTAssertEqual(store.notebook.stickers.count,4)
        for (key,record) in zip(keys,records) {
            XCTAssertEqual(store.notebook.stickers[key]?.artOrigin?.original,record.id)
            let cached=try await store.renderStickerArt(origin:record.id,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge)
            XCTAssertEqual(cached,store.bytes(key))
        }
        let layer=try store.reuse(keys[0],day:day,at:.center).layer
        XCTAssertEqual(layer.artOriginal,first.sticker)
        try store.removeSticker(first.sticker)
        try store.remove(first.id,day:day)
        _=try store.cleanUnusedMedia()
        XCTAssertNotNil(store.bytes(first.sticker))
        let restored=PersonalStore(root:destination)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.notebook,store.notebook)
        XCTAssertNotNil(restored.bytes(first.sticker))
    }

    func testPageStyleTextPresetPreservesHierarchyAndLockedText() throws {
        try assertPageStyleTextPresetPreservesHierarchyAndLockedText(explicit: false)
        try assertPageStyleTextPresetPreservesHierarchyAndLockedText(explicit: true)
    }

    private func assertPageStyleTextPresetPreservesHierarchyAndLockedText(explicit: Bool) throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        var first=try store.addText("Heading",day:day)
        first.fontSize=22;first.bold=true;first.explicitTextLines=explicit ? true:nil
        try store.update(first,day:day)
        var second=try store.addText("Body",day:day)
        second.fontSize=14;second.italic=true;second.explicitTextLines=explicit ? true:nil
        try store.update(second,day:day)
        var locked=try store.addText("Locked",day:day)
        locked.locked=true;try store.update(locked,day:day)
        let source=store.displayPage(day)
        var draft=PageStyleDraft(source:source,selected:[])
        draft.textPreset(.title)
        let a=try XCTUnwrap(draft.page.items.first(where:{$0.id==first.id}))
        let b=try XCTUnwrap(draft.page.items.first(where:{$0.id==second.id}))
        XCTAssertEqual(a.noteSize,28);XCTAssertEqual(b.noteSize,20)
        XCTAssertEqual(a.noteSize-b.noteSize,first.noteSize-second.noteSize)
        XCTAssertEqual(a.bold,true);XCTAssertEqual(b.italic,true)
        XCTAssertEqual(draft.page.items.first(where:{$0.id==locked.id}),locked)
        // Legacy boxes reflow from the top-left. Explicit-line text keeps its
        // authored center and transform when styles/font metrics change (T04/A14).
        for after in [a,b] {
            let before=try XCTUnwrap(source.items.first(where:{$0.id==after.id}))
            XCTAssertEqual(after.angle,before.angle)
            XCTAssertEqual(after.scale,before.scale)
            if explicit {
                XCTAssertEqual(after.at,before.at)
            } else {
                let old=before.logicalSize(),new=after.logicalSize()
                XCTAssertEqual(after.at.x*340-new.width/2,before.at.x*340-old.width/2,accuracy:0.001)
                XCTAssertEqual(after.at.y*340-new.height/2,before.at.y*340-old.height/2,accuracy:0.001)
            }
        }
        XCTAssertEqual(draft.page.items.first(where:{$0.id==locked.id})?.at,locked.at)
    }

    func testPageStyleScopeLockedObjectsAndSingleUndo() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let first=try store.place(png(.red),original:nil,day:day,at:.center).layer
        var locked=try store.place(png(.blue),original:nil,day:day,at:LayerPoint(x:0.8,y:0.8)).layer
        locked.locked=true;try store.update(locked,day:day)
        let note=try store.addText("Keep these words",day:day)
        store.beginHistory()
        let before=store.displayPage(day)
        var draft=PageStyleDraft(source:before,selected:[first.id,note.id])
        draft.edit(.stickers){$0.shadow=true;$0.raisedShadow=true}
        draft.edit(.text){$0.customInk=JournalRGB(r:0.2,g:0.3,b:0.4)}
        XCTAssertEqual(draft.page.items.first(where:{$0.id==locked.id}),locked)
        XCTAssertEqual(draft.page.items.first(where:{$0.id==note.id})?.content,note.content)
        XCTAssertEqual(draft.page.items.map(\.id),before.items.map(\.id))
        XCTAssertEqual(draft.page.items.map(\.at),before.items.map(\.at))
        try store.applyPageStyle(draft,day:day)
        XCTAssertTrue(store.canUndoEdit)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),before)
        XCTAssertFalse(store.canUndoEdit)
    }

    func testPageStyleArtAndOtherPropertiesCommitTogetherAndUndoOnce() async throws {
        let root=directory(),temp=directory()
        defer {for url in [root,temp] {try? FileManager.default.removeItem(at:url)}}
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        let store=PersonalStore(root:root),day=PersonalDay.today
        let layer=try store.place(png(.red),original:nil,day:day,at:.center).layer
        store.endHistory();store.beginHistory()
        let source=store.displayPage(day)
        var draft=PageStyleDraft(source:source,selected:[])
        draft.background(JournalRGB(r:0.8,g:0.9,b:0.8))
        draft.edit(.stickers){$0.outlinePattern = .dash}
        let recipe=StickerArtRecipe(),bytes=try await store.renderStickerArt(origin:layer.sticker,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge)
        let url=temp.appendingPathComponent("art.png")
        try bytes.write(to:url)
        let digest=PersonalStore.digest(bytes)
        draft.setArt(CanvasStickerArtDraft(selected:[layer.id],recipe:recipe,variants:[layer.id:digest],images:[:]))
        XCTAssertEqual(store.displayPage(day),source)
        XCTAssertEqual(draft.previewPage.items.first?.sticker,digest)
        try store.applyPageStyle(draft,day:day,rendered:[layer.sticker:url])
        let saved=store.displayPage(day)
        XCTAssertEqual(saved.paperColor,draft.page.paperColor)
        XCTAssertEqual(saved.items.first?.outlinePattern,.dash)
        XCTAssertEqual(saved.items.first?.sticker,digest)
        XCTAssertEqual(saved.items.first?.id,layer.id)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),source)
        XCTAssertFalse(store.canUndoEdit)
    }

    func testFixedPageClampsExplicitDropAndBatchNeverMovesExistingItems() throws {
        var page=PersonalPage()
        page.paperRatio = .portrait
        var item=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center)
        item.stickerAspect=1
        let edge=try XCTUnwrap(page.clampedFixedPosition(for:item,near:LayerPoint(x:1.3,y:-0.2)))
        item.at=edge
        page.items=[item]
        XCTAssertTrue(page.fitsPaper)
        let incoming=(0..<2).map{_ in PersonalLayer(sticker:item.sticker,at:.center)}
        let before=page
        let added=try page.arrangedBatch(incoming,columns:3)
        XCTAssertEqual(page,before)
        page.items.append(contentsOf:added)
        XCTAssertTrue(page.fitsPaper)
        for i in page.items.indices {
            for j in page.items.indices where j>i {
                let a=PaperBoardGeometry.occupied([page.items[i]]),b=PaperBoardGeometry.occupied([page.items[j]])
                XCTAssertFalse(a.intersects(b))
            }
        }
        var source=PersonalPage()
        source.items=(0..<4).map{_ in PersonalLayer(sticker:item.sticker,at:.center)}
        let first=try JournalAutoLayout.preview(source,template:.everyday,variant:0)
        let next=try JournalAutoLayout.preview(source,template:.everyday,variant:1)
        XCTAssertNotEqual(first.items.map(\.at),next.items.map(\.at))
        XCTAssertEqual(first.items.map(\.id),next.items.map(\.id))
        XCTAssertEqual(next,try JournalAutoLayout.preview(source,template:.everyday,variant:1))
    }

    func testPageStyleMixedValueOnlyExaminesApplicableUnlockedSelection() {
        var page=PersonalPage()
        var a=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center)
        var b=PersonalLayer(sticker:String(repeating:"b",count:64),at:.center)
        var c=PersonalLayer(sticker:String(repeating:"c",count:64),at:.center)
        a.edgeWidth=1;b.edgeWidth=5;c.edgeWidth=6;c.locked=true
        page.items=[a,b,c]
        var draft=PageStyleDraft(source:page,selected:[a.id,b.id,c.id])
        XCTAssertTrue(draft.mixed(.stickers){$0.displayEdgeWidth})
        draft.edit(.stickers){$0.edgeWidth=2}
        XCTAssertFalse(draft.mixed(.stickers){$0.displayEdgeWidth})
        XCTAssertEqual(draft.page.items[2],c)
        XCTAssertEqual(draft.page.items.map(\.id),page.items.map(\.id))
        let single=PageStyleDraft(source:page,selected:[a.id])
        XCTAssertFalse(single.mixed(.stickers){$0.displayEdgeWidth})
    }

    func testDailyExactVisibleGeometryKeepsSourceAndCachesByDigest() async throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:100,height:100),format:format).image {context in
            UIColor.red.setFill();context.fill(CGRect(x:20,y:30,width:60,height:20))
        }
        let original=try XCTUnwrap(image.pngData())
        let layer=try store.place(original,original:nil,day:PersonalDay.today,at:.center).layer
        let key=layer.sticker
        let value=await store.dailyVisibleGeometry([key,key])
        let geometry=try XCTUnwrap(value[key])
        XCTAssertEqual(geometry.aspect,3,accuracy:0.001)
        XCTAssertNotNil(geometry.trim)
        XCTAssertEqual(value.count,1)
        let repeated=await store.dailyVisibleGeometry([key])
        XCTAssertEqual(repeated,value)
        XCTAssertEqual(store.bytes(key),original)
    }

    func testDailySiblingMetadataPersistsAndRetryDoesNotResurrectLocation() async throws {
        let root=directory(),workspace=directory()
        defer {for url in [root,workspace] {try? FileManager.default.removeItem(at:url)}}
        try FileManager.default.createDirectory(at:workspace,withIntermediateDirectories:true)
        let store=PersonalStore(root:root),day=PersonalDay.today
        let original=workspace.appendingPathComponent("original"),a=workspace.appendingPathComponent("a"),b=workspace.appendingPathComponent("b"),c=workspace.appendingPathComponent("c")
        try png(.white).write(to:original);try png(.red).write(to:a);try png(.blue).write(to:b);try png(.green).write(to:c)
        let metadata=DailyPhotoMetadata(latitude:22,longitude:114,place:"Original")
        _=try await store.collectExtractedBatch([JournalBatchSource(original:original,cutouts:[a,b],metadata:metadata)],day:day,workspace:workspace,collection:nil,recordDaily:true)
        let id=try XCTUnwrap(store.dailyRecords(day).first?.id)
        try store.setDailyPlace(id,name:"Edited")
        XCTAssertEqual(store.dailyRecords(day).map(\.metadata.place),["Edited","Edited"])
        try store.setDailyPlace(id,name:"",removeLocation:true)
        try FileManager.default.removeItem(at:workspace.appendingPathComponent("hashed"))
        _=try await store.collectExtractedBatch([JournalBatchSource(original:original,cutouts:[a,c],metadata:metadata)],day:day,workspace:workspace,collection:nil,recordDaily:true)
        XCTAssertEqual(store.dailyRecords(day).count,3)
        XCTAssertTrue(store.dailyRecords(day).allSatisfy{$0.metadata.place==nil && $0.metadata.latitude==nil && $0.metadata.longitude==nil})
        XCTAssertEqual(PersonalStore(root:root).dailyRecords(day),store.dailyRecords(day))
    }

    func testDailyCameraWallClockAndStrictDateValidation() throws {
        let instant=Date(timeIntervalSince1970:1_700_000_000)
        let east=try XCTUnwrap(TimeZone(secondsFromGMT:8*3600))
        let west=try XCTUnwrap(TimeZone(secondsFromGMT:-8*3600))
        let camera=DailyPhotoMetadata.camera(at:instant,zone:east)
        XCTAssertEqual(camera.capturedAt,instant)
        XCTAssertEqual(camera.localTime,"2023:11:15 06:13:20")
        XCTAssertEqual(camera.offset,"+08:00")
        XCTAssertTrue(camera.valid)
        XCTAssertEqual(DailyPhotoMetadata.camera(at:instant,zone:west).offset,"-08:00")
        XCTAssertEqual(camera.label(recorded:.now,day:"2023-11-15",time:true,location:false),"06:13")
        XCTAssertFalse(DailyPhotoMetadata(localTime:"2023:02:29 09:20:00").valid)
        XCTAssertFalse(DailyPhotoMetadata(localTime:"2024:02:29 25:20:00").valid)
        XCTAssertTrue(DailyPhotoMetadata(localTime:"2024:02:29 09:20:00").valid)
        XCTAssertFalse(DailyPhotoMetadata(offset:"+14:01").valid)
        XCTAssertFalse(DailyPhotoMetadata(offset:"+09:60").valid)
        XCTAssertTrue(DailyPhotoMetadata(offset:"+05:45").valid)
        let bytes=try JSONEncoder().encode(camera)
        XCTAssertEqual(try JSONDecoder().decode(DailyPhotoMetadata.self,from:bytes),camera)
    }

    func testCaptureManifestInvalidDailyReferencesFailClosedOnReload() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        _=PersonalStore(root:root)
        var invalid=PersonalNotebook()
        invalid.dailyRepresentatives=[PersonalDay.today:UUID()]
        let path=root.appendingPathComponent("Notebook.json")
        let bytes=try JSONEncoder().encode(invalid)
        try bytes.write(to:path)
        let reopened=PersonalStore(root:root)
        XCTAssertNotNil(reopened.openingError)
        XCTAssertThrowsError(try reopened.cleanUnusedMedia())
        XCTAssertEqual(try Data(contentsOf:path),bytes)
    }

    func testDailySmartBoardKeepsMeasuredCaptionsAndArtInsideBounds() throws {
        for count in 1...100 {
            let ids=Array(0..<count)
            let boards=DailyBoardPlanner.boards(ids)
            XCTAssertEqual(boards.flatMap{$0},ids)
            XCTAssertTrue(boards.allSatisfy{(1...6).contains($0.count)})
            for board in boards {
                let aspects=board.map{DailyBoardPlanner.safeAspect(Double(($0%7)+1)/3)}
                let result=DailyBoardPlanner.plan(aspects:aspects,width:320) {i,w in
                    CGSize(width:w,height:w/aspects[i]+(i%2==0 ? 32:16))
                }
                XCTAssertEqual(result.frames.count,board.count)
                let bounds=CGRect(x:0,y:0,width:320,height:result.height).insetBy(dx:-0.01,dy:-0.01)
                XCTAssertTrue(result.frames.allSatisfy{bounds.contains($0)})
                for i in result.frames.indices {
                    for j in result.frames.indices where j>i {
                        XCTAssertFalse(result.frames[i].intersects(result.frames[j]))
                    }
                }
                if result.fixed {XCTAssertEqual(result.height,480,accuracy:0.01)}
            }
        }
        let fallback=DailyBoardPlanner.plan(aspects:[1,1,1],width:320) {_,w in CGSize(width:w,height:900)}
        XCTAssertFalse(fallback.fixed)
        XCTAssertEqual(fallback.frames.count,3)
        XCTAssertGreaterThan(fallback.height,2700)
    }

    func testFixedJournalGeometryAndLegacyFreePages() throws {
        var page=PersonalPage()
        page.items=(0..<8).map { _ in PersonalLayer(sticker:String(repeating:"a",count:64),at:.center) }
        let generated=try JournalFixedLayout.generate(page,ratio:.portrait)
        XCTAssertEqual(generated.paperRatio,.portrait)
        XCTAssertEqual(generated.items.map(\.id),page.items.map(\.id))
        XCTAssertTrue(generated.fitsPaper)
        XCTAssertEqual(generated.boardExtent().width/generated.boardExtent().height,0.75,accuracy:0.0001)
        let data=try JSONEncoder().encode(generated)
        XCTAssertEqual(try JSONDecoder().decode(PersonalPage.self,from:data),generated)
        XCTAssertNil(try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(page)).paperRatio)
        let free=PersonalPage()
        XCTAssertEqual(free.boardExtent(),PaperBoardGeometry.extent(free.items))
    }

    func testCollectionArtPreservesIdentityAndHistoricalLayers() async throws {
        let root=directory(),temp=directory(),destination=directory()
        defer {for url in [root,temp,destination] {try? FileManager.default.removeItem(at:url)}}
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        let store=PersonalStore(root:root),day=PersonalDay.today
        let layer=try store.place(png(.red),original:nil,day:day,at:.center).layer
        store.endHistory()
        let record=try XCTUnwrap(store.notebook.stickers[layer.sticker])
        let recipe=StickerArtRecipe(),url=temp.appendingPathComponent("rendered.png")
        let data=try await store.renderStickerArt(origin:record.id,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge)
        try data.write(to:url)
        try store.setCollectionArt([record],recipe:recipe,rendered:[record.id:url])
        XCTAssertEqual(store.notebook.stickers.count,1)
        let styled=try XCTUnwrap(store.notebook.stickers[record.id])
        XCTAssertEqual(styled.currentRecipe,recipe)
        XCTAssertEqual(store.bytes(styled.displayAsset),data)
        XCTAssertEqual(store.page(day).items.first,layer)
        let appearance=WorkStickerAppearance(pattern:.dash,color:JournalRGB(r:0.3,g:0.5,b:0.4),thickness:4,gap:2)
        try store.saveCollectionOutline(record.id,appearance:appearance)
        let preferences=StickerSharePreferences(lastFormat:"Card",
            placements:["Card":StickerSharePlacement(zoom:0.8,x:0.2,y:0.1)],
            backgrounds:["Card":JournalRGB(r:0.8,g:0.7,b:0.6)])
        try store.saveSharePreferences(record.id,preferences:preferences)
        let reused=try store.reuse(record.id,day:day,at:.center).layer
        XCTAssertEqual(reused.collectionStickerID,record.id)
        XCTAssertEqual(reused.sticker,styled.displayAsset)
        XCTAssertEqual(reused.outlinePattern,.dash)
        let restored=PersonalStore(root:destination)
        try restored.restore(store.backup())
        let saved=try XCTUnwrap(restored.notebook.stickers[record.id])
        XCTAssertEqual(saved.receivedAppearance,appearance)
        XCTAssertEqual(saved.sharePreferences,preferences)
        try restored.setCollectionArt([saved],recipe:nil)
        XCTAssertEqual(restored.notebook.stickers[record.id]?.displayAsset,record.id)
        XCTAssertNil(restored.notebook.stickers[record.id]?.currentRecipe)
        XCTAssertEqual(restored.page(day).items.first(where:{$0.id==reused.id}),reused)
        XCTAssertEqual(restored.bytes(styled.displayAsset),data)
        XCTAssertEqual(restored.notebook.stickers.count,1)
    }

    func testIndependentColorKeepsDifferentArtInputsAndRetainsSources() async throws {
        let root=directory(),temp=directory(),destination=directory()
        defer {for folder in [root,temp,destination] {try? FileManager.default.removeItem(at:folder)}}
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        let store=PersonalStore(root:root),day=PersonalDay.today
        let first=try store.place(png(.red),original:nil,day:day,at:.center).layer
        let second=try store.reuse(first.sticker,day:day,at:LayerPoint(x:0.6,y:1.2)).layer
        let original=try XCTUnwrap(store.bytes(first.sticker))
        store.beginHistory()
        for (layer,style) in [(first,StickerArtStyle.pastel),(second,.gouache)] {
            let recipe=StickerArtRecipe(style:style,tone:.quiet)
            let output=try await store.renderStickerArt(origin:first.sticker,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge)
            let url=temp.appendingPathComponent(layer.id.uuidString);try output.write(to:url)
            try store.applyCanvasArt(source:store.displayPage(day),day:day,selected:[layer.id],recipe:recipe,rendered:[first.sticker:url])
        }
        let before=store.displayPage(day)
        let layers=before.items.filter{[first.id,second.id].contains($0.id)}
        XCTAssertEqual(layers.count,2)
        XCTAssertEqual(Set(layers.map(\.sticker)).count,2)
        let recipe=StickerArtRecipe(style:.colorOnly,tone:.cream,customGrade:.init(temperature:10))
        var files:[String:URL]=[:]
        for layer in layers {
            let key=layer.artInput(for:recipe)
            let output=try await store.renderStickerArt(origin:key,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge)
            let url=temp.appendingPathComponent(key);try output.write(to:url);files[key]=url
        }
        XCTAssertEqual(files.count,2)
        try store.applyCanvasArt(source:before,day:day,selected:[first.id,second.id],recipe:recipe,rendered:files)
        let after=store.displayPage(day)
        for old in layers {
            let new=try XCTUnwrap(after.items.first{$0.id==old.id})
            XCTAssertEqual(new.artOriginal,first.sticker)
            XCTAssertEqual(new.artColorBase,old.sticker)
            XCTAssertEqual(new.artInput(for:recipe),old.sticker)
            XCTAssertEqual(new.at,old.at)
            XCTAssertNotEqual(new.sticker,old.sticker)
            let neutral=StickerArtRecipe(style:.colorOnly,tone:.natural)
            let recovered=try await store.renderStickerArt(origin:new.artInput(for:neutral),recipe:neutral,maxEdge:StickerArtRenderer.saveEdge)
            XCTAssertEqual(recovered,store.bytes(old.sticker))
        }
        XCTAssertTrue(store.canUndoEdit)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),before)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(day),after)
        store.endHistory()
        _=try store.cleanUnusedMedia()
        XCTAssertEqual(store.bytes(first.sticker),original)
        for layer in layers {XCTAssertNotNil(store.bytes(layer.sticker))}
        let restored=PersonalStore(root:destination)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.displayPage(day),after)
        for layer in layers {XCTAssertNotNil(restored.bytes(layer.sticker))}
    }

    func testLibraryColorBatchRestoresEachArtworkAndAllReusePathsKeepProvenance() async throws {
        let root=directory(),temp=directory(),destination=directory()
        defer {for folder in [root,temp,destination] {try? FileManager.default.removeItem(at:folder)}}
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        let store=PersonalStore(root:root),day=PersonalDay.today
        let first=try store.place(png(.red),original:nil,day:day,at:.center).layer
        let record=try XCTUnwrap(store.notebook.stickers[first.sticker])
        let original=try XCTUnwrap(store.bytes(first.sticker))
        var artworkKeys=[String]()
        for style in [StickerArtStyle.pastel,.gouache] {
            let recipe=StickerArtRecipe(style:style,tone:.quiet)
            let bytes=try await store.renderStickerArt(origin:record.id,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge)
            let url=temp.appendingPathComponent(UUID().uuidString)
            try bytes.write(to:url)
            let keys=try store.collectArtVariants([record],recipe:recipe,rendered:[record.id:url])
            artworkKeys.append(try XCTUnwrap(keys.first))
        }
        XCTAssertEqual(Set(artworkKeys).count,2)
        let artworks=try artworkKeys.map{try XCTUnwrap(store.notebook.stickers[$0])}
        let recipe=StickerArtRecipe(style:.colorOnly,tone:.cream,customGrade:.init(temperature:10))
        var files=[String:URL]()
        for artwork in artworks {
            let input=artwork.artInput(for:recipe)
            XCTAssertEqual(input,artwork.id)
            let bytes=try await store.renderStickerArt(origin:input,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge)
            let url=temp.appendingPathComponent(UUID().uuidString)
            try bytes.write(to:url);files[input]=url
        }
        let colored=try store.collectArtVariants(artworks,recipe:recipe,rendered:files)
        XCTAssertEqual(Set(colored).count,2)
        let coloredRecords=try colored.map{try XCTUnwrap(store.notebook.stickers[$0])}
        let neutral=StickerArtRecipe(style:.colorOnly,tone:.natural)
        var restoredFiles=[String:URL]()
        for (artwork,variant) in zip(artworks,coloredRecords) {
            XCTAssertEqual(variant.artOrigin?.original,record.id)
            XCTAssertEqual(variant.artOrigin?.renderInput,artwork.id)
            let input=variant.artInput(for:neutral)
            let bytes=try await store.renderStickerArt(origin:input,recipe:neutral,maxEdge:StickerArtRenderer.saveEdge)
            XCTAssertEqual(bytes,store.bytes(artwork.id))
            let url=temp.appendingPathComponent(UUID().uuidString)
            try bytes.write(to:url);restoredFiles[input]=url
        }
        XCTAssertEqual(try store.collectArtVariants(coloredRecords,recipe:neutral,rendered:restoredFiles),artworkKeys)
        let reused=try store.reuseBatch(colored,day:day)
        XCTAssertEqual(reused.map(\.artOriginal),[record.id,record.id])
        XCTAssertEqual(reused.compactMap(\.artColorBase),artworkKeys)
        let key=try XCTUnwrap(colored.first),base=try XCTUnwrap(artworkKeys.first)
        let pending=try store.preparePending(id:UUID(),data:nil,original:nil,key:key,day:day,point:.center)
        let dropped=try store.commitPending(pending).layer
        XCTAssertEqual(dropped.artOriginal,record.id)
        XCTAssertEqual(dropped.artColorBase,base)
        let source=temp.appendingPathComponent("original.png"),cutout=temp.appendingPathComponent("duplicate-art.png")
        try png(.blue).write(to:source)
        try XCTUnwrap(store.bytes(key)).write(to:cutout)
        let imported=try await store.placeExtractedBatch([JournalBatchSource(original:source,cutouts:[cutout])],day:day,workspace:temp)
        XCTAssertEqual(imported.collected,0)
        let duplicate=try XCTUnwrap(imported.layers.first)
        XCTAssertEqual(duplicate.artOriginal,record.id)
        XCTAssertEqual(duplicate.artColorBase,base)
        try store.removeSticker(record.id)
        for artwork in artworkKeys {try store.removeSticker(artwork)}
        store.endHistory()
        _=try store.cleanUnusedMedia()
        XCTAssertEqual(store.bytes(record.id),original)
        for artwork in artworkKeys {XCTAssertNotNil(store.bytes(artwork))}
        let restored=PersonalStore(root:destination)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.notebook,store.notebook)
        for artwork in artworkKeys {XCTAssertNotNil(restored.bytes(artwork))}
    }

    func testCaptureCollectionColorPreservesStableIDAndArtBaseThroughBackup() async throws {
        let root=directory(),temp=directory(),destination=directory()
        defer {for url in [root,temp,destination] {try? FileManager.default.removeItem(at:url)}}
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        let store=PersonalStore(root:root),day=PersonalDay.today
        let original=try store.place(png(.red),original:nil,day:day,at:.center).layer
        store.endHistory()
        let record=try XCTUnwrap(store.notebook.stickers[original.sticker])
        let art=StickerArtRecipe(style:.coloredPencil,tone:.natural)
        let artFile=temp.appendingPathComponent("art.png")
        try await store.renderStickerArt(origin:record.id,recipe:art,maxEdge:StickerArtRenderer.saveEdge).write(to:artFile)
        try store.setCollectionArt([record],recipe:art,rendered:[record.id:artFile])
        let styled=try XCTUnwrap(store.notebook.stickers[record.id])
        let base=styled.displayAsset
        let grade=StickerArtRecipe(style:.colorOnly,tone:.cream,customGrade:.init(temperature:10))
        XCTAssertEqual(styled.artInput(for:grade),base)
        let gradeFile=temp.appendingPathComponent("grade.png")
        try await store.renderStickerArt(origin:base,recipe:grade,maxEdge:StickerArtRenderer.saveEdge).write(to:gradeFile)
        try store.setCollectionArt([styled],recipe:grade,rendered:[base:gradeFile])
        let colored=try XCTUnwrap(store.notebook.stickers[record.id])
        XCTAssertEqual(colored.artInput(for:grade),base)
        XCTAssertEqual(colored.collectionArt?.input,base)
        XCTAssertEqual(store.notebook.stickers.count,1)
        let reused=try store.reuse(record.id,day:day,at:.center).layer
        XCTAssertEqual(reused.collectionStickerID,record.id)
        XCTAssertEqual(reused.artOriginal,record.id)
        XCTAssertEqual(reused.artColorBase,base)
        XCTAssertEqual(store.page(day).items.first(where:{$0.id==original.id}),original)
        _=try store.cleanUnusedMedia()
        XCTAssertNotNil(store.bytes(base))
        let backup=try store.backup()
        let artBackup=try JSONDecoder().decode(PersonalBackup.self,from:backup)
        XCTAssertTrue(artBackup.notebook.requiresEditorReader)
        XCTAssertEqual(artBackup.version,8)
        let restored=PersonalStore(root:destination)
        try restored.restore(backup)
        let saved=try XCTUnwrap(restored.notebook.stickers[record.id])
        let neutral=StickerArtRecipe(style:.colorOnly,tone:.natural)
        let neutralFile=temp.appendingPathComponent("neutral.png")
        let data=try await restored.renderStickerArt(origin:saved.artInput(for:neutral),recipe:neutral,maxEdge:StickerArtRenderer.saveEdge)
        XCTAssertEqual(data,restored.bytes(base))
        try data.write(to:neutralFile)
        try restored.setCollectionArt([saved],recipe:neutral,rendered:[base:neutralFile])
        XCTAssertEqual(restored.notebook.stickers[record.id]?.displayAsset,base)
        let neutralRecord=try XCTUnwrap(restored.notebook.stickers[record.id])
        try restored.setCollectionArt([neutralRecord],recipe:nil)
        XCTAssertEqual(restored.notebook.stickers[record.id]?.displayAsset,record.id)
        XCTAssertEqual(restored.page(day).items.first(where:{$0.id==reused.id}),reused)
    }

    func testArtCorruptSourceAndDestinationNeverCommitOrOverwrite() async throws {
        let root=directory(),temp=directory()
        defer {for folder in [root,temp] {try? FileManager.default.removeItem(at:folder)}}
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        let store=PersonalStore(root:root),day=PersonalDay.today
        let first=try store.place(png(.red),original:nil,day:day,at:.center).layer
        let record=try XCTUnwrap(store.notebook.stickers[first.sticker])
        let original=try XCTUnwrap(store.bytes(first.sticker)),recipe=StickerArtRecipe()
        let rendered=try await store.renderStickerArt(origin:first.sticker,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge)
        let digest=PersonalStore.digest(rendered)
        XCTAssertNotEqual(digest,first.sticker)
        let url=temp.appendingPathComponent("art.png")
        try rendered.write(to:url)
        let corrupt=Data("corrupt".utf8)
        let media=root.appendingPathComponent("Media",isDirectory:true)
        let target=media.appendingPathComponent(digest)
        try corrupt.write(to:target)
        let before=store.notebook,source=store.displayPage(day)
        XCTAssertThrowsError(try store.applyCanvasArt(source:source,day:day,selected:[first.id],recipe:recipe,rendered:[first.sticker:url]))
        XCTAssertEqual(store.notebook,before)
        XCTAssertEqual(try Data(contentsOf:target),corrupt)
        XCTAssertThrowsError(try store.collectArtVariants([record],recipe:recipe,rendered:[first.sticker:url]))
        XCTAssertEqual(store.notebook,before)
        XCTAssertEqual(try Data(contentsOf:target),corrupt)
        try FileManager.default.removeItem(at:target)
        let keys=try store.collectArtVariants([record],recipe:recipe,rendered:[first.sticker:url])
        XCTAssertEqual(keys,[digest])
        let after=store.notebook
        let originalURL=media.appendingPathComponent(first.sticker)
        try corrupt.write(to:originalURL,options:.atomic)
        // A valid collected variant must not hide corruption in the retained source.
        do {
            _=try await store.renderStickerArt(origin:first.sticker,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge)
            XCTFail("Corrupt retained origin must reject even a warm variant")
        } catch {}
        XCTAssertEqual(store.notebook,after)
        XCTAssertEqual(try Data(contentsOf:originalURL),corrupt)
        try original.write(to:originalURL,options:.atomic)
        let recovered=try await store.renderStickerArt(origin:first.sticker,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge)
        XCTAssertEqual(recovered,rendered)
    }

    func testArtDraftPreservesSelectionAndNewLayoutGeometry() throws {
        let root=directory()
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let first=try store.place(png(.red),original:nil,day:day,at:.center).layer
        let second=try store.place(png(.blue),original:nil,day:day,at:.center).layer
        let before=store.displayPage(day)
        let request=CanvasStickerArtRequest(day:day,source:before,initial:[first.id,second.id],allowed:[first.id],initialRecipe:nil)
        XCTAssertEqual(request.eligible.map(\.id),[first.id])
        XCTAssertNil(request.initialRecipe)
        let draft=CanvasStickerArtDraft(selected:[first.id],recipe:.init(style:.gouache,tone:.forest),
            variants:[first.id:second.sticker],images:[:])
        var changed=before
        let index=try XCTUnwrap(changed.items.firstIndex(where:{$0.id==first.id}))
        changed.items[index].at=LayerPoint(x:0.3,y:0.8)
        changed.items[index].scale=0.75
        let result=draft.preview(on:changed)
        var expected=changed
        expected.items[index].sticker=second.sticker
        XCTAssertEqual(result,expected)
        XCTAssertEqual(store.displayPage(day),before)
        XCTAssertEqual(draft.recipe?.tone,.forest)
    }

    func testLayoutAndArtApplyTogetherPreservesUndo() throws {
        let root=directory(),temp=directory()
        defer {for folder in [root,temp] {try? FileManager.default.removeItem(at:folder)}}
        let store=PersonalStore(root:root),day=PersonalDay.today
        let first=try store.place(png(.red),original:nil,day:day,at:.center).layer
        let before=store.displayPage(day)
        let layout=try JournalAutoLayout.preview(before,template:.everyday)
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        let url=temp.appendingPathComponent("art")
        try StickerArtRenderer.renderSync(try XCTUnwrap(store.bytes(first.sticker)),recipe:.init(),maxEdge:480).write(to:url)
        store.beginHistory()
        try store.applyCanvasArt(source:before,day:day,selected:[first.id],recipe:.init(),rendered:[first.sticker:url],layout:layout)
        let after=store.displayPage(day)
        XCTAssertEqual(after.items.first?.at,layout.items.first?.at)
        XCTAssertEqual(after.items.first?.artOriginal,first.sticker)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),before)
    }
}
