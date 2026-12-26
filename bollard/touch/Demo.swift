import AppKit
import CoreGraphics
import Foundation

// Pack selected clean Cycles frames into a standalone offline touch demo.
// Crop the plain margins, keep 1:1 geometry in the browser's projection.
let src = URL(fileURLWithPath:"bollard/touch",isDirectory:true)
let destination = URL(fileURLWithPath:"exports/bollard/touch",isDirectory:true)
let path = try JSONDecoder().decode([[Double]].self,from:Data(contentsOf:src.appendingPathComponent("track.json")))
let keys = [0,52] + Array(147...226) + Array(stride(from:227,through:261,by:2)) + Array(stride(from:279,through:357,by:2))
var frames = [String:String]()
for index in keys {
    autoreleasepool {
        let url=src.appendingPathComponent(String(format:"frames/%04d.png",index+1))
        let input = CGImageSourceCreateWithURL(url as CFURL,nil)!
        guard let image=CGImageSourceCreateImageAtIndex(input,0,nil),
              let crop=image.cropping(to:CGRect(x:0,y:228,width:1080,height:624)) else { fatalError(url.path) }
        let c=CGContext(data:nil,width:720,height:416,bitsPerComponent:8,bytesPerRow:720*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.interpolationQuality = .high
        c.draw(crop,in:CGRect(x:0,y:0,width:720,height:416))
        let rep=NSBitmapImageRep(cgImage:c.makeImage()!)
        frames[String(index)] = rep.representation(using:.jpeg,properties:[.compressionFactor:0.87])!.base64EncodedString()
    }
}
let positions = path.map{ round(100000*($0[0]-path[0][0])/(path[227][0]-path[0][0])) / 100000 }
func json<T:Encodable>(_ object:T)throws -> String {
    let e=JSONEncoder();e.outputFormatting=[.withoutEscapingSlashes,.sortedKeys]
    return String(decoding:try e.encode(object), as:UTF8.self)
}
let audio=try Data(contentsOf:src.appendingPathComponent("heavy.wav"))
let result=try String(contentsOf:src.appendingPathComponent("demo.html"),encoding:.utf8)
    .replacingOccurrences(of:"__FRAMES__",with:json(frames))
    .replacingOccurrences(of:"__POSITIONS__",with:json(positions))
    .replacingOccurrences(of:"__SOUND__",with:audio.base64EncodedString())
try result.write(to:destination.appendingPathComponent("Touch.html"),atomically:true,encoding:.utf8)
print("Bundled",frames.count,"frames and",result.utf8.count,"bytes")
