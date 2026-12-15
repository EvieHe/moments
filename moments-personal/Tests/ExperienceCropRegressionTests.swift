import XCTest
@testable import MomentsPersonal

final class ExperienceCropRegressionTests:XCTestCase {
    func testDirectCornerKeepsOppositeCornerAtAllAngles() throws {
        let source=PhotoCrop(x:0.15,y:0.2,width:0.7,height:0.6)
        let size=CGSize(width:240,height:180)
        for angle in stride(from:-180.0,through:180.0,by:15) {
            for delta in [-500.0,-20,0,20,500] {
                let scale=1.3
                let result=try XCTUnwrap(EditorV3Geometry.directCornerCrop(source:source,content:size,
                    scale:scale,angle:angle,delta:CGSize(width:delta,height:delta/2),unit:0.9))
                XCTAssertTrue(result.crop.valid)
                let original=EditorV3Geometry.rotatedVector(CGPoint(x:size.width*scale/2,y:size.height*scale/2),angle:angle)
                let moved=EditorV3Geometry.rotatedVector(CGPoint(x:result.size.width*scale/2,y:result.size.height*scale/2),angle:angle)
                XCTAssertEqual(result.shift.x+moved.x,original.x,accuracy:0.00001)
                XCTAssertEqual(result.shift.y+moved.y,original.y,accuracy:0.00001)
            }
        }
    }
    func testVirtualCropSurfaceUsesVisibleViewportAndPreservesCoordinateMapping() {
        let full=CGSize(width:100_000,height:400_000),center=CGPoint(x:200,y:300)
        let visible=CGRect(x:0,y:0,width:390,height:700)
        let source=PhotoCrop(x:0.2,y:0.3,width:0.0001,height:0.0001)
        XCTAssertTrue(EditorV3Geometry.oversizedCropSource(full:CGSize(width:500,height:500),window:PhotoCrop(),source:source))
        XCTAssertFalse(EditorV3Geometry.oversizedCropSource(full:CGSize(width:500,height:500),window:PhotoCrop(),source:PhotoCrop()))
        for angle in stride(from:-180.0,through:180.0,by:15) {
            let region=EditorV3Geometry.cropRenderRegion(full:full,center:center,visible:visible,angle:angle)
            XCTAssertTrue(CGRect(origin:.zero,size:full).contains(region))
            XCTAssertLessThan(region.width,1000);XCTAssertLessThan(region.height,1000)
            let local=CGPoint(x:full.width/2+20,y:full.height/2-30)
            let shift=EditorV3Geometry.rotatedVector(CGPoint(x:region.midX-full.width/2,y:region.midY-full.height/2),angle:angle)
            let before=EditorV3Geometry.rotatedVector(CGPoint(x:local.x-full.width/2,y:local.y-full.height/2),angle:angle)
            let after=EditorV3Geometry.rotatedVector(CGPoint(x:local.x-region.midX,y:local.y-region.midY),angle:angle)
            XCTAssertEqual(shift.x+after.x,before.x,accuracy:0.00001)
            XCTAssertEqual(shift.y+after.y,before.y,accuracy:0.00001)
        }
    }
}
