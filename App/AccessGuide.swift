import AppKit
import SwiftUI

private func appIcon(_ url: URL) -> NSImage {
    NSImage(contentsOf:url.appendingPathComponent("Contents/Resources/Tile.png")) ?? NSWorkspace.shared.icon(forFile:url.path)
}

private final class FileTile: NSView, NSDraggingSource {
    let url: URL
    init(_ url:URL) {
        self.url = url
        super.init(frame:.zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Drag OffComms to the list, or press to show in Finder")
        toolTip = "Drag OffComms into the list. If it’s already there, turn on its switch."
    }
    required init?(coder:NSCoder) { nil }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool {
        NSWorkspace.shared.activateFileViewerSelecting([url])
        return true
    }
    override func resetCursorRects() { addCursorRect(bounds,cursor:.openHand) }
    override func mouseDown(with event:NSEvent) {}
    override func mouseDragged(with event:NSEvent) {
        let item = NSDraggingItem(pasteboardWriter:url as NSURL)
        let at = convert(event.locationInWindow,from:nil)
        item.setDraggingFrame(NSRect(x:at.x-21,y:at.y-21,width:42,height:42),
                              contents:appIcon(url))
        beginDraggingSession(with:[item],event:event,source:self)
    }
    func draggingSession(_ session:NSDraggingSession,sourceOperationMaskFor context:NSDraggingContext) -> NSDragOperation { .copy }
}

private struct DragSurface: NSViewRepresentable {
    let bundle: URL
    func makeNSView(context:Context) -> NSView { FileTile(bundle) }
    func updateNSView(_ nsView:NSView,context:Context) {}
}

private struct GuideStrip: View {
    let bundle: URL
    let beside: Bool
    let dismiss: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var point = false
    var body: some View {
        HStack(spacing:4) {
            HStack(spacing:7) {
                Image(nsImage:appIcon(bundle)).renderingMode(.original)
                    .resizable().interpolation(.high).frame(width:38,height:38)
                VStack(alignment:.leading,spacing:2) {
                    Text(beside ? "Drag OffComms" : "Drag OffComms into the list").font(.system(size:12,weight:.semibold))
                    Text(beside ? "Then turn it on" : "Already listed? Turn on its switch.").font(.system(size:11)).foregroundStyle(.secondary)
                }
                Spacer(minLength:0)
                Image(systemName:beside ? "arrow.right" : "arrow.up")
                    .font(.system(size:14,weight:.semibold)).foregroundStyle(.mint)
                    .offset(x:beside && point ? 2 : 0,y:!beside && point ? -3 : 0)
            }.overlay { DragSurface(bundle:bundle) }
            Button(action:dismiss) { Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary).frame(width:22,height:30) }
                .buttonStyle(.plain).accessibilityLabel("Close guide")
        }
        .padding(.horizontal,7).frame(width:beside ? 214 : 292,height:50)
        .background(Color(red:0.075,green:0.089,blue:0.10),in:RoundedRectangle(cornerRadius:14))
        .overlay(RoundedRectangle(cornerRadius:14).stroke(.mint.opacity(0.46),lineWidth:1))
        .padding(1).preferredColorScheme(.dark)
        .onAppear {
            if !reduceMotion {
                withAnimation(.easeInOut(duration:0.6).repeatForever(autoreverses:true)) { point = true }
            }
        }
    }
}

final class AccessGuide {
    private var panel: NSPanel?
    private var timer: Timer?
    private var mode: Bool?
    private var missing = 0
    var visible: Bool { panel?.isVisible == true }
    func show(preview:Bool = false, bundle:URL = Bundle.main.bundleURL) {
        close()
        if !preview {
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
        let win = NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        win.title = "Allow OffComms"
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = true
        win.isReleasedWhenClosed = false
        win.level = .floating
        win.hidesOnDeactivate = false
        win.collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
        panel = win
        let end = Date().addingTimeInterval(150)
        let timer = Timer(timeInterval:0.12,repeats:true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            if (!preview && DiscordButton.trusted) || Date() > end { self.close(); return }
            self.follow(bundle:bundle,preview:preview)
        }
        self.timer = timer
        RunLoop.main.add(timer,forMode:.common)
        timer.fire()
    }
    // Window geometry is public before the grant. No screenshot or AX read is required.
    private func follow(bundle:URL,preview:Bool) {
        guard let win = panel else { return }
        let workspace = NSWorkspace.shared
        guard let settings = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.systempreferences").first,
              (preview || workspace.frontmostApplication?.processIdentifier == settings.processIdentifier),
              let primary = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]],
              let bounds = list.compactMap({ info -> CGRect? in
                  guard info[kCGWindowOwnerPID as String] as? Int32 == settings.processIdentifier,
                        info[kCGWindowLayer as String] as? Int == 0,
                        let data = info[kCGWindowBounds as String] as? NSDictionary,
                        let rect = CGRect(dictionaryRepresentation:data),rect.width > 480,rect.height > 320 else { return nil }
                  return rect
              }).max(by:{ $0.width*$0.height < $1.width*$1.height }) else {
            missing += 1
            if win.isVisible { win.orderOut(nil) }
            if missing > 80 { close() }
            return
        }
        missing = 0
        let frame = CGRect(x:bounds.minX,y:primary.frame.maxY-bounds.maxY,width:bounds.width,height:bounds.height)
        let screen = NSScreen.screens.max { a,b in
            let f = a.frame.intersection(frame), g = b.frame.intersection(frame)
            return f.width*f.height < g.width*g.height
        } ?? primary
        let slot = GuideSlot.place(window:frame,visible:screen.visibleFrame)
        if mode != slot.beside {
            mode = slot.beside
            win.contentView = NSHostingView(rootView:GuideStrip(bundle:bundle,beside:slot.beside,dismiss:{ [weak self] in self?.close() }))
        }
        if win.frame != slot.frame { win.setFrame(slot.frame,display:true) }
        if !win.isVisible { win.orderFrontRegardless() }
    }
    func close() {
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
        panel = nil
        missing = 0
        mode = nil
    }
}
