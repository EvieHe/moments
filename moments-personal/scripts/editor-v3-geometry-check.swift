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
                check(v.width>=EditorV3Geometry.minimumCropDimension-1e-10 && v.height>=EditorV3Geometry.minimumCropDimension-1e-10,"crop minimum")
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
for aspect in [0.01,0.02,0.05,0.1,10.0,20,50,100] {
    for ratio in [0.75,1,4.0/3,16.0/9] {
        let initial = EditorV3Geometry.presetWindow(CGRect(x:0,y:0,width:1,height:1),sourceAspect:aspect,targetAspect:ratio)!
        let crop = PhotoCrop(x:initial.minX,y:initial.minY,width:initial.width,height:initial.height)
        check(crop.valid,"extreme crop persists")
        check(close(aspect*initial.width/initial.height,ratio),"extreme ratio")
        let roundtrip=try JSONDecoder().decode(PhotoCrop.self,from:JSONEncoder().encode(crop))
        check(roundtrip==crop,"extreme crop serialization")
        for dx in [-2.0,0,2] { for dy in [-2.0,0,2] { for zoom in [0.1,0.5,1,2,10] {
            let v=EditorV3Geometry.reframe(initial,dx:dx,dy:dy,zoom:zoom,minimum:min(0.1,min(initial.width,initial.height)/3))
            check(PhotoCrop(x:v.minX,y:v.minY,width:v.width,height:v.height).valid,"extreme crop pan/pinch persists")
            check(close(aspect*v.width/v.height,ratio),"extreme aspect remains exact")
            check(v.minX>=0 && v.minY>=0 && v.maxX<=1+1e-8 && v.maxY<=1+1e-8,"extreme crop bounds")
        } } }
        for corner in PhotoCrop.Corner.allCases {
            let resized=crop.resizing(corner,dx:0.4,dy:-0.4)
            check(resized.valid,"legacy handle accommodates narrow crop")
        }
    }
}
let small=CGRect(x:0.999,y:0.4,width:0.0002,height:0.1)
check(EditorV3Geometry.ratioWindow(small,sourceAspect:0.01,targetAspect:1) == nil,"preset fallback necessary")
let recovered=EditorV3Geometry.presetWindow(small,sourceAspect:0.01,targetAspect:1)!
check(close(0.01*recovered.width/recovered.height,1),"preset fallback preserves ratio")
check(PhotoCrop(x:recovered.minX,y:recovered.minY,width:recovered.width,height:recovered.height).valid,"preset fallback persists")
for oldAspect in [0.01,0.5,1,2,100] {
    for newAspect in [0.01,0.5,1,2,100] {
        let prior=CGRect(x:0.15,y:0.22,width:0.45,height:0.55)
        let target=min(100,max(0.01,oldAspect*prior.width/prior.height))
        let window=EditorV3Geometry.replacementWindow(prior,sourceAspect:newAspect,targetAspect:target)!
        check(PhotoCrop(x:window.minX,y:window.minY,width:window.width,height:window.height).valid,"replacement crop valid")
        check(close(newAspect*window.width/window.height,target),"replacement keeps visible ratio")
    }
}
check(EditorV3Geometry.replacementWindow(CGRect(x:0,y:0,width:1,height:1),sourceAspect:100000,targetAspect:1) == nil,"unrepresentable replacement is rejected")
for handle in PhotoCrop.Handle.allCases {
    let source=PhotoCrop(x:0.2,y:0.2,width:0.6,height:0.6)
    let window=PhotoCrop(x:0.25,y:0.25,width:0.5,height:0.5)
    for dx in [-2.0,-0.1,0,0.1,2] { for dy in [-2.0,-0.1,0,0.1,2] {
        let next=EditorV3Geometry.resizeCrop(source:source,window:window,handle:handle,dx:dx,dy:dy)
        check(next.source.valid && next.window.valid,"V31 resize contained")
        check(close(next.source.width/next.window.width,source.width/window.width),"V31 fixed source x scale")
        check(close(next.source.height/next.window.height,source.height/window.height),"V31 fixed source y scale")
        if handle.xSide == -1 { check(close(next.window.x+next.window.width,window.x+window.width),"V31 fixed right edge") }
        if handle.xSide == 1 { check(close(next.window.x,window.x),"V31 fixed left edge") }
        if handle.ySide == -1 { check(close(next.window.y+next.window.height,window.y+window.height),"V31 fixed bottom edge") }
        if handle.ySide == 1 { check(close(next.window.y,window.y),"V31 fixed top edge") }
    } }
}
let focusCrop=PhotoCrop(x:0.1,y:0.2,width:0.7,height:0.6)
let focus=CGPoint(x:0.25,y:0.7)
let zoomed=EditorV3Geometry.focusedCrop(focusCrop,dx:0,dy:0,zoom:2,anchor:focus)
check(close(zoomed.x+zoomed.width*focus.x,focusCrop.x+focusCrop.width*focus.x),"V31 focus x")
check(close(zoomed.y+zoomed.height*focus.y,focusCrop.y+focusCrop.height*focus.y),"V31 focus y")
for kind in JournalDecorationKind.allCases {
    let value=JournalDecoration.preset(kind,date:"2026-12-05")
    check(value.valid,"V31 valid vector preset")
    check(try JSONDecoder().decode(JournalDecoration.self,from:JSONEncoder().encode(value))==value,"V31 vector round trip")
}
for aspect in [0.01,0.1,1.0,10,100] {
    for crop in [PhotoCrop(x:0,y:0,width:1,height:1),PhotoCrop(x:0.4,y:0.4,width:0.1,height:0.2)] {
        let window=EditorV3Geometry.cropDisplayWindow(crop,sourceAspect:aspect)
        check(window.valid,"V31 editing crop fit")
        check(close(window.width/window.height,aspect*crop.width/crop.height),"V31 editing crop aspect")
        check(close(max(window.width,window.height),0.88),"V31 usable display extent")
    }
}
for angle in [-135.0,-30,0,45,170] { for movingStart in [false,true] {
    for delta in [CGSize(width:10,height:20),CGSize(width:-200,height:30),.zero] {
        let center=CGPoint(x:170,y:220), length=120.0, sign=movingStart ? -1.0 : 1.0
        let result=EditorV3Geometry.curveEndpoint(center:center,length:length,angle:angle,movingStart:movingStart,translation:delta,minLength:12,maxLength:680)
        let a=angle * .pi/180, b=result.angle * .pi/180
        check(close(center.x-sign*cos(a)*length/2,result.center.x-sign*cos(b)*result.length/2),"V31 fixed curve endpoint x")
        check(close(center.y-sign*sin(a)*length/2,result.center.y-sign*sin(b)*result.length/2),"V31 fixed curve endpoint y")
        check(result.length>=12 && result.length<=680,"V31 curve length bounds")
        if delta == .zero { check(close(result.length,length),"V31 unchanged curve length") }
    }
} }
print("PASS \(count) assertions")
