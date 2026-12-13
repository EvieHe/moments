import XCTest
@testable import MomentsPersonal

final class WorkspaceGeometryTests: XCTestCase {
    func testSmallRotatedMediaHandlesKeepSeparateTouchTargets() {
        let center=CGPoint(x:170,y:200)
        for angle in [0.0,45,90,137] {
            let points=PaperBoardGeometry.mediaHandleCenters(center:center,size:CGSize(width:8,height:11),angle:angle)
            XCTAssertEqual(points.count,4)
            for i in points.indices {for j in points.indices where j>i {
                XCTAssertGreaterThanOrEqual(hypot(points[i].x-points[j].x,points[i].y-points[j].y),87.99)
            }}
            XCTAssertEqual((points[0].x+points[3].x)/2,center.x,accuracy:0.0001)
            XCTAssertEqual((points[0].y+points[3].y)/2,center.y,accuracy:0.0001)
        }
    }
    func testOppositeCornerAnchoredAtEveryRotation() {
        let center = CGPoint(x:170,y:210), size = CGSize(width:80,height:60)
        for angle in [0.0,45.0,90.0,137.0] {
            for corner in 0..<4 {
                let sx:CGFloat = corner.isMultiple(of:2) ? -1:1
                let sy:CGFloat = corner<2 ? -1:1
                let d = EditorV3Geometry.rotatedVector(CGPoint(x:sx*size.width,y:sy*size.height),angle:angle)
                let result = EditorV3Geometry.anchoredCornerScale(center:center,size:size,angle:angle,corner:corner,
                    translation:CGSize(width:d.x*0.4,height:d.y*0.4),minScale:0.25,maxScale:2.5,bounds:nil)
                XCTAssertEqual(result.scale,1.4,accuracy:0.000001)
                XCTAssertEqual(result.center.x-d.x*result.scale/2,center.x-d.x/2,accuracy:0.000001)
                XCTAssertEqual(result.center.y-d.y*result.scale/2,center.y-d.y/2,accuracy:0.000001)
            }
        }
    }
    func testOppositeCornerStaysFixedAtPaperBoundary() {
        let r = EditorV3Geometry.anchoredCornerScale(center:CGPoint(x:100,y:100),size:CGSize(width:80,height:60),
            angle:0,corner:3,translation:CGSize(width:1000,height:1000),minScale:0.25,maxScale:20,
            bounds:CGRect(x:0,y:0,width:340,height:400))
        XCTAssertEqual(r.scale,3.5,accuracy:0.000001)
        XCTAssertEqual(r.center.x-40*r.scale,60,accuracy:0.000001)
        XCTAssertEqual(r.center.y-30*r.scale,70,accuracy:0.000001)
        XCTAssertEqual(r.center.x+40*r.scale,340,accuracy:0.000001)
    }
    func testCropUsesOriginalVisualWindowAndWorkspaceIgnoresDrawer() {
        let window = EditorV3Geometry.cropDisplayWindow(PhotoCrop(),sourceAspect:2)
        let full = EditorV3Geometry.cropWorkspaceSize(visibleSize:CGSize(width:180,height:90),window:window)
        XCTAssertEqual(full.width*window.width,180,accuracy:0.000001)
        XCTAssertEqual(full.height*window.height,90,accuracy:0.000001)
        let stable = EditorV3Geometry.workspaceFitViewport(CGSize(width:390,height:760))
        XCTAssertEqual(stable,CGSize(width:390,height:638))
    }
}
