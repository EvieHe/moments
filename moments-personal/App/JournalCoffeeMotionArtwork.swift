import SwiftUI

/// Coffee Motion v2: local, deterministic, time-sampled geometry. No page
/// mutations, random allocations from the system RNG, or bitmap regeneration.
struct JournalCoffeeMotionArtwork:View {
    let preset:JournalSystemMotionPreset
    let phase:Double
    var perspective:Double=0.36
    var brightness:Double=1
    var text:String="HAVE A NICE DAY"
    private static let tau=2*Double.pi
    private func random(_ i:Int)->Double {
        let v=sin(Double(i)*127.1+311.7)*43758.5453
        return v-floor(v)
    }
    private func fract(_ x:Double)->Double {x-floor(x)}
    private func alpha(_ x:Double)->Double {max(0,min(1,x))}
    private func light(_ r:Double,_ g:Double,_ b:Double)->Color {
        // Gain adjusts emitted light color, not the placement opacity.
        // Tone-map above neutral so the pale cores retain color detail.
        func channel(_ v:Double)->Double {
            if brightness<=1 {return v*brightness}
            return v+(1-v)*(brightness-1)*1.6
        }
        return Color(red:channel(r),green:channel(g),blue:channel(b))
    }
    private func point(_ a:Double,_ r:Double,_ h:Double=0)->CGPoint {
        CGPoint(x:cos(a)*r,y:sin(a)*r*perspective+h)
    }
    private func stroke(_ c:GraphicsContext,_ points:[CGPoint],_ color:Color,_ opacity:Double,_ width:Double) {
        guard let first=points.first,points.count>1 else{return}
        var p=Path();p.move(to:first)
        for q in points.dropFirst(){p.addLine(to:q)}
        c.stroke(p,with:.color(color.opacity(alpha(opacity))),style:StrokeStyle(lineWidth:width,lineCap:.round,lineJoin:.round))
    }
    private func dot(_ c:GraphicsContext,_ p:CGPoint,_ radius:Double,_ color:Color,_ opacity:Double) {
        let r=CGFloat(radius)
        c.fill(Path(ellipseIn:CGRect(x:p.x-r,y:p.y-r,width:r*2,height:r*2)),with:.color(color.opacity(alpha(opacity))))
    }
    private func spark(_ c:GraphicsContext,_ p:CGPoint,_ radius:Double,_ color:Color,_ opacity:Double) {
        let r=CGFloat(radius)
        stroke(c,[CGPoint(x:p.x-r,y:p.y),CGPoint(x:p.x+r,y:p.y)],color,opacity,0.55)
        stroke(c,[CGPoint(x:p.x,y:p.y-r),CGPoint(x:p.x,y:p.y+r)],color,opacity,0.55)
    }
    private var blue:Color {light(0.71,0.91,0.98)}
    private var white:Color {light(0.94,0.98,0.99)}
    private var gold:Color {light(0.98,0.89,0.68)}
    private var cream:Color {light(0.98,0.96,0.88)}
    private func orbit(_ c:GraphicsContext,_ phase:Double,warm:Bool) {
        let color=warm ? gold:blue,core=warm ? cream:white
        for k in 0..<2 {
            let angle=phase*Self.tau+Double(k)*2.7,r=k==0 ? 100.0:84.0,h=k==0 ? 3.0:-10.0
            // Group neighboring segments: three nested stroke widths give a
            // fine white core, soft halo and a taper without per-pixel blur.
            for j in 0..<18 {
                let f=Double(j)/18
                let pts=(0...5).map { n in point(angle-(f+Double(n)/90)*4.65,r,h) }
                let a=pow(1-f,1.65)
                stroke(c,pts,color,a*0.10,5.5)
                stroke(c,pts,color,a*0.25,2.2)
                stroke(c,pts,core,a*0.82,0.75)
            }
            for j in 0..<84 {
                let f=fract(random(j+k*113)+phase)
                let a=angle-f*4.9
                let p=point(a,r+(random(j+221)-0.5)*18,h+(random(j+79)-0.5)*10)
                let fade=sin(Double.pi*f)*(0.25+0.75*random(j+17))
                dot(c,p,0.35+random(j+44)*0.8,color,fade*0.67)
                if j%23==0 {spark(c,p,1.8,core,fade*0.8)}
            }
            let p=point(angle,r,h)
            dot(c,p,4,color,0.10);dot(c,p,2,core,0.9)
        }
    }
    private func typography(_ c:GraphicsContext,_ phase:Double) {
        let seed=String(text.prefix(64))+"   ·   "
        let chars=Array(String(repeating:seed,count:max(1,Int(ceil(36/Double(max(1,seed.count)))))))
        let n=chars.count
        guard n>0 else{return}
        for pass in 0..<2 {
            for i in 0..<n {
                let a=phase*Self.tau-Double(i)/Double(n)*Self.tau
                let depth=sin(a),front=depth>=0
                guard front == (pass==1) else{continue}
                let p=point(a,100)
                var ctx=c
                ctx.translateBy(x:p.x,y:p.y)
                ctx.scaleBy(x:max(0.12,abs(depth)),y:1)
                ctx.rotate(by:.radians(0.13*cos(a)))
                let size=17*(0.80+0.22*depth)*min(1,36/Double(n))
                ctx.draw(Text(String(chars[i])).font(.system(size:size,weight:.medium)).foregroundColor(cream.opacity(alpha(front ? 0.97:0.28))),at:.zero)
            }
        }
    }
    private func rain(_ c:GraphicsContext,_ phase:Double) {
        let chars=Array("m·o+1✧n:")
        for i in 0..<34 {
            let x=(random(i+800)-0.5)*180,depth=random(i+904)
            let f=fract(phase*Double(1+i%2)+random(i+52))
            let height=145+55*random(i+32),y = -height+f*height+(depth-0.5)*25
            let len=15+34*random(i+9),fade=sin(f*Double.pi)*(0.20+0.55*depth)
            for j in 0..<5 {
                let u=Double(j)/5
                stroke(c,[CGPoint(x:x,y:y-len+len*u),CGPoint(x:x,y:y-len+len*(u+0.2))],white,fade*u,0.55)
            }
            c.draw(Text(String(chars[i%chars.count])).font(.system(size:5+3*depth,design:.monospaced)).foregroundColor(white.opacity(alpha(fade))),at:CGPoint(x:x,y:y+1))
        }
    }
    private func steam(_ c:GraphicsContext,_ phase:Double) {
        for i in 0..<7 {
            let f=fract(phase+random(i+40)),x0=(random(i+11)-0.5)*85
            let fade=sin(f*Double.pi)*0.15
            for j in 0..<8 {
                let u0=Double(j)/8
                let points=(0...5).map { k -> CGPoint in
                    let u=u0+Double(k)/40
                    let x=x0+sin(u*5+phase*Self.tau+Double(i))*14*u+(f-0.5)*15
                    return CGPoint(x:x,y:-u*135-f*40)
                }
                let a=sin((u0+0.0625)*Double.pi)*fade
                stroke(c,points,cream,a*0.16,12)
                stroke(c,points,cream,a*0.42,4)
                stroke(c,points,white,a,0.75)
            }
        }
    }
    private func treePoint(_ u:Double,_ phase:Double)->CGPoint {
        let a=u*Self.tau*3.8+phase*Self.tau,r=84*(1-u)
        return CGPoint(x:cos(a)*r,y:-u*148+sin(a)*r*perspective*0.6)
    }
    private func tree(_ c:GraphicsContext,_ phase:Double) {
        for j in 0..<36 {
            let u=Double(j)/36
            let points=(0...5).map{treePoint(u+Double($0)/180,phase)}
            let a=0.35+0.65*pow(0.5+0.5*cos(u*Self.tau*2-phase*Self.tau),4)
            stroke(c,points,blue,a*0.12,5)
            stroke(c,points,white,a*0.86,0.85)
        }
        for i in 0..<64 {
            let q=treePoint(random(i+36),phase)
            let a=0.25+0.5*pow(sin(phase*Self.tau+Double(i)),2)
            let p=CGPoint(x:q.x+(random(i+6)-0.5)*8,y:q.y+(random(i+66)-0.5)*8)
            dot(c,p,0.3+random(i)*0.8,blue,a)
        }
        spark(c,CGPoint(x:0,y:-150),3.4,blue,0.86)
    }
    var body:some View {
        Canvas { context,size in
            let scale=min(size.width,size.height)/320
            guard scale>0 else{return}
            var c=context
            // A square hit area; only the design anchor changes for upward effects.
            let raised=preset == .letterRain || preset == .quietSteam || preset == .christmasTrace
            c.translateBy(x:size.width/2,y:size.height*(raised ? 0.80:0.5))
            c.scaleBy(x:scale,y:scale)
            let t=fract(phase)
            switch preset {
            case .surfaceOrbit:orbit(c,t,warm:false)
            case .typographyRing:typography(c,t)
            case .letterRain:rain(c,t)
            case .refinedGoldOrbit:orbit(c,t,warm:true)
            case .quietSteam:steam(c,t)
            case .christmasTrace:tree(c,t)
            default:break
            }
        }.allowsHitTesting(false)
    }
}

struct JournalCoffeeMotionPlayback:View {
    let preset:JournalSystemMotionPreset
    let speed:Double
    let rate:Int
    var perspective:Double=0.36
    var brightness:Double=1
    var text:String="HAVE A NICE DAY"
    var body:some View {
        TimelineView(.animation(minimumInterval:1.0/Double(max(1,min(20,rate))),paused:false)) { _ in
            let phase=JournalSystemMotionPreset.phase(seconds:ProcessInfo.processInfo.systemUptime,speed:speed)
            JournalCoffeeMotionArtwork(preset:preset,phase:phase,perspective:perspective,brightness:brightness,text:text)
        }.allowsHitTesting(false)
    }
}
