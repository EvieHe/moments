import XCTest
@testable import MomentsPersonal

final class CompositionV3PackingTests: XCTestCase {
    func testAllPresetsAndLayoutsKeepAllObjectsAndRespectObstacles() throws {
        let ratios:[CGFloat] = [0.08,0.45,0.8,1,1.3,2,8]
        let shape = ObjectAtlasShape(occupied: Array(repeating: true, count: 1024), darkness: 0.5)
        let circle = ObjectAtlasShape(occupied:(0..<1024).map { i in
            let x=Double(i%32)-15.5,y=Double(i/32)-15.5
            return x*x+y*y<210
        },darkness:0.4)
        for count in [1,3,6,9,12,20,30] {
            let inputs=(0..<count).map { i -> CompositionV3Packing.Input in
                let r=ratios[i%ratios.count]
                return .init(size:CGSize(width:r>=1 ? 108:108*r,height:r>=1 ? 108/r:108),
                    angle:i%2==0 ? 0:3,shape:i%2==0 ? circle:shape,padding:1)
            }
            for preset in CompositionV3Planner.Preset.allCases {
                let plan=try CompositionV3Packing.plan(inputs,style:preset.style,preset:preset)
                XCTAssertEqual(plan.placements.map(\.index),Array(0..<count),preset.rawValue)
                XCTAssertEqual(plan.sections.reduce(0){$0+$1.count},count)
                XCTAssertTrue(plan.placements.allSatisfy{$0.bounds.minX>=0 && $0.bounds.maxX<=340 && (0.25...2.5).contains($0.scale)})
                XCTAssertEqual(plan,try CompositionV3Packing.plan(inputs,style:preset.style,preset:preset))
            }
            for style in CompositionV3Planner.Style.allCases {
                let obstacle=CGRect(x:0,y:0,width:340,height:90)
                let plan=try CompositionV3Packing.plan(Array(repeating:.init(size:CGSize(width:108,height:108),shape:shape),count:count),style:style,avoiding:[obstacle])
                XCTAssertEqual(plan.placements.count,count)
                XCTAssertFalse(plan.placements.contains{$0.bounds.intersects(obstacle)})
            }
        }
    }
    func testExactSectionPixelBoundsAndSafeFallback() throws {
        let a=CGRect(x:0,y:0,width:340,height:340)
        let b=CGRect(x:0,y:356,width:340,height:340)
        let extent=a.union(b)
        let artwork=[CGRect(x:10,y:10,width:40,height:40),CGRect(x:10,y:366,width:40,height:40)]
        for scale in [0.1,0.5,1,2,3,6] {
            let w=Int((340*scale).rounded()),h=Int((696*scale).rounded())
            let result=try XCTUnwrap(CompositionSectionExport.pixelRects(sections:[a,b],extent:extent,artwork:artwork,pixelWidth:w,pixelHeight:h))
            XCTAssertEqual(result.count,2)
            XCTAssertEqual(result[0].minY,0)
            XCTAssertEqual(result[1].maxY,CGFloat(h))
            XCTAssertLessThanOrEqual(result[0].maxY,result[1].minY)
        }
        for invalid in [CGRect(x:3,y:330,width:10,height:40),CGRect(x:-1,y:10,width:40,height:40),CGRect(x:0,y:700,width:30,height:30)] {
            XCTAssertNil(CompositionSectionExport.pixelRects(sections:[a,b],extent:extent,artwork:[invalid],pixelWidth:340,pixelHeight:696))
        }
        XCTAssertNil(CompositionSectionExport.pixelRects(sections:[b,a],extent:extent,artwork:[],pixelWidth:340,pixelHeight:696))
        XCTAssertNil(CompositionSectionExport.pixelRects(sections:[a,b],extent:extent,artwork:[],pixelWidth:340,pixelHeight:1))
    }

    func testPaperRoundTripAndLegacyDefaults() throws {
        for preset in CompositionV3Planner.Preset.allCases {
            let style=CompositionPaperStyle.preset(preset)
            XCTAssertTrue(style.valid)
            XCTAssertEqual(try JSONDecoder().decode(CompositionPaperStyle.self,from:JSONEncoder().encode(style)),style)
        }
        let forest=CompositionPaperStyle.preset(.paperJourney,forest:true)
        XCTAssertEqual(forest.background,.forest)
        XCTAssertTrue(forest.valid)
        var invalid=forest;invalid.ratio = .square
        XCTAssertFalse(invalid.valid)
        var page=PersonalPage()
        XCTAssertFalse(page.requiresCompositionReader)
        page.compositionPaper=forest
        XCTAssertTrue(page.requiresCompositionReader)
        XCTAssertEqual(try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(page)),page)
    }
}
