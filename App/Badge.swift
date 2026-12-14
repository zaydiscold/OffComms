import SwiftUI
import AppKit

private struct BadgeView: View {
    let title: String
    let detail: String?
    let warning: Bool
    let compact: Bool
    var body: some View {
        HStack(spacing: compact ? 5 : 9) {
            Image(systemName: warning ? "exclamationmark.triangle.fill" : "mic.slash.fill")
                .foregroundStyle(warning ? Color.orange : Color(red:0.38,green:0.94,blue:0.79))
            Text(title).fontWeight(.semibold)
            if let detail {
                Text("·").foregroundStyle(.tertiary)
                Text(detail).foregroundStyle(.secondary)
            }
        }
        .font(.system(size:compact ? 11 : 13)).lineLimit(1).fixedSize()
        .padding(.horizontal,compact ? 11 : 20).frame(height:compact ? 24 : 38)
        .background(Color(white:0.08),in:Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.23),lineWidth:1))
        .padding(2).preferredColorScheme(.dark)
    }
}

private final class DragView: NSHostingView<BadgeView> {
    var placed: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { bounds.contains(point) ? self : nil }
    private var offset = NSPoint.zero
    override func mouseDown(with event: NSEvent) { offset = event.locationInWindow }
    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let cursor = window.convertPoint(toScreen:event.locationInWindow)
        window.setFrameOrigin(NSPoint(x:cursor.x - offset.x, y:cursor.y - offset.y))
    }
    override func mouseUp(with event: NSEvent) { placed?() }
}

private extension NSScreen {
    var displayID: UInt32 {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

final class Badge {
    private let panel = NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    private var key = ""
    private var placement = UserDefaults.standard.data(forKey:"placement").flatMap { try? JSONDecoder().decode(Placement.self,from:$0) } ?? .initial
    private var reset = 0
    init() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle,.stationary]
        panel.title = "OffComms status"
        panel.isReleasedWhenClosed = false
        NotificationCenter.default.addObserver(self,selector:#selector(position),name:NSApplication.didChangeScreenParametersNotification,object:nil)
    }
    @objc private func position() {
        guard let screen = NSScreen.screens.first(where: { $0.displayID == placement.display }) ?? NSScreen.main else { return }
        panel.setFrame(placement.frame(size:panel.frame.size,within:screen.visibleFrame), display:true)
    }
    private func save(_ value: Placement) {
        placement = value
        UserDefaults.standard.set(try? JSONEncoder().encode(value),forKey:"placement")
        position()
    }
    func update(_ model: Controller) {
        let snap = model.snap
        let nativeMuted = model.nativeEnabled && model.nativeOwned && snap.muted
        let editing = model.editIndicator
        guard model.indicator && (editing || (model.running && (snap.banner != nil || model.speakerNote != nil || nativeMuted))) else {
            if panel.isVisible { panel.orderOut(nil) }
            key = ""
            return
        }
        if reset != model.resetIndicator { reset = model.resetIndicator; save(.initial) }
        let compact = model.compact
        let warning = snap.banner == .wrongInput || snap.banner == .unknown
        let title: String
        if warning { title = snap.headline }
        else if nativeMuted { title = compact ? "Discord muted" : "Muted in Discord" }
        else if editing && snap.banner == nil && model.speakerNote == nil { title = compact ? "Drag to move" : "Drag to position the indicator" }
        else if compact && snap.banner == .silent { title = "Mic silent" }
        else if compact && snap.banner == .checking { title = "Silencing…" }
        else { title = snap.headline }
        let detail = model.speakerNote
        panel.alphaValue = min(1, max(0.2, model.opacity / 100))
        panel.ignoresMouseEvents = !editing
        let next = "\(compact)|\(warning)|\(title)|\(detail ?? "")"
        guard next != key else { return }
        key = next
        let view = DragView(rootView: BadgeView(title:title,detail:detail,warning:warning,compact:compact))
        view.placed = { [weak self] in
            guard let self, let screen = self.panel.screen else { return }
            self.save(.moved(self.panel.frame,within:screen.visibleFrame,display:screen.displayID))
        }
        let fit = view.fittingSize
        panel.contentView = view
        panel.setContentSize(NSSize(width:ceil(fit.width)+6,height:ceil(fit.height)))
        position()
        panel.orderFrontRegardless()
    }
}
