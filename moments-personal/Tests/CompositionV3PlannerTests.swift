import XCTest
@testable import MomentsPersonal

final class CompositionV3PlannerTests: XCTestCase {
    func testBalancedCountsAndGeometry() throws {
        let ratios: [CGFloat] = [0.08,0.45,0.8,1,1.3,2,8]
        for preset in CompositionV3Planner.Preset.allCases {
            for n in [1,3,6,9,12,20,30] {
                let sizes = (0..<n).map { i -> CGSize in
                    let r=ratios[i%ratios.count]
                    return r>=1 ? CGSize(width:108,height:108/r) : CGSize(width:108*r,height:108)
                }
                let a=try CompositionV3Planner.plan(sizes,style:preset.style,preset:preset)
                XCTAssertEqual(a,try CompositionV3Planner.plan(sizes,style:preset.style,preset:preset))
                XCTAssertEqual(a.map(\.index),Array(0..<n))
                let counts=Dictionary(grouping:a,by:\.section).sorted{$0.key<$1.key}.map{$0.value.count}
                XCTAssertEqual(counts,CompositionV3Planner.sectionCounts(n,capacity:preset.capacity))
                for (i,p) in a.enumerated() {
                    XCTAssertGreaterThanOrEqual(p.frame.minX,0)
                    XCTAssertLessThanOrEqual(p.frame.maxX,340.001)
                    XCTAssertEqual(p.frame.width/p.frame.height,sizes[i].width/sizes[i].height,accuracy:0.0001)
                    for q in a.prefix(i) {
                        let r=p.frame.intersection(q.frame)
                        XCTAssertTrue(r.isNull || r.width<0.0001 || r.height<0.0001)
                    }
                }
            }
        }
    }
    func testFixedObstacleAndEveryPureStyle() throws {
        let fixed=CGRect(x:0,y:0,width:340,height:90)
        for style in CompositionV3Planner.Style.allCases {
            for n in [1,3,6,9,12,20,30] {
                let a=try CompositionV3Planner.plan(Array(repeating:CGSize(width:108,height:108),count:n),style:style,avoiding:[fixed])
                XCTAssertEqual(a.count,n)
                XCTAssertFalse(a.contains{$0.frame.intersects(fixed)})
            }
        }
        XCTAssertEqual(CompositionV3Planner.sectionCounts(30,capacity:12),[10,10,10])
        XCTAssertThrowsError(try CompositionV3Planner.plan([.zero],style:.collection))
    }
    func testPurePreviewPreservesInstanceAndLockedArt() throws {
        var page=PersonalPage()
        var locked=PersonalLayer(sticker:"locked",at:LayerPoint(x:0.5,y:0.15))
        locked.locked=true
        var media=PersonalLayer(sticker:"media",at:LayerPoint(x:0.4,y:0.4))
        media.stickerAspect=1.4; media.angle=13
        page.items=[locked,media]
        for choice in JournalLayoutTemplate.allCases where choice.compositionStyle != nil {
            let next=try JournalAutoLayout.preview(page,template:choice)
            XCTAssertEqual(next.items.map(\.id),page.items.map(\.id))
            XCTAssertEqual(next.items[0],locked)
            var expected=media
            expected.at=next.items[1].at;expected.scale=next.items[1].scale
            XCTAssertEqual(next.items[1],expected)
            XCTAssertEqual(next.finish,page.finish)
        }
    }
}
