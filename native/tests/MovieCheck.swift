import AVFoundation
import Foundation

// Measure quick brightness reversals in the glass area while the wipers
// are parked. Compare at the same 1/30s spacing for 30, 60 and 120 fps videos.
// Motion can also produce reversals, so this is a proxy, not a perceptual score.
private struct Flicker {
    var a=[UInt8](), b=[UInt8]()
    var reversals=0, pixels=0
    mutating func push(_ c:[UInt8],time:Double) {
        if !a.isEmpty && ((2.3...5.54).contains(time) || (7.8...10.65).contains(time)) {
            for i in c.indices {
                let d=Int(b[i])-Int(a[i]),e=Int(b[i])-Int(c[i])
                if (d>20 && e>20) || (d < -20 && e < -20) {reversals+=1}
            }
            pixels+=c.count
        }
        a=b;b=c
    }
    var ppm:Double {Double(reversals)*1e6/Double(max(1,pixels))}
}

@main struct MovieCheck {
    static func main() async throws {
        for file in CommandLine.arguments.dropFirst() {
            let asset=AVURLAsset(url:URL(fileURLWithPath:file))
            let track=try await asset.loadTracks(withMediaType:.video)[0]
            let sound=try await asset.loadTracks(withMediaType:.audio)[0]
            let fps=Int(try await track.load(.nominalFrameRate).rounded())
            precondition([30,60,120].contains(fps))
            if file.hasSuffix("fps.mp4") {
                precondition(file.hasSuffix("-\(fps)fps.mp4"),"exported rate differs from requested rate")
            }
            let length=try await sound.load(.timeRange).duration.seconds
            let name=URL(fileURLWithPath:file).lastPathComponent
            let weather=name.hasPrefix("Victoria-")
            let season=name.hasPrefix("Tokyo-") || name.hasPrefix("Paris-")
            let reader=try AVAssetReader(asset:asset)
            let out=AVAssetReaderTrackOutput(track:track,outputSettings:[
                kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange])
            reader.add(out)
            precondition(reader.startReading())
            var frame=0,previous=[UInt8](),first=[UInt8](),changes=[Double]()
            var flicker=Flicker(),native=Flicker()
            func delta(_ p:[UInt8],_ q:[UInt8]) -> Double {
                var sum=0
                for i in p.indices {sum+=abs(Int(p[i])-Int(q[i]))}
                return Double(sum)/Double(p.count)
            }
            while let sample=out.copyNextSampleBuffer(),let buffer=sample.imageBuffer {
                let t=sample.presentationTimeStamp.seconds
                precondition(abs(t-Double(frame)/Double(fps))<0.0001,"uneven timing")
                CVPixelBufferLockBaseAddress(buffer,.readOnly)
                defer {CVPixelBufferUnlockBaseAddress(buffer,.readOnly)}
                let stride=CVPixelBufferGetBytesPerRowOfPlane(buffer,0)
                let ptr=CVPixelBufferGetBaseAddressOfPlane(buffer,0)!.assumingMemoryBound(to:UInt8.self)
                let height=CVPixelBufferGetHeight(buffer)
                precondition(CVPixelBufferGetWidth(buffer)==1080 && (height==1080 || height==1440))
                let y0=weather ? height/2-89:(height==1440 ? 814:580)
                var region=[UInt8](),whole=[UInt8]()
                region.reserveCapacity(130000)
                if season {
                    let middle=height/2-(name.hasPrefix("Tokyo-") ? 44:0)
                    let span=name.hasPrefix("Tokyo-") ? 149:247
                    for y in Swift.stride(from:middle-span,to:middle+span,by:2) {
                        for x in 177...902 {region.append(ptr[y*stride+x])}
                    }
                } else if weather {
                    for y in Swift.stride(from:y0-145,to:y0+145,by:2) {
                        for x in 130...950 { region.append(ptr[y*stride+x]) }
                    }
                    for y in y0+240...y0+320 {
                        for x in 500...580 { region.append(ptr[y*stride+x]) }
                    }
                } else {
                    for y in y0-76..<y0+76 {
                        for x in 115...744 { region.append(ptr[y*stride+x]) }
                        for x in 808...970 { region.append(ptr[y*stride+x]) }
                    }
                }
                native.push(region,time:t)
                if frame%(fps/30)==0 { flicker.push(region,time:t) }
                for y in Swift.stride(from:0,to:height,by:5) {
                    for x in Swift.stride(from:0,to:1080,by:5) {whole.append(ptr[y*stride+x])}
                }
                if frame==0 {first=whole} else {changes.append(delta(whole,previous))}
                previous=whole
                frame+=1
            }
            precondition(reader.status == .completed && frame==Int((11.2*Double(fps)).rounded()))
            precondition(abs(length-11.2)<0.002 && changes.min()!>0.01)
            print(file,fps,"fps",frame,"frames, audio",length,"s")
            print("luma change min / median / max / join",changes.min()!,changes.sorted()[frame/2],changes.max()!,delta(first,previous))
            print("reversals per million samples at 30 Hz / native",flicker.ppm,native.ppm)
        }
    }
}
