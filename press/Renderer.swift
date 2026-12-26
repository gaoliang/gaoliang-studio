import MetalKit

struct Pose {
    var motion = SIMD4<Float>(428,0,0,0)
    var pull = SIMD4<Float>(0,0,0,1)
    var fly = SIMD4<Float>(0,0,0,1)
}

final class Renderer {
    let device: MTLDevice
    let queue: MTLCommandQueue
    private let metal, paper: MTLTexture
    private let housing, thermal: MTLRenderPipelineState

    init(_ dev:MTLDevice) throws {
        device=dev
        queue=dev.makeCommandQueue()!
        metal=Art.texture(dev,w:360,h:80,draw:Art.printer)
        paper=Art.texture(dev,w:280,h:428,draw:Art.sample)
        let source=try String(contentsOf:Bundle.main.url(forResource:"Press",withExtension:"metal")!,encoding:.utf8)
        let lib=try dev.makeLibrary(source:source,options:nil)
        func pipeline(_ v:String,_ f:String) throws -> MTLRenderPipelineState {
            let pd=MTLRenderPipelineDescriptor()
            pd.vertexFunction=lib.makeFunction(name:v)
            pd.fragmentFunction=lib.makeFunction(name:f)
            let dest=pd.colorAttachments[0]!
            dest.pixelFormat = .bgra8Unorm
            dest.isBlendingEnabled = true
            dest.sourceRGBBlendFactor = .one
            dest.sourceAlphaBlendFactor = .one
            dest.destinationRGBBlendFactor = .oneMinusSourceAlpha
            dest.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try dev.makeRenderPipelineState(descriptor:pd)
        }
        housing=try pipeline("cover","housing")
        thermal=try pipeline("sheet","thermal")
    }
    func draw(_ value:Pose, into texture:MTLTexture, present:CAMetalDrawable?=nil) {
        let pass=MTLRenderPassDescriptor()
        let target=pass.colorAttachments[0]!
        target.texture=texture;target.loadAction = .clear
        target.clearColor = MTLClearColorMake(0,0,0,0)
        target.storeAction = .store
        guard let cmd=queue.makeCommandBuffer(),let enc=cmd.makeRenderCommandEncoder(descriptor:pass) else {return}
        var state=value
        enc.setVertexBytes(&state,length:MemoryLayout<Pose>.stride,index:0)
        enc.setFragmentBytes(&state,length:MemoryLayout<Pose>.stride,index:0)
        enc.setRenderPipelineState(housing)
        enc.setFragmentTexture(metal,index:0)
        enc.drawPrimitives(type:.triangleStrip,vertexStart:0,vertexCount:4)
        if value.motion.x > 0.1 && value.fly.w>0 {
            enc.setRenderPipelineState(thermal)
            enc.setFragmentTexture(paper,index:0)
            for n in [1,2,0] {
                var index=Int32(n)
                enc.setVertexBytes(&index,length:4,index:1);enc.setFragmentBytes(&index,length:4,index:1)
                enc.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:52*112*6)
            }
        }
        enc.endEncoding()
        if let present { cmd.present(present) }
        cmd.commit()
        if present==nil {cmd.waitUntilCompleted()}
    }

    // Offline proof from the same shaders. The desktop-coloured matte is only for the PNG.
    func composite(_ pose:Pose, hand:CGPoint? = nil, held:Bool = false) -> CGImage {
        let w=1080,h=1320
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
        d.usage=[.renderTarget,.shaderRead];d.storageMode = .shared
        let t=device.makeTexture(descriptor:d)!
        draw(pose,into:t)
        let space=CGColorSpaceCreateDeviceRGB()
        let bitmap=CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let original=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:space,bitmapInfo:bitmap)!
        t.getBytes(original.data!,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)
        let bg=CGContext(data:nil,width:w,height:1180,bitsPerComponent:8,bytesPerRow:w*4,space:space,bitmapInfo:bitmap)!
        let grad=CGGradient(colorsSpace:space,colors:[NSColor(deviceRed:0.88,green:0.9,blue:0.93,alpha:1).cgColor,NSColor(deviceRed:0.63,green:0.69,blue:0.77,alpha:1).cgColor] as CFArray,locations:nil)!
        bg.drawLinearGradient(grad,start:.init(x:0,y:1180),end:.init(x:1080,y:0),options:[])
        bg.draw(original.makeImage()!,in:CGRect(x:0,y:-212,width:w,height:h))
        if let hand {
            let c = held ? NSCursor.closedHand : NSCursor.arrow
            let img = c.image
            if let cursor = img.cgImage(forProposedRect:nil,context:nil,hints:nil){
                let x=hand.x*2-c.hotSpot.x*2.6, y=1108-hand.y*2-(img.size.height-c.hotSpot.y)*2.6
                bg.draw(cursor,in:CGRect(x:x,y:y,width:img.size.width*2.6,height:img.size.height*2.6))
            }
        }
        return bg.makeImage()!
    }
    func proof(_ pose:Pose,at path:String) throws {
        try NSBitmapImageRep(cgImage:composite(pose)).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
    }
}
