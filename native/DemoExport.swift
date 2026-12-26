import AppKit
import SwiftUI
import ScreenCaptureKit


// Capture only this app's own borderless preview. The user's main window,
// desktop, cursor and system audio never enter the recording.
@MainActor final class DemoExport {
    private static var active:DemoExport?
    #if WEATHER
    private var scene=WeatherScene.rain
    private var folder:URL {
        Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(scene == .rain ? "exports/weather":"exports/seasons")
    }
    static func start(scene:WeatherScene) {
        let session=DemoExport()
        session.scene=scene
        session.capture()
    }
    #else
    private let folder=Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("exports")
    #endif
    private let sound=Sound()
    private var preview:NSWindow?
    static func start() {DemoExport().capture()}
    private func capture() {
        guard Self.active==nil else {return}
        let session=self
        Self.active=session
        Task {
            defer {Self.active=nil}
            do {try await session.run()}
            catch {session.log(error.localizedDescription)}
        }
    }
    private func log(_ message:String) {
        try? message.write(to:folder.appendingPathComponent("take-status.txt"),atomically:true,encoding:.utf8)
    }
    private func run() async throws {
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        log("Preparing")
        let rect=NSRect(x:0,y:0,width:648,height:864)
        let window=DemoWindow(contentRect:rect,styleMask:[.borderless],backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        window.hasShadow=false
        window.backgroundColor = .black
        window.title="原生玻璃 · 演示"
        sound.playing=true
        var root=AnyView(RainWindow(sound:sound,plateOnly:true))
        var fileName="GlassPlate.png"
        #if WEATHER
        if scene != .rain {
            root=AnyView(SeasonBase(scene:scene))
            fileName=scene.rawValue+"-Glass.png"
        }
        #endif
        window.contentView=NSHostingView(rootView:root.frame(width:rect.width,height:rect.height))
        window.setContentSize(rect.size)
        window.center()
        window.makeKeyAndOrderFront(nil)
        preview=window
        defer {window.close();preview=nil}
        try await Task.sleep(for:.seconds(1.6))
        let content=try await SCShareableContent.currentProcess
        guard let own=content.windows.first(where:{Int($0.windowID)==window.windowNumber}) else {
            log("Preview window not found");return
        }
        let filter=SCContentFilter(desktopIndependentWindow:own)
        let config=SCStreamConfiguration()
        config.width=1296;config.height=1728
        config.ignoreShadowsSingleWindow=true
        config.ignoreGlobalClipSingleWindow=true
        config.showsCursor=false
        config.capturesAudio=false
        config.captureMicrophone=false
        let plate=try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:config)
        let file=folder.appendingPathComponent(fileName)
        guard let data=NSBitmapImageRep(cgImage:plate).representation(using:.png,properties:[:]) else {
            log("PNG conversion failed");return
        }
        try data.write(to:file,options:.atomic)
        log("Saved \(file.lastPathComponent) \(plate.width)x\(plate.height)")
    }
}
private final class DemoWindow:NSWindow {
    override var canBecomeKey:Bool { true }
    override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?)->NSRect {frameRect}
}
