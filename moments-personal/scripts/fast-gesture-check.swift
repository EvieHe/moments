import Foundation

var checks = 0
func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    checks += 1
    if !condition() { fatalError(message) }
}
for w in [CGFloat(320),375,390,430] {
    for h in [CGFloat(120),240,540,800] {
        let r = CGRect(x: 10, y: 20, width: w, height: h)
        for i in 0..<100 {
            let y = r.minY + r.height * CGFloat(i) / 100
            let p = CGPoint(x: r.midX, y: y)
            let v = NotebookTargetGeometry.scrollVelocity(point:p, viewport:r)
            require(abs(v) <= 360.001,"bounded edge velocity")
            require(NotebookTargetGeometry.scrollVelocity(point:p,viewport:r,canScrollUp:false,canScrollDown:false) == 0,"edge limits")
            if v < 0 { require(NotebookTargetGeometry.scrollVelocity(point:p,viewport:r,canScrollUp:false) == 0,"top limit") }
            if v > 0 { require(NotebookTargetGeometry.scrollVelocity(point:p,viewport:r,canScrollDown:false) == 0,"bottom limit") }
        }
        require(NotebookTargetGeometry.scrollVelocity(point:CGPoint(x:r.midX,y:r.midY),viewport:r) == 0,"center must not scroll")
        require(NotebookTargetGeometry.scrollVelocity(point:CGPoint(x:r.maxX+1,y:r.midY),viewport:r) == 0,"outside must not scroll")
    }
}
let window = CGSize(width:320,height:180)
for image in [CGSize(width:400,height:600),CGSize(width:600,height:400),CGSize(width:600,height:200)] {
    for zoom in [1.0,1.5,3.0] {
        for x in [-1.0,0,1] {
            for y in [-1.0,0,1] {
                let f = StickerSourceFraming(zoom:zoom,x:x,y:y)
                let a = f.imageFrame(in:window,image:image)
                require(f.valid,"valid framing")
                require(a.minX <= 0.001 && a.minY <= 0.001 && a.maxX >= window.width-0.001 && a.maxY >= window.height-0.001,"photo covers window")
                require(abs(a.width/a.height-image.width/image.height)<0.001,"preserve aspect")
                let b = f.imageFrame(in:CGSize(width:960,height:540),image:image)
                require(abs(a.minX*3-b.minX)<0.001 && abs(a.minY*3-b.minY)<0.001,"resolution-independent offset")
            }
        }
    }
}
let clamped = StickerSourceFraming.initial.adjusted(in:window,image:CGSize(width:400,height:600),delta:CGSize(width:999,height:-999),multiplier:9)
require(clamped.valid && clamped.zoom == 3 && clamped.x == 1 && clamped.y == -1,"clamp transform")
let left = CGSize(width:-90,height:4)
require(StickerPagerMotion.destination(translation:left,predicted:left,index:0,count:3,width:320)==1,"one page only")
require(StickerPagerMotion.destination(translation:left,predicted:left,index:2,count:3,width:320)==2,"last page boundary")
let diagonal = CGSize(width:-100,height:110)
require(StickerPagerMotion.offset(translation:diagonal,index:1,count:3,width:320)==0,"ignore vertical drag")
print("Portable capture geometry/framing: \(checks) assertions passed")


// Long imports must never exhaust a search radius and collapse to one item per row.
for columns in [2,3] {
    for count in 2...200 {
        let sizes = (0..<count).map { index in
            CGSize(width: JournalBatchLayout.cellWidth(columns: columns) * CGFloat(0.5 + Double(index % 5) / 10),
                   height: CGFloat(60 + index % 60))
        }
        let frames = JournalBatchLayout.frames(sizes: sizes, columns: columns, after: 987)
        require(frames.count == count, "all batch items placed")
        let rows = Dictionary(grouping: frames, by: \.minY)
        require(rows.count == (count + columns - 1) / columns, "bounded row count")
        require(rows.values.allSatisfy { $0.count <= columns }, "row capacity")
        if columns == 3 && count > 1 { require(rows.values.allSatisfy { $0.count >= 2 }, "no lonely tail rows") }
        require(frames.allSatisfy { $0.minX >= 15.99 && $0.maxX <= 324.01 && $0.minY >= 1005 }, "respect paper margins and prior art")
        for i in frames.indices {
            for j in frames.indices where j > i { require(!frames[i].intersects(frames[j]), "nonoverlap") }
        }
    }
}
for columns in 2...6 {
    require(StickerCollectionDensity.next(columns,magnification:1.4)==max(2,columns-1),"pinch out grows sticker")
    require(StickerCollectionDensity.next(columns,magnification:0.6)==min(6,columns+1),"pinch in shrinks sticker")
    require(StickerCollectionDensity.next(columns,magnification:1.05)==columns,"pinch dead zone")
}
print("Including batch rows and sticker density: \(checks) assertions passed")
