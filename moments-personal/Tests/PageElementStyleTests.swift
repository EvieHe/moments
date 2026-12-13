import XCTest
@testable import MomentsPersonal

final class PageElementStyleTests: XCTestCase {
    private func photo() -> PersonalLayer {
        PersonalLayer(sticker:"fixture",at:.center,kind:.photo)
    }

    private func value(_ property:PageElementStyleProperty, change:(inout PersonalLayer)->Void) throws -> Data {
        var sample=photo()
        change(&sample)
        return try XCTUnwrap(property.value(sample))
    }

    func testGlobalCornerDefaultDoesNotFlattenLocalShapeOrLockedSelection() throws {
        var page=PersonalPage()
        var local=photo();local.cornerFraction=0.15
        var circle=photo();circle.photoShape = .circle
        var locked=photo();locked.locked=true
        let inherited=photo()
        page.items=[local,circle,locked,inherited]
        let corners=try value(.photoCorners){$0.cornerFraction=0.35}
        page.setElementStyle(.photoCorners,value:corners,selected:[])
        XCTAssertEqual(page.elementStyleDefaults?[.photoCorners],corners)
        XCTAssertEqual(page.items[0],local)
        XCTAssertEqual(page.items[1],circle)
        XCTAssertEqual(page.items[2],locked)
        XCTAssertEqual(page.items[3].cornerFraction,0.35)
        XCTAssertFalse(page.items[3].resolvedLocalStyle.contains(.photoCorners))
    }

    func testExplicitSelectionPreservesOtherPropertiesAndCanRestoreOne() throws {
        var page=PersonalPage()
        var first=photo();first.photoBorderWidth=1;first.cornerFraction=0.2
        var second=photo();second.photoBorderWidth=4
        let third=photo()
        page.items=[first,second,third]
        let border=try value(.photoBorderWidth){$0.photoBorderWidth=8}
        page.setElementStyle(.photoBorderWidth,value:border,selected:[])
        let noBorder=try value(.photoBorderWidth){$0.photoBorderWidth=nil}
        page.setElementStyle(.photoBorderWidth,value:noBorder,selected:[first.id,second.id])
        XCTAssertNil(page.items[0].photoBorderWidth)
        XCTAssertNil(page.items[1].photoBorderWidth)
        XCTAssertEqual(page.items[2].photoBorderWidth,8)
        XCTAssertTrue(page.items[0].resolvedLocalStyle.contains(.photoBorderWidth))
        page.restoreStyle(.photoBorderWidth,at:0)
        XCTAssertEqual(page.items[0].photoBorderWidth,8)
        XCTAssertEqual(page.items[0].cornerFraction,0.2)
        XCTAssertFalse(page.items[0].resolvedLocalStyle.contains(.photoBorderWidth))
    }

    func testNewObjectInheritsButOrdinaryExistingUpdateOverridesOnlyChangedKey() throws {
        var before=PersonalPage()
        before.items=[photo()]
        before.setElementStyle(.photoBorderWidth,value:try value(.photoBorderWidth){$0.photoBorderWidth=6},selected:[])
        before.setElementStyle(.photoCorners,value:try value(.photoCorners){$0.cornerFraction=0.28},selected:[])
        var after=before
        after.items[0].photoBorderWidth=2
        after.items.append(photo())
        after.resolveStyleBeforeSave(previous:before)
        XCTAssertEqual(after.items[0].resolvedLocalStyle,[.photoBorderWidth])
        XCTAssertEqual(after.items[1].photoBorderWidth,6)
        XCTAssertEqual(after.items[1].cornerFraction,0.28)
        XCTAssertTrue(after.items[1].resolvedLocalStyle.isEmpty)
    }

    func testAllSelectedUnifiesMixedBordersWithoutChangingDefaults() throws {
        var page=PersonalPage()
        page.items=[photo(),photo(),photo(),photo()]
        let defaultBorder=try value(.photoBorderWidth){$0.photoBorderWidth=3}
        page.setElementStyle(.photoBorderWidth,value:defaultBorder,selected:[])
        for index in page.items.indices {
            let selected:Set<UUID>=[page.items[index].id]
            page.setElementStyle(.photoBorderWidth,value:try value(.photoBorderWidth){$0.photoBorderWidth=Double(index)},selected:selected)
        }
        var draft=PageStyleDraft(source:page,selected:Set(page.items.map(\.id)))
        XCTAssertTrue(draft.styleIsMixed(.photoBorderWidth))
        draft.editProperty(.photoBorderWidth){$0.photoBorderWidth=5}
        XCTAssertFalse(draft.styleIsMixed(.photoBorderWidth))
        XCTAssertTrue(draft.page.items.allSatisfy{$0.photoBorderWidth == 5})
        XCTAssertEqual(draft.page.elementStyleDefaults?[.photoBorderWidth],defaultBorder)
        draft.restoreProperty(.photoBorderWidth)
        XCTAssertTrue(draft.page.items.allSatisfy{$0.photoBorderWidth == 3})
    }

    func testLegacyStickerWithoutOutlineIsLocalAndEffectiveMixedValuesAreAccurate() throws {
        var page=PersonalPage()
        var authored=PersonalLayer(sticker:"fixture",at:.center)
        authored.whiteEdge=false
        let inherited=PersonalLayer(sticker:"fixture",at:.center)
        page.items=[authored,inherited]
        var sample=inherited;sample.edge = .cream
        page.setElementStyle(.stickerEdge,value:try XCTUnwrap(PageElementStyleProperty.stickerEdge.value(sample)),selected:[])
        XCTAssertEqual(page.items[0].displayEdge,.original)
        XCTAssertTrue(page.items[0].resolvedLocalStyle.contains(.stickerEdge))
        XCTAssertEqual(page.items[1].displayEdge,.cream)
        page.restoreStyle(.stickerEdge,at:0)
        XCTAssertEqual(page.items[0].displayEdge,.cream)
        var explicit=inherited;explicit.shadow=true;explicit.edge = .white
        XCTAssertEqual(PageElementStyleProperty.stickerShadow.displayValue(inherited),PageElementStyleProperty.stickerShadow.displayValue(explicit))
        XCTAssertEqual(PageElementStyleProperty.stickerEdge.displayValue(inherited),PageElementStyleProperty.stickerEdge.displayValue(explicit))
    }

    func testPhotoShapeOverrideRestoreUpdatesPaperEdgeWithoutRefitting() throws {
        var page=PersonalPage()
        page.paperRatio = .portrait
        let bounds=try XCTUnwrap(page.fixedBounds)
        var layer=photo()
        layer.photoAspect=0.5
        layer.at=LayerPoint(x:(bounds.maxX-80)/340,y:0.61)
        page.items=[layer]
        XCTAssertTrue(page.fitsPaper)
        let original=page

        var draft=PageStyleDraft(source:page,selected:[layer.id])
        draft.editProperty(.photoShape){$0.photoShape = .circle}
        XCTAssertEqual(draft.page.items[0].at,layer.at)
        XCTAssertEqual(draft.page.items[0].scale,layer.scale)
        XCTAssertTrue(draft.page.fitsPaper)
        XCTAssertEqual(draft.page.authoredClippedItems.map(\.id),[layer.id])
        draft.restoreProperty(.photoShape)
        XCTAssertNil(draft.page.items[0].photoShape)
        XCTAssertNil(draft.page.items[0].authoredPaperOverflow)
        XCTAssertEqual(draft.page.items[0].logicalSize(),original.items[0].logicalSize())
    }

    func testPageRoundTripKeepsExplicitNoneDistinctFromDefault() throws {
        var page=PersonalPage()
        let a=photo()
        page.items=[a]
        page.setElementStyle(.photoShadow,value:try value(.photoShadow){$0.shadow=true},selected:[])
        page.setElementStyle(.photoShadow,value:try value(.photoShadow){$0.shadow=nil},selected:[a.id])
        let restored=try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(page))
        XCTAssertEqual(restored.elementStyleDefaults,page.elementStyleDefaults)
        XCTAssertEqual(restored.items[0].resolvedLocalStyle,[.photoShadow])
        XCTAssertNil(restored.items[0].shadow)
    }
}
