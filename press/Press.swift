import MetalKit
import AppKit

private func clamp(_ a:Float) -> Float { min(1,max(0,a)) }
private func smooth(_ a:Float) -> Float {let t=clamp(a);return t*t*(3-2*t)}

final class Ticket: MTKView {
    let renderer:Renderer
    enum Phase {case feeding, idle, retract, falling, empty}
    var phase:Phase = .empty
    var pose=Pose()
    var time:Float=0
    var last:Double=0
    var grip:CGPoint?
    var target=SIMD2<Float>.zero,velocity=SIMD2<Float>.zero
    var startDrop=SIMD2<Float>.zero
    var replay=false
    var onMenu: ((NSEvent)->Void)?
    init(_ renderer:Renderer) {
        self.renderer=renderer
        super.init(frame:.init(x:0,y:0,width:540,height:660),device:renderer.device)
        isPaused=true
        colorPixelFormat = .bgra8Unorm
        preferredFramesPerSecond=120
        (layer as? CAMetalLayer)?.isOpaque=false
        layer?.backgroundColor=NSColor.clear.cgColor
        pose.motion.x=0
    }
    required init(coder:NSCoder) {fatalError()}
    override var isOpaque:Bool {false}
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool {true}
    override func resetCursorRects(){
        super.resetCursorRects()
        let f=bounds.width/540
        addCursorRect(CGRect(x:388*f,y:613*f,width:45*f,height:34*f),cursor:.pointingHand)
        if phase == .idle {addCursorRect(CGRect(x:130*f,y:178*f,width:280*f,height:420*f),cursor:.openHand)}
    }
    func run(_ next:Phase) {
        phase=next;time=0;last=CACurrentMediaTime();isPaused=false
        window?.invalidateCursorRects(for:self)
    }
    func printDemo(){
        grip=nil;target = .zero;velocity = .zero
        pose=Pose();pose.motion.x=0
        run(.feeding)
    }
    func feedKey(){
        if phase == .idle || phase == .feeding {
            if pose.motion.x < 8 { printDemo();return }
            grip=nil;target = .zero
            replay=true;run(.retract)
        } else if phase == .empty {printDemo()}
    }
    func step(_ dt:Float){
        time+=dt
        pose.motion.y+=dt
        switch phase {
        case .feeding:
            // A roller moves in short bursts and pauses at two margins.
            func feed(_ start:Float,_ duration:Float,_ amount:Float) -> Float {
                let t=clamp((time-start)/duration)
                let ease:Float=0.09
                let ramp=min(t,1-t)
                let a=(ramp<ease ? ramp*ramp/(2*ease) : ramp-ease/2)/(1-ease)
                return amount*(t>0.5 ? 1-a:a)
            }
            let total=feed(0.10,0.41,107)+feed(0.59,0.75,215)+feed(1.47,0.39,106)
            pose.motion.x=floor(total/1.6)*1.6+smooth((time-1.83)*12)*(428-floor(total/1.6)*1.6)
            pose.motion.w=1-smooth((time-0.09)/0.12)
            pose.motion.z=smooth(time*6)*(1-smooth((time-1.8)*1.6))
            if time>=2.47 {pose.motion.x=428;run(.idle)}
        case .idle:
            let d=max(1,Int(ceil(dt*180)))
            for _ in 0..<d {
                let step=dt/Float(d)
                velocity+=((target-pose.pull.xy)*370-velocity*25)*step
                pose.pull.xy+=velocity*step
            }
            if grip != nil {
                let force=abs(pose.pull.x)*0.96+max(0,pose.pull.y)
                pose.pull.z=max(pose.pull.z,smooth((force-13)/93))
                if force>102 {detach()}
                else if pose.pull.z<0.008{pose.pull.w=pose.pull.x>0 ? 1:-1}
            } else {
                pose.pull.z=max(0,pose.pull.z-dt*5)
                if simd_length(pose.pull.xy)<0.06 && simd_length(velocity)<0.6 && pose.pull.z==0 {
                    pose.pull.xy = .zero;velocity = .zero;isPaused=true
                }
            }
        case .retract:
            pose.motion.x=max(0,pose.motion.x-1690*dt)
            pose.motion.z=0.5;pose.motion.w=1
            if pose.motion.x==0 && replay {replay=false;printDemo()}
        case .falling:
            let pull=1-smooth(time*3.8)
            pose.pull.xy=startDrop*pull
            pose.pull.z=min(1,pose.pull.z+dt*6)
            let angle=pose.pull.w*(0.12*time+0.66*time*time)
            pose.fly = .init(startDrop.x*(1-pull+time)*0.64,
                             startDrop.y*(1-pull)*0.6+65*time+1080*time*time,
                             angle,1-smooth((time-0.32)*3.6))
            if time>0.62 {pose=Pose();pose.motion.x=0;run(.empty)}
        case .empty: isPaused=true
        }
    }
    override func draw(_ dirtyRect:NSRect) {
        let now=CACurrentMediaTime()
        step(Float(max(0,min(0.045,now-last))))
        last=now
        guard let drawable=currentDrawable else {return}
        renderer.draw(pose,into:drawable.texture,present:drawable)
    }
    private func point(_ event:NSEvent)->CGPoint {
        let p=convert(event.locationInWindow,from:nil)
        return CGPoint(x:p.x*540/bounds.width,y:660-p.y*660/bounds.height)
    }
    override func mouseDown(with event:NSEvent) {
        let p=point(event)
        if p.y<83 && abs(p.x-270)<180 {feedKey();return}
        if phase == .idle && p.y<490 && abs(p.x-270)<144 {
            grip=p;target = .zero;last=CACurrentMediaTime()
            NSCursor.closedHand.set();isPaused=false
        } else if phase == .empty || abs(p.x-270)>173 || p.y>515 {window?.orderOut(nil)}
    }
    override func mouseDragged(with event:NSEvent) {
        guard let grip else {return}
        let p=point(event)
        target = .init(Float(max(-114,min(114,p.x-grip.x))),Float(max(-28,min(115,p.y-grip.y))))
    }
    private func detach(){
        startDrop=pose.pull.xy
        if abs(startDrop.x)<6 {pose.pull.w = -1}
        grip=nil;target = .zero;velocity = .zero
        NSCursor.arrow.set()
        run(.falling)
    }
    override func mouseUp(with event:NSEvent){
        if grip != nil {
            mouseDragged(with:event)
            if pose.pull.z>0.48 || abs(target.x)+max(target.y,0)>78 {detach()}
            else {grip=nil;target = .zero;NSCursor.openHand.set()}
        }
    }
    override func rightMouseDown(with event:NSEvent){onMenu?(event)}
}
private extension SIMD4 where Scalar==Float {
    var xy:SIMD2<Float> {
        get { .init(x,y) }
        set { x=newValue.x; y=newValue.y }
    }
}

@main final class Press:NSObject,NSApplicationDelegate {
    let renderer:Renderer
    var status:NSStatusItem!
    var panel:NSPanel!
    var ticket:Ticket!
    var observer:Any?
    init(_ renderer:Renderer){self.renderer=renderer}
    static func main() throws {
        let app=NSApplication.shared
        let renderer=try Renderer(MTLCreateSystemDefaultDevice()!)
        if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--proof" {
            try renderer.proof(Pose(),at:CommandLine.arguments[2])
            return
        }
        if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--movie" {
            try preview(renderer,at:CommandLine.arguments[2])
            return
        }
        let delegate=Press(renderer)
        app.delegate=delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate){app.run()}
    }
    func applicationDidFinishLaunching(_ note:Notification){
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        guard let b=status.button else {return}
        b.image=NSImage(systemSymbolName:"printer.fill",accessibilityDescription:"Token Press 小票机")
        b.toolTip="Token Press · 点击出示样票，右键打开菜单"
        b.action = #selector(toggle);b.target=self
        b.sendAction(on:[.leftMouseUp,.rightMouseUp])
        panel=NSPanel(contentRect:.init(x:0,y:0,width:540,height:660),styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        panel.title="Token Press"
        panel.backgroundColor = .clear;panel.isOpaque=false;panel.hasShadow=false
        panel.hidesOnDeactivate=false
        panel.level = .popUpMenu
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        ticket=Ticket(renderer)
        panel.contentView=ticket
        ticket.onMenu={ [weak self] event in self?.menu(event) }
        observer=NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown]){[weak self] e in
            guard let self, self.panel.isVisible else{return}
            if let w=b.window,w.frame.contains(NSEvent.mouseLocation){return}
            self.hide()
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.35){self.show()}
    }
    func show(){
        guard let b=status.button,let w=b.window,let screen=w.screen ?? NSScreen.main else {return}
        let anchor=w.convertToScreen(b.convert(b.bounds,to:nil))
        let f=screen.visibleFrame
        let scale=min(1.0,f.height/555)
        let x=max(f.minX+187*scale,min(f.maxX-187*scale,anchor.midX))
        let top=min(f.maxY,anchor.minY)
        panel.setFrame(.init(x:round(x-270*scale),y:round(top-660*scale),width:540*scale,height:660*scale),display:false)
        panel.orderFrontRegardless()
        ticket.printDemo()
    }
    func hide(){ticket.isPaused=true;panel.orderOut(nil)}
    @objc func toggle(){
        if let e=NSApp.currentEvent,e.type == .rightMouseUp || e.modifierFlags.contains(.control){menu(e);return}
        panel.isVisible ? hide():show()
    }
    @objc func sample(){ if !panel.isVisible{show()}else{ticket.feedKey()} }
    @objc func quit(){NSApp.terminate(nil)}
    func menu(_ e:NSEvent){
        let m=NSMenu()
        m.addItem(withTitle:"Token Press  ·  样票预览",action:nil,keyEquivalent:"")
        m.addItem(.separator())
        m.addItem(withTitle:"打印样票",action:#selector(sample),keyEquivalent:"").target=self
        m.addItem(withTitle:"退出小票机",action:#selector(quit),keyEquivalent:"q").target=self
        m.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)
    }
}
