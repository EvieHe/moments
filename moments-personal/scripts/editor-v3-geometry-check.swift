import Foundation
var count = 0
func check(_ b: Bool, _ name: String) { count += 1; precondition(b, name) }
func close(_ a: Double, _ b: Double) -> Bool { abs(a-b) < 1e-7 }
let aspects = [0.01,0.1,0.25,0.5,0.75,1,1.33,2,4,10,100.0]
let crops = [CGRect(x:0,y:0,width:1,height:1),CGRect(x:0.1,y:0.2,width:0.5,height:0.6),CGRect(x:0.8,y:0.0,width:0.2,height:0.1),CGRect(x:0.0,y:0.8,width:0.1,height:0.2)]
for crop in crops {
    for aspect in aspects {
        let w = EditorV3Geometry.squareWindow(x:crop.minX,y:crop.minY,width:crop.width,height:crop.height,aspect:aspect)
        check(w.minX >= crop.minX-1e-8 && w.maxX <= crop.maxX+1e-8 && w.minY >= crop.minY-1e-8 && w.maxY <= crop.maxY+1e-8,"square containment")
        check(close(aspect*w.width/w.height,1),"square aspect")
        check(close(w.midX,crop.midX) && close(w.midY,crop.midY),"square center")
        for ratio in [0.75,1,4.0/3,16.0/9] {
            if let v=EditorV3Geometry.ratioWindow(crop,sourceAspect:aspect,targetAspect:ratio) {
                check(v.width>=0.1-1e-8 && v.height>=0.1-1e-8,"crop minimum")
                check(close(aspect*v.width/v.height,ratio),"requested ratio")
                check(v.minX>=crop.minX-1e-8 && v.maxX<=crop.maxX+1e-8 && v.minY>=crop.minY-1e-8 && v.maxY<=crop.maxY+1e-8,"ratio containment")
            }
        }
    }
    for x in [-5.0,-1,0,0.5,1,5] { for y in [-5.0,-1,0,0.5,1,5] { for z in [0.05,0.5,1,2,10] {
        let r=EditorV3Geometry.reframe(crop,dx:x,dy:y,zoom:z)
        check(r.minX >= -1e-8 && r.minY >= -1e-8 && r.maxX<=1+1e-8 && r.maxY<=1+1e-8,"crop bounds")
        check(r.width>=0.1-1e-8 && r.height>=0.1-1e-8,"min crop dimensions")
        check(close(r.width/r.height,crop.width/crop.height),"no pan/pinch aspect drift")
    } } }
}
func topLeft(_ center:CGPoint,_ size:CGSize,_ angle:Double)->CGPoint { let a=angle*Double.pi/180; return CGPoint(x:center.x*340-size.width/2*cos(a)+size.height/2*sin(a),y:center.y*340-size.width/2*sin(a)-size.height/2*cos(a)) }
for angle in stride(from:-360.0,through:360,by:15) { for w in [36.0,70,100,280,320] { for h in [40.0,100,600] {
    let a=CGSize(width:100,height:40), b=CGSize(width:w,height:h)
    let center=CGPoint(x:0.4,y:0.6), next=EditorV3Geometry.anchoredCenter(x:center.x,y:center.y,angle:angle,before:a,after:b)
    let old=topLeft(center,a,angle),new=topLeft(next,b,angle)
    check(close(old.x,new.x) && close(old.y,new.y),"rotated text anchor")
} } }
for f in [-1.0,0,0.1,0.25,0.5,1] { for sz in [CGSize(width:20,height:100),CGSize(width:100,height:20),CGSize(width:80,height:80)] {
    let r=EditorV3Geometry.radius(f,size:sz); check(r>=0 && r<=min(sz.width,sz.height)*0.5,"radius range")
} }
for shape in JournalPhotoShape.allCases { let d=try JSONEncoder().encode(shape); let v=try JSONDecoder().decode(JournalPhotoShape.self,from:d);check(v==shape,"shape roundtrip") }
for x in [-1.0,0,0.5,1,2] { let c=JournalRGB(r:x,g:0.5,b:1); check(c.valid == (0...1).contains(x),"RGB validation") }
for width in [320.0, 375, 390, 430] {
    for source in [false,true] {
        let slots=EditorV3Geometry.dockSlots(width:width,hasSource:source)
        check(slots>=4,"dock capacity minimum")
        check(Double(slots*44+30+(source ? 44 : 0))<=width,"dock capacity includes source and margin")
        check(Double((slots+1)*44+30+(source ? 44 : 0))>width,"dock capacity maximal")
    }
}
print("PASS \(count) assertions")
