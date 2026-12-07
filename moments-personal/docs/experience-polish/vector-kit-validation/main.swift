import Foundation
guard CommandLine.arguments.count == 2 else { fatalError("Usage: check <original kit directory>") }
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let catalog = try VectorKitCatalog.decode(Data(contentsOf: root.appendingPathComponent("asset-manifest.json")))
let ids = Set(catalog.assets.map(\.id))
let ratios: [Double] = [0.05, 0.25, 0.5, 1, 2, 4, 20]
var cases=0, failures=0, count=0, custom=0
var minScale=Double.infinity,maxScale=0.0
for id in ["compression","objects","food-notes"] {
    let template=try VectorKitTemplate.decode(Data(contentsOf:root.appendingPathComponent("templates/\(id).json")),assetIDs:ids)
    let ns=Set(Array(1...template.maxStickersPerPage)+[15,30])
    for n in ns.sorted() {
        for a in ratios { for b in ratios {
            cases += 1
            let input=(0..<n).map { i in VectorKitPlanner.Sticker(mediaID:"asset-\(i)",visibleSize:CGSize(width:i%2 == 0 ? a : b,height:1)) }
            do {
                let pages=try VectorKitPlanner.plan(input,template:template)
                let placements=pages.flatMap(\.stickers)
                guard placements.map(\.mediaID)==input.map(\.mediaID),pages.count==(n+template.maxStickersPerPage-1)/template.maxStickersPerPage else { fatalError("selection/page count") }
                for p in pages {
                    for (i,s) in p.stickers.enumerated() {
                        let source=input[s.selectionIndex].visibleSize
                        precondition(abs(s.size.width/s.size.height-source.width/source.height)<1e-8)
                        precondition(CGRect(origin:.zero,size:p.canvasSize).insetBy(dx:-0.00001,dy:-0.00001).contains(s.collisionFrame))
                        for prev in p.stickers.prefix(i) {
                            let intersect=s.collisionFrame.intersection(prev.collisionFrame)
                            precondition(intersect.isNull || intersect.width<=0.01 || intersect.height<=0.01)
                        }
                        let sizing=try s.editorSizing()
                        let scale=sizing.scale
                        if sizing.baseEdge != nil { custom += 1 }
                        precondition(abs((sizing.baseEdge ?? 108.8)*scale-max(s.size.width,s.size.height))<0.00001)
                        minScale=min(minScale,scale);maxScale=max(maxScale,scale)
                        count += 1
                        if !(0.25...2.5).contains(scale) { failures += 1; print("scale reject",id,n,a,b,s.selectionIndex,scale) }
                    }
                }
            } catch { failures += 1; print("plan reject",id,n,a,b,error) }
        } }
    }
}
print("cases=\(cases) placements=\(count) failures=\(failures) customBases=\(custom) minScale=\(minScale) maxScale=\(maxScale)")
if failures != 0 { exit(1) }
