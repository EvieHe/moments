import XCTest
@testable import MomentsPersonal

final class DirectLayoutCatalogTests: XCTestCase {
    func testReferenceCoverageAndGeometry() throws {
        let recipes=DirectLayoutCatalog.recipes
        XCTAssertEqual(recipes.count,320)
        XCTAssertEqual(Set(recipes.map(\.id)).count,320)
        XCTAssertEqual(recipes.filter{$0.kind=="partition"}.count,282)
        XCTAssertEqual(recipes.filter(\.isWhitespace).count,37)
        for recipe in recipes {
            let count=try XCTUnwrap(Int(recipe.id.dropFirst().prefix(2)))
            XCTAssertEqual(recipe.count,count,recipe.id)
            let choice=JournalDirectLayout.Choice(pattern:.balanced,ratio:recipe.ratio,recipeID:recipe.id)
            XCTAssertEqual(JournalDirectLayout.choice(choice.id),choice,recipe.id)
            for width in [100.0,340.0] {
                let bounds=CGRect(x:0,y:0,width:width,height:width/recipe.ratio)
                let frames=choice.frames(count:count,in:bounds,gap:0)
                XCTAssertEqual(frames.count,count,recipe.id)
                for (i,frame) in frames.enumerated() {
                    XCTAssertGreaterThan(frame.width,0,recipe.id)
                    XCTAssertGreaterThan(frame.height,0,recipe.id)
                    XCTAssertTrue(bounds.insetBy(dx:-0.001,dy:-0.001).contains(frame),recipe.id)
                    for prior in frames.prefix(i) {
                        let overlap=prior.intersection(frame)
                        XCTAssertTrue(overlap.isNull || overlap.width<0.001 || overlap.height<0.001,recipe.id)
                    }
                }
                let area=frames.reduce(CGFloat(0)){$0+$1.width*$1.height}
                if recipe.kind=="partition" {XCTAssertEqual(area,bounds.width*bounds.height,accuracy:0.01,recipe.id)}
                if recipe.isWhitespace {XCTAssertLessThan(area,bounds.width*bounds.height,recipe.id)}
            }
        }
    }
}
