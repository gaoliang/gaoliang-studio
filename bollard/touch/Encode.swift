import AppKit
import AVFoundation
import CoreGraphics

@_silgen_name("finish")
func finish(_ dst:UnsafeMutableRawPointer,_ stride:Int32,_ w:Int32,_ h:Int32,
            _ input:UnsafePointer<UnsafeMutableRawPointer>)
let width=1080, height=1080, fps:Int32=60
let space=CGColorSpaceCreateDeviceRGB()
let layout=CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
let src=root.appendingPathComponent("bollard/touch"), dst=root.appendingPathComponent("exports/bollard/touch")
let wav=src.appendingPathComponent("heavy.wav")
enum Err:Error{ case invalid(String) }
func png(_ index:Int)throws -> CGContext {
    let url=src.appendingPathComponent(String(format:"frames/%04d.png",index+1))
    guard let source=CGImageSourceCreateWithURL(url as CFURL,nil),
          let image=CGImageSourceCreateImageAtIndex(source,0,nil),
          image.width==width && image.height==height else {throw Err.invalid(url.path)}
    let ctx=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:space,bitmapInfo:layout)!
    ctx.draw(image,in:CGRect(x:0,y:0,width:width,height:height))
    return ctx
}
func saveProof(_ ctx:CGContext, to url:URL)throws {
    let rep=NSBitmapImageRep(cgImage:ctx.makeImage()!)
    try rep.representation(using:.png,properties:[:])!.write(to:url)
}
final class Master {
    let writer:AVAssetWriter,video:AVAssetWriterInput,adaptor:AVAssetWriterInputPixelBufferAdaptor
    let audio:AVAssetWriterInput,reader:AVAssetReader,aout:AVAssetReaderTrackOutput
    let completed = DispatchGroup()
    let stream = DispatchQueue(label:"heavy.audio",qos:.userInitiated)
    func pump(_ n:Int) {
        completed.enter()
        audio.requestMediaDataWhenReady(on:stream) { [self] in
            while audio.isReadyForMoreMediaData {
                guard let b=aout.copyNextSampleBuffer(), b.presentationTimeStamp.seconds<Double(n)/60, audio.append(b) else {
                    audio.markAsFinished()
                    completed.leave()
                    return
                }
            }
        }
    }
    init(_ name:String, frames:Int, audioAsset:AVAsset,audioTrack:AVAssetTrack)throws {
        let out=dst.appendingPathComponent(name+".mp4")
        writer=try AVAssetWriter(outputURL:out,fileType:.mp4)
        writer.shouldOptimizeForNetworkUse=true
        video=AVAssetWriterInput(mediaType:.video,outputSettings:[
            AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:width,AVVideoHeightKey:height,
            AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:26_000_000,
                AVVideoExpectedSourceFrameRateKey:60,AVVideoMaxKeyFrameIntervalKey:30,
                AVVideoProfileLevelKey:AVVideoProfileLevelH264HighAutoLevel,AVVideoAllowFrameReorderingKey:false]])
        adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:video,sourcePixelBufferAttributes:[
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height])
        audio=AVAssetWriterInput(mediaType:.audio,outputSettings:[AVFormatIDKey:kAudioFormatMPEG4AAC,
            AVSampleRateKey:48000,AVNumberOfChannelsKey:2,AVEncoderBitRateKey:192000])
        writer.add(video);writer.add(audio)
        reader=try AVAssetReader(asset:audioAsset)
        aout=AVAssetReaderTrackOutput(track:audioTrack,outputSettings:[AVFormatIDKey:kAudioFormatLinearPCM])
        reader.add(aout)
        guard reader.startReading(),writer.startWriting() else {throw Err.invalid("Could not start encoder")}
        writer.startSession(atSourceTime:.zero);pump(frames)
    }
    func append(_ ctx:CGContext,_ frame:Int)throws {
        let t=CMTime(value:Int64(frame),timescale:fps)
        let deadline=Date().addingTimeInterval(10)
        while !video.isReadyForMoreMediaData{
            if Date()>deadline {throw Err.invalid("video stalled at frame "+String(frame))}
            if writer.status != .writing{throw writer.error ?? Err.invalid("writer")}
            Thread.sleep(forTimeInterval:0.002)
        }
        var data:CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil,adaptor.pixelBufferPool!,&data)
        guard let data else{throw Err.invalid("buffer")}
        CVPixelBufferLockBaseAddress(data,[])
        let stride=CVPixelBufferGetBytesPerRow(data)
        let p=CVPixelBufferGetBaseAddress(data)!
        for y in 0..<height{memcpy(p+y*stride,ctx.data!+y*ctx.bytesPerRow,width*4)}
        CVPixelBufferUnlockBaseAddress(data,[])
        guard adaptor.append(data,withPresentationTime:t) else {throw writer.error ?? Err.invalid("append")}
    }
    func close(_ n:Int)async throws {
        video.markAsFinished()
        guard completed.wait(timeout:.now()+15) == .success else {throw Err.invalid("audio stalled")}
        writer.endSession(atSourceTime:.init(value:Int64(n),timescale:fps))
        await writer.finishWriting()
        if let e=writer.error {throw e}
    }
}
@main struct Export {
    static func main()async throws {
        if CommandLine.arguments.contains("--proof") {
            for (source,t) in [(1,26),(1,104),(150,149),(237,236)] {
                let file=src.appendingPathComponent(String(format:"qa/%04d.png",source))
                let im=try NSBitmapImageRep(data:Data(contentsOf:file))!.cgImage!
                let ctx=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:space,bitmapInfo:layout)!
                ctx.draw(im,in:CGRect(x:0,y:0,width:width,height:height))
                drawTouches(ctx,t)
                try saveProof(ctx,to:src.appendingPathComponent("qa/touch-\(t).png"))
            }
            return
        }
        let n=Int(CommandLine.arguments.dropFirst().first ?? "360")!,full=n==360
        precondition((1...360).contains(n))
        let asset=AVURLAsset(url:wav)
        let track=try await asset.loadTracks(withMediaType:.audio)[0]
        let film=try Master(full ? "Touch":"Preview-\(n)",frames:n,audioAsset:asset,audioTrack:track)
        let result=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:space,bitmapInfo:layout)!
        var cache=[Int:CGContext]()
        for i in 0..<n{
            try autoreleasepool{
                let keys=(-3...3).map{full ? (i+$0+n)%n : max(0,min(n-1,i+$0))}
                cache=cache.filter{keys.contains($0.key)}
                for j in keys where cache[j]==nil{cache[j]=try png(j)}
                let list=keys.map{cache[$0]!.data!}
                finish(result.data!,Int32(width*4),Int32(width),Int32(height),list)
                drawTouches(result,i)
                if full && [0,149,236].contains(i){
                    try saveProof(result,to:dst.appendingPathComponent(i==0 ? "Off.png":(i==149 ? "Cover.png":"On.png")))
                }
                try film.append(result,i)
                if i%60==0 {print(i,"frames");fflush(stdout)}
            }
        }
        try await film.close(n)
    }
}
