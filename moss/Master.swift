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
let src=root.appendingPathComponent("moss"), dst=root.appendingPathComponent("exports/dew")
let wav=src.appendingPathComponent("dew.wav")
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
func ease(_ t:Double)->Double {let u=max(0,min(1,t));return u*u*(3-2*u)}
func drawPointer(_ ctx:CGContext,_ frame:Int) {
    let s=Double(frame)/60
    let t=s.truncatingRemainder(dividingBy:2.5)
    let d:Double=s<2.5 ? 1:-1
    let path:[(Double,Double,Double)]=[(0,-196,758),(0.27,-222,564),(0.44,-228,579),(0.97,146,553),(1.20,197,637),(1.59,234,727),(2.05,255,758),(2.50,196,758)]
    let i=path.lastIndex(where:{$0.0<=t})!,a=path[i],b=path[i+1]
    let m=ease((t-a.0)/(b.0-a.0))
    let x=540+d*(a.1+(b.1-a.1)*m),y=a.2+(b.2-a.2)*m
    let size=1-0.155*ease((t-0.235)/0.115)+0.155*ease((t-0.85)/0.13)
    ctx.saveGState()
    ctx.translateBy(x:x,y:1080-y);ctx.scaleBy(x:size,y:-size)
    ctx.setShadow(offset:CGSize(width:0,height:-3),blur:4,color:NSColor.black.withAlphaComponent(0.29).cgColor)
    ctx.setLineJoin(.round);ctx.setLineWidth(3.6)
    ctx.setFillColor(NSColor(white:0.077,alpha:1).cgColor);ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.beginPath();ctx.move(to:.zero)
    for (x,y) in [(0,44),(11,33),(20,52),(28,48),(19,29),(35,29)] {
        ctx.addLine(to:CGPoint(x:x,y:y))
    }
    ctx.closePath();ctx.drawPath(using:.fillStroke);ctx.restoreGState()
}
final class Master {
    let writer:AVAssetWriter,video:AVAssetWriterInput,adaptor:AVAssetWriterInputPixelBufferAdaptor
    let audio:AVAssetWriterInput,reader:AVAssetReader,aout:AVAssetReaderTrackOutput
    let completed = DispatchGroup()
    let stream = DispatchQueue(label:"dew.audio",qos:.userInitiated)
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
            AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:19_000_000,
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
        let n=Int(CommandLine.arguments.dropFirst().first ?? "300")!,full=n==300
        let asset=AVURLAsset(url:wav)
        let track=try await asset.loadTracks(withMediaType:.audio)[0]
        let pure=try Master(full ? "Dew":"Probe-\(n)",frames:n,audioAsset:asset,audioTrack:track)
        let gesture=try Master(full ? "Dew-cursor":"Pointer-\(n)",frames:n,audioAsset:asset,audioTrack:track)
        let result=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:space,bitmapInfo:layout)!
        var cache=[Int:CGContext]()
        for i in 0..<n{
            try autoreleasepool{
                let keys=(-3...3).map{full ? (i+$0+n)%n : max(0,min(n-1,i+$0))}
                cache=cache.filter{keys.contains($0.key)}
                for j in keys where cache[j]==nil{cache[j]=try png(j)}
                let list=keys.map{cache[$0]!.data!}
                finish(result.data!,Int32(width*4),Int32(width),Int32(height),list)
                if full && [0,47,113].contains(i){
                    try saveProof(result,to:dst.appendingPathComponent(i==0 ? "off.png":(i==47 ? "glide.png":"on.png")))
                }
                try pure.append(result,i)
                drawPointer(result,i)
                try gesture.append(result,i)
                if i%30==0 {print(i,"frames");fflush(stdout)}
            }
        }
        try await pure.close(n);try await gesture.close(n)
    }
}
