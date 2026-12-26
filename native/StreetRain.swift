import SwiftUI

// Split near and distant rain around the player in the compositor.
struct StreetRain {
    struct Seed {
        let x:Double, y:Double, depth:Double, length:Double
    }
    static let seeds:[Seed] = {
        var state:UInt64=419
        func next()->Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 32) / 4294967296
        }
        return (0..<2400).map { _ in Seed(x:next(),y:next(),depth:next(),length:next()) }
    }()

    let size:CGSize
    let time:Double
    var intensity=1.0
    // Quantize full traversals, never individual positions. The two parts
    // of the loop dissolve then contain the very same moving rain.
    private func cycle(_ offset:Double,_ rate:Double) -> (Double,Double) {
        #if MOVIE
        let count=max(1,(rate*11.2).rounded())
        let phase=offset+time*count/11.2
        return (phase-floor(phase),floor(phase).truncatingRemainder(dividingBy:count))
        #else
        let phase=offset+time*rate
        return (phase-floor(phase),floor(phase))
        #endif
    }
    func draw(_ ctx:inout GraphicsContext, foreground:Bool=false) {
        let w=size.width,h=size.height
        let scale=max(0.8,min(1.6,h/680))
        let wind=0.139+0.023*sin(time*4*Double.pi/11.2)
        let count=min(Self.seeds.count,max(230,Int(w*h/875*intensity)))
        var paths=[Path](repeating:Path(),count:6)
        let span=h+70
        for i in 0..<count {
            let seed=Self.seeds[i]
            if (seed.depth>0.955) != foreground { continue }
            let near=seed.depth>0.77
            let speed=scale*(near ? 720+seed.length*460:330+seed.depth*380)
            let (phase,pass)=cycle(seed.y,speed/span)
            let y=phase*span-6
            let drift=(wind+0.04*seed.length)
            let u=seed.x+pass*0.61803398875
            let x=(u-floor(u))*(w+h*0.20)-drift*y
            let length=max(speed/60,scale*(near ? 17+seed.length*24:6+seed.length*13))
            let group=(near ? 3:0)+i%3
            paths[group].move(to:CGPoint(x:x,y:y))
            paths[group].addLine(to:CGPoint(x:x+length*drift,y:y-length))
        }
        for i in paths.indices {
            let near=i>=3
            let opacity=[0.075,0.12,0.16,0.105,0.155,0.20][i] * (foreground ? 1.25:1)
            ctx.stroke(paths[i],with:.color(Color(red:0.81,green:0.92,blue:1).opacity(opacity)),
                       style:StrokeStyle(lineWidth:scale*(near ? 0.94:0.56),lineCap:.round))
        }
        if foreground { return }
        // Place impacts in photo space, on the reflective road below the tracks.
        #if WEATHER
        let pw=max(w,h*0.75), ph=pw/0.75
        #else
        let pw=max(w,h*1.5), ph=pw/1.5
        #endif
        for i in 0..<42 {
            let seed=Self.seeds[2300+i]
            let (t,pass)=cycle(seed.y,0.8+seed.depth)
            if t>0.62 { continue }
            let u=seed.x+pass*0.381966
            let x=(u-floor(u)-0.5)*pw*0.55+w*0.54
            let y=h/2+ph*(0.205+0.29*seed.length)
            let r=(2+t*22)*(0.5+seed.length)*scale
            let ring=CGRect(x:x-r,y:y-r*0.16,width:r*2,height:r*0.32)
            ctx.stroke(Path(ellipseIn:ring),with:.color(.white.opacity(0.32*min(1,t/0.065)*(1-t/0.62))),lineWidth:0.66*scale)
        }
    }

    func drawImpacts(_ hits:[Impact],in ctx:inout GraphicsContext) {
        for hit in hits {
            let drop=hit.bead, age=hit.age
            if age<0 {
                let flight = -age*hit.speed
                let head=CGPoint(x:drop.x+hit.slope*flight,y:drop.y-flight)
                let len=10+3.3*drop.r
                let tail=CGPoint(x:head.x+len*hit.slope,y:head.y-len)
                var line=Path()
                line.move(to:tail)
                line.addLine(to:head)
                let alpha=min(1,(0.23+age)*16,-age*36)
                ctx.stroke(line,with:.linearGradient(Gradient(colors:[.clear,.white.opacity(0.51*alpha)]),startPoint:tail,endPoint:head),style:StrokeStyle(lineWidth:0.54+drop.r*0.15,lineCap:.round))
                continue
            }
            // A flattened contact patch breaks into a few escaping highlights.
            let t=age/0.145, r=drop.r*(0.75+1.15*sqrt(t))
            let splash=min(1,age/0.024)*(1-t)
            let area=CGRect(x:drop.x-r,y:drop.y-r*0.66,width:2*r,height:1.32*r)
            ctx.stroke(Path(ellipseIn:area),with:.color(.white.opacity(0.43*splash*(1-t))),lineWidth:0.65)
            for j in 0..<5 {
                let theta=drop.phase+Double(j)*2.38
                let d=r+t*(3+drop.r)*abs(cos(theta*4))
                let x=drop.x+d*cos(theta),y=drop.y+d*sin(theta)*0.72-3*t+3*t*t
                let radius=(0.38+0.10*drop.r)*(1-t*0.6)
                let rect=CGRect(x:x-radius,y:y-radius,width:radius*2,height:radius*2)
                ctx.fill(Path(ellipseIn:rect),with:.color(.white.opacity(0.70*splash)))
            }
        }
    }
}
