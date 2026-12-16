import XCTest
@testable import MomentsPersonal

final class DecemberNotebookTests: XCTestCase {
    func testBindingRemainsOpaqueUntilInnerArtworkIsReady() {
        for shelf: CGFloat in [145, 420, 785] {
            let start = HomeVisualGeometry.coverFlight(0, referenceWidth: 390)
            let final = HomeVisualGeometry.coverFlight(1, referenceWidth: 390)
            XCTAssertEqual(start.centerY(from: shelf, to: 390), shelf, accuracy: 0.001)
            XCTAssertEqual(final.centerY(from: shelf, to: 390), 390, accuracy: 0.001)
            XCTAssertLessThan(HomeVisualGeometry.coverFlight(0.93, referenceWidth: 390)
                .centerY(from: shelf, to: 390), 390)
            var angle = 0.0
            for step in 0...500 {
                let pose = HomeVisualGeometry.coverFlight(CGFloat(step)/500, referenceWidth: 390)
                XCTAssertLessThanOrEqual(pose.hinge + pose.angle, angle)
                angle = pose.hinge + pose.angle
                XCTAssertGreaterThan(angle, -80)
                XCTAssertEqual(max(pose.coverOpacity,pose.paperOpacity), 1, accuracy: 0.00001)
            }
            XCTAssertEqual(angle, -78, accuracy: 0.001)
        }
    }

    func testPageFramesAndCornerHandoff() {
        for width: CGFloat in [320,375,390,430,768] {
            for height: CGFloat in [320,568,740,890] {
                for ratio: CGFloat in [0.3,9.0/16,0.75,1,1.4] {
                    let area = NotebookBrowseGeometry.viewport(
                        in: CGRect(x:0,y:0,width:width,height:height), stripHeight:46)
                    let frame = NotebookBrowseGeometry.paperRect(in:area,extent:CGSize(width:ratio*400,height:400))
                    XCTAssertEqual(frame.midX, area.midX, accuracy: 0.001)
                    XCTAssertEqual(frame.midY, area.midY, accuracy: 0.001)
                    XCTAssertTrue(area.contains(frame))
                    XCTAssertEqual(frame.width/frame.height,ratio,accuracy:0.001)
                    XCTAssertLessThan(frame.width,NotebookBrowseGeometry.stride(width,reduced:true))
                }
            }
        }
        XCTAssertEqual(HomeVisualGeometry.paperRadius(width:280),17.08,accuracy:0.01)
        XCTAssertEqual(HomeVisualGeometry.paperRadius(width:370,reading:1),9.99,accuracy:0.01)
    }

    func testMixedAspectSideTapersWithoutOccludingCenter() {
        for width: CGFloat in [320,375,390,430,768] {
            let focus = width * NotebookBrowseGeometry.paperFraction
            for n in 1...100 {
                let paper = focus*CGFloat(n)/100
                let p = NotebookBrowseGeometry.projection(distance:1,width:width,reduced:false,
                                                            focusWidth:focus,pageWidth:paper)
                let edge = paper * p.scale * p.perspectiveScale * cos(CGFloat(p.degrees) * .pi / 180) / 2
                let left = p.offset + NotebookBrowseGeometry.stride(width) - edge
                XCTAssertGreaterThan(left,focus/2)
                XCTAssertGreaterThanOrEqual(p.degrees,-48)
                XCTAssertLessThanOrEqual(p.degrees,-20)
                if n <= 75 { XCTAssertEqual(p.degrees,-20,accuracy:0.001) }
            }
        }
    }
}
