import SwiftUI

/// Stable, bundled procedural artwork. These IDs are persisted in page recipes,
/// never in the user's sticker collection or date records.
enum JournalSystemMotionPreset:String,Codable,CaseIterable,Identifiable {
    case frostTree="frost-tree", lightTree="light-tree", miniFireworks="mini-fireworks"
    case goldOrbit="gold-orbit", stardust, steam, heart, snow
    var id:String {rawValue}
    var english:String {
        switch self {
        case .frostTree:return "Frost tree"
        case .lightTree:return "Light tree"
        case .miniFireworks:return "Tiny fireworks"
        case .goldOrbit:return "Golden orbit"
        case .stardust:return "Stardust"
        case .steam:return "Steam"
        case .heart:return "Heart trail"
        case .snow:return "Soft snow"
        }
    }
    var chinese:String {
        switch self {
        case .frostTree:return "冰晶树"
        case .lightTree:return "彩灯树"
        case .miniFireworks:return "杯口烟花"
        case .goldOrbit:return "金色星轨"
        case .stardust:return "星屑流光"
        case .steam:return "轻盈热气"
        case .heart:return "心动光轨"
        case .snow:return "微光飘雪"
        }
    }
    var name:String {MomentL10n.locale.identifier.lowercased().hasPrefix("zh") ? chinese:english}
    var searchTerms:String {
        switch self {
        case .frostTree,.lightTree:return "Christmas festive tree winter light 圣诞 节日 冬日 光"
        case .miniFireworks:return "celebration fireworks festive 星星 庆祝 节日 烟花"
        case .goldOrbit,.stardust:return "magic sparkle light star 光影 星星 粒子"
        case .steam:return "coffee tea food everyday 咖啡 热气 日常"
        case .heart:return "love pink everyday 爱心 日常"
        case .snow:return "snow winter festive 雪 冬日 节日"
        }
    }
    func matches(_ term:String)->Bool {
        let words=[rawValue,english,chinese,searchTerms,"dynamic motion 动态"].joined(separator:" ")
        return term.split(whereSeparator:{$0.isWhitespace}).allSatisfy{words.localizedCaseInsensitiveContains(String($0))}
    }
    static let duration:Double=3
    var posterPhase:Double {self == .stardust ? 0.52:0.60}
    static func phase(seconds:Double,speed:Double=1)->Double {
        guard seconds.isFinite,speed.isFinite,speed>0 else{return 0.60}
        let value=(seconds*speed/duration).truncatingRemainder(dividingBy:1)
        return value<0 ? value+1:value
    }
    func placement(day:String)->JournalDecoration {
        // A solid square hit area (no outline-shaped hit holes), and the
        // existing independent decoration transform. Only the recipe draws.
        var value=JournalDecoration.preset(.rectangle,date:day)
        value.width=112;value.height=112;value.filled=true
        return value
    }
}

private struct MotionRandom {
    var state:UInt64=1701
    mutating func unit()->Double {
        state=state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11)/9007199254740992
    }
    mutating func range(_ a:Double,_ b:Double)->Double {a+(b-a)*unit()}
}

/// Shared pure-time renderer: canvas, preview, poster and sampled export all
/// use the same deterministic geometry. No network, mutable particle state,
/// per-frame image decoding, or timer survives view removal.
struct JournalSystemMotionArtwork:View {
    let preset:JournalSystemMotionPreset
    let phase:Double
    private let ice=Color(red:0.855,green:0.945,blue:1)
    private let gold=Color(red:1,green:0.87,blue:0.62)
    private let pink=Color(red:1,green:0.68,blue:0.74)
    private let palette:[Color]=[
        Color(red:1,green:0.87,blue:0.56),Color(red:1,green:0.50,blue:0.60),
        Color(red:0.56,green:0.91,blue:0.73),Color(red:0.55,green:0.80,blue:1),
        Color(red:0.89,green:0.66,blue:1)]
    private func clamp(_ x:Double)->Double {min(1,max(0,x))}
    private func smooth(_ x:Double)->Double {let v=clamp(x);return v*v*(3-2*v)}
    private func point(_ x:Double,_ y:Double)->CGPoint {CGPoint(x:x,y:y)}
    private func tree(_ u:Double)->CGPoint {
        let th=2*Double.pi*3.75*u-0.3,r=103*pow(max(0,1-u),0.91)
        return point(160+r*cos(th),241-192*u+17*(1-u)*sin(th))
    }
    private func heart(_ u:Double)->CGPoint {
        let th=u*2*Double.pi,s=sin(th)
        let y=13*cos(th)-5*cos(2*th)-2*cos(3*th)-cos(4*th)
        return point(160+99.2*s*s*s,143-6.2*y)
    }
    private func comet(_ u:Double)->CGPoint {
        point(53+211*u,239-153*u-29*sin(u*Double.pi*1.4))
    }
    private func dot(_ c:inout GraphicsContext,_ p:CGPoint,_ r:Double,_ color:Color,_ alpha:Double,_ glow:Bool) {
        guard alpha>0,r>0 else{return}
        let radius=CGFloat(r*(glow ? 2.4:1))
        c.fill(Path(ellipseIn:CGRect(x:p.x-radius,y:p.y-radius,width:radius*2,height:radius*2)),with:.color(color.opacity(clamp(alpha*(glow ? 0.55:1)))))
    }
    private func spark(_ c:inout GraphicsContext,_ p:CGPoint,_ r:Double,_ color:Color,_ alpha:Double,_ glow:Bool) {
        guard alpha>0 else{return}
        if glow {dot(&c,p,r*0.55,color,alpha,true);return}
        let x=Double(p.x),y=Double(p.y)
        var path=Path()
        path.addLines([point(x,y-r),point(x+r*0.18,y-r*0.18),point(x+r*0.72,y),point(x+r*0.18,y+r*0.18),point(x,y+r),point(x-r*0.18,y+r*0.18),point(x-r*0.72,y),point(x-r*0.18,y-r*0.18)])
        path.closeSubpath()
        c.fill(path,with:.color(color.opacity(clamp(alpha))))
    }
    private func trail(_ c:inout GraphicsContext,_ pts:[CGPoint],_ color:Color,_ alpha:Double,_ width:Double,_ glow:Bool) {
        guard pts.count>1,alpha>0 else{return}
        var p=Path();p.addLines(pts)
        c.stroke(p,with:.color(color.opacity(clamp(alpha*(glow ? 0.55:1)))),style:StrokeStyle(lineWidth:CGFloat(width*(glow ? 4:1)),lineCap:.round,lineJoin:.round))
    }
    private func draw(_ c:inout GraphicsContext,t:Double,glow:Bool) {
        let env=smooth(t/0.12)*smooth((1-t)/0.15)
        var rng=MotionRandom()
        switch preset {
        case .frostTree,.lightTree:
            let neon=preset == .lightTree,p=smooth((t-0.025)/0.55),fade=smooth((1-t)/0.19)
            let lineColor=neon ? Color(red:0.64,green:0.95,blue:0.69):ice
            for j in 0..<(neon ? 1:3) {
                let pts=(0...Int(p*220)).map { i -> CGPoint in
                    let a=tree(Double(i)/220),k=Double(j),u=Double(i)
                    return point(Double(a.x)+sin(u*0.18+k*1.4)*(0.6+k*0.6),Double(a.y)+cos(u*0.17+k)*(0.7+k*0.6))
                }
                trail(&c,pts,lineColor,fade*(j==0 ? 0.9:0.23),j==0 ? 2:1,glow)
            }
            for i in 0..<(neon ? 54:170) {
                let u=rng.unit(),a=tree(u),spread=rng.range(2,12),angle=rng.range(0,2*Double.pi),offset=rng.unit(),r=rng.range(0.5,neon ? 2.8:1.8)
                let pos=point(Double(a.x)+cos(angle)*spread,Double(a.y)+sin(angle)*spread)
                let alpha=smooth((p-u)/0.07)*fade*(0.35+0.65*(0.5+0.5*sin(2*Double.pi*(t*2+offset))))
                let color=neon ? palette[i%palette.count]:ice
                dot(&c,pos,r,color,alpha,glow)
                if i%15==0 {spark(&c,pos,5,color,alpha,glow)}
            }
            if p>0.91 {spark(&c,point(160,47),(neon ? 12:16)*(0.9+0.1*sin(t*18)),neon ? gold:.white,smooth((p-0.91)/0.09)*fade,glow)}
            if p>0.015 && p<0.99 {spark(&c,tree(p),6,ice,fade,glow)}
        case .miniFireworks:
            for i in 0..<9 {
                let angle = -Double.pi*(0.10+0.80*Double(i)/8)
                let q=clamp((t-0.04-Double(i%3)*0.09)/0.7),alpha=smooth(q/0.10)*smooth((1-q)/0.24)
                let length=84+rng.range(0,55),color=palette[i%palette.count]
                func pos(_ u:Double)->CGPoint {point(160+cos(angle)*length*u,240+sin(angle)*length*u+40*u*u)}
                trail(&c,(0...Int(q*40)).map{pos(Double($0)/40)},color,alpha*0.58,1,glow)
                spark(&c,pos(q),6,color,alpha,glow)
                for k in 0..<4 {dot(&c,pos(max(0,q-Double(k+1)*0.045)),1.1,color,alpha*(1-Double(k)/5),glow)}
            }
            for i in 0..<24 {
                let p=point(160+rng.range(-106,106),rng.range(84,221)),offset=rng.unit(),r=rng.range(2,4)
                spark(&c,p,r,palette[i%palette.count],env*max(0,sin((t*2+offset)*2*Double.pi))*0.75,glow)
            }
        case .goldOrbit:
            for j in 0..<2 {
                let p=t*2*Double.pi+Double(j)*Double.pi
                let pts=(0..<90).map { i -> CGPoint in
                    let a=p-2.8+Double(i)/89*2.8
                    return point(160+105*cos(a),197+35*sin(a)-12*cos(a))
                }
                for i in 1..<pts.count {trail(&c,[pts[i-1],pts[i]],gold,env*pow(Double(i)/89,1.6),2,glow)}
                if let last=pts.last {spark(&c,last,10,gold,env,glow)}
            }
            for _ in 0..<42 {
                let a=rng.range(0,2*Double.pi),p=point(160+cos(a)*rng.range(83,120),197+sin(a)*rng.range(25,53))
                let alpha=env*(0.5+0.5*sin(t*12+rng.range(0,6)))*0.85,r=rng.range(0.6,1.8)
                dot(&c,p,r,gold,alpha,glow)
            }
        case .stardust:
            let q=smooth(t/0.72)
            for i in 1..<100 {
                let u=q-Double(i)*0.0045,r=rng.range(0.5,2.8),spread=Double(i)/100*20
                let dx=rng.range(-spread,spread),dy=rng.range(-spread,spread),color=rng.unit()>0.5 ? gold:ice
                guard u>=0 else{continue}
                let a=comet(u),p=point(Double(a.x)+dx,Double(a.y)+dy),alpha=env*(1-Double(i)/100)
                dot(&c,p,r,color,alpha,glow)
                if i%17==0 {spark(&c,p,6,color,alpha,glow)}
            }
            spark(&c,comet(q),11,gold,env,glow)
        case .steam:
            let color=Color(red:0.98,green:0.96,blue:0.90)
            for j in 0..<3 {
                for i in 1..<75 {
                    let u=Double(i)/74,angle=t*2*Double.pi+Double(j)*1.2
                    let x=160+Double(j-1)*36+sin(u*5.1+angle)*(4+u*16),y=242-162*u
                    let a=env*sin(Double.pi*u)*(0.46+0.12*sin(angle+u*7))
                    dot(&c,point(x,y),glow ? 2.5+u:1.4+u*0.7,color,a*0.55,glow)
                }
            }
            for _ in 0..<20 {
                let u=(t+rng.unit()).truncatingRemainder(dividingBy:1)
                let p=point(160+rng.range(-52,52)+sin(u*6)*7,236-u*158)
                dot(&c,p,1.2,ice,env*sin(u*Double.pi)*0.42,glow)
            }
        case .heart:
            let q=smooth(t/0.63)
            trail(&c,(0...Int(q*180)).map{heart(Double($0)/180)},pink,env*0.92,2,glow)
            for i in 0..<62 {
                let u=rng.unit(),a=heart(u)
                let p=point(Double(a.x)+rng.range(-8,8),Double(a.y)+rng.range(-8,8))
                let alpha=env*smooth((q-u)/0.05)*(0.5+0.5*sin(t*16+rng.range(0,6))),r=rng.range(0.6,1.7)
                dot(&c,p,r,pink,alpha,glow)
                if i%12==0 {spark(&c,p,5,gold,alpha,glow)}
            }
            spark(&c,heart(q),8,pink,env,glow)
        case .snow:
            for i in 0..<48 {
                let x0=rng.range(37,283),u=(rng.unit()+t).truncatingRemainder(dividingBy:1)
                let p=point(x0+8*sin(u*5+Double(i)),20+278*u)
                let a=smooth(u/0.13)*smooth((1-u)/0.13)*(0.38+0.55*rng.unit()),r=rng.range(0.8,2.5)
                dot(&c,p,r,ice,a,glow)
                if i%8==0 {spark(&c,p,5,ice,a,glow)}
            }
        }
    }
    var body:some View {
        Canvas { context,size in
            guard size.width>0,size.height>0 else{return}
            var c=context
            let scale=min(size.width,size.height)/320
            c.translateBy(x:(size.width-320*scale)/2,y:(size.height-320*scale)/2)
            c.scaleBy(x:scale,y:scale)
            let t=phase.isFinite ? clamp(phase):preset.posterPhase
            c.drawLayer { halo in
                halo.addFilter(.blur(radius:3.6))
                draw(&halo,t:t,glow:true)
            }
            draw(&c,t:t,glow:false)
        }.allowsHitTesting(false)
    }
}

struct JournalSystemMotionPreview:View {
    let preset:JournalSystemMotionPreset
    var animate:Bool=true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        if animate && scenePhase == .active && !reduced {
            TimelineView(.animation(minimumInterval:1.0/12)) { clock in
                JournalSystemMotionArtwork(preset:preset,phase:JournalSystemMotionPreset.phase(seconds:clock.date.timeIntervalSinceReferenceDate))
            }
        } else {JournalSystemMotionArtwork(preset:preset,phase:preset.posterPhase)}
    }
}
