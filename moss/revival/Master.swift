import AppKit
import AVFoundation
import CoreGraphics

let mode = CommandLine.arguments[1]
@_silgen_name("finish")
func finish(_ dst:UnsafeMutableRawPointer,_ stride:Int32,_ w:Int32,_ h:Int32,
            _ input:UnsafePointer<UnsafeMutableRawPointer>)
@_silgen_name("pairshots")
func pairshots(_ dst:UnsafeMutableRawPointer,_ top:UnsafeMutableRawPointer,_ bottom:UnsafeMutableRawPointer)
let width=1080, height=1080, fps:Int32=60
let outputHeight = mode=="pair" ? 1440:1080
let space=CGColorSpaceCreateDeviceRGB()
let layout=CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
let src=root.appendingPathComponent("moss/revival/"+mode), dst=root.appendingPathComponent("exports/dew/"+mode)
let wav=src.appendingPathComponent("dew.wav")
enum Err:Error{ case invalid(String) }
func png(_ index:Int,_ channel:String)throws -> CGContext {
    let url=root.appendingPathComponent("moss/revival/"+channel).appendingPathComponent(String(format:"frames/%04d.png",index+1))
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
            AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:width,AVVideoHeightKey:outputHeight,
            AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:27_000_000,
                AVVideoExpectedSourceFrameRateKey:60,AVVideoMaxKeyFrameIntervalKey:30,
                AVVideoProfileLevelKey:AVVideoProfileLevelH264HighAutoLevel,AVVideoAllowFrameReorderingKey:false]])
        adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:video,sourcePixelBufferAttributes:[
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:outputHeight])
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
        for y in 0..<outputHeight{memcpy(p+y*stride,ctx.data!+y*ctx.bytesPerRow,width*4)}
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
        precondition(["01","02","pair"].contains(mode))
        let n=Int(CommandLine.arguments.dropFirst(2).first ?? "300")!,full=n==300
        let title = mode=="01" ? "Revival":(mode=="02" ? "First-Rain":"Two-Drops")
        let asset=AVURLAsset(url:wav)
        let track=try await asset.loadTracks(withMediaType:.audio)[0]
        let pure=try Master(full ? title:"Probe-\(n)",frames:n,audioAsset:asset,audioTrack:track)
        func canvas(_ h:Int)->CGContext {
            CGContext(data:nil,width:width,height:h,bitsPerComponent:8,bytesPerRow:width*4,space:space,bitmapInfo:layout)!
        }
        let result=canvas(outputHeight)
        let channels=mode=="pair" ? ["01","02"]:[mode]
        let singles=mode=="pair" ? [canvas(height),canvas(height)]:[result]
        var cache=channels.map{_ in [Int:CGContext]()}
        for i in 0..<n{
            try autoreleasepool{
                let keys=(-3...3).map{max(0,min(n-1,i+$0))}
                for (k,c) in channels.enumerated() {
                    cache[k]=cache[k].filter{keys.contains($0.key)}
                    for j in keys where cache[k][j]==nil{cache[k][j]=try png(j,c)}
                    let list=keys.map{cache[k][$0]!.data!}
                    finish(singles[k].data!,Int32(width*4),Int32(width),Int32(height),list)
                }
                if mode=="pair"{pairshots(result.data!,singles[0].data!,singles[1].data!)}
                if full && [0,77,263].contains(i){
                    try saveProof(result,to:dst.appendingPathComponent(i==0 ? "off.png":(i==77 ? "glide.png":"on.png")))
                }
                try pure.append(result,i)
                if i%30==0 {print(i,"frames");fflush(stdout)}
            }
        }
        try await pure.close(n)
    }
}
