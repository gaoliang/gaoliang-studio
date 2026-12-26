import AVFoundation
import MetalKit

// Silent UI study. Run only when the executable is launched with --movie.
func preview(_ renderer:Renderer,at path:String) throws {
    let out=try AVAssetWriter(outputURL:URL(fileURLWithPath:path),fileType:.mp4)
    let track=AVAssetWriterInput(mediaType:.video,outputSettings:[
        AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:1080,AVVideoHeightKey:1180,
        AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:11_000_000,AVVideoExpectedSourceFrameRateKey:60]])
    let adapter=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:track,sourcePixelBufferAttributes:[
        kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String:1080,kCVPixelBufferHeightKey as String:1180])
    out.add(track)
    guard out.startWriting() else {throw out.error!}
    out.startSession(atSourceTime:.zero)
    let ticket=Ticket(renderer)
    let path:[(Int,CGFloat,CGFloat)]=[(0,410,28),(24,410,28),(90,449,219),(140,449,219),
        (181,325,415),(192,325,415),(213,302,425),(249,325,415),
        (273,325,415),(314,406,478),(330,410,482),(352,403,390),(407,410,28),(432,410,28)]
    var states=Set<String>()
    for f in 0..<432 {
        while !track.isReadyForMoreMediaData {
            if out.status != .writing {throw out.error!}
            Thread.sleep(forTimeInterval:0.003)
        }
        try autoreleasepool{
            let i=path.lastIndex(where:{$0.0<=f})!
            let (frame,x,y)=path[i],(next,x1,y1)=path[i+1]
            let t=CGFloat(f-frame)/CGFloat(next-frame)
            let a=t*t*(3-2*t)
            let pointer=CGPoint(x:x+(x1-x)*a,y:y+(y1-y)*a)
            if f==9 {ticket.printDemo()}
            if f==192 || f==273 {ticket.grip=pointer}
            if f==213 {ticket.grip=nil;ticket.target = .zero}
            if let p=ticket.grip {ticket.target = .init(Float(pointer.x-p.x),Float(pointer.y-p.y))}
            ticket.step(1.0/60)
            states.insert(String(describing:ticket.phase))
            let image=renderer.composite(ticket.pose,hand:pointer,held:ticket.grip != nil)
            var storage:CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil,adapter.pixelBufferPool!,&storage)
            let buffer=storage!
            CVPixelBufferLockBaseAddress(buffer,[])
            let flags=CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            let c=CGContext(data:CVPixelBufferGetBaseAddress(buffer)!,width:1080,height:1180,bitsPerComponent:8,bytesPerRow:CVPixelBufferGetBytesPerRow(buffer),space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:flags)!
            c.draw(image,in:CGRect(x:0,y:0,width:1080,height:1180))
            CVPixelBufferUnlockBaseAddress(buffer,[])
            guard adapter.append(buffer,withPresentationTime:CMTime(value:Int64(f),timescale:60)) else {throw out.error!}
        }
    }
    print("Preview",states)
    precondition(states.isSuperset(of:["idle","empty","feeding","falling"]))
    track.markAsFinished()
    let done=DispatchSemaphore(value:0)
    out.finishWriting{done.signal()};done.wait()
    if let error=out.error{throw error}
}
