import SwiftUI
import AppKit

enum RainLevel:Int,CaseIterable {
    case drizzle,steady,downpour
    var name:String { ["小雨","中雨","大雨"][rawValue] }
    var icon:String { ["cloud.drizzle.fill","cloud.rain.fill","cloud.heavyrain.fill"][rawValue] }
    var intensity:Double { [0.52,1.0,1.62][rawValue] }
    var interval:Double { [8.3,5.6,3.4][rawValue] }
    var next:RainLevel { Self.allCases[(rawValue+1)%Self.allCases.count] }
}

#if !MOVIE
@main struct WeatherApp:App {
    @StateObject private var sound=Sound()
    var body:some Scene {
        Window("天气之窗",id:"weather-window") {
            Group {
                if sound.scene == .rain {RainWindow(sound:sound)}
                else {SeasonWindow(scene:sound.scene,sound:sound).id(sound.scene)}
            }.frame(minWidth:370,minHeight:440)
                .background(WeatherTitleBar())
        }
        .windowStyle(.titleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width:600,height:800)
        .commands {
            CommandMenu("天气") {
                Button("东京 · 玻璃除霜") {sound.scene = .frost}.keyboardShortcut("f",modifiers:[])
                Button("巴黎 · 雾面写字") {sound.scene = .fog}.keyboardShortcut("g",modifiers:[])
                Button("维港 · 双雨刮") {sound.scene = .rain}.keyboardShortcut("r",modifiers:[])
                if sound.scene != .rain {
                    Button("重新演示") {sound.replay+=1}.keyboardShortcut("w",modifiers:[])
                }
                Divider()
                ForEach(RainLevel.allCases,id:\.rawValue) { level in
                    Button(level.name) { sound.scene = .rain; sound.level=level }
                        .keyboardShortcut(KeyEquivalent(Character(String(level.rawValue+1))),modifiers:[])
                }
                Divider()
                Toggle(sound.scene == .rain ? "自动雨刮":"自动演示",isOn:$sound.automatic).keyboardShortcut(.space,modifiers:[])
                Button(sound.playing ? "关闭雨声":"开启雨声") {sound.toggle()}.keyboardShortcut("s",modifiers:[])
                Divider()
                Button("导出窗口控制按钮") {WindowControls.export()}
                    .keyboardShortcut("b",modifiers:[.command,.shift])
                Button("导出当前场景玻璃底图") { DemoExport.start(scene:sound.scene) }
                    .keyboardShortcut("e",modifiers:[.command,.shift])
            }
        }
    }
}
#endif

// Keep the composition stable through full screen, square and portrait crops.
private struct Layout {
    let size:CGSize
    let scale:Double
    let card,button:CGRect
    var buttonScale:Double {button.width/80}
    init(_ size:CGSize) {
        self.size=size
        let k=min(size.width*0.816/296,size.height*0.54/176,2.5)
        scale=k
        let mid=size.height/2-k*30
        card=CGRect(x:size.width/2-148*k,y:mid-Pane.height*k/2,width:296*k,height:Pane.height*k)
        button=CGRect(x:size.width/2-21*k,y:card.maxY+15*k,width:42*k,height:42*k)
    }
}

extension RainWindow {
    var body:some View {
        GeometryReader { proxy in
            let layout=Layout(proxy.size)
            ZStack {
                harbour(layout)
                if !plateOnly {
                    TimelineView(.animation(minimumInterval:1/60.0)) { tick in
                        rearRain(tick.date,layout,maskGlass:false)
                    }.allowsHitTesting(false)
                }
                Button {sound.level=sound.level.next} label:{
                    Color.clear.frame(width:layout.card.width,height:layout.card.height)
                        .contentShape(.rect(cornerRadius:Pane.corner*layout.scale))
                }
                .buttonStyle(.plain)
                .glassEffect(.clear,in:.rect(cornerRadius:Pane.corner*layout.scale))
                .position(x:layout.card.midX,y:layout.card.midY)
                .accessibilityLabel("香港，23 度，"+sound.level.name+"，切换雨量")
                Button(action:sound.wipe) {
                    Color.clear.frame(width:layout.button.width,height:layout.button.height)
                        .contentShape(Circle())
                }
                .buttonStyle(WiperButton(pressing:$sound.pressing))
                .position(x:layout.button.midX,y:layout.button.midY)
                .keyboardShortcut("w",modifiers:[])
                .accessibilityLabel("雨刮器")
                if !plateOnly {
                    TimelineView(.animation(minimumInterval:1/60.0)) { tick in
                        layers(tick.date,layout,press:sound.pressing ? 0.92:1,fps:60)
                    }.allowsHitTesting(false).accessibilityHidden(true)
                }
            }.clipped()
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .task(id:sound.automatic ? sound.level.rawValue : -1) {
            guard sound.automatic && !plateOnly else {return}
            do {
                try await Task.sleep(for:.seconds(1.1))
                while !Task.isCancelled {
                    let wait=sound.level.interval-Date.now.timeIntervalSince(sound.start)
                    if wait<=0 {sound.wipe()}
                    try await Task.sleep(for:.seconds(wait>0 ? max(0.05,wait):sound.level.interval))
                }
            } catch {}
        }
    }

    private func harbour(_ l:Layout) -> some View {
        let k=l.scale
        let photo=Image(nsImage:background).resizable().scaledToFill()
            .frame(width:l.size.width,height:l.size.height).clipped()
        return ZStack {
            photo.blur(radius:1.04*k,opaque:true)
                .overlay {
                    RadialGradient(colors:[.black.opacity(0.16),Color(red:0.01,green:0.038,blue:0.09).opacity(0.48)],
                                   center:.center,startRadius:l.card.width*0.22,endRadius:l.size.height*0.72)
                }
            // Keep detail just inside the glass rim for macOS refraction.
            photo.mask {
                RoundedRectangle(cornerRadius:Pane.corner*k)
                    .frame(width:l.card.width+14*k,height:l.card.height+14*k)
                    .position(x:l.card.midX,y:l.card.midY).blur(radius:9*k)
            }.opacity(0.75)
            photo.blur(radius:k*8,opaque:true).overlay(Color(red:0.035,green:0.10,blue:0.19).opacity(0.29))
                .mask {
                    RoundedRectangle(cornerRadius:(Pane.corner-6)*k)
                        .frame(width:l.card.width-14*k,height:l.card.height-14*k)
                        .position(x:l.card.midX,y:l.card.midY).blur(radius:k*4.8)
                }
        }
    }

    private func reading(wet:Bool) -> some View {
        ZStack(alignment:.topLeading) {
            Color.clear
            HStack(spacing:5) {
                Text("香港").font(.system(size:17,weight:.semibold))
                Image(systemName:"location.fill").font(.system(size:11,weight:.semibold))
            }.blur(radius:wet ? 0.48:0).position(x:49,y:26)
            Text("23°").font(.system(size:61,weight:.light)).tracking(-2.6)
                .blur(radius:wet ? 1.34:0)
                .frame(width:125,alignment:.leading).position(x:82,y:65)
            VStack(alignment:.trailing,spacing:5) {
                Image(systemName:sound.level.icon)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white,Color(red:0.43,green:0.85,blue:1))
                    .font(.system(size:29,weight:.medium))
                    .frame(height:34)
                    .blur(radius:wet ? 0.85:0)
                Text(sound.level.name).font(.system(size:16,weight:.semibold)).blur(radius:wet ? 0.7:0)
                HStack(spacing:2) {
                    Image(systemName:"arrow.up").font(.system(size:11,weight:.semibold))
                    Text("26°").padding(.trailing,6)
                    Image(systemName:"arrow.down").font(.system(size:11,weight:.semibold))
                    Text("21°")
                }.font(.system(size:14,weight:.medium))
                    .foregroundStyle(.white.opacity(0.95)).blur(radius:wet ? 0.46:0)
            }
            .frame(width:148,alignment:.trailing).position(x:195,y:54)
        }
        .frame(width:296,height:Pane.height)
        .foregroundStyle(.white)
        .shadow(color:.black.opacity(0.45),radius:2.5,y:1.25)
        .environment(\.colorScheme,.dark)
    }

    private func rearRain(_ date:Date,_ l:Layout,maskGlass:Bool) -> some View {
        let rain=StreetRain(size:l.size,time:date.timeIntervalSinceReferenceDate,intensity:sound.level.intensity)
        return Canvas { ctx,_ in
            if maskGlass {
                var cutout=Path(roundedRect:l.card,cornerRadius:Pane.corner*l.scale)
                cutout.addEllipse(in:l.button)
                ctx.clip(to:cutout,options:.inverse)
            }
            rain.draw(&ctx)
        }.opacity(0.82)
    }

    private func layers(_ date:Date,_ l:Layout,press:Double,fps:Double) -> some View {
        let t=date.timeIntervalSinceReferenceDate
        let strength=sound.level.intensity
        weather.intensity=strength
        buttonWeather.intensity=strength
        weather.advance(t,max(0,date.timeIntervalSince(sound.start)))
        buttonWeather.advance(t,max(0,date.timeIntervalSince(sound.press)))
        optics.update(sound.level.rawValue,face:reading(wet:false),wet:reading(wet:true))
        let mask=weather.sweep?.mask()
        let face=Image(decorative:optics.render(weather,track:mask),scale:3)
        let street=Image(nsImage:background)
        let rain=StreetRain(size:l.size,time:t,intensity:strength)
        let ratio=max(l.size.width/background.size.width,l.size.height/background.size.height)
        let w=background.size.width*ratio,h=background.size.height*ratio
        let full=CGRect(x:(l.size.width-w)/2,y:(l.size.height-h)/2,width:w,height:h)
        let arms=weather.blades, angle=weather.angle
        let rim=weather.runoff, rimB=buttonWeather.runoff
        let drops=rim.fallingLenses(street:street,fps:fps), small=rimB.fallingLenses(street:street,fps:fps)
        let hits=weather.impacts,hitsB=buttonWeather.impacts
        return ZStack {
            Canvas { ctx,_ in
                ctx.clip(to:Path(roundedRect:l.card,cornerRadius:Pane.corner*l.scale,style:.continuous))
                if let mask {
                    var clear=ctx
                    clear.clipToLayer { c in
                        c.addFilter(.blur(radius:0.8*l.scale))
                        c.draw(Image(decorative:mask,scale:2),in:l.card)
                    }
                    clear.opacity=0.91
                    clear.drawLayer { layer in
                        layer.draw(street,in:full)
                        layer.fill(Path(l.card),with:.color(.black.opacity(0.24)))
                        rain.draw(&layer)
                    }
                }
                ctx.draw(face,in:l.card)
                ctx.translateBy(x:l.card.minX,y:l.card.minY)
                ctx.scaleBy(x:l.scale,y:l.scale)
                for arm in arms {drawArm(ctx,arm:arm,angle:angle)}
            }
            ZStack { glint(date);buttonSurface(date) }
                .frame(width:80,height:80).clipShape(Circle())
                .scaleEffect(l.buttonScale*press)
                .animation(.spring(duration:0.32,bounce:0.32),value:sound.pressing)
                .position(x:l.button.midX,y:l.button.midY)
            Canvas { ctx,_ in
                rain.draw(&ctx,foreground:true)
                var pane=ctx
                pane.translateBy(x:l.card.minX,y:l.card.minY)
                pane.scaleBy(x:l.scale,y:l.scale)
                for drop in drops {pane.draw(drop.image,in:drop.rect)}
                rim.draw(pane,street:street)
                rain.drawImpacts(hits,in:&pane)
                ctx.translateBy(x:l.button.minX,y:l.button.minY)
                ctx.scaleBy(x:l.buttonScale,y:l.buttonScale)
                for drop in small {ctx.draw(drop.image,in:drop.rect)}
                rimB.draw(ctx,street:street,press:press)
                rain.drawImpacts(hitsB,in:&ctx)
            }
        }.frame(width:l.size.width,height:l.size.height)
    }

    #if MOVIE
    func sample(_ date:Date,plate:CGImage,press:Double,fps:Double) -> some View {
        let l=Layout(CGSize(width:648,height:864))
        return ZStack {
            Image(decorative:plate,scale:2)
            rearRain(date,l,maskGlass:true)
            layers(date,l,press:press,fps:fps)
        }.frame(width:l.size.width,height:l.size.height).environment(\.colorScheme,.dark)
    }
    #endif
}
