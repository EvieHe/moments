import SwiftUI

/// Coffee Motion v2: local, deterministic, time-sampled geometry. No page
/// mutations, random allocations from the system RNG, or bitmap regeneration.
struct JournalCoffeeMotionArtwork:View {
    let preset:JournalSystemMotionPreset
    let phase:Double
    var perspective:Double=0.36
    var brightness:Double=1
    var text:String="HAVE A NICE DAY"
    var letterStyle:JournalDecorationMotion.LetterStyle? = nil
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
        if letterStyle == .floating {
            // A separate editable object per word. The word's deterministic
            // offset avoids synchronized bouncing even on a shared clock.
            let offset = Double(text.utf8.reduce(0) { $0 + Int($1) } % 31) / 31
            let a = (phase + offset) * Self.tau
            var ctx = c
            ctx.translateBy(x:14*cos(a), y:34*sin(a))
            ctx.rotate(by:.radians(0.055*cos(a)))
            let label = Text(text).font(.custom("AvenirNext-Bold",size:102)).foregroundColor(cream)
            let resolved = ctx.resolve(label)
            let bounds = resolved.measure(in:CGSize(width:20000,height:300))
            let fit = min(1,540/max(1,bounds.width))
            ctx.scaleBy(x:fit,y:fit)
            ctx.draw(resolved,at:.zero)
            return
        }
        let seed=String(text.prefix(64))+"   ·   "
        let chars=Array(String(repeating:seed,count:max(1,Int(ceil(36/Double(max(1,seed.count)))))))
        let n=chars.count
        guard n>0 else{return}
        for pass in 0..<2 {
            for i in 0..<n {
                let a=phase*Self.tau-Double(i)/Double(n)*Self.tau
                let depth=sin(a),front=depth>=0
                guard front == (pass==1) else{continue}
                let p=point(a,letterStyle == .orbit ? 135:100)
                var ctx=c
                ctx.translateBy(x:p.x,y:p.y)
                ctx.scaleBy(x:max(0.12,abs(depth)),y:1)
                ctx.rotate(by:.radians(0.13*cos(a)))
                let size=17*(0.80+0.22*depth)*min(1,36/Double(n))
                if letterStyle == .orbit {
                    let glyph = Text(String(chars[i])).font(.custom("AvenirNextCondensed-DemiBold",size:size*1.32))
                    ctx.draw(glyph.foregroundColor(cream.opacity(alpha(front ? 1:0.48))),at:.zero)
                    continue
                }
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

    // Independent transparent overlays; the reference photograph is not baked in.
    private func cloud(_ c:GraphicsContext,_ phase:Double,snow:Bool) {
        let center = -116.0
        for i in 0..<27 {
            let x=(random(i+201)-0.5)*115
            let y=center + (random(i+301)-0.5)*26 + sin(phase*Self.tau+Double(i))*2
            let r=9+random(i+401)*14
            let rect=CGRect(x:x-r,y:y-r,width:r*2,height:r*2)
            let gradient=Gradient(colors:[white.opacity(0.25),white.opacity(0.06),white.opacity(0)])
            c.fill(Path(ellipseIn:rect),with:.radialGradient(gradient,center:CGPoint(x:x,y:y),startRadius:0,endRadius:r))
        }
        for i in 0..<46 {
            let f=fract(phase*Double(1+i%2)+random(i+91))
            let x=(random(i+511)-0.5)*(79+f*36)+sin(f*Self.tau+Double(i))*5
            let y=center+20+f*145
            let a=sin(f*Double.pi)*0.8
            let q=CGPoint(x:x,y:y)
            if snow && i%5==0 {
                let r=2.0+random(i+70)*2
                for j in 0..<3 {
                    let angle=Double(j)*Double.pi/3+phase*Self.tau
                    let dx=cos(angle)*r,dy=sin(angle)*r
                    stroke(c,[CGPoint(x:x-dx,y:y-dy),CGPoint(x:x+dx,y:y+dy)],white,a,0.65)
                }
            } else if !snow && i%7==0 {spark(c,q,2.0,gold,a)}
            else {dot(c,q,0.5+random(i+71)*1.2,snow ? white:cream,a)}
        }
    }
    private func coloredRain(_ c:GraphicsContext,_ phase:Double) {
        let palette=[light(0.93,0.62,0.64),light(0.65,0.91,0.72),light(0.66,0.80,1),light(0.98,0.89,0.57),light(0.88,0.73,0.99)]
        for i in 0..<38 {
            let f=fract(phase*Double(1+i%2)+random(i+110))
            let x=(random(i+21)-0.5)*103+sin(f*Self.tau+Double(i))*3
            let y = -137+f*180
            let a=sin(f*Double.pi)*0.85
            dot(c,CGPoint(x:x,y:y),0.75+random(i+13)*0.65,palette[i%palette.count],a)
        }
    }
    private func ribbonTree(_ c:GraphicsContext,_ phase:Double,silver:Bool) {
        let color=silver ? white:gold
        // Gold reference is a thin ribbon drawn upwards, not a solid tree.
        if !silver {
            let reveal=0.15+0.85*pow(sin(phase*Double.pi),2)
            for j in 0..<40 {
                let u=Double(j)/40
                guard u<=reveal else{continue}
                let pts=(0...4).map { k -> CGPoint in
                    let f=min(1,u+Double(k)/160)
                    let a=f*Self.tau*3.3+0.8
                    let r=74*(1-f)
                    return CGPoint(x:cos(a)*r,y:sin(a)*r*perspective*0.52-f*148)
                }
                let fade=min(1,max(0,(reveal-u)*14))
                stroke(c,pts,color,fade*0.12,4)
                stroke(c,pts,cream,fade*0.9,1.0)
            }
            for i in 0..<19 {
                let u=random(i+40)
                let a=u*Self.tau*3.3+0.8
                let r=74*(1-u)
                let q=CGPoint(x:cos(a)*r+(random(i+9)-0.5)*9,y:sin(a)*r*perspective*0.52-u*148)
                dot(c,q,0.6+random(i+3),color,0.6*pow(sin(phase*Self.tau+Double(i)),2))
            }
        } else {
            // Dense but airy horizontal tiers made from independently twinkling ice.
            for row in 0..<12 {
                let u=Double(row)/12
                let r=70*(1-u)
                for i in 0..<24 {
                    let a=Double(i)/24*Self.tau+Double(row)*0.43
                    let q=CGPoint(x:cos(a)*r,y:-u*145+sin(a)*r*perspective*0.38)
                    let a0=0.16+0.66*pow(sin(phase*Self.tau+Double(i*3+row)),2)
                    dot(c,q,0.38+random(i+row*29)*0.78,color,a0)
                }
            }
        }
        let glow=0.65+0.35*pow(sin(phase*Self.tau),2)
        spark(c,CGPoint(x:0,y:-151),4.4,gold,glow)
        dot(c,CGPoint(x:0,y:-151),1.8,cream,glow)
    }
    private func droplets(_ c:GraphicsContext,_ phase:Double) {
        let water=light(0.49,0.74,0.94)
        for i in 0..<8 {
            let f=fract(phase*Double(1+i%2)+random(i+93))
            let x=(random(i+20)-0.5)*118
            let y = -125+f*153
            let r=3+random(i+5)*3
            var path=Path()
            path.move(to:CGPoint(x:x,y:y-r*1.9))
            path.addQuadCurve(to:CGPoint(x:x+r,y:y+r*0.2),control:CGPoint(x:x+r,y:y-r*0.25))
            path.addQuadCurve(to:CGPoint(x:x,y:y+r),control:CGPoint(x:x+r,y:y+r))
            path.addQuadCurve(to:CGPoint(x:x-r,y:y+r*0.2),control:CGPoint(x:x-r,y:y+r))
            path.addQuadCurve(to:CGPoint(x:x,y:y-r*1.9),control:CGPoint(x:x-r,y:y-r*0.25))
            let fade=sin(f*Double.pi)
            c.fill(path,with:.color(water.opacity(fade*0.67)))
            dot(c,CGPoint(x:x-r*0.27,y:y-r*0.1),0.85,white,fade*0.9)
        }
    }
    private func prism(_ c:GraphicsContext,_ phase:Double) {
        let palette=[light(0.99,0.55,0.58),light(1,0.85,0.56),light(0.60,0.91,0.65),light(0.58,0.83,1),light(0.85,0.65,1)]
        let fade=0.60+0.32*sin(phase*Self.tau)
        for (i,color) in palette.enumerated() {
            let offset=Double(i-2)*4
            var path=Path()
            path.move(to:CGPoint(x:-91,y:74+offset))
            path.addQuadCurve(to:CGPoint(x:92,y:-72+offset),control:CGPoint(x:-18,y:-19+offset))
            c.stroke(path,with:.color(color.opacity(fade*0.075)),style:StrokeStyle(lineWidth:10,lineCap:.round))
            c.stroke(path,with:.color(color.opacity(fade*0.12)),style:StrokeStyle(lineWidth:3,lineCap:.round))
        }
    }
    private func notes(_ c:GraphicsContext,_ phase:Double) {
        let symbols=["♪","♫","♩"]
        for i in 0..<5 {
            let f=fract(phase+random(i+82))
            let x=(random(i+21)-0.5)*114+sin(f*Self.tau+Double(i))*9
            let y = -12-f*126
            let color=i%2==0 ? white:blue
            c.draw(Text(symbols[i%3]).font(.system(size:13+random(i+12)*9,weight:.semibold)).foregroundColor(color.opacity(sin(f*Double.pi)*0.85)),at:CGPoint(x:x,y:y))
        }
    }
    private func floatingStars(_ c:GraphicsContext,_ phase:Double) {
        for i in 0..<14 {
            let x=(random(i+101)-0.5)*248,y=(random(i+56)-0.5)*245+sin(phase*Self.tau+Double(i))*4
            let r=1.5+random(i+28)*4
            let alpha=0.35+0.6*pow(sin(phase*Self.tau+Double(i)),2)
            let q=CGPoint(x:x,y:y)
            if i%3==0 {
                var path=Path()
                for j in 0..<10 {
                    let a=Double(j)*Double.pi/5-Double.pi/2,rr=j%2==0 ? r:r*0.4
                    let v=CGPoint(x:x+cos(a)*rr,y:y+sin(a)*rr)
                    if j==0{path.move(to:v)}else{path.addLine(to:v)}
                }
                path.closeSubpath();c.fill(path,with:.color(cream.opacity(alpha)))
            } else {spark(c,q,r,white,alpha)}
        }
    }
    private func doodle(_ source:GraphicsContext,_ phase:Double,kind:JournalSystemMotionPreset) {
        var c=source
        c.translateBy(x:0,y:sin(phase*Self.tau)*4)
        c.scaleBy(x:3.6,y:3.6)
        let ink=Color(red:0.23,green:0.20,blue:0.19),paper=cream
        func oval(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ color:Color) {
            let shape=Path(ellipseIn:CGRect(x:x,y:y,width:w,height:h))
            c.fill(shape,with:.color(color));c.stroke(shape,with:.color(ink),lineWidth:1.5)
        }
        func line(_ points:[CGPoint]){stroke(c,points,ink,1,1.5)}
        if kind == .littleCat {
            oval(-20,-11,40,32,paper)
            var ears=Path();ears.move(to:CGPoint(x:-17,y:-10));ears.addLine(to:CGPoint(x:-18,y:-25));ears.addLine(to:CGPoint(x:-6,y:-13));ears.addLine(to:CGPoint(x:6,y:-13));ears.addLine(to:CGPoint(x:18,y:-25));ears.addLine(to:CGPoint(x:17,y:-10))
            c.fill(ears,with:.color(paper));c.stroke(ears,with:.color(ink),lineWidth:1.5)
            dot(c,CGPoint(x:-7,y:0),1.7,ink,1);dot(c,CGPoint(x:7,y:0),1.7,ink,1)
            line([CGPoint(x:-3,y:5),CGPoint(x:0,y:7),CGPoint(x:3,y:5)])
            oval(15,8,12,9,paper)
            spark(c,CGPoint(x:30,y:-20),3.2,gold,0.9)
        } else if kind == .littleSnowman {
            oval(-14,0,28,29,paper);oval(-11,-18,22,22,paper)
            dot(c,CGPoint(x:-4,y:-8),1.2,ink,1);dot(c,CGPoint(x:4,y:-8),1.2,ink,1)
            stroke(c,[CGPoint(x:0,y:-3),CGPoint(x:6,y:-2)],light(0.92,0.51,0.26),1,2)
            stroke(c,[CGPoint(x:-10,y:2),CGPoint(x:10,y:2),CGPoint(x:9,y:12)],light(0.78,0.34,0.30),1,3)
            dot(c,CGPoint(x:0,y:16),1.2,ink,1)
        } else {
            oval(-24,5,48,19,light(0.92,0.54,0.38))
            oval(-12,7,24,10,paper)
            oval(-10,-15,20,22,paper)
            line([CGPoint(x:-10,y:-4),CGPoint(x:-22,y:1),CGPoint(x:-26,y:-3)])
            line([CGPoint(x:10,y:-4),CGPoint(x:22,y:1),CGPoint(x:26,y:-3)])
            stroke(c,[CGPoint(x:-9,y:-8),CGPoint(x:9,y:-8)],ink,1,2)
            dot(c,CGPoint(x:-4,y:-7),2,ink,1);dot(c,CGPoint(x:4,y:-7),2,ink,1)
        }
    }
    var body:some View {
        Canvas { context,size in
            let scale=min(size.width,size.height)/320
            guard scale>0 else{return}
            var c=context
            // A square hit area; only the design anchor changes for upward effects.
            let raised:[JournalSystemMotionPreset]=[.letterRain,.quietSteam,.christmasTrace,.cloudSnow,.cloudDust,.colorShower,.goldTree,.silverTree,.blueDrops,.musicNotes]
            let isRaised=raised.contains(preset)
            c.translateBy(x:size.width/2,y:size.height*(isRaised ? 0.76:0.5))
            c.scaleBy(x:scale,y:scale)
            if letterStyle == .orbit { c.rotate(by:.degrees(-10)) }
            let t=fract(phase)
            switch preset {
            case .surfaceOrbit:orbit(c,t,warm:false)
            case .typographyRing:typography(c,t)
            case .letterRain:rain(c,t)
            case .refinedGoldOrbit:orbit(c,t,warm:true)
            case .quietSteam:steam(c,t)
            case .christmasTrace:tree(c,t)
            case .cloudSnow:cloud(c,t,snow:true)
            case .cloudDust:cloud(c,t,snow:false)
            case .colorShower:coloredRain(c,t)
            case .goldTree:ribbonTree(c,t,silver:false)
            case .silverTree:ribbonTree(c,t,silver:true)
            case .blueDrops:droplets(c,t)
            case .rainbowGlint:prism(c,t)
            case .musicNotes:notes(c,t)
            case .littleStars:floatingStars(c,t)
            case .littleCat,.littleSnowman,.littleSwimmer:doodle(c,t,kind:preset)
            default:break
            }
        }.allowsHitTesting(false)
    }
}

@MainActor
struct JournalCoffeeMotionPlayback:View {
    let preset:JournalSystemMotionPreset
    let speed:Double
    let rate:Int
    var perspective:Double=0.36
    var brightness:Double=1
    var text:String="HAVE A NICE DAY"
    var letterStyle:JournalDecorationMotion.LetterStyle? = nil
    var playing=true
    @Environment(\.notebookPlaybackScope) private var scope
    var body:some View {
        let key=scope?.key("procedural|"+preset.rawValue+"|"+String(speed))
        TimelineView(.animation(minimumInterval:1.0/Double(max(1,min(20,rate))),paused:!playing)) { _ in
            let phase=playing
                ? JournalSystemMotionPreset.phase(seconds:ProcessInfo.processInfo.systemUptime,speed:speed,duration:preset.cycleDuration)
                : (key.flatMap{scope?.continuity.lastSample($0)} ?? preset.posterPhase)
            JournalCoffeeMotionArtwork(preset:preset,phase:phase,perspective:perspective,brightness:brightness,text:text,letterStyle:letterStyle)
                .onChange(of:phase,initial:true) {_,value in
                    if playing,let key {scope?.continuity.rememberSample(value,for:key)}
                }
        }.allowsHitTesting(false)
    }
}
