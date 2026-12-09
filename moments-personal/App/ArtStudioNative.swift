import Foundation

// V5 and V6-C reference-derived native raster engine.
// Portable Swift; visual and SDK acceptance are separate from kernel tests.

/// Logical analysis and vector mark positions are size-independent. The
/// actual output mask is rasterized at the requested media resolution.
struct ArtStudioOutputGrid {
    let width:Int,height:Int,logicalWidth:Int,logicalHeight:Int
    let alpha:[UInt8]
    let x0:[Int],x1:[Int],y0:[Int],y1:[Int],fx:[Float],fy:[Float],nx:[Int],ny:[Int]
    var count:Int {width*height}
    var scale:Float {min(Float(width)/Float(logicalWidth),Float(height)/Float(logicalHeight))}
    init(width:Int,height:Int,logicalWidth:Int,logicalHeight:Int,alpha:[UInt8]) throws {
        guard (1...1600).contains(width),(1...1600).contains(height),(1...448).contains(logicalWidth),(1...448).contains(logicalHeight),alpha.count==width*height else{throw ArtStudioPencilStage.Failure.invalid}
        self.width=width;self.height=height;self.logicalWidth=logicalWidth;self.logicalHeight=logicalHeight;self.alpha=alpha
        func coordinates(_ n:Int,_ logical:Int)->([Int],[Int],[Float],[Int]){
            let p=(0..<n).map{min(Float(logical-1),max(0,(Float($0)+0.5)*Float(logical)/Float(n)-0.5))}
            let lo=p.map{Int($0)},hi=lo.map{min(logical-1,$0+1)},f=zip(p,lo).map{$0-Float($1)},nearest=p.map{min(logical-1,Int($0.rounded()))}
            return(lo,hi,f,nearest)
        }
        (x0,x1,fx,nx)=coordinates(width,logicalWidth);(y0,y1,fy,ny)=coordinates(height,logicalHeight)
    }
    func index(_ i:Int)->Int {ny[i/width]*logicalWidth+nx[i%width]}
    func point(_ p:SIMD2<Float>)->SIMD2<Float>{SIMD2((p.x+0.5)*Float(width)/Float(logicalWidth)-0.5,(p.y+0.5)*Float(height)/Float(logicalHeight)-0.5)}
    func value(_ a:[Float],_ i:Int)->Float{let x=i%width,y=i/width,u=fx[x],v=fy[y],r=y0[y]*logicalWidth,s=y1[y]*logicalWidth;return (a[r+x0[x]]*(1-u)+a[r+x1[x]]*u)*(1-v)+(a[s+x0[x]]*(1-u)+a[s+x1[x]]*u)*v}
    func value(_ a:[SIMD3<Float>],_ i:Int)->SIMD3<Float> {
        let x=i%width,y=i/width,u=fx[x],v=fy[y],r=y0[y]*logicalWidth,s=y1[y]*logicalWidth
        let left:Float=1-u, top:Float=1-v
        let row0:SIMD3<Float> = a[r+x0[x]]*left + a[r+x1[x]]*u
        let row1:SIMD3<Float> = a[s+x0[x]]*left + a[s+x1[x]]*u
        return row0*top + row1*v
    }
    func valueRGB(_ a:[Float],_ i:Int,_ c:Int)->Float{let x=i%width,y=i/width,u=fx[x],v=fy[y],r=y0[y]*logicalWidth,s=y1[y]*logicalWidth;return (a[(r+x0[x])*3+c]*(1-u)+a[(r+x1[x])*3+c]*u)*(1-v)+(a[(s+x0[x])*3+c]*(1-u)+a[(s+x1[x])*3+c]*u)*v}
}

/// V6-C native painting stage. The region/structure analysis is intentionally
/// an explicit input: this file is NOT the complete shipping Art renderer.
/// Coordinates are normalized to the frozen 448px reference canvas.
enum ArtStudioPencilStage {
    enum Failure: Error { case invalid }
    struct Fields {
        let width: Int, height: Int
        let alpha: [UInt8], labels: [UInt8]
        let pigment: [Float], detail: [Float] // interleaved straight RGB, 0...255
        let angle: [Float], coherence: [Float], distance: [Float]
    }
    private struct Random {
        var state: UInt64 = 981
        mutating func next() -> Float {
            state &+= 0x9e3779b97f4a7c15
            var z = state
            z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
            z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
            return Float((z ^ (z >> 31)) >> 40) / 16777216
        }
        mutating func normal() -> Float {
            let u = max(0.0000001,next()), v = next()
            return sqrt(-2 * log(u)) * cos(2 * Float.pi * v)
        }
        mutating func integer(_ n: Int) -> Int { min(n-1,Int(next()*Float(n))) }
        mutating func between(_ a: Float,_ b: Float) -> Float { a+(b-a)*next() }
    }
    private static func clamp(_ x:Float,_ a:Float=0,_ b:Float=1)->Float {min(b,max(a,x))}
    private static func blur(_ x:[Float],_ w:Int,_ h:Int,_ sigma:Float)throws->[Float] {
        let radius=max(1,Int(ceil(sigma*4)))
        var weights=(-radius...radius).map { exp(-Float($0*$0)/(2*sigma*sigma)) }
        let total=weights.reduce(0,+);weights=weights.map{$0/total}
        func reflected(_ i:Int,_ n:Int)->Int {
            if n==1{return 0};let period=n*2
            let j=((i%period)+period)%period
            return j<n ? j:period-1-j
        }
        var tmp=[Float](repeating:0,count:x.count),out=tmp
        for y in 0..<h {
            try Task.checkCancellation()
            for i in 0..<w {
                var v:Float=0
                for k in -radius...radius {v += weights[k+radius]*x[y*w+reflected(i+k,w)]}
                tmp[y*w+i]=v
            }
        }
        for y in 0..<h {
            try Task.checkCancellation()
            for i in 0..<w {
                var v:Float=0
                for k in -radius...radius {v += weights[k+radius]*tmp[reflected(y+k,h)*w+i]}
                out[y*w+i]=v
            }
        }
        return out
    }
    private static func noise(_ n:Int,_ w:Int,_ h:Int,_ sigma:Float,_ random:inout Random)throws->[Float] {
        var source=[Float](repeating:0,count:n)
        for i in 0..<n {source[i]=random.normal()}
        let filtered=try blur(source,w,h,sigma)
        let m=filtered.reduce(0,+)/Float(n)
        let dev=max(0.00001,sqrt(filtered.reduce(0){$0+($1-m)*($1-m)}/Float(n)))
        return filtered.map{$0/dev}
    }
    private static func components(_ f:Fields)throws->[[Int]] {
        let w=f.width,h=f.height,n=w*h
        var visited=[Bool](repeating:false,count:n),regions=[[Int]]()
        for start in 0..<n where !visited[start] && f.alpha[start]>127 && f.labels[start]<14 {
            if start%1024==0 {try Task.checkCancellation()}
            let label=f.labels[start];var points=[start];visited[start]=true;var cursor=0
            while cursor<points.count {
                let i=points[cursor],x=i%w,y=i/w;cursor+=1
                for yy in max(0,y-1)...min(h-1,y+1) {for xx in max(0,x-1)...min(w-1,x+1) {
                    let j=yy*w+xx
                    if !visited[j] && f.alpha[j]>127 && f.labels[j]==label {visited[j]=true;points.append(j)}
                }}
            }
            if points.count>=3 {regions.append(points.sorted())}
        }
        return regions.sorted {a,b in
            let la=f.labels[a[0]],lb=f.labels[b[0]]
            return la==lb ? a[0]<b[0]:la<lb
        }
    }
    private static func axis(_ ids:[Int],_ f:Fields)->Float {
        if ids.count<4{return -0.85}
        let n=Float(ids.count),w=f.width
        let mx=ids.reduce(Float(0)){$0+Float($1%w)}/n,my=ids.reduce(Float(0)){$0+Float($1/w)}/n
        var xx:Float=0,yy:Float=0,xy:Float=0,zx:Float=0,zy:Float=0,zweight:Float=0
        for i in ids {
            let x=Float(i%w)-mx,y=Float(i/w)-my
            xx+=x*x;yy+=y*y;xy+=x*y
            let weight=f.coherence[i]*f.coherence[i]
            zx+=weight*cos(2*f.angle[i]);zy+=weight*sin(2*f.angle[i]);zweight+=weight
        }
        xx/=max(1,n-1);yy/=max(1,n-1);xy/=max(1,n-1)
        let root=sqrt(max(0,(xx-yy)*(xx-yy)+4*xy*xy))
        let high=(xx+yy+root)*0.5,low=(xx+yy-root)*0.5
        var theta:Float = -0.85
        if high>2.8*max(low,1) {theta=0.5*atan2(2*xy,xx-yy)}
        else if sqrt(zx*zx+zy*zy)/max(0.000001,zweight)>0.45 {theta=0.5*atan2(zy,zx)}
        if ids.count>250 {
            let def:Float = -0.82,pi=Float.pi
            var delta=(theta-def+pi/2).truncatingRemainder(dividingBy:pi)
            if delta<0 {delta+=pi};delta-=pi/2
            theta=def+clamp(delta,-0.80,0.80)
        }
        return theta
    }
    /// Analytic antialiasing of a finite straight stroke with rounded ends.
    /// No curved streamlines and no post-hoc black edge overlay.
    private static func mark(_ coverage:inout [Float],_ region:[Int32],_ index:Int32,_ w:Int,_ h:Int,
                             _ x:Float,_ y:Float,_ angle:Float,_ length:Float,_ width:Float,_ opacity:Float) {
        let dx=cos(angle)*length*0.5,dy=sin(angle)*length*0.5
        let ax=x-dx,ay=y-dy,bx=x+dx,by=y+dy,r=width*0.5
        let sx=max(0,Int(floor(min(ax,bx)-r-1))),ex=min(w-1,Int(ceil(max(ax,bx)+r+1)))
        let sy=max(0,Int(floor(min(ay,by)-r-1))),ey=min(h-1,Int(ceil(max(ay,by)+r+1)))
        guard sx<=ex,sy<=ey else{return}
        let vx=bx-ax,vy=by-ay,den=max(0.0001,vx*vx+vy*vy)
        for iy in sy...ey {for ix in sx...ex {
            let i=iy*w+ix;guard region[i]==index else{continue}
            let px=Float(ix)-ax,py=Float(iy)-ay,t=clamp((px*vx+py*vy)/den)
            let qx=px-t*vx,qy=py-t*vy
            let a=clamp(r+0.5-sqrt(qx*qx+qy*qy))
            if a>0 {coverage[i]=coverage[i]*(1-a)+opacity*a}
        }}
    }
    static func render(_ f:Fields, target:ArtStudioOutputGrid?=nil)throws->[UInt8] {
        let w=f.width,h=f.height
        guard (1...448).contains(w),(1...448).contains(h) else{throw Failure.invalid}
        let n=w*h
        guard f.alpha.count==n,f.labels.count==n,f.pigment.count==n*3,f.detail.count==n*3,
              f.angle.count==n,f.coherence.count==n,f.distance.count==n,
              f.pigment.allSatisfy({$0.isFinite}),f.detail.allSatisfy({$0.isFinite}),
              f.angle.allSatisfy({$0.isFinite}),f.coherence.allSatisfy({$0.isFinite}),f.distance.allSatisfy({$0.isFinite}) else{throw Failure.invalid}
        try Task.checkCancellation()
        let grid=try target ?? ArtStudioOutputGrid(width:w,height:h,logicalWidth:w,logicalHeight:h,alpha:f.alpha)
        guard grid.logicalWidth==w,grid.logicalHeight==h else{throw Failure.invalid}
        let ow=grid.width,oh=grid.height,on=grid.count
        var random=Random()
        let grain=try noise(n,w,h,0.48,&random),paper:[Float]=[249,246,236]
        let tooth=grain.map{clamp(0.88+0.105*$0,0.52,1)}
        var canvas=[Float](repeating:0,count:on*3)
        for i in 0..<on {let q=grid.index(i);for c in 0..<3 {canvas[i*3+c]=paper[c]+grain[q]*1.05}}
        let regions=try components(f)
        var logicalRegion=[Int32](repeating:-1,count:n)
        for (j,ids) in regions.enumerated() {for i in ids {logicalRegion[i]=Int32(j)}}
        let region=(0..<on).map{logicalRegion[grid.index($0)]}
        var targetRegions=[[Int]](repeating:[],count:regions.count),coverage=[Float](repeating:0,count:on)
        for i in 0..<on where region[i]>=0 {targetRegions[Int(region[i])].append(i)}
        for (j,ids) in regions.enumerated() {
            try Task.checkCancellation()
            let theta=axis(ids,f),index=Int32(j)
            for i in targetRegions[j] {
                let a=clamp(0.38+0.04*grain[grid.index(i)],0.25,0.46)
                for c in 0..<3 {let k=i*3+c;canvas[k]=canvas[k]*(1-a)+grid.valueRGB(f.pigment,i,c)*a}
            }
            for pass in 0..<2 {
                let count=max(1,ids.count/(pass==0 ? 27:64))
                for i in targetRegions[j] {coverage[i]=0}
                for _ in 0..<count {
                    let i=ids[random.integer(ids.count)],x=Float(i%w),y=Float(i/w)
                    let angle=theta+random.normal()*(pass==0 ? 0.075:0.14)+(pass==0 ? 0:0.12)
                    let length=pass==0 ? random.between(15,45):random.between(10,32)
                    let width=Float(pass==0 ? 4+random.integer(3):3+random.integer(2))/3
                    let opacity=random.between(160,249)/255
                    let point=grid.point(SIMD2(x,y))
                    mark(&coverage,region,index,ow,oh,point.x,point.y,angle,length*grid.scale,width*grid.scale,opacity)
                }
                for i in targetRegions[j] {
                    let a=coverage[i]*tooth[grid.index(i)]*(pass==0 ? 0.97:0.85)
                    let pigment:Float=pass==0 ? 0.96:0.88
                    for c in 0..<3 {let k=i*3+c;canvas[k]=canvas[k]*(1-a)+grid.valueRGB(f.pigment,i,c)*pigment*a}
                }
            }
        }
        var gray=[Float](repeating:0,count:n)
        for i in 0..<n {let k=i*3;gray[i]=0.299*f.detail[k]+0.587*f.detail[k+1]+0.114*f.detail[k+2]}
        let fineGray=try blur(gray,w,h,1),local=try blur(fineGray,w,h,5)
        let edgeNoise=try noise(n,w,h,3,&random)
        var out=[UInt8](repeating:0,count:on*4)
        for y in 0..<oh {
            try Task.checkCancellation()
            for x in 0..<ow {
                let i=y*ow+x,j=grid.index(i)
                let accent=f.alpha[j]>127 ? clamp((local[j]-fineGray[j]-12)/65,0,0.45)*tooth[j]:0
                for c in 0..<3 {
                    let k=i*3+c,v=canvas[k]*(1-accent)+grid.valueRGB(f.detail,i,c)*0.9*accent
                    out[i*4+c]=UInt8(clamp(v,0,255))
                }
                let distance=grid.value(f.distance,i)
                let edge=distance>=5 ? 1:clamp((distance+0.75*grid.value(edgeNoise,i)+0.35)/2.2)
                out[i*4+3]=UInt8((Float(grid.alpha[i])*edge).rounded())
            }
        }
        return out
    }
}

/// Portable native analysis for the frozen 448px logical canvas.
/// Numerically distinct from OpenCV/NumPy; require visual comparison before shipping.
enum ArtStudioNativeAnalysis {
    typealias RGB = SIMD3<Float>
    struct Analysis {
        let width:Int,height:Int
        let alpha:[UInt8],labels:[UInt8],palette:[RGB],base:[RGB],smooth:[RGB],filled:[RGB]
        let angle:[Float],coherence:[Float],distance:[Float]
    }
    struct RNG {
        var state:UInt64=73
        mutating func next()->Float {state &+= 0x9e3779b97f4a7c15;var z=state;z=(z^(z>>30)) &* 0xbf58476d1ce4e5b9;z=(z^(z>>27)) &* 0x94d049bb133111eb;return Float((z^(z>>31))>>40)/16777216}
    }
    static func clamp(_ x:Float,_ a:Float=0,_ b:Float=255)->Float {min(b,max(a,x))}
    static func dot(_ x:RGB)->Float {(x*x).sum()}
    static func gray(_ c:RGB)->Float {0.299*c.x+0.587*c.y+0.114*c.z}
    static func gaussian(_ values:[Float],_ w:Int,_ h:Int,_ sigma:Float)throws->[Float] {
        let r=max(1,Int(ceil(4*sigma)));var weights=(-r...r).map{exp(-Float($0*$0)/(2*sigma*sigma))};let sum=weights.reduce(0,+);weights=weights.map{$0/sum}
        var tmp=[Float](repeating:0,count:w*h),out=tmp
        for y in 0..<h {try Task.checkCancellation();for x in 0..<w {var v:Float=0;for k in -r...r {v+=weights[k+r]*values[y*w+min(w-1,max(0,x+k))]};tmp[y*w+x]=v}}
        for y in 0..<h {try Task.checkCancellation();for x in 0..<w {var v:Float=0;for k in -r...r {v+=weights[k+r]*tmp[min(h-1,max(0,y+k))*w+x]};out[y*w+x]=v}}
        return out
    }
    static func gaussianRGB(_ values:[RGB],_ w:Int,_ h:Int,_ sigma:Float)throws->[RGB] {
        let x=try gaussian(values.map(\.x),w,h,sigma),y=try gaussian(values.map(\.y),w,h,sigma),z=try gaussian(values.map(\.z),w,h,sigma)
        return values.indices.map{RGB(x[$0],y[$0],z[$0])}
    }
    // Exact squared Euclidean nearest-seed transform; tie order is deterministic.
    static func nearest(_ seed:[Bool],_ w:Int,_ h:Int)throws->([Int],[Float]) {
        let n=w*h,inf:Float=1e12
        func transform(_ f:[Float])->([Float],[Int]) {
            let n=f.count;var v=[Int](repeating:0,count:n),z=[Float](repeating:0,count:n+1),k=0
            z[0] = -.infinity;z[1] = .infinity
            if n>1 {for q in 1..<n {
                func cross(_ p:Int)->Float {(f[q]+Float(q*q)-f[p]-Float(p*p))/Float(2*(q-p))}
                var s=cross(v[k]);while s<=z[k] && k>0 {k-=1;s=cross(v[k])}
                k+=1;v[k]=q;z[k]=s;z[k+1] = .infinity
            }}
            k=0;var d=[Float](repeating:0,count:n),idx=[Int](repeating:0,count:n)
            for q in 0..<n {while z[k+1]<Float(q){k+=1};let p=v[k];d[q]=Float((q-p)*(q-p))+f[p];idx[q]=p}
            return (d,idx)
        }
        var rowDist=[Float](repeating:inf,count:n),rowIdx=[Int](repeating:0,count:n)
        for y in 0..<h {try Task.checkCancellation();let (d,ids)=transform((0..<w).map{seed[y*w+$0] ? 0:inf});for x in 0..<w {rowDist[y*w+x]=d[x];rowIdx[y*w+x]=ids[x]}}
        var dist=rowDist,nearest=rowIdx
        for x in 0..<w {let (d,ys)=transform((0..<h).map{rowDist[$0*w+x]});for y in 0..<h {let i=y*w+x,yy=ys[y];dist[i]=sqrt(d[y]);nearest[i]=yy*w+rowIdx[yy*w+x]}}
        return (nearest,dist)
    }
    static func resize(_ image:[RGB],_ w:Int,_ h:Int,_ dw:Int,_ dh:Int)->[RGB] {
        var out=[RGB](repeating:.zero,count:dw*dh)
        for y in 0..<dh {let sy=max(0,min(Float(h-1),(Float(y)+0.5)*Float(h)/Float(dh)-0.5)),y0=Int(sy),y1=min(h-1,y0+1),fy=sy-Float(y0)
            for x in 0..<dw {let sx=max(0,min(Float(w-1),(Float(x)+0.5)*Float(w)/Float(dw)-0.5)),x0=Int(sx),x1=min(w-1,x0+1),fx=sx-Float(x0)
                let left:Float=1-fx, top:Float=1-fy
                let row0:RGB = image[y0*w+x0]*left + image[y0*w+x1]*fx
                let row1:RGB = image[y1*w+x0]*left + image[y1*w+x1]*fx
                out[y*dw+x]=row0*top + row1*fy
            }
        };return out
    }
    static func bilateral(_ image:[RGB],_ w:Int,_ h:Int,_ radius:Int,_ range:Float,_ spatial:Float)throws->[RGB] {
        let offsets=(-radius...radius).flatMap{dy in (-radius...radius).compactMap{dx -> (Int,Int,Float)? in let d=dx*dx+dy*dy;guard d<=radius*radius else{return nil};return (dx,dy,exp(-Float(d)/(2*spatial*spatial)))}}
        var out=image
        for y in 0..<h {try Task.checkCancellation();for x in 0..<w {let i=y*w+x,c=image[i];var sum=RGB.zero,total:Float=0
            for (dx,dy,weight) in offsets {let p=image[min(h-1,max(0,y+dy))*w+min(w-1,max(0,x+dx))],v=weight*exp(-dot(p-c)/(2*range*range));sum+=p*v;total+=v}
            if total>0 {out[i]=sum/total}
        }};return out
    }
    static func meanShift(_ image:[RGB],_ w:Int,_ h:Int,_ radius:Int,_ range:Float)throws->[RGB] {
        var out=image
        for y in 0..<h {try Task.checkCancellation();for x in 0..<w {var cx=x,cy=y,c=image[y*w+x]
            for _ in 0..<5 {var sx=0,sy=0,count=0,sum=RGB.zero
                for yy in max(0,cy-radius)...min(h-1,cy+radius){for xx in max(0,cx-radius)...min(w-1,cx+radius){let p=image[yy*w+xx];if dot(p-c)<=range*range {sum+=p;sx+=xx;sy+=yy;count+=1}}}
                if count==0{break};let nc=sum/Float(count),nx=sx/count,ny=sy/count,done=dot(nc-c)<1 && nx==cx && ny==cy;c=nc;cx=nx;cy=ny;if done{break}
            };out[y*w+x]=c
        }};return out
    }
    static func lab(_ c:RGB)->RGB {
        func linear(_ a:Float)->Float{let x=clamp(a)/255;return x<=0.04045 ? x/12.92:pow((x+0.055)/1.055,2.4)}
        func curve(_ x:Float)->Float{x>0.008856 ? pow(x,1/Float(3)):7.787*x+16/116}
        let r=linear(c.x),g=linear(c.y),b=linear(c.z)
        let x=curve((0.4124564*r+0.3575761*g+0.1804375*b)/0.95047),y=curve(0.2126729*r+0.7151522*g+0.072175*b),z=curve((0.0193339*r+0.119192*g+0.9503041*b)/1.08883)
        return RGB((116*y-16)*2.55*0.82,500*(x-y)+128,200*(y-z)+128)
    }
    static func closest(_ c:RGB,_ centers:[RGB])->(Int,Float) {var j=0,d=Float.greatestFiniteMagnitude;for i in centers.indices{let v=dot(c-centers[i]);if v<d{j=i;d=v}};return(j,d)}
    static func kmeans(_ pts:[RGB],_ k:Int)throws->[RGB] {
        var random=RNG(),best=[RGB](),bestError=Float.greatestFiniteMagnitude
        for _ in 0..<3 {
            var centers=[pts[min(pts.count-1,Int(random.next()*Float(pts.count)))]],distance=[Float](repeating:Float.greatestFiniteMagnitude,count:pts.count)
            while centers.count<k {let c=centers.last!;var total:Float=0;for i in pts.indices{distance[i]=min(distance[i],dot(pts[i]-c));total+=distance[i]};var target=total*random.next(),j=0;while j<pts.count-1 && target>distance[j]{target-=distance[j];j+=1};centers.append(pts[j])}
            var err:Float=0
            for _ in 0..<30 {try Task.checkCancellation();var sums=[RGB](repeating:.zero,count:k),counts=[Int](repeating:0,count:k);err=0
                for p in pts {let (j,d)=closest(p,centers);sums[j]+=p;counts[j]+=1;err+=d}
                var change:Float=0;for j in 0..<k where counts[j]>0{let c=sums[j]/Float(counts[j]);change=max(change,dot(c-centers[j]));centers[j]=c};if change<0.15*0.15{break}
            };if err<bestError{bestError=err;best=centers}
        };return best
    }
    static func components(_ labels:[UInt8],_ w:Int,_ h:Int,_ k:Int)throws->[[Int]] {
        var used=[Bool](repeating:false,count:w*h),out=[[Int]]()
        for i in labels.indices where !used[i] && Int(labels[i])<k {if i%1024==0{try Task.checkCancellation()};let l=labels[i];var q=[i],head=0;used[i]=true
            while head<q.count {let j=q[head],x=j%w,y=j/w;head+=1;for yy in max(0,y-1)...min(h-1,y+1){for xx in max(0,x-1)...min(w-1,x+1){let t=yy*w+xx;if !used[t] && labels[t]==l{used[t]=true;q.append(t)}}}}
            out.append(q)
        };return out
    }
    static func median(_ v:[UInt8],_ w:Int,_ h:Int,_ k:Int)throws->[UInt8] {
        var out=v
        for y in 0..<h {try Task.checkCancellation();var hist=[Int](repeating:0,count:k)
            for yy in -4...4 {for xx in -4...4{hist[Int(v[min(h-1,max(0,y+yy))*w+min(w-1,max(0,xx))])]+=1}}
            for x in 0..<w {var sum=0;for i in 0..<k {sum+=hist[i];if sum>=41{out[y*w+x]=UInt8(i);break}}
                if x<w-1{let l=max(0,x-4),r=min(w-1,x+5);for yy in -4...4{let t=min(h-1,max(0,y+yy))*w;hist[Int(v[t+l])]-=1;hist[Int(v[t+r])]+=1}}
            }
        };return out
    }
    static func gradient(_ a:[Float],_ w:Int,_ h:Int)->([Float],[Float]) {
        var gx=[Float](repeating:0,count:w*h),gy=gx
        func at(_ x:Int,_ y:Int)->Float{a[min(h-1,max(0,y))*w+min(w-1,max(0,x))]}
        for y in 0..<h{for x in 0..<w{let i=y*w+x;gx[i]=at(x+1,y-1)+2*at(x+1,y)+at(x+1,y+1)-at(x-1,y-1)-2*at(x-1,y)-at(x-1,y+1);gy[i]=at(x-1,y+1)+2*at(x,y+1)+at(x+1,y+1)-at(x-1,y-1)-2*at(x,y-1)-at(x+1,y-1)}};return(gx,gy)
    }
    static func analyze(_ rgba:[UInt8],width w:Int,height h:Int,k count:Int)throws->Analysis {
        guard (1...448).contains(w),(1...448).contains(h),rgba.count==w*h*4,(1...14).contains(count) else{throw ArtStudioPencilStage.Failure.invalid}
        let n=w*h,alpha=(0..<n).map{rgba[$0*4+3]},valid=alpha.map{$0>127}
        guard valid.contains(true) else{throw ArtStudioPencilStage.Failure.invalid}
        let (near,_)=try nearest(valid,w,h),(_,distance)=try nearest(valid.map{!$0},w,h)
        let input=(0..<n).map{let i=near[$0]*4;return RGB(Float(rgba[i]),Float(rgba[i+1]),Float(rgba[i+2]))}
        // The analysis canvas is 1/4 of logical resolution. Keep the mean-shift
        // radius in source-space equivalent (14px at 1/2 scale becomes 7px at
        // 1/4 scale). The old 224x224 × 29x29 × 5 scan made each V5/V6 preview
        // perform ~210M neighborhood visits, appearing as a permanent spinner.
        let sw=max(1,w/4),sh=max(1,h/4)
        let low=resize(input,w,h,sw,sh),shift=try meanShift(low,sw,sh,7,29),sm=try bilateral(shift,sw,sh,4,30,9),smooth=resize(sm,sw,sh,w,h)
        let features=smooth.map(lab)
        // Deterministic palette fitting needs broad coverage, not every third
        // full-resolution pixel. Reduce k-means input while retaining all
        // full-resolution labels and output detail.
        let samples=features.indices.filter{valid[$0]}.enumerated().compactMap{$0.offset%8==0 ? features[$0.element]:nil},k=min(count,samples.count)
        let centers=try kmeans(samples,k)
        var labels=try median(features.map{UInt8(closest($0,centers).0)},w,h,k)
        for i in labels.indices where !valid[i]{labels[i]=255}
        let regions=try components(labels,w,h,k)
        for ids in regions where ids.count<180 {let original=labels[ids[0]];var hist=[Int](repeating:0,count:k);for i in ids {let x=i%w,y=i/w;for yy in max(0,y-3)...min(h-1,y+3){for xx in max(0,x-3)...min(w-1,x+3){let l=labels[yy*w+xx];if Int(l)<k && l != original{hist[Int(l)]+=1}}}};if let j=hist.indices.max(by:{hist[$0]<hist[$1]}),hist[j]>0{for i in ids{labels[i]=UInt8(j)}}}
        var palette=[RGB](repeating:.zero,count:k)
        for j in 0..<k{let ids=labels.indices.filter{labels[$0]==UInt8(j)};if ids.isEmpty{palette[j]=input[valid.firstIndex(of:true)!];continue};var hist=[[Int]](repeating:[Int](repeating:0,count:256),count:3)
            for i in ids{for c in 0..<3{hist[c][Int(clamp(input[i][c]).rounded())]+=1}}
            for c in 0..<3{var sum=0;for v in 0..<256{sum+=hist[c][v];if sum>ids.count/2{palette[j][c]=Float(v);break}}}
        }
        let base=labels.map{palette[min(k-1,Int($0))]},gray=try gaussian(bilateral(input,w,h,5,36,9).map{Self.gray($0)/255},w,h,2)
        let (gx,gy)=gradient(gray,w,h),xx=try gaussian(gx.map{$0*$0},w,h,5),yy=try gaussian(gy.map{$0*$0},w,h,5),xy=try gaussian(zip(gx,gy).map(*),w,h,5)
        var angle=[Float](repeating:0,count:n),coherence=angle
        for i in 0..<n{let d=xx[i]-yy[i],cross=2*xy[i];angle[i]=0.5*atan2(cross,d)+Float.pi/2;coherence[i]=sqrt(d*d+cross*cross)/(xx[i]+yy[i]+0.00001)}
        return Analysis(width:w,height:h,alpha:alpha,labels:labels,palette:palette,base:base,smooth:smooth,filled:input,angle:angle,coherence:coherence,distance:distance)
    }
    static func stylize(_ c:RGB,_ mode:String)->RGB {
        let hi=max(c.x,c.y,c.z),lo=min(c.x,c.y,c.z),delta=hi-lo
        let s:Float=hi>0 ? delta/hi:0
        var v=hi,sat=s
        switch mode {case "ink":v=43+hi*0.78+max(0,110-hi)*0.36;sat*=0.98
        case "water":v=hi*0.94+10;sat*=1.05
        case "pencil":v=hi*0.92+5;sat*=1.10
        default:v=hi*0.96+3;sat*=1.08}
        v=clamp(v);sat=clamp(sat,0,1)
        if delta<0.0001{return RGB(repeating:v)}
        let relative=(c-RGB(repeating:lo))/delta
        return relative*(v*sat)+RGB(repeating:v*(1-sat))
    }
    static func pencilFields(_ a:Analysis)throws->ArtStudioPencilStage.Fields {
        let w=a.width,h=a.height,detail=try gaussianRGB(bilateral(a.filled,w,h,4,25,6),w,h,1)
        let pigment=zip(a.base,detail).map{stylize($0*0.62+$1*0.38,"pencil")}
        func flatten(_ arr:[RGB])->[Float] {arr.flatMap{[$0.x,$0.y,$0.z]}}
        return .init(width:w,height:h,alpha:a.alpha,labels:a.labels,pigment:flatten(pigment),detail:flatten(detail),angle:a.angle,coherence:a.coherence,distance:a.distance)
    }
}

/// Portable V5 redraw implementation. The input analysis is native Swift.
/// Coordinates and widths are measured in the approved 448px logical canvas.
enum ArtStudioV5Stage {
    typealias RGB=ArtStudioNativeAnalysis.RGB
    typealias Analysis=ArtStudioNativeAnalysis.Analysis
    typealias Point=SIMD2<Float>
    enum Style: String, CaseIterable {case simple,ink,water,crayon}
    private struct Path {var points:[Point];var outer:Bool=false;var closed:Bool=false}
    private struct RNG {
        var state:UInt64
        mutating func next()->Float{state &+= 0x9e3779b97f4a7c15;var z=state;z=(z^(z>>30)) &* 0xbf58476d1ce4e5b9;z=(z^(z>>27)) &* 0x94d049bb133111eb;return Float((z^(z>>31))>>40)/16777216}
        mutating func normal()->Float{sqrt(-2*log(max(0.0000001,next())))*cos(2*Float.pi*next())}
        mutating func between(_ a:Float,_ b:Float)->Float{a+(b-a)*next()}
        mutating func integer(_ n:Int)->Int{min(n-1,Int(next()*Float(n)))}
    }
    private static let paper=RGB(249,246,236),ink=RGB(42,29,24)
    private static func clamp(_ x:Float,_ a:Float=0,_ b:Float=1)->Float{min(b,max(a,x))}
    private static func length(_ x:Point)->Float{sqrt((x*x).sum())}
    private static func field(_ x:[Float],_ w:Int,_ h:Int,_ s:Float)throws->[Float]{let b=try ArtStudioNativeAnalysis.gaussian(x,w,h,s),m=b.reduce(0,+)/Float(b.count),d=max(0.00001,sqrt(b.reduce(0){$0+($1-m)*($1-m)}/Float(b.count)));return b.map{$0/d}}
    private static func morph(_ m:[Bool],_ w:Int,_ h:Int,_ r:Int,_ dilate:Bool)throws->[Bool]{
        var out=[Bool](repeating:false,count:m.count)
        for y in 0..<h{try Task.checkCancellation();for x in 0..<w{var found=false
            outer: for yy in max(0,y-r)...min(h-1,y+r){for xx in max(0,x-r)...min(w-1,x+r){if m[yy*w+xx]==dilate{found=true;break outer}}}
            out[y*w+x]=dilate ? found:!found
        }};return out
    }
    private static func canny(_ gray:[Float],_ w:Int,_ h:Int,_ low:Float,_ high:Float)throws->[Bool]{
        let (gx,gy)=ArtStudioNativeAnalysis.gradient(gray,w,h),n=w*h
        let mag=zip(gx,gy).map{sqrt($0*$0+$1*$1)}
        var weak=[Bool](repeating:false,count:n),strong=weak,q=[Int]()
        if w<3 || h<3{return strong}
        for y in 1..<(h-1){try Task.checkCancellation();for x in 1..<(w-1){let i=y*w+x,m=mag[i];if m<low{continue}
            var deg=atan2(gy[i],gx[i])*180/Float.pi;if deg<0{deg+=180};let step:Int
            if deg<22.5 || deg>=157.5{step=1}else if deg<67.5{step=w+1}else if deg<112.5{step=w}else{step=w-1}
            if m>=mag[i-step] && m>=mag[i+step]{weak[i]=true;if m>=high{strong[i]=true;q.append(i)}}
        }}
        var head=0;while head<q.count{let i=q[head],x=i%w,y=i/w;head+=1;for yy in max(0,y-1)...min(h-1,y+1){for xx in max(0,x-1)...min(w-1,x+1){let j=yy*w+xx;if weak[j] && !strong[j]{strong[j]=true;q.append(j)}}}}
        return strong
    }
    private static func skeleton(_ mask:[Bool],_ w:Int,_ h:Int)throws->[Bool]{
        if w<3 || h<3{return mask};var out=mask
        for _ in 0..<64 {try Task.checkCancellation();var change=false
            for pass in 0..<2 {var remove=[Int]()
                for y in 1..<(h-1){for x in 1..<(w-1){let i=y*w+x;guard out[i] else{continue}
                    let p=[out[i-w],out[i-w+1],out[i+1],out[i+w+1],out[i+w],out[i+w-1],out[i-1],out[i-w-1]]
                    let count=p.filter{$0}.count;guard (2...6).contains(count) else{continue}
                    var transitions=0;for k in 0..<8 where !p[k] && p[(k+1)%8]{transitions+=1};guard transitions==1 else{continue}
                    if pass==0{if p[0] && p[2] && p[4] || p[2] && p[4] && p[6]{continue}}
                    else{if p[0] && p[2] && p[6] || p[0] && p[4] && p[6]{continue}}
                    remove.append(i)
                }};if !remove.isEmpty{change=true;for i in remove{out[i]=false}}
            };if !change{break}
        };return out
    }
    private static func trace(_ mask:[Bool],_ w:Int,_ h:Int)throws->[[Point]]{
        let ids=mask.indices.filter{mask[$0]};var graph=[Int:[Int]]();graph.reserveCapacity(ids.count)
        for i in ids{let x=i%w,y=i/w;var a=[Int]();for dy in -1...1{for dx in -1...1 where dx != 0 || dy != 0{let xx=x+dx,yy=y+dy;guard xx>=0,xx<w,yy>=0,yy<h,mask[yy*w+xx]else{continue};if dx != 0 && dy != 0 && (mask[y*w+xx] || mask[yy*w+x]){continue};a.append(yy*w+xx)}};graph[i]=a.sorted()}
        var used=Set<UInt64>(),paths=[[Point]]()
        func key(_ a:Int,_ b:Int)->UInt64{(UInt64(min(a,b))<<32)|UInt64(max(a,b))}
        func walk(_ a:Int,_ b:Int)->[Point]{var seq=[a,b],prev=a,end=b;used.insert(key(a,b));while let ns=graph[end],ns.count==2{let next=ns[0]==prev ? ns[1]:ns[0];if used.contains(key(end,next)){break};used.insert(key(end,next));seq.append(next);prev=end;end=next;if end==a{break}};return seq.map{Point(Float($0%w),Float($0/w))}}
        for i in ids where graph[i]?.count != 2{try Task.checkCancellation();for j in graph[i] ?? [] where !used.contains(key(i,j)){paths.append(walk(i,j))}}
        for i in ids{for j in graph[i] ?? [] where !used.contains(key(i,j)){paths.append(walk(i,j))}}
        return paths
    }
    private static func pathLength(_ p:[Point])->Float{guard p.count>1 else{return 0};return zip(p.dropFirst(),p).reduce(Float(0)){$0+length($1.0-$1.1)}}
    private static func simplify(_ p:[Point],_ epsilon:Float)->[Point]{
        guard p.count>2 else{return p};var keep=[Bool](repeating:false,count:p.count);keep[0]=true;keep[p.count-1]=true;var stack=[(0,p.count-1)]
        while let (a,b)=stack.popLast(){guard b>a+1 else{continue};let start=p[a],v=p[b]-start,d=max(0.00001,(v*v).sum());var best:Float=0,idx=a
            for i in (a+1)..<b{let q=p[i]-start,t=clamp((q*v).sum()/d),e=length(q-t*v);if e>best{best=e;idx=i}}
            if best>epsilon{keep[idx]=true;stack.append((a,idx));stack.append((idx,b))}
        };return p.indices.filter{keep[$0]}.map{p[$0]}
    }
    private static func resample(_ p:[Point],_ closed:Bool)->[Point]{
        guard p.count>1 else{return p};var points=p;if closed && points.last != points.first{points.append(points[0])}
        var d=[Float](repeating:0,count:points.count);for i in 1..<points.count{d[i]=d[i-1]+length(points[i]-points[i-1])};let total=d.last!;guard total>=2 else{return p}
        let count=max(3,Int(total/1.5)+1);var q=[Point](),j=0
        for i in 0..<count{let t=total*Float(i)/Float(count-1);while j<d.count-2 && d[j+1]<t{j+=1};let u=clamp((t-d[j])/max(0.00001,d[j+1]-d[j]));q.append(points[j]+u*(points[j+1]-points[j]))}
        let weights=(-5...5).map{exp(-Float($0*$0)/(2*1.25*1.25))},sum=weights.reduce(0,+);var out=q
        for i in q.indices{var v=Point.zero;for k in -5...5{v+=q[min(q.count-1,max(0,i+k))]*weights[k+5]};out[i]=v/sum};if closed{out[out.count-1]=out[0]};return out
    }
    private static func outline(_ mask:[Bool],_ w:Int,_ h:Int)throws->[[Point]]{
        let stride=w+1;var edges=[Int:[Int]]()
        func add(_ a:Int,_ b:Int){edges[a,default:[]].append(b)}
        for y in 0..<h{try Task.checkCancellation();for x in 0..<w where mask[y*w+x]{let tl=y*stride+x,tr=tl+1,bl=tl+stride,br=bl+1
            if y==0 || !mask[(y-1)*w+x]{add(tl,tr)};if x==w-1 || !mask[y*w+x+1]{add(tr,br)};if y==h-1 || !mask[(y+1)*w+x]{add(br,bl)};if x==0 || !mask[y*w+x-1]{add(bl,tl)}
        }}
        var paths=[[Point]]()
        for start in edges.keys.sorted(){while !(edges[start] ?? []).isEmpty{var q=[start],v=start
            while let next=edges[v]?.popLast(){q.append(next);v=next;if v==start{break}}
            if q.count>12 && q.first==q.last {let p=q.map{Point(Float($0%stride)-0.5,Float($0/stride)-0.5)};var area:Float=0;for i in 1..<p.count{area+=p[i-1].x*p[i].y-p[i].x*p[i-1].y};if area>40{paths.append(p)}}
        }};return paths
    }
    private static func mark(_ mask:inout [Float],_ w:Int,_ h:Int,_ a:Point,_ b:Point,_ width:Float,_ opacity:Float,_ labels:[UInt8]?=nil,_ label:UInt8=255){
        let r=width*0.5,loX=max(0,Int(floor(min(a.x,b.x)-r-1))),hiX=min(w-1,Int(ceil(max(a.x,b.x)+r+1))),loY=max(0,Int(floor(min(a.y,b.y)-r-1))),hiY=min(h-1,Int(ceil(max(a.y,b.y)+r+1)))
        guard loX<=hiX,loY<=hiY else{return};let v=b-a,den=max(0.00001,(v*v).sum())
        for y in loY...hiY{for x in loX...hiX{let i=y*w+x;if let labels,labels[i] != label{continue};let p=Point(Float(x),Float(y))-a,t=clamp((p*v).sum()/den),alpha=clamp(r+0.5-length(p-t*v));if alpha>0{mask[i]=mask[i]*(1-alpha)+opacity*alpha}}}
    }
    private static func linework(_ a:Analysis,_ grid:ArtStudioOutputGrid)throws->[Float]{
        let w=a.width,h=a.height,n=w*h,valid=a.alpha.map{$0>127},inside=a.distance.map{$0>6}
        let gray=try ArtStudioNativeAnalysis.bilateral(a.filled,w,h,4,32,7).map(ArtStudioNativeAnalysis.gray)
        let fine=try ArtStudioNativeAnalysis.gaussian(gray,w,h,1.7),broad=try ArtStudioNativeAnalysis.gaussian(fine,w,h,3)
        let e1=try canny(fine,w,h,35,82),e2=try canny(broad,w,h,24,56),broadDilated=try morph(e2,w,h,4,true)
        let chroma=try ArtStudioNativeAnalysis.gaussianRGB(a.filled,w,h,2).map(ArtStudioNativeAnalysis.lab)
        let ea=try canny(chroma.map(\.y),w,h,24,56),eb=try canny(chroma.map(\.z),w,h,24,56),fineDilated=try morph(e1,w,h,6,true)
        let merged=(0..<n).map{inside[$0] && ((e1[$0] && broadDilated[$0]) || e2[$0] || ((ea[$0] || eb[$0]) && fineDilated[$0]))}
        let closed=try morph(morph(merged,w,h,1,true),w,h,1,false),paths=try trace(skeleton(closed,w,h),w,h)
        let (gx,gy)=ArtStudioNativeAnalysis.gradient(fine,w,h),gradient=zip(gx,gy).map{sqrt($0*$0+$1*$1)}
        var candidates=[(Float,Float,[Point])]();for p in paths{let l=pathLength(p);if l<19{continue};let values=p.map{gradient[min(h-1,max(0,Int($0.y)))*w+min(w-1,max(0,Int($0.x)))]}.sorted(),strength=values[min(values.count-1,Int(Float(values.count)*0.65))];let q=simplify(p,2.1);if q.count>1{candidates.append((pow(min(l,180),0.60)*pow(strength+8,0.90),l,resample(q,false)))}}
        candidates.sort{$0.0>$1.0};let budget:Float=1.65*sqrt(Float(valid.filter{$0}.count))*2.8;var used:Float=0,selected=[Path]()
        for c in candidates{if used>budget || selected.count>=19{break};selected.append(Path(points:c.2));used+=c.1}
        let flat=try ArtStudioNativeAnalysis.gaussian(a.smooth.map(ArtStudioNativeAnalysis.gray),w,h,0.8),second=try canny(flat,w,h,29,70)
        let secondary=zip(second,inside).map{$0 && $1},secondaryPaths=try trace(skeleton(secondary,w,h),w,h)
        var occupied=[Float](repeating:0,count:n);for path in selected{for (p,q) in zip(path.points,path.points.dropFirst()){mark(&occupied,w,h,p,q,12,1)}}
        var extras=[(Float,[Point])]();for p in secondaryPaths{let l=pathLength(p);if l<27{continue};let novelty=Float(p.filter{occupied[min(h-1,max(0,Int($0.y)))*w+min(w-1,max(0,Int($0.x)))]<0.01}.count)/Float(p.count);if novelty<0.78{continue};let q=simplify(p,2.4);if q.count>1{extras.append((l*novelty,resample(q,false)))}}
        extras.sort{$0.0>$1.0};selected+=extras.prefix(3).map{Path(points:$0.1)}
        for p in try outline(valid,w,h){let q=simplify(p,2.6);if q.count>2{selected.append(Path(points:resample(q,true),outer:true,closed:true))}}
        var random=RNG(state:711),out=[Float](repeating:0,count:grid.count)
        for path in selected{try Task.checkCancellation();var p=path.points;guard p.count>=3 else{continue};let center=p.reduce(Point.zero,+)/Float(p.count);let source=p
            let noise=p.map{_ in random.normal()},weights=(-12...12).map{exp(-Float($0*$0)/18)},sum=weights.reduce(0,+)
            for i in p.indices{let tangent=source[min(p.count-1,i+1)]-source[max(0,i-1)],normal=Point(-tangent.y,tangent.x)/max(0.0001,length(tangent));var v:Float=0;for k in -12...12{v+=weights[k+12]*noise[min(noise.count-1,max(0,i+k))]};if path.outer{let inward=center-source[i];p[i]+=inward/max(0.0001,length(inward))*1.65};p[i]+=normal*v/sum*0.70}
            var breaks=Set<Int>();if p.count>45{for i in stride(from:20,to:p.count-20,by:45) where random.next()<0.20{breaks.insert(i);breaks.insert(i+1)}}
            for i in 1..<p.count where !breaks.contains(i) && !breaks.contains(i-1){mark(&out,grid.width,grid.height,grid.point(p[i-1]),grid.point(p[i]),2.65*grid.scale,250/255)}
        }
        let local=try ArtStudioNativeAnalysis.gaussian(fine,w,h,11),dark=(0..<n).map{inside[$0] && fine[$0]<local[$0]-24 && fine[$0]<92},opened=try morph(morph(dark,w,h,1,false),w,h,1,true)
        let regions=try ArtStudioNativeAnalysis.components(opened.map{$0 ? 0:255},w,h,1)
        var marks=[Bool](repeating:false,count:n)
        for ids in regions where ids.count>34 && ids.count<750{var perimeter=0;for i in ids{let x=i%w,y=i/w;for (dx,dy) in [(-1,0),(1,0),(0,-1),(0,1)]{let xx=x+dx,yy=y+dy;if xx<0 || xx>=w || yy<0 || yy>=h || !opened[yy*w+xx]{perimeter+=1}}};if perimeter>0 && 4*Float.pi*Float(ids.count)/pow(Float(perimeter)*0.82,2)>0.40{for i in ids{marks[i]=true}}}
        for i in 0..<grid.count where marks[grid.index(i)] {out[i]=235/255}
        return out
    }
    private static func soft(_ a:Analysis,_ mode:String,_ sigma:Float)throws->[RGB]{
        let w=a.width,h=a.height,colors=a.palette.map{ArtStudioNativeAnalysis.stylize($0,mode)},valid=a.alpha.map{$0>127}
        let source=a.labels.indices.map{valid[$0] ? colors[min(colors.count-1,Int(a.labels[$0]))]:RGB.zero}
        let weighted=try ArtStudioNativeAnalysis.gaussianRGB(source,w,h,sigma),weight=try ArtStudioNativeAnalysis.gaussian(valid.map{$0 ? 1:0},w,h,sigma)
        return weighted.indices.map{weight[$0]>0.00001 ? weighted[$0]/weight[$0]:paper}
    }
    private static func wax(_ a:Analysis,_ fine:[Float],_ coarse:[Float],_ grid:ArtStudioOutputGrid)throws->[RGB]{
        let w=a.width,h=a.height,colors=a.palette.map{ArtStudioNativeAnalysis.stylize($0,"crayon")}
        let ow=grid.width,oh=grid.height,n=grid.count,targetLabels=(0..<n).map{a.labels[grid.index($0)]}
        var canvas=[RGB](repeating:paper,count:n),random=RNG(state:93),stroke=[Float](repeating:0,count:n),targetRegions=[[Int]](repeating:[],count:colors.count)
        for i in 0..<n where Int(targetLabels[i])<colors.count {targetRegions[Int(targetLabels[i])].append(i)}
        for (i,col) in colors.enumerated(){try Task.checkCancellation();let label=UInt8(i),ids=a.labels.indices.filter{a.labels[$0]==label && a.alpha[$0]>127};if ids.isEmpty{continue}
            for j in targetRegions[i]{let alpha=clamp(0.38+0.018*coarse[grid.index(j)]);canvas[j]=canvas[j]*(1-alpha)+col*alpha}
            for pass in 0..<2 {for j in targetRegions[i]{stroke[j]=0};let count=max(1,Int(Float(ids.count)/48*(pass==0 ? 1:0.54)))
                for _ in 0..<count{let j=ids[random.integer(ids.count)],start=Point(Float(j%w),Float(j/w)),length=random.between(19,44),defaultAngle = -0.75+Float(i%3)*0.20+Float(pass)*0.43,initial=a.coherence[j]>0.3 ? a.angle[j]:defaultAngle;let axis=Point(cos(initial),sin(initial));var path=[start]
                    for sign:Float in [-1,1]{var q=start,prev=axis*sign,half=[Point]();for _ in 0..<max(2,Int(length/3.1/2)){let xi=min(w-1,max(0,Int(q.x))),yi=min(h-1,max(0,Int(q.y))),k=yi*w+xi,angle=a.coherence[k]>0.32 ? a.angle[k]:defaultAngle;var v=Point(cos(angle),sin(angle));if (v*prev).sum()<0{v = -v};v=prev*0.65+v*0.35;v/=max(0.00001,Self.length(v));q+=v*3.1;let xx=Int(q.x.rounded()),yy=Int(q.y.rounded());if xx<0 || xx>=w || yy<0 || yy>=h || a.labels[yy*w+xx] != label{break};half.append(q);prev=v};if sign<0{path=Array(half.reversed())+path}else{path+=half}}
                    let width=Float(3+random.integer(3)),opacity=random.between(150,250)/255;for (p,q) in zip(path,path.dropFirst()){mark(&stroke,ow,oh,grid.point(p),grid.point(q),width*grid.scale,opacity,targetLabels,label)}
                }
                for j in targetRegions[i]{let tooth=clamp(0.92+fine[grid.index(j)]*0.075,0.65,1),alpha=stroke[j]*tooth*0.98,pigment=col*(pass==0 ? 1:0.89);canvas[j]=canvas[j]*(1-alpha)+pigment*alpha}
            }
        };return canvas
    }
    static func render(_ a:Analysis,styles:Set<Style>,target:ArtStudioOutputGrid?=nil)throws->[Style:[UInt8]]{
        let w=a.width,h=a.height,n=w*h
        let grid=try target ?? ArtStudioOutputGrid(width:w,height:h,logicalWidth:w,logicalHeight:h,alpha:a.alpha)
        guard grid.logicalWidth==w,grid.logicalHeight==h else{throw ArtStudioPencilStage.Failure.invalid}
        var random=RNG(state:321),noise=[Float](repeating:0,count:n)
        for i in 0..<n{noise[i]=random.normal()};let fine=try field(noise,w,h,0.45),coarse=try field(noise,w,h,16)
        let pen=styles.contains(.simple) || styles.contains(.ink) ? try linework(a,grid):[]
        var edgeSource=[Float](repeating:0,count:n);for i in 0..<n{edgeSource[i]=random.normal()};let edgeNoise=try field(edgeSource,w,h,3)
        var output=[Style:[UInt8]]()
        for style in Style.allCases where styles.contains(style) {
            try Task.checkCancellation()
            var solid=[RGB](),wet=[RGB](),waxImage=[RGB](),deposit=[Float]()
            if style == .ink {solid=try soft(a,"ink",0.65)}
            if style == .water {
                let color=try soft(a,"water",0.7),detail=try ArtStudioNativeAnalysis.gaussianRGB(ArtStudioNativeAnalysis.bilateral(a.filled,w,h,5,28,7),w,h,0.75).map{ArtStudioNativeAnalysis.stylize($0,"water")}
                wet=zip(color,detail).map{$0*0.64+$1*0.36};deposit=[Float](repeating:0,count:n)
                for i in a.palette.indices{try Task.checkCancellation();let label=UInt8(i),(_,d)=try ArtStudioNativeAnalysis.nearest(a.labels.map{$0 != label},w,h);for j in a.labels.indices where a.labels[j]==label{deposit[j]=exp(-d[j]/3.8)*0.14}}
                deposit=try ArtStudioNativeAnalysis.gaussian(deposit,w,h,0.9)
            }
            if style == .crayon {waxImage=try wax(a,fine,coarse,grid)}
            var bytes=[UInt8](repeating:0,count:grid.count*4)
            for i in 0..<grid.count {
                if i%grid.width==0{try Task.checkCancellation()}
                let j=grid.index(i),basePaper=paper+RGB(repeating:fine[j]*1.2)
                let c:RGB
                switch style {
                case .simple:let alpha=pen[i]*clamp(0.99+fine[j]*0.012,0.94,1);c=basePaper*(1-alpha)+ink*alpha
                case .ink:let fill=clamp(0.99+coarse[j]*0.004+fine[j]*0.002),base=basePaper*(1-fill)+grid.value(solid,i)*fill,alpha=pen[i]*clamp(0.99+fine[j]*0.012,0.94,1);c=base*(1-alpha)+ink*alpha
                case .water:let alpha=clamp(0.86+0.036*coarse[j]+0.014*fine[j]+grid.value(deposit,i),0.72,1);c=basePaper*(1-alpha)+grid.value(wet,i)*alpha
                case .crayon:c=waxImage[i]
                }
                for k in 0..<3{bytes[i*4+k]=UInt8(clamp(c[k],0,255))}
                let line=style == .simple || style == .ink,distance=grid.value(a.distance,i),edge=distance>=5 ? 1:clamp((distance+(line ? 0.55:0.75)*grid.value(edgeNoise,i)+(line ? 0.45:0.35))/(line ? 1.6:style == .water ? 2.7:2.2))
                bytes[i*4+3]=UInt8((Float(grid.alpha[i])*edge).rounded())
            }
            output[style]=bytes
        }
        return output
    }
}

/// New styles are versioned separately from the original V2 paint recipes.
enum ArtStudioMedium: String, CaseIterable, Hashable, Codable, Sendable {
    case minimalLine, handDrawInk, coloredPencil, watercolor, waxCrayon
}

struct ArtStudioColorGrade: Codable, Hashable, Sendable {
    var brightness=0,contrast=0,saturation=0,temperature=0,tint=0,fade=0
    var isNeutral:Bool {self == .init()}
    var cacheKey:String {[brightness,contrast,saturation,temperature,tint,fade].map(String.init).joined(separator:",")}
    private func unit(_ value:Int)->Float {Float(min(100,max(-100,value)))/100}
    func apply(_ bytes:[UInt8],width w:Int,height h:Int)throws->[UInt8]{
        guard (1...1600).contains(w),(1...1600).contains(h),bytes.count==w*h*4 else{throw ArtStudioPencilStage.Failure.invalid}
        try Task.checkCancellation();if isNeutral{return bytes}
        let b=unit(brightness)*0.25,c=1+unit(contrast)*0.65,s=1+unit(saturation),t=unit(temperature)*0.16,m=unit(tint)*0.12,f=max(0,unit(fade))*0.32
        var output=bytes
        func channel(_ value:Float,_ shift:Float,_ gray:Float,_ alpha:Float)->UInt8{
            let chroma=gray+(value-gray)*s,v=((chroma-0.5)*c+0.5+b+shift)*(1-f)+f*0.5
            return UInt8((min(1,max(0,v))*alpha).rounded())
        }
        for y in 0..<h {try Task.checkCancellation();for x in 0..<w{
            let i=(y*w+x)*4,a=Float(bytes[i+3]);guard a>0 else{output[i]=0;output[i+1]=0;output[i+2]=0;continue}
            let r=Float(bytes[i])/a,g=Float(bytes[i+1])/a,blue=Float(bytes[i+2])/a,gray=r*0.2126+g*0.7152+blue*0.0722
            output[i]=channel(r,t+m*0.5,gray,a);output[i+1]=channel(g,-m,gray,a);output[i+2]=channel(blue,-t+m*0.5,gray,a)
        }};return output
    }
}

/// Complete native image-to-painting bridge. The original cutout is immutable;
/// only the derived raster has a stylized edge band. Logical paths are rasterized
/// at target resolution rather than scaling a low-resolution painted bitmap.
enum ArtStudioNativeRenderer {
    static let logicalEdge=448
    static func render(_ bytes:[UInt8],width w:Int,height h:Int,medium:ArtStudioMedium)throws->[UInt8]{
        guard (1...1600).contains(w),(1...1600).contains(h),bytes.count==w*h*4 else{throw ArtStudioPencilStage.Failure.invalid}
        let alpha=(0..<(w*h)).map{bytes[$0*4+3]};guard alpha.contains(where:{$0>0}) else{throw ArtStudioPencilStage.Failure.invalid}
        try Task.checkCancellation()
        let scale=Float(max(w,h)<16 ? max(w,h):logicalEdge)/Float(max(w,h)),lw=max(1,Int((Float(w)*scale).rounded())),lh=max(1,Int((Float(h)*scale).rounded()))
        // Resample premultiplied channels; divide by coverage only after resampling.
        // This prevents black fringes from fully transparent pixels.
        var logical=[UInt8](repeating:0,count:lw*lh*4)
        for y in 0..<lh {try Task.checkCancellation();let sy=min(Float(h-1),max(0,(Float(y)+0.5)*Float(h)/Float(lh)-0.5)),y0=Int(sy),y1=min(h-1,y0+1),fy=sy-Float(y0)
            for x in 0..<lw {let sx=min(Float(w-1),max(0,(Float(x)+0.5)*Float(w)/Float(lw)-0.5)),x0=Int(sx),x1=min(w-1,x0+1),fx=sx-Float(x0)
                func sample(_ c:Int)->Float{(Float(bytes[(y0*w+x0)*4+c])*(1-fx)+Float(bytes[(y0*w+x1)*4+c])*fx)*(1-fy)+(Float(bytes[(y1*w+x0)*4+c])*(1-fx)+Float(bytes[(y1*w+x1)*4+c])*fx)*fy}
                let i=(y*lw+x)*4,a=sample(3);logical[i+3]=UInt8(min(255,max(0,a)).rounded())
                if a>0{for c in 0..<3{logical[i+c]=UInt8(min(255,max(0,sample(c)*255/a)).rounded())}}
            }
        }
        // Very translucent objects are still valid. Use a binary analysis mask
        // only if the normal >127 mask is empty; actual output alpha is untouched.
        // Bilinear downsampling can miss a sparse opaque island altogether.
        // Seed analysis from the strongest real source pixel in that case only.
        let missedCoverage = !stride(from:3,to:logical.count,by:4).contains(where:{logical[$0]>0})
        if missedCoverage,let peak=alpha.indices.max(by:{alpha[$0]<alpha[$1]}) {
            let x=min(lw-1,(peak%w)*lw/w),y=min(lh-1,(peak/w)*lh/h)
            let target=(y*lw+x)*4,source=peak*4,a=Int(alpha[peak])
            for c in 0..<3 {logical[target+c]=UInt8(min(255,(Int(bytes[source+c])*255+a/2)/a))}
            logical[target+3]=255
        }
        if !stride(from:3,to:logical.count,by:4).contains(where:{logical[$0]>127}) {
            for i in stride(from:3,to:logical.count,by:4) where logical[i]>0{logical[i]=255}
        }
        let a=try ArtStudioNativeAnalysis.analyze(logical,width:lw,height:lh,k:medium == .coloredPencil ? 14:10)
        let target=try ArtStudioOutputGrid(width:w,height:h,logicalWidth:lw,logicalHeight:lh,alpha:alpha)
        var straight:[UInt8]
        switch medium {
        case .coloredPencil:straight=try ArtStudioPencilStage.render(ArtStudioNativeAnalysis.pencilFields(a),target:target)
        default:
            let style:ArtStudioV5Stage.Style
            switch medium{case .minimalLine:style = .simple;case .handDrawInk:style = .ink;case .watercolor:style = .water;case .waxCrayon:style = .crayon;case .coloredPencil:throw ArtStudioPencilStage.Failure.invalid}
            guard let result=try ArtStudioV5Stage.render(a,styles:[style],target:target)[style] else{throw ArtStudioPencilStage.Failure.invalid};straight=result
        }
        // Never let the stylized edge band erase an entire valid sticker.
        let preserveCoverage = missedCoverage || !stride(from:3,to:straight.count,by:4).contains(where:{straight[$0]>0})
        for i in stride(from:0,to:straight.count,by:4){
            if i%(w*4)==0{try Task.checkCancellation()}
            if preserveCoverage {straight[i+3]=alpha[i/4]}
            let a=Int(straight[i+3]);for c in 0..<3{straight[i+c]=UInt8((Int(straight[i+c])*a+127)/255)}
        }
        return straight
    }
}
