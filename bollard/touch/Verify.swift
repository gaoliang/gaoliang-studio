import AppKit
import AVFoundation
@main struct Verify {
 static func main() async throws {
  for path in CommandLine.arguments.dropFirst(){
    let asset=AVURLAsset(url:URL(fileURLWithPath:path))
    let v=try await asset.loadTracks(withMediaType:.video)[0]
    let a=try await asset.loadTracks(withMediaType:.audio)[0]
    let fps=try await v.load(.nominalFrameRate)
    let size=try await v.load(.naturalSize)
    let vd=try await v.load(.timeRange).duration.seconds
    let ad=try await a.load(.timeRange).duration.seconds
    print(path,size,fps,vd,ad)
    let reader=try AVAssetReader(asset:asset)
    let out=AVAssetReaderTrackOutput(track:v,outputSettings:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange])
    reader.add(out);guard reader.startReading() else{throw reader.error!}
    var frame=0,first=[UInt8](),previous=[UInt8](),movement=[Double]()
    func diff(_ x:[UInt8],_ y:[UInt8])->Double{
        var sum=0
        for k in x.indices {sum+=abs(Int(x[k])-Int(y[k]))}
        return Double(sum)/Double(x.count)
    }
    while let sample=out.copyNextSampleBuffer(),let buffer=sample.imageBuffer{
        precondition(abs(sample.presentationTimeStamp.seconds-Double(frame)/60)<0.0001)
        CVPixelBufferLockBaseAddress(buffer,.readOnly)
        let p=CVPixelBufferGetBaseAddressOfPlane(buffer,0)!.assumingMemoryBound(to:UInt8.self)
        let w=CVPixelBufferGetBytesPerRowOfPlane(buffer,0)
        var luma=[UInt8]()
        for y in stride(from:245,to:840,by:5){for x in stride(from:48,to:1032,by:5){luma.append(p[w*y+x])}}
        if frame==0 {first=luma}
        if !previous.isEmpty {movement.append(diff(luma,previous))}
        previous=luma;CVPixelBufferUnlockBaseAddress(buffer,.readOnly)
        frame+=1
    }
    print("Frame count",frame,"decoded",reader.status == .completed,"mean luma change", movement.reduce(0,+)/Double(movement.count),"max",movement.max()!,"seam",diff(first,previous))
    precondition(abs(vd-ad)<0.036 && fps==60 && frame==Int(round(vd*60)) && reader.status == .completed)
    if path.hasSuffix("Touch.mp4"){precondition(frame==360 && size.width==1080 && size.height==1080 && ad==6 && vd==6)}
    if path.contains("Touch") || path.contains("Preview") {
        let thumbnails=AVAssetImageGenerator(asset:asset)
        thumbnails.requestedTimeToleranceBefore = .zero
        thumbnails.requestedTimeToleranceAfter = .zero
        thumbnails.maximumSize=CGSize(width:460,height:460)
        for i in [0,29,46,67,99,123,149,190,206,227,236,259,288,321,336,347,359] where i<frame {
            let (img,_)=try await thumbnails.image(at:CMTime(value:Int64(i),timescale:60))
            try NSBitmapImageRep(cgImage:img).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"bollard/touch/qa/inspect-\(i).png"))
        }
    }
  }
 }
}
