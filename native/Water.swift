import SwiftUI

// The mask, foreground raster, gravity and blade pivot share one coordinate system.
enum Pane {
    #if WEATHER
    static let height=116.0, corner=28.0
    static let pivots=[106.0,209.0]
    #else
    static let height=80.0, corner=34.0
    static let pivots=[99.0,201.0]
    #endif
}

// All lengths here are in player points. Each arm carries the water it
// actually encounters, binned by distance along its rubber edge.
struct Blade {
    var x: Double
    #if WEATHER
    static let y=108.0, inner=9.0, outer=99.0
    static let rest = -1.481, travel=2.49
    #else
    static let y = 75.5, inner = 8.0, outer = 72.0
    static let rest = -1.508, travel = 2.79
    #endif
    var load = Array(repeating:0.0,count:1+Int((Blade.outer-Blade.inner)/2))
    func point(_ d: Double, _ a: Double, _ side: Double) -> CGPoint {
        CGPoint(x:x + sin(a)*d + cos(a)*side, y:Self.y - cos(a)*d + sin(a)*side)
    }
    mutating func collect(_ d: Double, _ area: Double) {
        let i = min(load.count-1,max(0,Int((d-Self.inner)/2)))
        load[i] += area*0.55
        if i > 0 { load[i-1] += area*0.225 }
        if i+1 < load.count { load[i+1] += area*0.225 }
    }
}

// Both blades have the same angle. Cache the angular bin at each point
// for each pivot. The most recent contact wins where the two tracks overlap.
final class Sweep {
    private static let bins=384, width=592, height=Int(Pane.height*2)
    private struct Sample {
        let left:Int, right:Int, rim:Double
    }
    private var samples=[Sample]()
    private var touched=Array(repeating: -Double.infinity,count:bins+1)
    private var dry=Array(repeating:0.0,count:bins+1)
    private var active=false
    private static func bin(_ angle:Double) -> Int {
        min(bins,max(1,1+Int((angle-Blade.rest)*Double(bins)/Blade.travel)))
    }
    init(_ blades:[Blade]) {
        samples.reserveCapacity(Self.width*Self.height)
        for j in 0..<Self.height {
            let y=(Double(j)+0.5)/2, dy=Blade.y-y
            let rim=min(1,y/11,(Pane.height-y)/12)
            for i in 0..<Self.width {
                func index(_ blade:Blade) -> Int {
                    let dx=(Double(i)+0.5)/2-blade.x, d=hypot(dx,dy), a=atan2(dx,dy)
                    guard d>=Blade.inner,d<=Blade.outer,a>=Blade.rest,a<=Blade.rest+Blade.travel else {return 0}
                    return Self.bin(a)
                }
                samples.append(Sample(left:index(blades[0]),right:index(blades[1]),rim:rim))
            }
        }
    }
    func advance(_ t:Double,from:Double,to:Double) {
        if from != to {
            for i in Self.bin(min(from,to))...Self.bin(max(from,to)) { touched[i]=t }
        }
        active=false
        for i in 1...Self.bins {
            let f=min(1,max(0,(t-touched[i]-1.55)/2.8))
            dry[i]=1-f*f*(3-2*f)
            if dry[i]>0 { active=true }
        }
    }
    func dryness(_ x:Double,_ y:Double) -> Double {
        guard active,x>=0,x<296,y>=0,y<Pane.height else { return 0 }
        let sample=samples[Int(2*y)*Self.width+Int(2*x)]
        return max(dry[sample.left],dry[sample.right])
    }
    func mask() -> CGImage? {
        guard active else {return nil}
        let pixels=samples.map { sample -> UInt32 in
            let opacity=max(dry[sample.left],dry[sample.right])*sample.rim
            return UInt32(255*opacity)*0x01010101
        }
        return coverageMask(pixels,width:Self.width,height:Self.height)
    }
}

private func coverageMask(_ pixels:[UInt32],width:Int,height:Int) -> CGImage {
    let provider=CGDataProvider(data:pixels.withUnsafeBytes {Data($0)} as CFData)!
    return CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,
                   bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),
                   bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
                   provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
}

// A fingertip displaces water around the centre, leaving the rim untouched.
struct ButtonContact {
    var radius=0.0, strength=0.0
    mutating func update(_ elapsed:Double) {
        let u=min(1,elapsed/0.14)
        radius=23*u*(2-u)
        let v=min(1,max(0,(elapsed-1.35)/2.8))
        strength=1-v*v*(3-2*v)
    }
    func dryness(_ distance:Double) -> Double {
        strength*min(1,max(0,(radius-distance)/5))
    }
    private static let distances:[Double]=(0..<160*160).map { i in
        let x=Double(i%160)-79.5, y=Double(i/160)-79.5
        return hypot(x,y)*0.5
    }
    func mask() -> CGImage? {
        guard strength>0 else {return nil}
        let pixels=Self.distances.map { UInt32(255*dryness($0))*0x01010101 }
        return coverageMask(pixels,width:160,height:160)
    }
}

struct Bead {
    var x, y, r: Double
    var speed = 0.0, phase = 0.0, age = 0.0, trail = 0.0
    var radius: Double {
        if age >= 0.16 { return r }
        let u = min(1,age/0.16)
        let spread=min(1,age/0.055)
        return r * spread*(2-spread) * (0.58+0.42*u+0.25*sin(u*Double.pi))
    }
}

// Negative age is an approaching streak. Its head reaches the bead's
// coordinates at age zero, then the same bead enters the wiper simulation.
struct Impact {
    var bead:Bead
    var age = -0.23
    var speed:Double { 455 + bead.r * 29 }
    var slope:Double { 0.16+0.035*sin(bead.phase) }
}

final class Shower: ObservableObject {
    static let duration = 1.56
    let button:Bool
    var blades:[Blade]
    var angle = Blade.rest
    var direction = 0.0
    var runoff:Runoff
    var drops = [Bead]()
    var impacts = [Impact]()
    var stamp: Double?
    var deposit = 0.0
    let sweep:Sweep?
    var intensity=1.0
    var capacity:Int { Int((button ? 38 : 242*Pane.height/80)*intensity) }
    var contact=ButtonContact()
    func dry(_ x:Double,_ y:Double) -> Double {
        if button { return contact.dryness(hypot(x-40,y-40)) }
        return sweep?.dryness(x,y) ?? 0
    }
    private var seed: UInt64 = 17812
    private func rand() -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double(seed >> 32) / 4294967296
    }
    init(button:Bool=false) {
        self.button=button
        runoff=Runoff(button:button)
        blades=button ? [] : Pane.pivots.map { Blade(x:$0) }
        sweep=button ? nil : Sweep(blades)
        if button {
            seed=812
            for _ in 0..<34 { spawn(true) }
            return
        }
        // A few larger lenses land across strokes on the opening frame.
        for (x,y,r) in [(91.0,30.0,3.5),(132,34,2.9),(230,38,3.75),(257,44,2.8)] {
            drops.append(Bead(x:x,y:y,r:r,phase:rand()*20,age:1))
        }
        for _ in 0..<Int(223*Pane.height/80) { spawn(true) }
    }
    func spawn(_ initial: Bool) {
        let x:Double, y:Double, r:Double
        if button {
            let a=rand()*2*Double.pi
            let distance=36*sqrt(rand())
            x=40+distance*cos(a)
            y=40+distance*sin(a)
            r=0.54+(distance<19 ? 2.1:3.65)*pow(rand(),2.3)
        } else {
            x=296*rand()
            y=Pane.height*rand()
            r=0.42+3.38*pow(rand(),3.2)
        }
        if y>runoff.edge(x) || y<runoff.height-runoff.edge(x) {return}
        if !initial && rand() < dry(x,y) { return }
        let b=Bead(x:x,y:y,r:r,speed:r > (button ? 4.1:3.05) ? rand()*12:0,phase:rand()*20,age:initial ? 1:0)
        if !initial && r>2.05 && rand()<0.52 && x>6 && x<290 && y>4 && y<runoff.height-5 &&
            (button || x>27 && x<269 || y>23 && y<runoff.height-23) && impacts.count<(button ? 1:5) {
            impacts.append(Impact(bead:b))
        } else { drops.append(b) }
    }
    func advance(_ t: Double, _ elapsed: Double) {
        if stamp == t { return }
        let dt = min(0.055,max(0,t-(stamp ?? t)))
        stamp=t
        let phase=button ? 1:min(1,elapsed/Self.duration)
        let stroke=phase<0.46 ? phase/0.46 : (1-phase)/0.54
        let a=Blade.rest+Blade.travel*0.5*(1-cos(stroke*Double.pi))
        let sign = a == angle ? 0.0 : (a > angle ? 1.0 : -1.0)
        if sign != direction && direction != 0 {
            // When the rubber reverses it leaves a broken line of water at the limit.
            for i in blades.indices {
                for j in blades[i].load.indices {
                    let m = blades[i].load[j]
                    if m > 0.38 {
                        let d=Blade.inner+2*Double(j)
                        let pos=blades[i].point(d,angle,direction*(3+rand()*2))
                        drops.append(Bead(x:pos.x,y:pos.y,r:min(2.55,sqrt(m)*0.57),speed:rand()*9,phase:rand()*20,age:1))
                    }
                    blades[i].load[j]=0
                }
            }
        }
        direction=sign
        sweep?.advance(t,from:angle,to:a)
        if button { contact.update(elapsed) }
        for i in impacts.indices {
            let previous=impacts[i].age
            impacts[i].age += dt
            if previous<0 && impacts[i].age>=0 {
                let b=impacts[i].bead
                if dry(b.x,b.y)<1 { drops.append(b) }
            }
        }
        impacts.removeAll { $0.age > 0.145 }
        let lo=min(a,angle)-0.009,hi=max(a,angle)+0.009
        var trails = [Bead]()
        for i in drops.indices {
            var b = drops[i]
            b.age += dt
            // Surface tension pins small drops. Bigger ones creep, release and leave satellites.
            // Gravity grows with volume, pinning with contact width. A sliding
            // bead needs less force to keep moving than a pinned one to start.
            let threshold=(button ? 2.85:2.67)+0.29*sin(b.phase)-(b.speed>2 ? 0.45:0)
            let target=max(0,b.r*b.r-threshold*threshold)*(button ? 1.24:2.15)*(1+0.58*sin(t*3.9+b.phase))
            b.speed += (target-b.speed)*min(1,dt*5)
            if button {
                // Water is mobile on the convex face. A press dislodges a few larger beads.
                b.speed += dt*max(0,b.r-2.8)*11
                if elapsed<0.2 {
                    let d=hypot(b.x-40,b.y-40)
                    let push=max(0,contact.radius+b.r-1.8+1.3*sin(b.phase)-d)
                    if d>0 && push>0 {
                        b.x+=(b.x-40)*push/d
                        b.y+=(b.y-40)*push/d
                    }
                    if elapsed<0.13 && b.r>1.9 { b.speed += dt*205 }
                }
            }
            var travel=dt*b.speed
            if travel>0 && dry(b.x,b.y+travel)==1 && dry(b.x,b.y)<1 {
                travel=0
            }
            b.y += travel
            b.x += travel*(0.058+0.105*sin(b.y*0.42+b.phase))
            b.trail += travel
            if travel>0 && b.trail > 6.5+2*sin(b.phase+b.y) && b.speed>8 {
                b.trail=0
                trails.append(Bead(x:b.x+rand()-0.5,y:b.y-b.r*1.22,r:0.32+rand()*0.69,phase:b.phase,age:1))
            }
            if b.r<1.2 && b.age>2.4 { b.r -= dt*0.42 }
            if b.age>13 { b.r -= dt*1.3 }
            if sign != 0 {
                for k in blades.indices {
                    let dx=b.x-blades[k].x,dy=Blade.y-b.y
                    let d=hypot(dx,dy)
                    guard d >= Blade.inner && d <= Blade.outer else {continue}
                    let theta=atan2(dx,dy)
                    if theta >= lo && theta <= hi {
                        blades[k].collect(d,b.radius*b.radius)
                        b.r=0
                        break
                    }
                }
            }
            drops[i]=b
        }
        // A newly landed bead can release a stationary neighbour.
        for i in drops.indices where (drops[i].speed>3 && drops[i].r>2.5) || (drops[i].r>1.5 && drops[i].age<0.16) {
            var b=drops[i]
            for j in drops.indices where j != i {
                let other=drops[j], dx=b.x-other.x, dy=b.y-other.y
                // Use visible contact radii. Never shrink a mature drop back
                // to the newborn size when an impact joins it.
                let reach=b.radius+0.65*other.radius
                if other.r>0 && (other.r<=b.r || b.age<0.16) && dx*dx+dy*dy < reach*reach {
                    guard b.age>=0.055 && other.age>=0.055 else {continue}
                    let added=other.r*other.r*other.r
                    let volume=b.r*b.r*b.r+added
                    let portion=added/volume
                    b.x -= dx*portion
                    b.y -= dy*portion
                    b.speed+=(other.speed-b.speed)*portion
                    b.r=min(button ? 5.0:4.5,cbrt(volume))
                    drops[j].r=0
                }
            }
            drops[i]=b
        }
        for i in drops.indices where drops[i].r>0.21 {
            let b=drops[i]
            if b.age>=0.055 && b.y+b.radius>=runoff.edge(b.x) {
                runoff.receive(b.x,b.y,b.r)
                drops[i].r=0
            }
        }
        runoff.advance(dt)
        drops.removeAll { $0.r<0.21 }
        if capacity > drops.count {
            drops += trails.filter { dry($0.x,$0.y)<1 }.prefix(capacity-drops.count)
        }
        let deficit=Double(max(0,capacity-drops.count))
        deposit=min(12,deposit+dt*((button ? 6.5:45*Pane.height/80)*intensity+deficit*1.75))
        while deposit>=1 { if drops.count+impacts.count<capacity {spawn(false)};deposit-=1 }
        angle=a
    }
}

// A height field shared by drops and rubber-edge ridges. A central difference
// gives the surface normal, so touching beads form a single refracting lens.
final class WaterMap: ObservableObject {
    static let scale=3
    private let w:Int, h:Int
    private var height:[Float], radius:[Float], base:[UInt8]
    init(width:Int=296) {
        w=width*Self.scale
        h=(width==80 ? 80:Int(Pane.height))*Self.scale
        height=Array(repeating:0,count:w*h)
        radius=Array(repeating:0,count:w*h)
        base=Array(repeating:0,count:w*h*4)
    }
    private let rgb=CGColorSpace(name:CGColorSpace.sRGB)!
    private let alpha=CGImageAlphaInfo.premultipliedLast.rawValue
    private var key = -1
    private var clearFace:CGImage?
    @MainActor func update<Face:View>(_ state:Int, face:Face, wet:Face?=nil) {
        guard key != state else {return}
        func snapshot(_ content:Face) -> CGImage? {
            let renderer=ImageRenderer(content:content)
            renderer.scale=CGFloat(Self.scale)
            return renderer.cgImage
        }
        guard let image=snapshot(wet ?? face) else {return}
        clearFace=wet == nil ? nil : snapshot(face)
        base.withUnsafeMutableBytes { data in
            let ctx=CGContext(data:data.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:rgb,bitmapInfo:alpha)!
            ctx.setBlendMode(.copy)
            ctx.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
        }
        key=state
    }
    // Replace all four channels, including transparent gaps between strokes.
    // Source-over would leave a fuzzy halo behind each freshly cleared glyph.
    private func facePixels(_ track:CGImage?) -> [UInt8] {
        guard let track, let clearFace else {return base}
        var result=base
        result.withUnsafeMutableBytes { data in
            let ctx=CGContext(data:data.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:rgb,bitmapInfo:alpha)!
            let rect=CGRect(x:0,y:0,width:w,height:h)
            ctx.clip(to:rect,mask:track)
            ctx.setBlendMode(.copy)
            ctx.draw(clearFace,in:rect)
        }
        return result
    }
    private func bead(_ x:Double,_ y:Double,_ size:Double,_ stretch:Double,_ wobble:Double) {
        guard size>0.13 else{return}
        let scale=Double(Self.scale)
        let r=Float(size*scale),cx=Float(x*scale),cy=Float(y*scale)
        let ry=r*Float(stretch),twist=Float(wobble)
        let top=max(0,Int(cy-ry-1)),bottom=min(h,Int(cy+ry+2))
        let left=max(0,Int(cx-r*1.3-1)),right=min(w,Int(cx+r*1.3+2))
        guard top<bottom && left<right else{return}
        for j in top..<bottom {
            let v=(Float(j)-cy)/ry
            let width=1+v*0.12+twist*v*v
            for i in left..<right {
                let u=((Float(i)-cx)/r+twist*v)/width
                let m=1-u*u-v*v
                guard m>0 else{continue}
                let index=j*w+i
                let z=r*m*(0.94-0.24*m)
                let old=height[index]
                height[index]=max(z,old)+0.26*min(z,old)
                radius[index]=max(radius[index],r)
            }
        }
    }
    func render(_ rain:Shower,track:CGImage?=nil) -> CGImage {
        height.withUnsafeMutableBufferPointer { $0.update(repeating:0) }
        radius.withUnsafeMutableBufferPointer { $0.update(repeating:0) }
        for b in rain.drops {
            bead(b.x,b.y,b.radius,1.01+min(0.34,b.speed*0.012)+0.09*cos(b.phase),sin(b.phase+b.y*0.15)*0.12)
        }
        // As an arriving bead spreads it still refracts the inside of the rim.
        for flow in rain.runoff.incoming {
            let u=flow.progress, r=flow.r
            let y=flow.y+(rain.runoff.edge(flow.x)-flow.y)*u
            bead(flow.x,y,r*(1+0.25*u)*(1-u*u),1-0.6*u,0)
        }
        if rain.direction != 0 {
            for arm in rain.blades {
                for (i,m) in arm.load.enumerated() where m>0 {
                    let d=Double(i)*2+Blade.inner
                    let r=min(3.55,sqrt(m)*0.98)
                    let pos=arm.point(d,rain.angle,rain.direction*(1.22+0.64*r))
                    bead(pos.x,pos.y,r,1.04,0)
                    let rim=arm.point(d,rain.angle,rain.direction*1.9)
                    bead(rim.x,rim.y,min(r,1.22),1.02,0)
                }
            }
        }
        let source=facePixels(track)
        var pixels=source
        let stride=w*4
        for i in w+1..<(w*(h-1)-1) where height[i]>0 {
            guard i%w != 0 && i%w != w-1 else {continue}
            let gx=(height[i+1]-height[i-1])*0.5
            let gy=(height[i+w]-height[i-w])*0.5
            let q=gx*gx+gy*gy
            let nz=1/sqrt(1+q)
            // Snell's law, air -> water. Trace the ray back to the type and artwork.
            let eta:Float=1/1.333
            let bend=(sqrt(1-eta*eta*(1-nz*nz))-eta*nz)*nz
            let dist=(2.02*radius[i]+height[i])*bend/(eta+nz*bend)
            let x=min(Float(w-2),max(0,Float(i%w)+dist*gx))
            let y=min(Float(h-2),max(0,Float(i/w)+dist*gy))
            let start=(Int(y)*w+Int(x))*4
            let fx=x-Float(Int(x)),fy=y-Float(Int(y))
            let nx = -gx*nz, ny = -gy*nz
            let sky=max(0,ny-0.30)*0.86
            let glint=max(0,1-12*((nx+0.32)*(nx+0.32)+(ny+0.49)*(ny+0.49)))
            let caustic=max(0,1-26*(ny-0.69)*(ny-0.69)-3.5*(nx-0.19)*(nx-0.19))
            let light=min(0.97,sky+glint*glint*0.83+caustic*0.46)
            let shadow=min(0.84,max(0,0.82-nz)*1.75+max(0,-ny)*0.42)
            let transmit=(1-shadow)*(1-light)
            // Approximate pixel coverage at the contact line. Apply it to
            // all premultiplied channels so the text also transitions smoothly.
            let coverage=min(1,height[i]/1.35)*min(1,radius[i]/3.1)
            for k in 0..<4 {
                let o=start+k
                let above=Float(source[o])*(1-fx)+Float(source[o+4])*fx
                let below=Float(source[o+stride])*(1-fx)+Float(source[o+stride+4])*fx
                let value=(above*(1-fy)+below*fy)*transmit
                let reflection=light*(k==0 ? 228 : (k==1 ? 245:255))
                let wet=value+reflection+(k==3 ? shadow*(1-light)*255:0)
                let dry=Float(source[i*4+k])
                pixels[i*4+k]=UInt8(clamping:Int((dry+coverage*(wet-dry)).rounded()))
            }
        }
        let provider=CGDataProvider(data:Data(pixels) as CFData)!
        return CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:stride,space:rgb,bitmapInfo:CGBitmapInfo(rawValue:alpha),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
    }
}
