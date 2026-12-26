import SwiftUI
import MetalKit

enum WeatherScene:String,CaseIterable {
    case frost="Tokyo", fog="Paris", rain="Victoria"
    var asset:String { self == .frost ? "tokyo":(self == .fog ? "mist":"victoria") }
    var title:String { self == .frost ? "东京 · 玻璃除霜":(self == .fog ? "巴黎 · 雾面写字":"维港 · 双雨刮") }
}

struct PaneLayout {
    let size:CGSize
    let card:CGRect
    let key:CGRect
    let photo:CGRect
    init(_ scene:WeatherScene,_ size:CGSize) {
        self.size=size
        let w=size.width,h=size.height,unit=min(w,h*1.1)
        let cw=unit*(scene == .frost ? 0.8:0.82)
        let ch=cw*(scene == .frost ? 0.432:0.68)
        card=CGRect(x:(w-cw)/2,y:h/2-ch/2-(scene == .frost ? 0.045*unit:0),width:cw,height:ch)
        key=CGRect(x:w/2-0.058*unit,y:card.maxY+0.055*unit,width:0.116*unit,height:0.116*unit)
        let d=max(w,h)
        photo=CGRect(x:(w-d)*(scene == .frost ? 0.82:0.5),y:(h-d)/2,width:d,height:d)
    }
}

#if !SEASON_MOVIE
struct SeasonBase:View {
    let scene:WeatherScene
    var body:some View {
        GeometryReader { geo in
            let l=PaneLayout(scene,geo.size)
            let snowy=scene == .frost
            ZStack(alignment:.topLeading) {
                Image(nsImage:NSImage(named:scene.asset)!).resizable()
                    .frame(width:l.photo.width,height:l.photo.height)
                    .blur(radius:snowy ? 0.9:2.5,opaque:true)
                    .position(x:l.photo.midX,y:l.photo.midY)
                RadialGradient(colors:[.black.opacity(0.07),.black.opacity(snowy ? 0.30:0.47)],
                               center:.center,startRadius:l.card.width*0.22,endRadius:geo.size.height*0.72)
                Color.clear.frame(width:l.card.width,height:l.card.height)
                    .glassEffect(.clear,in:.rect(cornerRadius:l.card.width*0.096,style:.circular))
                    .position(x:l.card.midX,y:l.card.midY)
                if snowy {
                    Color.clear.frame(width:l.key.width,height:l.key.height)
                        .glassEffect(.clear,in:Circle()).position(x:l.key.midX,y:l.key.midY)
                }
            }.frame(width:geo.size.width,height:geo.size.height).clipped()
        }.ignoresSafeArea().preferredColorScheme(.dark)
    }
}

@MainActor private final class Handwriting:ObservableObject {
    weak var target:WeatherView?
    var writing=false
}
struct SeasonWindow:View {
    @StateObject private var input=Handwriting()
    let scene:WeatherScene
    @ObservedObject var sound:Sound
    var body:some View {
        ZStack {
            SeasonBase(scene:scene)
            SeasonSurface(scene:scene,sound:sound,input:input)
                .allowsHitTesting(false)
            Color.clear.contentShape(Rectangle()).gesture(
                DragGesture(minimumDistance:0,coordinateSpace:.local)
                    .onChanged { drag in
                        if !input.writing {
                            input.target?.begin(drag.startLocation)
                            input.writing=true
                        }
                        input.target?.move(drag.location)
                    }
                    .onEnded { drag in
                        input.target?.move(drag.location)
                        input.target?.lastPoint=nil
                        input.writing=false
                    }
            )
        }.ignoresSafeArea()
    }
}

private struct SeasonSurface:NSViewRepresentable {
    let scene:WeatherScene
    let sound:Sound
    let input:Handwriting
    func makeNSView(context:Context)->WeatherView {
        let view=WeatherView(scene:scene,sound:sound)
        input.target=view
        return view
    }
    func updateNSView(_ view:WeatherView,context:Context) {}
}

private final class WeatherView:MTKView {
    let model:Sound
    let scene:WeatherScene
    let engine:SeasonEngine?
    var start=CACurrentMediaTime()
    var first=true
    var manual=false
    var lastPoint:CGPoint?
    var lastReplay=0
    var lastAutomatic=true
    override var isOpaque:Bool { false }
    override var mouseDownCanMoveWindow:Bool { false }
    override var acceptsFirstResponder:Bool {true}
    init(scene:WeatherScene,sound:Sound) {
        self.scene=scene;self.model=sound
        let device=MTLCreateSystemDefaultDevice()
        engine=device.flatMap {try? SeasonEngine(device:$0,scene:scene)}
        super.init(frame:.zero,device:device)
        if engine==nil {
            let message=NSTextField(labelWithString:"无法加载玻璃效果，请检查 Metal 与应用资源")
            message.frame.origin=CGPoint(x:16,y:20)
            addSubview(message)
            isPaused=true
        }
        colorPixelFormat = .bgra8Unorm
        layer?.isOpaque=false
        clearColor=MTLClearColorMake(0,0,0,0)
        preferredFramesPerSecond=60
        lastReplay=sound.replay
        lastAutomatic=sound.automatic
        setAccessibilityLabel(scene == .frost ? "点击玻璃或下方按钮除霜":"在玻璃上按住鼠标写字")
    }
    required init(coder:NSCoder) {fatalError()}
    override func draw(_ dirtyRect:NSRect) {
        guard let engine,bounds.width>0,let drawable=currentDrawable else {return}
        let now=CACurrentMediaTime()
        if first || lastReplay != model.replay || lastAutomatic != model.automatic {
            let replay=lastReplay != model.replay
            first=false;lastReplay=model.replay;lastAutomatic=model.automatic
            start=now-(!model.automatic && !replay ? 11.2:0)
            manual=false;lastPoint=nil;engine.clearInk()
        }
        if manual && model.automatic && lastPoint==nil && now-lastInput>7 {
            manual=false;start=now;engine.clearInk()
        }
        let elapsed=now-start
        let time=model.automatic && !manual ? elapsed.truncatingRemainder(dividingBy:11.2):elapsed
        engine.draw(target:drawable.texture,time:time,manual:manual,drawable:drawable)
    }
    var lastInput=0.0
    func begin(_ p:CGPoint) {
        guard let engine else {return}
        let l=PaneLayout(scene,bounds.size)
        guard l.card.contains(p) || (scene == .frost && l.key.contains(p)) else {return}
        let now=CACurrentMediaTime()
        if scene == .frost {
            manual=false;start=now-0.51
        } else {
            if !manual {engine.clearInk();manual=true;start=now;engine.lastTime = -1}
            lastPoint=nil
            mark(p,now)
        }
    }
    private func mark(_ point:CGPoint,_ now:Double) {
        let r=PaneLayout(scene,bounds.size).card
        let p=CGPoint(x:(point.x-r.minX)/r.width,y:(point.y-r.minY)/r.height)
        engine?.line(lastPoint ?? p,p,at:Float(now-start))
        lastInput=now;lastPoint=p
    }
    func move(_ point:CGPoint) {
        if manual && lastPoint != nil {mark(point,CACurrentMediaTime())}
    }
}
#endif

// All drawing coordinates are expressed in card space. Store coverage and
// contact time separately so later strokes never renew the entire drawing.
@MainActor final class SeasonEngine {
    let device:MTLDevice,queue:MTLCommandQueue,pipe:MTLRenderPipelineState
    let scene:WeatherScene
    var textures=[MTLTexture]()
    static let iw=900,ih=612
    var canvas=[SIMD2<Float>](repeating:.init(0,-100),count:iw*ih)
    var lastTime = -1.0
    var lastHeart:CGPoint?
    var inkChanged=true
    init(device:MTLDevice,scene:WeatherScene,plate:URL?=nil) throws {
        self.device=device;self.scene=scene;queue=device.makeCommandQueue()!
        #if SEASON_MOVIE
        let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
        let folder=root.appendingPathComponent("assets")
        let shader=root.appendingPathComponent("native/Season.metal")
        #else
        let folder=Bundle.main.resourceURL!
        let shader=folder.appendingPathComponent("Season.metal")
        #endif
        let lib=try device.makeLibrary(source:try String(contentsOf:shader,encoding:.utf8),options:nil)
        let desc=MTLRenderPipelineDescriptor()
        desc.vertexFunction=lib.makeFunction(name:"paneVertex")
        desc.fragmentFunction=lib.makeFunction(name:"season")
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipe=try device.makeRenderPipelineState(descriptor:desc)
        // Normalise grayscale, indexed and colour-managed sources before
        // upload. MTKTextureLoader rejects some system cursor representations.
        func upload(_ picture:CGImage) throws -> MTLTexture {
            let w=picture.width,h=picture.height
            let spec=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:w,height:h,mipmapped:true)
            spec.storageMode = .shared
            guard let tex=device.makeTexture(descriptor:spec),
                let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                    space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
                else {throw CocoaError(.fileReadCorruptFile)}
            ctx.draw(picture,in:CGRect(x:0,y:0,width:w,height:h))
            tex.replace(region:MTLRegionMake2D(0,0,w,h),mipmapLevel:0,withBytes:ctx.data!,bytesPerRow:w*4)
            let job=queue.makeCommandBuffer()!
            let blit=job.makeBlitCommandEncoder()!
            blit.generateMipmaps(for:tex)
            blit.endEncoding();job.commit()
            return tex
        }
        func loadImage(_ url:URL) throws -> MTLTexture {
            guard let source=CGImageSourceCreateWithURL(url as CFURL,nil),
                  let image=CGImageSourceCreateImageAtIndex(source,0,nil) else {throw CocoaError(.fileReadCorruptFile)}
            return try upload(image)
        }
        for name in [scene.asset,"rime"] {
            textures.append(try loadImage(folder.appendingPathComponent(name+".png")))
        }
        let ink=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rg32Float,width:Self.iw,height:Self.ih,mipmapped:false)
        ink.storageMode = .private
        textures.append(device.makeTexture(descriptor:ink)!)
        let glyphs=ImageRenderer(content:ZStack {
            HStack {
                Text("−5°").font(.system(size:88,weight:.light)).tracking(-3)
                Spacer()
                Image(systemName:"snowflake").font(.system(size:62,weight:.regular))
            }.padding(.horizontal,55)
        }.foregroundStyle(.white).shadow(color:.black.opacity(0.5),radius:3,y:2).frame(width:500,height:216))
        glyphs.scale=3
        let pointer=ImageRenderer(content:Canvas { ctx,_ in
            var p=Path()
            p.addLines([CGPoint(x:3,y:3),CGPoint(x:3,y:37),CGPoint(x:11,y:29),
                        CGPoint(x:18,y:44),CGPoint(x:24,y:41),CGPoint(x:17,y:26),
                        CGPoint(x:29,y:26),CGPoint(x:3,y:3)])
            p.closeSubpath()
            ctx.fill(p,with:.color(.black))
            ctx.stroke(p,with:.color(.white),style:StrokeStyle(lineWidth:2,lineJoin:.round))
        }.frame(width:32,height:48))
        pointer.scale=3
        guard let text=glyphs.cgImage,let cursor=pointer.cgImage else {throw CocoaError(.fileReadUnknown)}
        textures.append(try upload(text))
        textures.append(try upload(cursor))
        if let plate {textures.append(try loadImage(plate))}
        else {textures.append(textures[0])}
    }
    func clearInk(){
        canvas.withUnsafeMutableBufferPointer {$0.update(repeating:.init(0,-100))}
        inkChanged=true;lastHeart=nil
    }
    func line(_ start:CGPoint,_ end:CGPoint,at time:Float) {
        let w=Self.iw,h=Self.ih
        let a=SIMD2<Float>(Float(start.x)*Float(w),Float(start.y)*Float(h))
        let b=SIMD2<Float>(Float(end.x)*Float(w),Float(end.y)*Float(h))
        let delta=b-a,dd=max(0.0001,delta.x*delta.x+delta.y*delta.y)
        let x0=max(0,Int(min(a.x,b.x))-42),x1=min(w,Int(max(a.x,b.x))+43)
        let y0=max(0,Int(min(a.y,b.y))-42),y1=min(h,Int(max(a.y,b.y))+43)
        guard x0<x1 && y0<y1 else {return}
        for j in y0..<y1 {
            for i in x0..<x1 {
                let q=SIMD2<Float>(Float(i),Float(j))-a
                let t=min(1,max(0,(q.x*delta.x+q.y*delta.y)/dd))
                let r=q-t*delta
                let d=sqrt(r.x*r.x+r.y*r.y)
                let v=max(0,min(1,(39-d)/14))
                let old=canvas[j*w+i]
                if v>0 && (v>=old.x || time-old.y>0.32 && v>0.9) {
                    canvas[j*w+i]=SIMD2(v,time)
                } else if v>0 && time-old.y>5.5 {
                    canvas[j*w+i]=SIMD2(v,time)
                }
            }
        }
        inkChanged=true
    }
    // Two lobes and a slightly off-axis last flick, with a slow turn at the cleft.
    private func heart(_ u:Double)->CGPoint {
        let path:[CGPoint]=[.init(x:0.52,y:0.823),.init(x:0.46,y:0.74),.init(x:0.158,y:0.488),.init(x:0.236,y:0.29),
                            .init(x:0.298,y:0.126),.init(x:0.432,y:0.207),.init(x:0.49,y:0.379),
                            .init(x:0.543,y:0.126),.init(x:0.736,y:0.102),.init(x:0.78,y:0.305),
                            .init(x:0.83,y:0.519),.init(x:0.59,y:0.722),.init(x:0.50,y:0.84)]
        let s=u*4,idx=min(3,Int(s)),t=s-Double(idx)
        var p=CGPoint.zero
        for (i,k) in [pow(1-t,3),3*t*pow(1-t,2),3*t*t*(1-t),pow(t,3)].enumerated() {
            p.x+=path[idx*3+i].x*k; p.y+=path[idx*3+i].y*k
        }
        return p
    }
    @discardableResult func draw(target:MTLTexture,time:Double,manual:Bool=false,drawable:CAMetalDrawable?=nil)->MTLCommandBuffer {
        if time<lastTime && !manual {clearInk()}
        let l=PaneLayout(scene,.init(width:target.width,height:target.height))
        var cursor=CGPoint(x:-3,y:-3)
        if scene == .fog && !manual && time<5.5 {
            let fraction=min(1,max(0,(time-0.46)/3.75))
            cursor=heart(fraction)
            if time>=0.46 && time<=4.28 {
                line(lastHeart ?? heart(0),cursor,at:Float(time))
                lastHeart=cursor
            }
        }
        lastTime=time
        let job=queue.makeCommandBuffer()!
        if inkChanged {
            // Enqueue the upload after all reads of the preceding brush state.
            let copy=job.makeBlitCommandEncoder()!
            let staging=canvas.withUnsafeBytes {device.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)!}
            copy.copy(from:staging,sourceOffset:0,sourceBytesPerRow:Self.iw*8,sourceBytesPerImage:Self.iw*Self.ih*8,
                      sourceSize:MTLSize(width:Self.iw,height:Self.ih,depth:1),to:textures[2],destinationSlice:0,
                      destinationLevel:0,destinationOrigin:MTLOrigin(x:0,y:0,z:0))
            copy.endEncoding()
            inkChanged=false
        }
        func rect(_ r:CGRect)->SIMD4<Float> { SIMD4(Float(r.minX),Float(r.minY),Float(r.width),Float(r.height)) }
        var uniforms=[rect(l.card),rect(l.key),rect(l.photo),SIMD4(Float(target.width),Float(target.height),Float(time),scene == .fog ? 1:0),
                      SIMD4(Float(cursor.x),Float(cursor.y),manual ? 1:0,drawable == nil ? 1:0)]
        let pass=MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture=target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        let e=job.makeRenderCommandEncoder(descriptor:pass)!
        e.setRenderPipelineState(pipe)
        e.setFragmentBytes(&uniforms,length:uniforms.count*16,index:0)
        for (i,tex) in textures.enumerated(){e.setFragmentTexture(tex,index:i)}
        e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        e.endEncoding()
        if let drawable {job.present(drawable)}
        job.commit()
        return job
    }
}
