import AVFoundation
import AppKit

private func time(_ t:Double) -> CMTime { CMTime(seconds:t,preferredTimescale:600) }

@main struct Loop {
    @MainActor static func main() async throws {
        let args=CommandLine.arguments
        guard args.count==4 else { print("Loop <take.mov> <rain.wav> <folder>");return }
        let raw=AVURLAsset(url:URL(fileURLWithPath:args[1]))
        let sound=AVURLAsset(url:URL(fileURLWithPath:args[2]))
        let directory=URL(fileURLWithPath:args[3])
        let source=try await raw.loadTracks(withMediaType:.video)[0]
        let audio=try await sound.loadTracks(withMediaType:.audio)[0]
        let input=try await source.load(.naturalSize)
        let fps=try await source.load(.nominalFrameRate)
        let rate:CMTimeScale=abs(fps-120)<0.01 ? 120:(abs(fps-60)<0.01 ? 60:30)
        let suffix=rate==30 ? "loop":"\(rate)fps"
        let weather=ProcessInfo.processInfo.environment["WEATHER"]=="1"
        let windowed=weather && ProcessInfo.processInfo.environment["WINDOWED"]=="1"
        let scene=ProcessInfo.processInfo.environment["GLASS_SCENE"]
        let pane=scene=="Tokyo" || scene=="Paris"
        let name=pane ? (scene!+"-Mac"):weather ? (windowed ? "Victoria-Mac":"Victoria"):"Kamakura"
        let crop=weather ? 0.5:0.65
        let comp=AVMutableComposition()
        let main=comp.addMutableTrack(withMediaType:.video,preferredTrackID:kCMPersistentTrackID_Invalid)!
        let dissolve=comp.addMutableTrack(withMediaType:.video,preferredTrackID:kCMPersistentTrackID_Invalid)!
        let bed=comp.addMutableTrack(withMediaType:.audio,preferredTrackID:kCMPersistentTrackID_Invalid)!
        // The last blended frame leads directly into the opening frame at 0.70s.
        let start=time(pane ? 0:0.7),duration=time(11.2),fade=time(0.45)
        try main.insertTimeRange(CMTimeRange(start:start,duration:duration),of:source,at:.zero)
        if !pane {try dissolve.insertTimeRange(CMTimeRange(start:start-fade,duration:fade),of:source,at:duration-fade)}
        try bed.insertTimeRange(CMTimeRange(start:.zero,duration:duration),of:audio,at:.zero)
        for (ratio,h) in [("3x4",1440),("1x1",1080)] {
            let destination=directory.appendingPathComponent("\(name)-\(ratio)-\(suffix).mp4")
            let size=CGSize(width:1080,height:h)
            let surround=WindowMatte(size:size,backdrop:pane ? (scene=="Tokyo" ? "tokyo":"mist"):"victoria")
            let scale=(windowed ? surround.opening.width+2:size.width)/input.width
            let transform=CGAffineTransform(a:scale,b:0,c:0,d:scale,tx:(size.width-input.width*scale)/2,ty:(size.height-input.height*scale)*crop)
            let bottom=AVMutableVideoCompositionLayerInstruction(assetTrack:main)
            let top=AVMutableVideoCompositionLayerInstruction(assetTrack:dissolve)
            bottom.setTransform(transform,at:.zero)
            top.setTransform(transform,at:.zero)
            top.setOpacityRamp(fromStartOpacity:0,toEndOpacity:1,timeRange:CMTimeRange(start:duration-fade,duration:fade))
            let pass=AVMutableVideoCompositionInstruction()
            pass.timeRange=CMTimeRange(start:.zero,duration:duration)
            pass.layerInstructions=pane ? [bottom]:[top,bottom]
            let mix=AVMutableVideoComposition()
            mix.renderSize=size
            mix.frameDuration=CMTime(value:1,timescale:rate)
            mix.instructions=[pass]
            if windowed {try surround.attach(to:mix)}
            let session=AVAssetExportSession(asset:comp,presetName:AVAssetExportPresetHighestQuality)!
            session.videoComposition=mix
            session.timeRange=pass.timeRange
            session.shouldOptimizeForNetworkUse=true
            try await session.export(to:destination,as:.mp4)
            print(destination.path)
        }
    }
}
