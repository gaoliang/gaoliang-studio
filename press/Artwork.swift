import AppKit
import Metal

// All dimensions in points, y increasing down the page. The printed artwork
// is independent of the lighting, curl and shadows applied to the sheet.
private func color(_ rgb: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(deviceRed: CGFloat((rgb >> 16) & 255)/255,
            green: CGFloat((rgb >> 8) & 255)/255, blue: CGFloat(rgb & 255)/255, alpha: alpha)
}
private let ink = 0x262522
private func rect(_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat,_ r: CGFloat,
                  _ rgb: Int,_ alpha: CGFloat = 1) {
    color(rgb,alpha).setFill()
    NSBezierPath(roundedRect: .init(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r).fill()
}
private func finish(_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat,_ r: CGFloat,
                    _ stops:[Int], horizontal:Bool = false) {
    let path = NSBezierPath(roundedRect:.init(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r)
    NSGradient(colors:stops.map{color($0)})!.draw(in:path,angle:horizontal ? 0:90)
}
private func printLine(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,
                       _ fontName:String = "Menlo", align:CGFloat = 0, kern:CGFloat = 0, rgb:Int = ink) {
    let font = NSFont(name:fontName,size:size) ?? NSFont.monospacedSystemFont(ofSize:size,weight:.medium)
    let attrs: [NSAttributedString.Key:Any] = [.font:font,.foregroundColor:color(rgb),.kern:kern]
    let s = NSAttributedString(string:text,attributes:attrs)
    s.draw(at:.init(x:x-align*s.size().width,y:y-s.size().height/2))
}
private func bars(_ x:CGFloat,_ y:CGFloat,_ factor:CGFloat,_ rgb:Int) {
    let c = NSGraphicsContext.current!.cgContext
    c.saveGState()
    c.translateBy(x:x,y:y)
    c.concatenate(.init(a:factor,b:0,c:-0.32*factor,d:factor,tx:0,ty:0))
    for i in 0..<3 {rect(CGFloat(i)*5,0,3.5,10,0.4,rgb)}
    c.restoreGState()
}

enum Art {
    // Brushed housing, countersunk feed key, dark roller and stainless tear bar.
    static func printer() {
        finish(1,2,358,77,17,[0xadb0b3,0x818488,0x515358,0x404144])
        finish(1,0,358,77,17,[0xffffff,0xe4e6e9,0xc2c4c8,0xa0a3a6,0x78797b])
        finish(2,1,356,73,15,[0xfcfcfb,0xc7c9cc,0xd5d6d8,0xb3b5b8,0xe3e5e6], horizontal:true)
        finish(3.5,1,353,71,14,[0xffffff,0xeeeeef,0xe4e4e5,0xdedee0,0xd4d5d8,0xc0c1c4,0xa9aaae])
        rect(18,2,324,0.8,0,0xffffff,0.95)
        bars(27,19.6,1.12,0xf8f8fa); bars(27,19,1.12,0x343538)
        printLine("Token Press",50,25.5,13.5,"HelveticaNeue-Bold",kern:-0.42,rgb:0xffffff)
        printLine("Token Press",50,24.7,13.5,"HelveticaNeue-Bold",kern:-0.42,rgb:0x353537)
        for i in 0..<12 {
            let x = CGFloat(i)*4.35+152
            rect(x,19.7,1.9,11.5,1,0xf9f9fa)
            rect(x,18.9,1.9,11.5,1,0x76777b)
            rect(x+0.25,19.2,1.4,9.5,0.7,0x4c4e50)
        }
        printLine("TP–01",246,24.8,10,"Menlo-Bold",kern:0.45,rgb:0x636467)
        finish(285,20.2,9,9,4.5,[0x7e7f80,0xededef,0xffffff])
        rect(285.9,21.1,7.2,7.2,3.6,0x18342a)
        finish(302,11,36,27.5,8,[0x959594,0xc4c4c6,0xffffff])
        rect(303,12,34,24.8,7.2,0x434142)
        finish(304.6,13.2,30.8,22.4,6,[0xffaf72,0xe55213,0xb2380a,0x842908])
        finish(305.2,13.5,29.6,19.2,5.5,[0xffb36d,0xff7731,0xff641e,0xf2540e])
        for i in 0..<3 {
            rect(314.3,19.5+CGFloat(i)*3.5,11.4,1.45,0.7,0xff9b5a)
            rect(314.3,19+CGFloat(i)*3.5,11.4,1.17,0.58,0xae390e)
        }
        finish(18,45,324,19.3,8.9,[0x858689,0xe1e3e5,0xfafafc])
        finish(19,46,322,16.5,8,[0x38383b,0x141416,0x343437])
        rect(22,48,316,11.8,5.8,0x0c0d0f)
        for x in stride(from:27,through:333,by:3){rect(CGFloat(x),51,1.2,7,0.5,0x26272a)}
        finish(34,48.6,292,3.5,1,[0x77777c,0x3b3b3d,0x1b1b1c])
        for x in stride(from:36,through:322,by:3){
            let tooth=NSBezierPath()
            tooth.move(to:.init(x:x,y:51));tooth.line(to:.init(x:CGFloat(x)+1.5,y:53))
            tooth.line(to:.init(x:x+3,y:51));tooth.close()
            color(0x777678).setFill();tooth.fill()
        }
    }

    static func sample() {
        rect(0,0,280,428,0,0xfffefb)
        // A tiny thermal dot-matrix shopping bag.
        let pixel = ["000011110000","000100001000","000100001000","011111111110",
                     "011111111110","011011110110","011011110110","011111111110",
                     "011011110110","011100001110","011111111110","111111111111"]
        for (row,str) in pixel.enumerated(){
            for (col,c) in str.enumerated() where c=="1"{
                rect(44+CGFloat(col)*2.59,34+CGFloat(row)*2.59,2.63,2.63,0,ink)
            }
        }
        printLine("TOKEN MART",83,51,28,"HelveticaNeue-CondensedBlack",kern:0.2)
        printLine("算  力  便  利  店",140,82,12,"PingFangSC-Semibold",align:0.5,kern:2)
        func rule(_ y:CGFloat) {
            for x in stride(from:20,through:257,by:6){rect(CGFloat(x),y,3.85,1.05,0,0x484742)}
        }
        func pair(_ a:String,_ b:String,_ y:CGFloat){
            printLine(a,21,y,12,"Menlo")
            printLine(b,259,y,12,"Menlo",align:1)
        }
        rule(100)
        pair("20 DEC 2026","22:18  #0042",118)
        pair("CODEX","GPT-6.3 ASTRA",137)
        rule(153)
        func row(_ name:String,_ count:String,_ amount:String,_ y:CGFloat,header:Bool=false){
            let font=header ? "Menlo-Bold":"Menlo", s:CGFloat=header ? 11.5:13
            printLine(name,21,y,s,font)
            printLine(count,184,y,s,font,align:1)
            printLine(amount,259,y,s,font,align:1)
        }
        row("ITEM","TOKENS","USD",171,header:true)
        row("Input","240,000","1.92",194)
        row("Cached","750,000","0.30",215)
        row("Output","16,000","0.64",236)
        rule(253)
        printLine("TOTAL",21,281,22,"Menlo-Bold",kern:-1)
        printLine("$2.86",259,280,30,"Menlo-Bold",align:1,kern:-1.6)
        rect(21,304,238,1.15,0,ink);rect(21,307,238,0.65,0,ink)
        // Decorative barcode, fixed artwork without any identifier from the user.
        let code = "2112141211421312223222111131411141313111231222313113212321212114121211422331112"
        var x:CGFloat=25
        let barScale=173.0/CGFloat(code.reduce(0){$0+Int(String($1))!})
        for (n,c) in code.enumerated(){
            let w=CGFloat(Int(String(c))!)*barScale
            if n%2==0{rect(x,331,w,33,0,0x242320)}
            x+=w
        }
        printLine("0 0 0 4 2   1 0 0 6 0 0 0",111.5,374,10.2,"Menlo",align:0.5)
        printLine("✳  THANK YOU  ✳",140,397,11.5,"Menlo-Bold",align:0.5,kern:1.2)
        let cg=NSGraphicsContext.current!.cgContext
        cg.saveGState();cg.translateBy(x:230,y:342);cg.rotate(by:-0.205)
        let red=0xc74224
        color(red).setStroke()
        let stamp=NSBezierPath(roundedRect:.init(x:-31,y:-14,width:62,height:28),xRadius:3,yRadius:3)
        stamp.lineWidth=1.65;stamp.stroke()
        printLine("样 票",0,-0.6,16.7,"PingFangSC-Semibold",align:0.5,kern:1,rgb:red)
        cg.restoreGState()
    }
    static func texture(_ device:MTLDevice, w:Int,h:Int,draw:()->Void) -> MTLTexture {
        let W=w*3,H=h*3
        let cg=CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:W*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        cg.translateBy(x:0,y:CGFloat(H));cg.scaleBy(x:3,y:-3)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(cgContext:cg,flipped:true)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        let texture=device.makeTexture(descriptor:.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:W,height:H,mipmapped:false))!
        texture.replace(region:MTLRegionMake2D(0,0,W,H),mipmapLevel:0,withBytes:cg.data!,bytesPerRow:W*4)
        return texture
    }
}
