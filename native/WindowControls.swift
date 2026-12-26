import AppKit
import SwiftUI

// Keep the working window controls in the title bar, above the full-bleed sky.
struct WeatherTitleBar:NSViewRepresentable {
    final class Anchor:NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else {return}
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent=true
            window.titlebarSeparatorStyle = .none
            window.isMovableByWindowBackground=false
            window.styleMask.insert(.fullSizeContentView)
        }
    }
    func makeNSView(context:Context)->Anchor { Anchor() }
    func updateNSView(_ view:Anchor,context:Context) {}
}

// Export only the AppKit controls, with alpha. Neither the window content nor
// other desktop items are captured, and the movie can be cropped independently.
@MainActor enum WindowControls {
    static func export() {
        guard let container=NSApp.mainWindow?.contentView else {return}
        let folder=Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("exports/weather")
        do {
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            let buttons:[NSWindow.ButtonType]=[.closeButton,.miniaturizeButton,.zoomButton]
            for (index,kind) in buttons.enumerated() {
                // The system can temporarily replace the title-bar group with
                // its window-sharing indicator. Render independent AppKit buttons.
                let style:NSWindow.StyleMask=[.titled,.closable,.miniaturizable,.resizable]
                guard let view=NSWindow.standardWindowButton(kind,for:style) else {throw CocoaError(.fileWriteUnknown)}
                view.frame=NSRect(x:container.bounds.width+10,y:100,width:14,height:14)
                view.isEnabled=true
                container.addSubview(view)
                defer {view.removeFromSuperview()}
                let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:28,pixelsHigh:28,
                    bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:112,bitsPerPixel:32)!
                bitmap.size=NSSize(width:14,height:14)
                NSGraphicsContext.saveGraphicsState()
                let gc=NSGraphicsContext(bitmapImageRep:bitmap)!
                NSGraphicsContext.current=gc
                gc.cgContext.clear(view.bounds)
                view.cell?.draw(withFrame:view.bounds,in:view)
                NSGraphicsContext.restoreGraphicsState()
                guard (bitmap.colorAt(x:14,y:14)?.alphaComponent ?? 0)>0.5 else {throw CocoaError(.fileWriteUnknown)}
                guard let png=bitmap.representation(using:.png,properties:[:]) else {throw CocoaError(.fileWriteUnknown)}
                try png.write(to:folder.appendingPathComponent("control-\(index).png"),options:.atomic)
            }
        } catch { NSApp.presentError(error) }
    }
}
