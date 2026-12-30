import XCTest
import CoreGraphics
@testable import MomentsPersonal

final class MF20261211RecipeTests: XCTestCase {
    func testClusterCrossNaturalRatioAndStructuralIdentity() throws {
        let input=[CGSize(width:120,height:80),CGSize(width:40,height:100),CGSize(width:90,height:90),CGSize(width:180,height:110)]
        for height in [340.0,340.0*4/3,340.0*16/9] {
            let paper=CGRect(x:0,y:0,width:340,height:height)
            for size in [0.45,0.7,0.85,1.0] {
                for gap in [0.0,4.0,15.0] {
                    let settings=JournalRecipeGeometry.Settings(kind:.cluster,margin:20,gapX:gap,gapY:gap,size:size)
                    let frames=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:input,paper:paper,settings:settings))
                    XCTAssertEqual(frames.count,4)
                    XCTAssertEqual(frames[1].minX-frames[0].maxX,gap,accuracy:0.001)
                    XCTAssertEqual(frames[2].minY-frames[0].maxY,gap,accuracy:0.001)
                    XCTAssertEqual(frames[0].maxX,frames[2].maxX,accuracy:0.001)
                    XCTAssertEqual(frames[1].minX,frames[3].minX,accuracy:0.001)
                    XCTAssertEqual(JournalRecipeGeometry.signature(frames),JournalRecipeGeometry.signature(Array(frames.reversed())))
                    for (i,frame) in frames.enumerated() {
                        XCTAssertTrue(JournalRecipeGeometry.contains(paper.insetBy(dx:20,dy:20),frame))
                        XCTAssertEqual(frame.width/frame.height,input[i].width/input[i].height,accuracy:0.001)
                    }
                }
            }
        }
    }

    func testGridCapacityAndStackGeometry() throws {
        let paper=CGRect(x:0,y:0,width:340,height:453.333)
        let input=Array(repeating:CGSize(width:120,height:80),count:4)
        var settings=JournalRecipeGeometry.Settings(kind:.grid,rows:1,columns:1)
        XCTAssertNil(JournalRecipeGeometry.frames(sizes:input,paper:paper,settings:settings))
        settings.rows=2;settings.columns=2
        XCTAssertEqual(JournalRecipeGeometry.frames(sizes:input,paper:paper,settings:settings)?.count,4)
        settings.kind = .stack
        for direction in JournalRecipeGeometry.Direction.allCases {
            settings.direction=direction
            for overlap in [0.0,0.35,0.8] {
                settings.overlap=overlap
                let frames=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:input,paper:paper,settings:settings))
                XCTAssertEqual(frames.count,4)
                XCTAssertTrue(frames.allSatisfy{JournalRecipeGeometry.contains(paper.insetBy(dx:settings.margin,dy:settings.margin),$0)})
            }
        }
        settings.size = .nan
        XCTAssertNil(JournalRecipeGeometry.frames(sizes:input,paper:paper,settings:settings))
    }

    func testIndependentMarginsAndCustomStackEndpoints() throws {
        let paper=CGRect(x:0,y:0,width:340,height:453.333)
        var margins=JournalRecipeGeometry.Margins(12)
        margins.left=44;margins.bottom=30
        var settings=JournalRecipeGeometry.Settings(kind:.stack,size:0.85)
        settings.margins=margins
        settings.stackPath = .init(startX:0.9,startY:0.1,endX:0.2,endY:0.8)
        let sizes=Array(repeating:CGSize(width:100,height:100),count:4)
        let frames=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:sizes,paper:paper,settings:settings))
        XCTAssertTrue(frames.allSatisfy{JournalRecipeGeometry.contains(margins.inset(paper),$0)})
        XCTAssertGreaterThan(frames[0].midX,frames[3].midX)
        XCTAssertLessThan(frames[0].midY,frames[3].midY)
        XCTAssertEqual(frames[1].midX-frames[0].midX,(frames[3].midX-frames[0].midX)/3,accuracy:0.001)
        XCTAssertEqual(try JSONDecoder().decode(JournalRecipeGeometry.Settings.self,from:JSONEncoder().encode(settings)),settings)
        let seed=UUID()
        let ids=(0..<36).map{JournalDraftIdentity.id(seed:seed,key:"grid-slot-\($0)")}
        XCTAssertEqual(Set(ids).count,36)
        XCTAssertEqual(ids,(0..<36).map{JournalDraftIdentity.id(seed:seed,key:"grid-slot-\($0)")})
    }

}

extension MF20261211RecipeTests {
    func testDistributedGridAxesRemainIndependent() throws {
        let paper=CGRect(x:0,y:0,width:340,height:453)
        let sizes=Array(repeating:CGSize(width:100,height:100),count:4)
        var s=JournalRecipeGeometry.Settings()
        s.distributionX=0
        s.distributionY=0
        let center=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:sizes,paper:paper,settings:s))
        XCTAssertTrue(center.allSatisfy{$0==center[0]})
        s.distributionX=1
        let line=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:sizes,paper:paper,settings:s))
        XCTAssertEqual(line[0].minX,20,accuracy:0.001)
        XCTAssertEqual(line[1].maxX,320,accuracy:0.001)
        s.distributionY=1
        s.margin=32
        let full=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:sizes,paper:paper,settings:s))
        for i in full.indices {
            XCTAssertEqual(line[i].midY,center[i].midY)
            XCTAssertEqual(full[i].size,center[i].size)
            XCTAssertTrue(JournalRecipeGeometry.contains(paper.insetBy(dx:32,dy:32),full[i]))
        }
        XCTAssertEqual(full[3].maxY,421,accuracy:0.001)
        s.distributionY = .nan
        XCTAssertFalse(s.valid)
    }

    func testAdaptiveClusterCounts() throws {
        let paper=CGRect(x:0,y:0,width:340,height:453)
        for n in 1...36 {
            let sizes=(0..<n).map{CGSize(width:$0.isMultiple(of:2) ? 100:65,height:80)}
            var s=JournalRecipeGeometry.Settings(kind:.cluster)
            s.distributionX=0.9
            s.distributionY=0.9
            let boxes=try XCTUnwrap(JournalRecipeGeometry.frames(sizes:sizes,paper:paper,settings:s))
            XCTAssertEqual(boxes.count,n)
            for i in sizes.indices {
                XCTAssertEqual(boxes[i].width/sizes[i].width,boxes[0].height/sizes[0].height,accuracy:0.001)
                XCTAssertTrue(JournalRecipeGeometry.contains(paper.insetBy(dx:20,dy:20),boxes[i]))
            }
        }
    }
}
