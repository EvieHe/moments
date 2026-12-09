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
