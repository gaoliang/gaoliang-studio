import SwiftUI
import AVFoundation

// Use 240 samples per second with a 180-degree shutter. The simulation
// advances on the same clock regardless of encoder or window-server load.
@main struct Render {
    enum Failure:Error {case plate, snapshot, encoding, buffer}
    @MainActor static func main() async throws {
        let args=CommandLine.arguments
        guard args.count==3 || args.count==4,
              let fps=Int(args.count==4 ? args[3]:"60"),[60,120].contains(fps) else {
            print("Render <GlassPlate.png> <take.mov> [60|120]");exit(2)
        }
        let count=12*fps, samples=240/fps
        let clock=CMTimeScale(fps)
        let target=URL(fileURLWithPath:args[2])
        let width=1296,height=1728
        guard let plate=NSBitmapImageRep(data:try Data(contentsOf:URL(fileURLWithPath:args[1])))?.cgImage,
              plate.width==width,plate.height==height else {throw Failure.plate}
        let sound=Sound()
        sound.playing=true
        let scene=RainWindow(sound:sound)
        let writer=try AVAssetWriter(outputURL:target,fileType:.mov)
        let input=AVAssetWriterInput(mediaType:.video,outputSettings:[
            AVVideoCodecKey:AVVideoCodecType.proRes422,AVVideoWidthKey:width,AVVideoHeightKey:height])
        let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String:true])
        writer.add(input)
        guard writer.startWriting() else {throw writer.error ?? Failure.encoding}
        writer.startSession(atSourceTime:.zero)
        guard let pool=adaptor.pixelBufferPool else {throw Failure.buffer}
        let space=CGColorSpace(name:CGColorSpace.sRGB)!
        let flags=CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        let rect=CGRect(x:0,y:0,width:width,height:height)
        let taps=[1.12,6.56]
        for frame in 0..<count {
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing else {throw writer.error ?? Failure.encoding}
                try await Task.sleep(for:.milliseconds(2))
            }
            try autoreleasepool {
                var storage:CVPixelBuffer?
                guard CVPixelBufferPoolCreatePixelBuffer(nil,pool,&storage)==kCVReturnSuccess,let buffer=storage else {throw Failure.buffer}
                CVPixelBufferLockBaseAddress(buffer,[])
                do {
                    defer {CVPixelBufferUnlockBaseAddress(buffer,[])}
                    guard let ctx=CGContext(data:CVPixelBufferGetBaseAddress(buffer),width:width,height:height,
                        bitsPerComponent:8,bytesPerRow:CVPixelBufferGetBytesPerRow(buffer),space:space,bitmapInfo:flags)
                        else {throw Failure.buffer}
                    for sub in 0..<samples {
                        let offset=0.25+(Double(sub)+0.5)/(2*Double(samples))
                        let time=(Double(frame)+offset)/Double(fps)
                        let date=Date(timeIntervalSinceReferenceDate:time)
                        if let tap=taps.last(where:{$0<=time}),sound.start.timeIntervalSinceReferenceDate<tap {
                            sound.start=Date(timeIntervalSinceReferenceDate:tap)
                            sound.press=sound.start
                        }
                        var press=1.0
                        for tap in taps {
                            let u=min(1,max(0,(time-tap+0.105)/0.105))
                            let t=max(0,time-tap)
                            press-=0.08*u*u*(3-2*u)*exp(-17*t)*cos(24*t)
                        }
                        let renderer=ImageRenderer(content:scene.sample(date,plate:plate,press:press,fps:Double(fps)))
                        renderer.scale=2
                        renderer.isOpaque=true
                        guard let image=renderer.cgImage else {throw Failure.snapshot}
                        ctx.setAlpha(1/Double(sub+1))
                        ctx.draw(image,in:rect)
                    }
                }
                guard adaptor.append(buffer,withPresentationTime:CMTime(value:Int64(frame),timescale:clock)) else {
                    throw writer.error ?? Failure.encoding
                }
            }
            if frame%fps==0 {print("Frame",frame,"/",count);fflush(stdout)}
        }
        writer.endSession(atSourceTime:CMTime(value:Int64(count),timescale:clock))
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {throw writer.error ?? Failure.encoding}
    }
}
