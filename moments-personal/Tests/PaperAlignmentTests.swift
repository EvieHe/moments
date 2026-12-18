import CoreGraphics
import XCTest
@testable import MomentsPersonal

final class PaperAlignmentTests: XCTestCase {
    func testAcquireHoldAndReleaseWithHysteresis() {
        let paper = CGRect(x: 0, y: 0, width: 300, height: 400)
        let original = CGRect(x: 126, y: 73, width: 40, height: 30)
        let result = PaperAlignment.resolve(rect: original, paper: paper, peers: [])
        XCTAssertEqual(result.dx, 4)
        XCTAssertTrue(result.entersGuide(from: .init()))
        let near = PaperAlignment.resolve(rect: original.offsetBy(dx: -4, dy: 0), paper: paper, peers: [], previous: result)
        XCTAssertEqual(near.dx, 8)
        XCTAssertFalse(near.entersGuide(from: result))
        let far = PaperAlignment.resolve(rect: original.offsetBy(dx: -7, dy: 0), paper: paper, peers: [], previous: near)
        XCTAssertNil(far.x)
    }

    func testPeerEdgesAndFreePlacement() {
        let paper = CGRect(x: 0, y: 0, width: 320, height: 600)
        let peer = CGRect(x: 80, y: 100, width: 50, height: 60)
        let rect = CGRect(x: 83, y: 164, width: 50, height: 44)
        let result = PaperAlignment.resolve(rect: rect, paper: paper, peers: [peer])
        XCTAssertEqual(result.x?.guide, 80)
        XCTAssertEqual(result.dx, -3)
        XCTAssertEqual(result.y?.guide, 160)
        XCTAssertEqual(result.dy, -4)
        let free = PaperAlignment.resolve(rect: CGRect(x: 21, y: 237, width: 31, height: 29), paper: paper, peers: [peer])
        XCTAssertNil(free.x); XCTAssertNil(free.y)
    }

    func testConstrainedCornerKeepsCorrectionOnDiagonalAndHysteresis() {
        let guides=PaperAlignment.Guides(paper:CGRect(x:0,y:0,width:300,height:400),peers:[])
        let first=PaperAlignment.constrainedCorner(point:CGPoint(x:146,y:161),vector:CGPoint(x:3,y:4),guides:guides)
        XCTAssertEqual(first.result.x?.guide,150)
        XCTAssertEqual(first.correction.width,4,accuracy:0.00001)
        XCTAssertEqual(first.correction.height,16.0/3.0,accuracy:0.00001)
        let retained=PaperAlignment.constrainedCorner(point:CGPoint(x:143,y:161),vector:CGPoint(x:3,y:4),guides:guides,previous:first.result)
        XCTAssertEqual(retained.result.x?.guide,150)
        XCTAssertFalse(retained.result.entersGuide(from:first.result))
        let released=PaperAlignment.constrainedCorner(point:CGPoint(x:139,y:161),vector:CGPoint(x:3,y:4),guides:guides,previous:retained.result)
        XCTAssertNil(released.result.x)
    }
}
