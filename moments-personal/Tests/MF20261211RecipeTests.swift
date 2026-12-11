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
}
