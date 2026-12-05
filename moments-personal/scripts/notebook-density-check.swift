import Foundation

var count = 0
func check(_ result: @autoclosure () -> Bool, _ message: String) {
    precondition(result(), message)
    count += 1
}
for d in 1...4 {
    for i in 1...1000 {
        let m = CGFloat(i)/100
        let n = NotebookDensity.next(d, magnification: m)
        let f = NotebookDensity.feedbackScale(d, magnification: m)
        check((1...4).contains(n), "range")
        check(abs(n-d) <= 1, "single step")
        check(f >= 0.84-1e-8 && f <= 1.16+1e-8, "feedback limit")
        check(m < 1 ? f <= 1 : f >= 1, "feedback direction")
        if (d == 1 && m > 1) || (d == 4 && m < 1) { check(abs(f-1) <= 0.035+1e-8, "end stop") }
    }
    for m in [CGFloat.nan, .infinity, -.infinity, 0, -1] {
        check(NotebookDensity.next(d, magnification: m) == d, "bad gesture density")
        check(NotebookDensity.feedbackScale(d, magnification: m) == 1, "bad gesture scale")
    }
}
for width in [320.0, 375, 390, 430] {
    for cols in 2...4 {
        let viewport = CGRect(x: 0, y: 0, width: width, height: 600)
        let w = (width - 30 - Double(cols-1)*10)/Double(cols)
        var frames: [String:CGRect] = [:]
        for i in 0..<cols*4 {
            frames[String(i)] = CGRect(x: 15+Double(i%cols)*(w+10), y: Double(i/cols)*(w*4/3+12)-25, width: w, height: w*4/3)
        }
        frames["hidden"] = CGRect(x: 10, y: 900, width: 100, height: 100)
        for (key, frame) in frames where frame.intersects(viewport) {
            let visible = frame.intersection(viewport)
            for x in [0.1,0.5,0.9] { for y in [0.1,0.5,0.9] {
                let point = CGPoint(x: visible.minX + visible.width*x, y: visible.minY + visible.height*y)
                check(NotebookDensity.focalKey(frames, point: point, viewport: viewport) == key, "visible focus")
            }}
        }
    }
}
for w in stride(from: 20.0, through: 1000.0, by: 20.0) {
    for h in [20.0,100,400] { for unit in [0.05,0.25,0.5,1] { for scale in [0.5,1.0,2,3] {
        let px = max(w,h)*unit*scale
        check(NotebookDensity.usesSmallPreview(logicalSize: CGSize(width:w,height:h),boardUnit:unit,displayScale:scale) == (px<=160), "tier")
    }}}
}
check(NotebookDensity.focalKey(["wide":CGRect(x:0,y:0,width:180,height:100),"narrow":CGRect(x:184,y:0,width:12,height:100)],point:CGPoint(x:179,y:50),viewport:CGRect(x:0,y:0,width:200,height:100)) == "wide", "actual containment")
check(NotebookDensity.focalKey(["a":CGRect(x:0,y:0,width:100,height:100)],point:CGPoint(x:CGFloat.nan,y:0),viewport:CGRect(x:0,y:0,width:200,height:100)) == nil, "invalid point")
print("\(count) assertions passed")
