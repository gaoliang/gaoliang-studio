import MetalKit
import AVFoundation

// Use the same GPU draw call as the live window and sample the periodic
// simulation directly. Frame 672 is frame zero of the next loop.
@main struct SeasonMovie {
    enum Failure:Error {case device, encoding, buffer}
    @MainActor static func main() async throws {
        let args=CommandLine.arguments
        guard args.count==3,let scene=WeatherScene(rawValue:args[1]),scene != .rain else {
            print("SeasonMovie Tokyo|Paris output.mov");exit(2)
        }
        let width=1296,height=1728
        let plate=URL(fileURLWithPath:"exports/seasons/"+scene.rawValue+"-Glass.png")
        guard let device=MTLCreateSystemDefaultDevice() else {throw Failure.device}
        let engine=try SeasonEngine(device:device,scene:scene,plate:plate)
        let spec=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
        spec.storageMode = .shared
        spec.usage=[.renderTarget,.shaderRead]
        guard let texture=device.makeTexture(descriptor:spec) else {throw Failure.buffer}
        let writer=try AVAssetWriter(outputURL:URL(fileURLWithPath:args[2]),fileType:.mov)
        let input=AVAssetWriterInput(mediaType:.video,outputSettings:[AVVideoCodecKey:AVVideoCodecType.proRes422,
                        AVVideoWidthKey:width,AVVideoHeightKey:height])
        let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height])
        writer.add(input)
        guard writer.startWriting() else {throw writer.error ?? Failure.encoding}
        writer.startSession(atSourceTime:.zero)
        guard let pool=adaptor.pixelBufferPool else {throw Failure.buffer}
        for frame in 0..<672 {
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing else {throw writer.error ?? Failure.encoding}
                try await Task.sleep(for:.milliseconds(2))
            }
            try autoreleasepool {
                let job=engine.draw(target:texture,time:(Double(frame)+0.5)/60)
                var storage:CVPixelBuffer?
                guard CVPixelBufferPoolCreatePixelBuffer(nil,pool,&storage)==kCVReturnSuccess,let buffer=storage else {throw Failure.buffer}
                job.waitUntilCompleted()
                if let error=job.error {throw error}
                CVPixelBufferLockBaseAddress(buffer,[])
                texture.getBytes(CVPixelBufferGetBaseAddress(buffer)!,bytesPerRow:CVPixelBufferGetBytesPerRow(buffer),
                                 from:MTLRegionMake2D(0,0,width,height),mipmapLevel:0)
                CVPixelBufferUnlockBaseAddress(buffer,[])
                guard adaptor.append(buffer,withPresentationTime:CMTime(value:Int64(frame),timescale:60)) else {
                    throw writer.error ?? Failure.encoding
                }
            }
            if frame%168==0 {print(scene.rawValue,frame,"/ 672");fflush(stdout)}
        }
        writer.endSession(atSourceTime:CMTime(value:672,timescale:60))
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {throw writer.error ?? Failure.encoding}
    }
}
