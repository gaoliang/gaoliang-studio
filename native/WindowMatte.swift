import SwiftUI
import AVFoundation

// Build one static surround per aspect ratio, independently of the rain clock.
// The cutout is transparent. It clips the movie and keeps rain under the controls.
struct WindowMatte {
    let size:CGSize
    var backdrop="victoria"
    var opening:CGRect {
        let h:Double=size.height>1100 ? 1200:920
        return CGRect(x:60,y:(size.height-h)/2,width:size.width-120,height:h)
    }
    @MainActor func artwork() throws -> CGImage {
        let photo=try picture("assets/\(backdrop).png")
        let controls=try (0...2).map {try picture("exports/weather/control-\($0).png")}
        let frame=opening
        let shape=RoundedRectangle(cornerRadius:44,style:.continuous)
        let content=ZStack {
            ZStack {
                Image(decorative:photo,scale:1).resizable().scaledToFill()
                    .frame(width:size.width,height:size.height)
                    .scaleEffect(1.28).blur(radius:68,opaque:true)
                LinearGradient(colors:[Color(red:0.02,green:0.045,blue:0.115).opacity(0.21),
                                       Color(red:0.03,green:0.048,blue:0.10).opacity(0.37)],
                               startPoint:.top,endPoint:.bottom)
                shape.fill(.black)
                    .frame(width:frame.width,height:frame.height)
                    .shadow(color:.black.opacity(0.52),radius:34,y:19)
                    .shadow(color:.black.opacity(0.32),radius:4,y:2)
                shape.fill(.black).frame(width:frame.width,height:frame.height)
                    .blendMode(.destinationOut)
            }.compositingGroup()
            shape.strokeBorder(LinearGradient(colors:[.white.opacity(0.60),.white.opacity(0.24),.white.opacity(0.13)],
                                              startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1.6)
                .frame(width:frame.width,height:frame.height)
            ForEach(controls.indices,id:\.self) { i in
                Image(decorative:controls[i],scale:1).resizable()
                    .frame(width:24,height:24)
                    .position(x:frame.minX+35+Double(i)*36,y:frame.minY+35)
            }
        }.frame(width:size.width,height:size.height).clipped()
        let renderer=ImageRenderer(content:content)
        renderer.scale=1
        guard let image=renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
        return image
    }
    private func picture(_ path:String) throws -> CGImage {
        let data=try Data(contentsOf:URL(fileURLWithPath:path))
        guard let image=NSBitmapImageRep(data:data)?.cgImage else {throw CocoaError(.fileReadCorruptFile)}
        return image
    }
    @MainActor func attach(to mix:AVMutableVideoComposition) throws {
        let parent=CALayer(),movie=CALayer(),frame=CALayer()
        parent.frame=CGRect(origin:.zero,size:size)
        movie.frame=parent.bounds
        frame.frame=parent.bounds
        frame.contents=try artwork()
        parent.addSublayer(movie)
        parent.addSublayer(frame)
        mix.animationTool=AVVideoCompositionCoreAnimationTool(postProcessingAsVideoLayer:movie,in:parent)
    }
}
