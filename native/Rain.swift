import SwiftUI
import AppKit
import AVFoundation

#if !MOVIE && !WEATHER
@main
struct RainApp: App {
    @StateObject private var sound=Sound()
    var body: some Scene {
        Window("镰仓夜雨", id: "rain") {
            RainWindow(sound:sound).frame(minWidth: 430, minHeight: 370)
        }
        .defaultSize(width: 980, height: 680)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(after:.newItem) {
                Button("导出原生玻璃底图（3∶4）") { DemoExport.start() }
                    .keyboardShortcut("e",modifiers:[.command,.shift])
            }
        }
    }
}

#endif

@MainActor final class Sound: ObservableObject {
    private let player: AVAudioPlayer?
    @Published var start = Date.distantPast
    @Published var press = Date.distantPast
    private var queued = false
    func wipe() {
        press = .now
        if press.timeIntervalSince(start) >= Shower.duration {
            start = press
        } else if !queued {
            queued=true
            let delay=Shower.duration-press.timeIntervalSince(start)
            Task { @MainActor in
                try? await Task.sleep(for:.seconds(delay))
                self.queued=false
                self.start = .now
            }
        }
    }
    #if WEATHER
    #if !MOVIE
    @Published var scene=WeatherScene.frost
    @Published var replay=0
    #endif
    @Published var level=RainLevel.steady
    @Published var automatic=true
    #endif
    @Published var playing = false
    @Published var pressing = false
    init() {
        player = Bundle.main.url(forResource: "rain", withExtension: "wav")
            .flatMap { try? AVAudioPlayer(contentsOf: $0) }
        player?.numberOfLoops = -1
        player?.volume = 0.55
        player?.prepareToPlay()
    }
    func toggle() {
        guard let player else { NSSound.beep(); return }
        if player.isPlaying { player.pause() } else { player.play() }
        playing = player.isPlaying
    }
}

struct RainWindow: View {
    private let playerRadius: CGFloat = Pane.corner
    @ObservedObject var sound:Sound
    var plateOnly=false
    #if MOVIE
    let weather=Shower(), buttonWeather=Shower(button:true)
    let optics=WaterMap(), buttonOptics=WaterMap(width:80)
    #if WEATHER
    let background=NSImage(contentsOfFile:"assets/victoria.png")!
    #else
    private let artwork=NSImage(contentsOfFile:"assets/kamakura-night.svg")!
    private let background=NSImage(contentsOfFile:"assets/kamakura.png")!
    #endif
    #else
    @StateObject var weather = Shower()
    @StateObject var optics = WaterMap()
    @StateObject var buttonWeather = Shower(button:true)
    @StateObject var buttonOptics = WaterMap(width:80)
    #if WEATHER
    let background=NSImage(contentsOf:Bundle.main.url(forResource:"victoria",withExtension:"png")!)!
    #else
    let artwork = NSImage(contentsOf: Bundle.main.url(forResource:"kamakura-night",withExtension:"svg")!)!
    let background = NSImage(contentsOf: Bundle.main.url(forResource: "kamakura", withExtension: "png")!)!
    #endif
    #endif
    #if !WEATHER
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let scale=min(1.36,max(1,(size.width-24)/389))
            let shift=size.height*0.065
            ZStack {
                let street = Image(nsImage: background).resizable().scaledToFill()
                    .frame(width: size.width, height: size.height).clipped()
                // Keep a sharp backdrop for the native glass. Roll off detail
                // and contrast outside the player, independently of crop ratio.
                let span=389*scale
                street
                    .blur(radius:2.65*scale,opaque:true)
                    .saturation(0.76)
                    .overlay {
                        RadialGradient(colors:[.black.opacity(0.20),Color(red:0.015,green:0.037,blue:0.072).opacity(0.53)],
                                       center:UnitPoint(x:0.5,y:0.565),startRadius:0,endRadius:hypot(size.width,size.height)*0.55)
                    }
                street.mask {
                    RadialGradient(stops:[.init(color:.white,location:0),.init(color:.white.opacity(0.34),location:0.54),.init(color:.clear,location:1)],
                                   center:.center,startRadius:span*0.37,endRadius:span*0.87)
                        .frame(width:span*1.8,height:span*1.8)
                        .scaleEffect(x:1,y:0.39)
                        .offset(y:shift)
                }
                // Diffuse the scene behind the wet centre. Leave the perimeter
                // sharp for Liquid Glass to refract, including the rounded ends.
                let centre = CGSize(width:-46.5*scale, height:shift)
                street
                    .offset(x:-centre.width,y:-centre.height)
                    .frame(width:296*scale,height:80*scale).clipped()
                    .blur(radius:8*scale)
                    .mask {
                        RoundedRectangle(cornerRadius:playerRadius*scale)
                            .inset(by:10*scale).blur(radius:4*scale)
                    }
                    .opacity(0.8)
                    .offset(centre)
                    .allowsHitTesting(false).accessibilityHidden(true)
                if !plateOnly {
                    TimelineView(.animation(minimumInterval:1.0/60)) { tick in
                        let shower=StreetRain(size:size,time:tick.date.timeIntervalSinceReferenceDate)
                        Canvas { ctx,_ in shower.draw(&ctx) }.opacity(0.73)
                    }.allowsHitTesting(false).accessibilityHidden(true)
                }
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 13) {
                        face().opacity(0.001)
                            .glassEffect(.clear, in: .rect(cornerRadius: playerRadius))
                        Button(action:sound.wipe) {
                            wiperIcon.opacity(0.001).contentShape(Circle())
                        }
                        .buttonStyle(WiperButton(pressing:$sound.pressing))
                        .accessibilityLabel("雨刮器").help("刮掉播放器上的雨水 · W")
                        .keyboardShortcut("w", modifiers: [])
                    }.foregroundStyle(.white)
                }
                // The GlassEffectContainer collects and recomposites its children.
                // Keep two independent, transparent water surfaces above the native glass.
                .overlay(alignment: .leading) {
                    if !plateOnly {
                        TimelineView(.animation(minimumInterval: 1.0 / 60)) { timeline in
                            controls(timeline.date,size,scale,shift,sound.pressing ? 0.92:1)
                        }
                        .frame(width:389,height:80)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
                .scaleEffect(scale)
                .offset(y:shift)
                // The near rain is above the native material, the album and the blades.
                if !plateOnly {
                    TimelineView(.animation(minimumInterval:1.0/60)) { tick in
                        foreground(tick.date,size,scale,shift,sound.pressing ? 0.92:1)
                    }.allowsHitTesting(false).accessibilityHidden(true)
                }
            }.preferredColorScheme(.dark)
        }
        .ignoresSafeArea()
    }

    private func controls(_ date:Date,_ size:CGSize,_ scale:CGFloat,_ shift:CGFloat,_ press:Double) -> some View {
        HStack(spacing:13) {
            surface(date,window:size,scale:scale,shift:shift)
                .frame(width:296,height:80)
                .clipShape(.rect(cornerRadius:playerRadius))
            ZStack {
                glint(date)
                buttonSurface(date)
            }
            .frame(width:80,height:80).clipShape(Circle())
            .scaleEffect(press)
            .animation(.spring(duration:0.32,bounce:0.32),value:sound.pressing)
        }
    }

    private func foreground(_ date:Date,_ size:CGSize,_ scale:CGFloat,_ shift:CGFloat,_ press:Double,fps:Double=60) -> some View {
        let shower=StreetRain(size:size,time:date.timeIntervalSinceReferenceDate)
        let hits=weather.impacts, buttonHits=buttonWeather.impacts
        let rim=weather.runoff, buttonRim=buttonWeather.runoff
        let streetImage=Image(nsImage:background)
        let drops=rim.fallingLenses(street:streetImage,fps:fps)
        let buttonDrops=buttonRim.fallingLenses(street:streetImage,fps:fps)
        return Canvas { ctx,_ in
            shower.draw(&ctx,foreground:true)
            ctx.translateBy(x:size.width/2-194.5*scale,y:size.height/2+shift-40*scale)
            ctx.scaleBy(x:scale,y:scale)
            for drop in drops {ctx.draw(drop.image,in:drop.rect)}
            rim.draw(ctx,street:streetImage)
            shower.drawImpacts(hits,in:&ctx)
            ctx.translateBy(x:309,y:0)
            for drop in buttonDrops {ctx.draw(drop.image,in:drop.rect)}
            buttonRim.draw(ctx,street:streetImage,press:press)
            shower.drawImpacts(buttonHits,in:&ctx)
        }
    }

    #if MOVIE
    func sample(_ date:Date,plate:CGImage,press:Double,fps:Double) -> some View {
        let size=CGSize(width:648,height:864),scale=1.36,shift=size.height*0.065
        let time=date.timeIntervalSinceReferenceDate
        weather.advance(time,max(0,date.timeIntervalSince(sound.start)))
        buttonWeather.advance(time,max(0,date.timeIntervalSince(sound.press)))
        let rain=StreetRain(size:size,time:time)
        return ZStack {
            Image(decorative:plate,scale:2)
            Canvas { ctx,_ in
                // The glass is already baked into the plate. Rear streaks are
                // visible outside the glass and through freshly swept areas.
                let x=size.width/2-194.5*scale,y=size.height/2+shift-40*scale
                var glass=Path(roundedRect:CGRect(x:x,y:y,width:296*scale,height:80*scale),cornerRadius:34*scale)
                glass.addEllipse(in:CGRect(x:x+309*scale,y:y,width:80*scale,height:80*scale))
                ctx.clip(to:glass,options:.inverse)
                rain.draw(&ctx)
            }.opacity(0.73)
            controls(date,size,scale,shift,press).scaleEffect(scale).offset(y:shift)
            foreground(date,size,scale,shift,press,fps:fps)
        }.frame(width:size.width,height:size.height).environment(\.colorScheme,.dark)
    }
    #endif

    #endif

    func glint(_ date:Date) -> some View {
        let age=max(0,date.timeIntervalSince(max(sound.start,sound.press)))
        let level=min(1,max(0,(Shower.duration-age)/0.4))*(0.58+0.42*max(0,1-age/0.55))
        let progress=min(1,age/Shower.duration)
        let hotspot=UnitPoint(x:0.21+0.56*sin(progress*Double.pi),y:0.12)
        return Circle()
            .fill(RadialGradient(colors:[.white.opacity(0.84),Color(red:0.4,green:0.8,blue:1).opacity(0.46),.clear],center:hotspot,startRadius:0,endRadius:72))
            .overlay(Circle().strokeBorder(LinearGradient(colors:[.white,.white.opacity(0.1),.white.opacity(0.78)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1.15))
            .opacity(level)
    }

    var wiperIcon: some View {
        Image(systemName:"windshield.front.and.wiper")
            .font(.system(size:29,weight:.medium)).foregroundStyle(.white)
            .shadow(color:.black.opacity(0.42),radius:1.6,y:0.75)
            .frame(width:80,height:80)
    }
    func buttonSurface(_ date:Date) -> some View {
        buttonOptics.update(0,face:wiperIcon.blur(radius:0),wet:wiperIcon.blur(radius:0.93))
        buttonWeather.advance(date.timeIntervalSinceReferenceDate,max(0,date.timeIntervalSince(sound.press)))
        return Image(decorative:buttonOptics.render(buttonWeather,track:buttonWeather.contact.mask()),scale:3).resizable()
    }
    #if !WEATHER
    private func face(wet:Bool=false) -> some View {
        HStack(spacing: 15) {
            Image(nsImage: artwork).resizable().scaledToFill()
                .frame(width: 54, height: 54)
                .blur(radius:wet ? 1.85:0)
                .clipShape(.rect(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius:13).strokeBorder(.white.opacity(wet ? 0.38:0.72),lineWidth:0.85))
                .shadow(color:.black.opacity(0.55),radius:3,y:1.5)
            VStack(alignment: .leading, spacing: 4) {
                Text("镰仓夜雨").font(.system(size: 18, weight: .semibold))
                Text(sound.playing ? "雨声 · 播放中" : "雨声 · 已暂停")
                    .font(.system(size: 13,weight:.medium)).foregroundStyle(.white.opacity(0.9))
            }.frame(width: 128,alignment: .leading)
            .shadow(color:.black.opacity(0.56),radius:1.6,y:0.75)
            .blur(radius:wet ? 1.05:0)
            Button(action: sound.toggle) {
                Image(systemName: sound.playing ? "pause.fill" : "play.fill")
                    .shadow(color:.black.opacity(0.5),radius:1.6,y:0.75)
                    .blur(radius:wet ? 0.95:0)
                    .font(.system(size: 26)).frame(width: 52,height: 52)
                    .contentShape(Rectangle())
            }.accessibilityLabel(sound.playing ? "暂停" : "播放")
            .keyboardShortcut(.space, modifiers: [])
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.leading,14).padding(.trailing,18).frame(width:296,height:80)
        .environment(\.colorScheme,.dark)
    }
    // Keep the real controls in the glass for hit testing and accessibility.
    // Only re-rasterize the foreground when its text or symbols change.
    private func surface(_ date:Date,window:CGSize,scale:CGFloat,shift:CGFloat) -> some View {
        optics.update(sound.playing ? 1:0,face:face(),wet:face(wet:true))
        weather.advance(date.timeIntervalSinceReferenceDate,max(0,date.timeIntervalSince(sound.start)))
        let arms=weather.blades, angle=weather.angle
        let track=weather.sweep?.mask()
        let image=optics.render(weather,track:track)
        let rain=StreetRain(size:window,time:date.timeIntervalSinceReferenceDate)
        let factor=max(window.width/background.size.width,window.height/background.size.height)/scale
        let width=background.size.width*factor, height=background.size.height*factor
        let scene=CGRect(x:194.5-width/2,y:40-shift/scale-height/2,width:width,height:height)
        let photo=Image(nsImage:background)
        return Canvas { ctx,size in
            let bounds=CGRect(origin:.zero,size:size)
            if let track {
                var detail=ctx
                detail.clipToLayer { mask in
                    mask.addFilter(.blur(radius:0.7))
                    mask.draw(Image(decorative:track,scale:2),in:bounds)
                }
                // Composite the moving rain and the street together, preserving
                // the native glass glints around the player's curved edges.
                detail.opacity=0.94
                detail.drawLayer { layer in
                    layer.draw(photo,in:scene)
                    layer.translateBy(x:194.5-window.width/(2*scale),y:40-(window.height/2+shift)/scale)
                    layer.scaleBy(x:1/scale,y:1/scale)
                    rain.draw(&layer)
                }
            }
            ctx.draw(Image(decorative:image,scale:3),in:bounds)
            for arm in arms { drawArm(ctx,arm:arm,angle:angle) }
        }
    }
    #endif
}

// A sprung metal arm holds a tapered beam with a separate rubber contact edge.
func drawArm(_ context:GraphicsContext,arm:Blade,angle:Double) {
    var c=context
    c.translateBy(x:arm.x,y:Blade.y)
    c.rotate(by:.radians(angle))
    func line(_ pts:[CGPoint],_ shade:Double,_ width:CGFloat,_ opacity:Double=1) {
        var p=Path()
        p.addLines(pts)
        c.stroke(p,with:.color(Color(white:shade,opacity:opacity)),style:StrokeStyle(lineWidth:width,lineCap:.round,lineJoin:.round))
    }
    let tip = -Blade.outer
    let rubber=[CGPoint(x:0,y:tip),CGPoint(x:0,y:-Blade.inner)]
    line(rubber,0,4,0.23)
    line(rubber,0.035,1.65)
    var beam=Path()
    beam.move(to:.init(x:-0.6,y:tip+1))
    beam.addQuadCurve(to:.init(x:-0.6,y:-9),control:.init(x:-3.9,y:-40))
    c.stroke(beam,with:.color(Color(white:0.12)),lineWidth:1.35)
    c.translateBy(x:-0.5,y:0)
    c.stroke(beam,with:.color(Color(white:0.59)),lineWidth:0.38)
    c.translateBy(x:0.5,y:0)
    let lever=[CGPoint.zero,CGPoint(x:-4.0,y:-13),CGPoint(x:-4.8,y:-32),CGPoint(x:-2.2,y:-40)]
    line(lever,0.035,2.4)
    line(lever,0.21,1.46)
    line(lever.map{CGPoint(x:$0.x-0.6,y:$0.y)},0.55,0.35)
    line([.zero,.init(x:-3.7,y:-12)],0.09,3.55)
    line([.init(x:-1,y:-1),.init(x:-4.4,y:-11)],0.47,0.55)
    line([.init(x:-2,y:-37),.init(x:-2,y:-43)],0.055,3.4)
    line([.init(x:-2.75,y:-37),.init(x:-2.75,y:-43)],0.54,0.48)
    for (r,shade) in [(2.85,0.04),(2.15,0.29),(1.63,0.10)] {
        c.fill(Path(ellipseIn:.init(x:-r,y:-r,width:2*r,height:2*r)),with:.color(Color(white:shade)))
    }
}

struct WiperButton: ButtonStyle {
    @Binding var pressing:Bool
    func makeBody(configuration:Configuration) -> some View {
        configuration.label
            .glassEffect(.clear.interactive(),in:Circle())
            .overlay(Circle().fill(.white.opacity(configuration.isPressed ? 0.32:0)).allowsHitTesting(false))
            .onChange(of:configuration.isPressed) { _,value in pressing=value }
            .scaleEffect(configuration.isPressed ? 0.92:1)
            .animation(.spring(duration:0.32,bounce:0.32),value:configuration.isPressed)
    }
}
