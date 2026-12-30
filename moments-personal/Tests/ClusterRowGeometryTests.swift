import XCTest
import Foundation
@testable import MomentsPersonal

final class ClusterRowGeometryTests: XCTestCase {
    private let paper = CGRect(x: 0, y: 0, width: 340, height: 453)
    private let mixed = [
        CGSize(width: 135,height: 70), CGSize(width: 65,height: 143),
        CGSize(width: 80,height: 80), CGSize(width: 114,height: 62),
        CGSize(width: 90,height: 120), CGSize(width: 52,height: 90),
        CGSize(width: 110,height: 110), CGSize(width: 98,height: 54),
        CGSize(width: 67,height: 113),
    ]

    private func recipe(columns:Int)->JournalRecipeGeometry.Settings {
        var value=JournalRecipeGeometry.Settings()
        value.kind = .cluster
        value.clusterColumns=columns
        return value
    }

    func testOneFiveAndNineItemsUseStableRaggedRowsAndPreserveAspect() throws {
        for count in [1,5,9] {
            let input=Array(mixed.prefix(count))
            let settings=recipe(columns:2)
            let frames=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:input,paper:paper,settings:settings))
            XCTAssertEqual(frames.count,count)
            XCTAssertEqual(frames,JournalRecipeGeometry.frames(sizes:input,paper:paper,settings:settings))
            for (frame,size) in zip(frames,input) {
                XCTAssertTrue(JournalRecipeGeometry.contains(paper,frame))
                XCTAssertEqual(frame.width/frame.height,size.width/size.height,accuracy:0.0001)
            }
            for start in stride(from:0,to:count,by:2) where start+1<count {
                XCTAssertEqual(frames[start].midY,frames[start+1].midY,accuracy:0.001)
                XCTAssertLessThan(frames[start].midX,frames[start+1].midX)
                if start>0 {XCTAssertGreaterThan(frames[start].midY,frames[start-2].midY)}
            }
            XCTAssertEqual(try XCTUnwrap(frames.last).midX,paper.midX,accuracy:0.001)
        }
    }

    func testGapsAndInsetsDoNotResizeBoxesOrMoveOtherAxis() throws {
        var settings=recipe(columns:3)
        let start=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:mixed,paper:paper,settings:settings))
        settings.gapX=340
        let horizontal=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:mixed,paper:paper,settings:settings))
        XCTAssertNotEqual(start.map(\.midX),horizontal.map(\.midX))
        XCTAssertEqual(start.map(\.midY),horizontal.map(\.midY))
        settings.gapX=8
        settings.gapY=340
        let vertical=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:mixed,paper:paper,settings:settings))
        XCTAssertNotEqual(start.map(\.midY),vertical.map(\.midY))
        XCTAssertEqual(start.map(\.midX),vertical.map(\.midX))
        settings.gapX = -340
        settings.gapY=340
        settings.margins = .init(48)
        let clamped=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:mixed,paper:paper,settings:settings))
        for (original,changed) in zip(start,clamped) {
            XCTAssertEqual(original.width,changed.width,accuracy:0.0001)
            XCTAssertEqual(original.height,changed.height,accuracy:0.0001)
            XCTAssertTrue(JournalRecipeGeometry.contains(paper,changed))
        }
    }

    func testAlignmentDoesNotShiftOtherRowsOrResizeBoxes() throws {
        var settings=recipe(columns:2)
        settings.clusterColumnAlignment = .leading
        settings.clusterRowAlignment = .top
        let leading=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:mixed,paper:paper,settings:settings))
        XCTAssertEqual(leading[0].minX,leading[2].minX,accuracy:0.001)
        XCTAssertEqual(leading[0].minY,leading[1].minY,accuracy:0.001)
        settings.clusterColumnAlignment = .trailing
        settings.clusterRowAlignment = .bottom
        let trailing=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:mixed,paper:paper,settings:settings))
        XCTAssertEqual(trailing[0].maxX,trailing[2].maxX,accuracy:0.001)
        XCTAssertEqual(trailing[0].maxY,trailing[1].maxY,accuracy:0.001)
        XCTAssertEqual(leading.map(\.size),trailing.map(\.size))
    }

    func testLegacyClusterRecipeDecodesWithoutRowOptIn() throws {
        var legacy=JournalRecipeGeometry.Settings()
        legacy.kind = .cluster
        let data=try JSONEncoder().encode(legacy)
        let decoded=try JSONDecoder().decode(JournalRecipeGeometry.Settings.self,from:data)
        XCTAssertNil(decoded.clusterColumns)
        let four=Array(mixed.prefix(4))
        XCTAssertEqual(JournalRecipeGeometry.frames(sizes:four,paper:paper,settings:legacy),
                       JournalRecipeGeometry.frames(sizes:four,paper:paper,settings:decoded))
    }

    func testClusterArrangementPreservesIdentityCropAndUnselectedLayer() throws {
        var page=PersonalPage()
        page.paperRatio = .portrait
        page.items=(0..<5).map { i in
            var layer=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center,kind:i==1 ? .sticker:.photo)
            layer.photoAspect=Double(mixed[i].width/mixed[i].height)
            layer.stickerAspect=Double(mixed[i].width/mixed[i].height)
            layer.angle=Double(i*7)
            if i==0 {layer.crop=PhotoCrop(x:0.12,y:0.08,width:0.6,height:0.7)}
            return layer
        }
        var options=JournalFixedLayout.Options()
        options.composition = .cluster
        options.recipe=recipe(columns:2)
        options.selected=Set(page.items.prefix(4).map(\.id))
        options.selectedOrder=Array(page.items.prefix(4).reversed().map(\.id))
        let proposed=try JournalFixedLayout.arrange(page,ratio:.portrait,options:options)
        XCTAssertEqual(page.items.map(\.id),proposed.items.map(\.id))
        XCTAssertEqual(page.items.map(\.angle),proposed.items.map(\.angle))
        XCTAssertEqual(page.items[0].crop,proposed.items[0].crop)
        XCTAssertEqual(page.items.last,proposed.items.last)
        XCTAssertLessThan(proposed.items[3].at.x,proposed.items[2].at.x)
        XCTAssertLessThan(proposed.items[3].at.y,proposed.items[1].at.y)
        XCTAssertTrue(proposed.fitsPaper)
    }
}
