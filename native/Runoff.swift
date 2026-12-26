import SwiftUI

// Volumes are in equivalent radius cubed. The rim receives a fraction of
// surface runoff; the rest wets the underside out of view.
struct Runoff {
    struct Flow {
        var x,y,r:Double
        var progress=0.0
    }
    var incoming=[Flow]()
    mutating func receive(_ x:Double,_ y:Double,_ r:Double) {
        guard x>0,x<width,r>0.5 else { return }
        incoming.append(Flow(x:x,y:min(y,edge(x)),r:r))
    }
    struct Pool {
        var x, volume:Double
        var visible=0.0, neck=0.0
        var limit:Double { 43+10*sin(x*0.51)+6*cos(x*0.89) }
        var radius:Double { cbrt(visible) }
        var fullness:Double { min(1,visible/limit) }
        var extensionY:Double { radius*(0.03+0.81*fullness+1.28*neck*neck) }
    }
    struct Free {
        var x,y,r,vx:Double
        var age=0.0
        var height:Double { y+age*(52+1050*age) }
        var velocity:Double { 52+2100*age }
        // Short exposure at release. Blend into a full frame of travel
        // once the drop is moving faster than its diameter per frame.
        func exposure(fps:Double) -> Double {
            let travel=velocity/fps
            return min(velocity*age,travel*(0.55+0.45*min(1,travel/(2*r))))
        }
    }
    let width,corner,height:Double
    var pools=[Pool]()
    var falling=[Free]()
    init(button:Bool) {
        width=button ? 80:296
        corner=button ? 40:Pane.corner
        height=button ? 80:Pane.height
    }
    func offset(_ x:Double) -> Double {
        x-max(corner,min(width-corner,x))
    }
    func edge(_ x:Double) -> Double {
        let d=offset(x)
        return height-corner+sqrt(max(0,corner*corner-d*d))
    }
    mutating func collect(_ x:Double,_ volume:Double) {
        guard volume>0,x>0,x<width else {return}
        // A wet, broad contact line captures more runoff than a dry one.
        func distance(_ p:Pool) -> Double {
            abs(p.x-x)/(1.5+1.4*p.radius)
        }
        if let i=pools.indices.min(by:{distance(pools[$0])<distance(pools[$1])}), distance(pools[i])<1 {
            let weight=volume/(pools[i].volume+volume)
            if pools[i].neck==0 { pools[i].x+=(x-pools[i].x)*weight }
            pools[i].volume+=volume
        } else {
            pools.append(Pool(x:x,volume:volume))
        }
    }
    mutating func advance(_ dt:Double) {
        // Transfer the volume over the contact interval instead of deleting the
        // upper half of the bead on the frame that it reaches the silhouette.
        for i in incoming.indices {
            let f=incoming[i], u=min(1,f.progress+dt/0.18)
            let fraction=(u-f.progress)*(2-u-f.progress)
            collect(f.x,f.r*f.r*f.r*fraction*(corner==40 ? 0.39:0.33))
            incoming[i].progress=u
        }
        incoming.removeAll { $0.progress>=1 }
        for i in falling.indices {falling[i].age+=dt}
        falling.removeAll { $0.height>900 }
        for i in pools.indices {
            var p=pools[i]
            // Tangential component of gravity drives mobile drops to the low point.
            let slope=offset(p.x)/corner
            let vx = -slope*max(0,cbrt(p.volume)-1.1)*18
            if p.neck==0 { p.x+=vx*dt }
            p.volume=max(0,p.volume-dt*(1.75+0.18*p.volume))
            p.visible+=(min(p.limit,p.volume)-p.visible)*(1-exp(-20*dt))
            if p.neck>0 || (p.volume>=p.limit && p.visible>0.88*p.limit) {
                p.neck=min(1,p.neck+dt/0.17)
                if p.neck==1 {
                    let amount=min(p.limit,p.volume)*0.92
                    falling.append(Free(x:p.x,y:edge(p.x)+p.extensionY,r:cbrt(amount),vx:vx*0.25))
                    p.volume-=amount
                    p.visible=min(p.volume,2)
                    p.neck=0
                }
            }
            pools[i]=p
        }
        pools.removeAll { $0.volume<0.005 }
        pools.sort { $0.x<$1.x }
        for i in pools.indices.reversed() where i>0 {
            let a=pools[i-1],b=pools[i]
            if b.x-a.x<1.75*(a.radius+b.radius) && a.neck==0 && b.neck==0 {
                let v=a.volume+b.volume
                pools[i-1].x=(a.x*a.volume+b.x*b.volume)/v
                pools[i-1].volume=v
                pools[i-1].visible+=b.visible
                pools.remove(at:i)
            }
        }
    }
}

// Draw on the foreground canvas so the meniscus can cross the glass outline.
// An inverted, compressed sample of the street supplies light inside the lens.
extension Runoff {
    func draw(_ ctx:GraphicsContext,street:Image,press:Double=1) {
        for p in pools where p.radius>0.55 {
            var c=ctx
            c.translateBy(x:40*(1-press),y:40*(1-press))
            c.scaleBy(x:press,y:press)
            let x=p.x,r=p.radius,base=edge(x),sag=p.extensionY
            let w=r*(1.85-0.68*p.fullness+0.21*cos(p.x))
            let depth=r*(0.17+0.83*p.fullness)
            let left=edge(x-w)-base-0.25,right=edge(x+w)-base-0.25
            let neck=r*max(0,1-1.24*p.neck),mid=sag*0.28
            var shape=Path()
            shape.move(to:.init(x:-w,y:left))
            shape.addCurve(to:.init(x:-r,y:sag),control1:.init(x:-neck,y:mid),control2:.init(x:-neck,y:mid))
            shape.addCurve(to:.init(x:r,y:sag),control1:.init(x:-r,y:sag+1.34*depth),control2:.init(x:r,y:sag+1.34*depth))
            shape.addCurve(to:.init(x:w,y:right),control1:.init(x:neck,y:mid),control2:.init(x:neck,y:mid))
            shape.addQuadCurve(to:.init(x:-w,y:left),control:.init(x:0,y:-1.5*r))
            c.opacity=min(1,0.24+1.15*p.fullness)
            c.translateBy(x:x,y:base)
            paint(c,shape,street,r,sag,x,depth)
        }
    }

    struct Lens {
        let image:Image
        let rect:CGRect
    }

    // Integrate the premultiplied lens along its vertical trajectory, in
    // local coordinates only. A fractional-width kernel prevents banding
    // as gravity increases speed. The surrounding scene stays sharp.
    @MainActor func fallingLenses(street:Image,fps:Double) -> [Lens] {
        let scale=4.0
        return falling.compactMap { f -> Lens? in
            let r=f.r,age=f.age,travel=f.exposure(fps:fps)
            let half=ceil(r*1.4+1),side=2*half
            let stretch=1+0.27*exp(-age*19)*cos(80*age)
            let renderer=ImageRenderer(content:Canvas { ctx,_ in
                ctx.translateBy(x:half,y:half)
                ctx.scaleBy(x:1/sqrt(stretch),y:stretch)
                ctx.opacity=max(0,1-age*0.92)
                paint(ctx,Path(ellipseIn:.init(x:-r,y:-r,width:2*r,height:2*r)),street,r,0,f.x,r)
            }.frame(width:side,height:side))
            renderer.scale=scale
            guard let lens=renderer.cgImage else {return nil}
            let extent=travel*scale
            let pad=Int(ceil(extent/2))+1
            let w=lens.width,h=lens.height+2*pad,stride=w*4
            let space=CGColorSpace(name:CGColorSpace.sRGB)!
            let flags=CGImageAlphaInfo.premultipliedLast.rawValue
            guard let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:stride,
                                    space:space,bitmapInfo:flags),let data=ctx.data else {return nil}
            ctx.draw(lens,in:CGRect(x:0,y:pad,width:w,height:lens.height))
            // The prefix sum at a fractional row gives the exact contribution
            // of the two partially exposed pixels at the ends of the shutter.
            let rgba=data.assumingMemoryBound(to:UInt8.self)
            let length=max(1,extent)
            var prefix=[Double](repeating:0,count:h+1)
            for x in 0..<stride {
                for y in 0..<h {prefix[y+1]=prefix[y]+Double(rgba[y*stride+x])}
                func integral(_ row:Double) -> Double {
                    if row<=0 {return 0}
                    if row>=Double(h) {return prefix[h]}
                    let i=Int(row)
                    return prefix[i]+(prefix[i+1]-prefix[i])*(row-Double(i))
                }
                for y in 0..<h {
                    let lo=Double(y)+0.5-length/2
                    rgba[y*stride+x]=UInt8(clamping:Int(((integral(lo+length)-integral(lo))/length).rounded()))
                }
            }
            guard let swept=ctx.makeImage() else {return nil}
            let height=Double(h)/scale
            return Lens(image:Image(decorative:swept,scale:scale),
                        rect:CGRect(x:f.x+f.vx*age-half,y:f.height-height/2,width:side,height:height))
        }
    }

    private func paint(_ ctx:GraphicsContext,_ shape:Path,_ street:Image,_ r:Double,_ sag:Double,_ x:Double,_ depth:Double) {
        var c=ctx
        c.clip(to:shape)
        var lens=c
        lens.opacity*=0.43
        lens.translateBy(x:0,y:sag)
        lens.scaleBy(x:-1,y:-1)
        lens.draw(street,in:CGRect(x:-(1.6+x/width)*r,y:-1.45*r,width:4.5*r,height:3*r))
        let tint=Gradient(stops:[
            .init(color:.clear,location:0),
            .init(color:.black.opacity(0.48),location:0.25),
            .init(color:.black.opacity(0.22),location:0.44),
            .init(color:.white.opacity(0.07),location:0.66),
            .init(color:.white.opacity(0.68),location:0.88),
            .init(color:.black.opacity(0.48),location:1)])
        c.fill(shape,with:.linearGradient(tint,startPoint:.init(x:0,y:-r*0.82),endPoint:.init(x:0,y:sag+depth)))
        c.stroke(shape,with:.linearGradient(Gradient(colors:[.clear,.black.opacity(0.6)]),startPoint:.init(x:0,y:-0.5*r),endPoint:.init(x:0,y:sag+depth)),lineWidth:0.65)
        c.fill(Path(ellipseIn:.init(x:-0.7*r,y:sag-0.38*depth,width:0.36*r,height:0.23*r)),with:.color(.white.opacity(0.92)))
    }
}
