import SwiftUI

extension StudioArtwork {
    func lamp(_ c:inout GraphicsContext) {
        func tone(_ hex:Int) -> Color {
            Color(red:Double(hex>>16)/255,green:Double(hex>>8 & 255)/255,blue:Double(hex & 255)/255)
        }
        func poly(_ points:[CGPoint])->Path {
            var p=Path();p.addLines(points);p.closeSubpath();return p
        }
        let wall=Path(CGRect(x:0,y:0,width:1290,height:1720))
        c.fill(wall,with:.linearGradient(Gradient(colors:[tone(0x735034),tone(0x321f12),tone(0x2c190e),tone(0x64432a)]),startPoint:.zero,endPoint:CGPoint(x:1290,y:0)))
        let ceiling=poly([.zero,CGPoint(x:1180,y:0),CGPoint(x:797,y:584),CGPoint(x:447,y:584)])
        c.fill(ceiling,with:.linearGradient(Gradient(colors:[tone(0x1a0e08),tone(0x382518)]),startPoint:CGPoint(x:464,y:110),endPoint:CGPoint(x:802,y:369)))
        c.fill(Path(roundedRect:CGRect(x:449,y:125,width:352,height:461),cornerRadius:19),with:.color(tone(0x160e08)))
        c.fill(wall,with:.radialGradient(Gradient(colors:[tone(0xffb344).opacity(0.66),.clear]),center:CGPoint(x:94,y:973),startRadius:0,endRadius:770))
        c.fill(wall,with:.radialGradient(Gradient(colors:[tone(0xe0bc93).opacity(0.46),.clear]),center:CGPoint(x:1180,y:1320),startRadius:0,endRadius:750))
        c.fill(wall,with:.linearGradient(Gradient(colors:[.clear,tone(0x8d7a66)]),startPoint:CGPoint(x:600,y:950),endPoint:CGPoint(x:600,y:1720)))
        c.fill(poly([CGPoint(x:0,y:1695),CGPoint(x:521,y:1572),CGPoint(x:783,y:1565),CGPoint(x:1290,y:1698),CGPoint(x:1290,y:1720),CGPoint(x:0,y:1720)]),with:.color(tone(0x241b17)))
        c.fill(Path(CGRect(x:518,y:1160,width:258,height:404)),with:.linearGradient(Gradient(colors:[.clear,tone(0x625752)]),startPoint:CGPoint(x:600,y:1160),endPoint:CGPoint(x:600,y:1460)))
        let fixtures:[(CGFloat,CGFloat,CGFloat)]=[(635.0,1120.0,0.2),(627,797,0.38),(591,189,1.0)]
        for (x,y,f) in fixtures {
            var l=c
            l.translateBy(x:x,y:y)
            l.scaleBy(x:f,y:f)
            l.fill(Path(CGRect(x:-4,y:-660,width:8,height:670)),with:.color(.black.opacity(0.65)))
            l.fill(poly([CGPoint(x:-10,y:-147),CGPoint(x:8,y:-147),CGPoint(x:24,y:0),CGPoint(x:-24,y:0)]),with:.color(tone(0x784114)))
            l.fill(Path(ellipseIn:CGRect(x:-410,y:-165,width:820,height:620)),with:.radialGradient(Gradient(colors:[.orange.opacity(0.36),.clear]),center:CGPoint(x:0,y:148),startRadius:60,endRadius:310))
            l.fill(Path(ellipseIn:CGRect(x:-200,y:0,width:400,height:229)),with:.linearGradient(Gradient(colors:[tone(0xcf6209),tone(0xff9903),tone(0xff7e00),tone(0xaf4602)]),startPoint:.zero,endPoint:CGPoint(x:0,y:226)))
            l.fill(Path(ellipseIn:CGRect(x:-147,y:178,width:294,height:55)),with:.radialGradient(Gradient(colors:[tone(0xffed82),tone(0xffbd09)]),center:CGPoint(x:0,y:199),startRadius:4,endRadius:150))
        }
    }
}

struct StudioMarks:View {
    let recipe:MomentTemplate
    let replay:UUID?
    var seconds:Double?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var progress:CGFloat=1
    var body:some View {
        StudioArtwork(recipe:recipe,foreground:true,progress:seconds.map { min(1,max(0,($0-0.24)/0.78)) } ?? progress,drawLamplightGrid:false)
            .task(id:replay) {
                guard replay != nil,!reduced,recipe.motion.effect != .none,recipe.kind != .lamp else {progress=1;return}
                progress=0
                try? await Task.sleep(nanoseconds:240_000_000)
                guard !Task.isCancelled else{return}
                withAnimation(.easeOut(duration:0.78/recipe.motion.speed.multiplier)) {progress=1}
            }
            .allowsHitTesting(false)
    }
}

extension View {
    func studioIndicator(_ selected:Bool, ink:Color)->some View {
        self.overlay(alignment:.bottom) {
            if selected {RoundedRectangle(cornerRadius:1).fill(ink).frame(height:2).padding(.horizontal,8)}
        }.contentShape(Rectangle())
    }
}
