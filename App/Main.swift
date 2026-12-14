import AppKit
import CoreAudio
import SwiftUI

final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model = Controller()
    private lazy var badge = Badge()
    private var window: NSWindow!
    private var item: NSStatusItem!
    private var manual: NSMenuItem!
    private var status: NSMenuItem!
    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        status = menu.addItem(withTitle: "TurnOff", action: #selector(show), keyEquivalent: "")
        manual = menu.addItem(withTitle: "Mute now", action: #selector(toggle), keyEquivalent: "m")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open TurnOff", action: #selector(show), keyEquivalent: ",")
        menu.addItem(withTitle: "Quit TurnOff", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for entry in menu.items where entry.action != #selector(NSApplication.terminate(_:)) { entry.target = self }
        item.menu = menu
        let host = NSHostingController(rootView: Panel(model: model))
        window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.appearance = NSAppearance(named: .darkAqua)
        window.title = "TurnOff"
        window.isReleasedWhenClosed = false
        window.delegate = self
        let power = NSWorkspace.shared.notificationCenter
        power.addObserver(self,selector:#selector(sleeping),name:NSWorkspace.willSleepNotification,object:nil)
        power.addObserver(self,selector:#selector(waking),name:NSWorkspace.didWakeNotification,object:nil)
        window.center()
        model.didChange = { [weak self] in self?.refresh() }
        refresh()
        let launchedAtLogin = NSAppleEventManager.shared().currentAppleEvent?
            .paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !launchedAtLogin && !CommandLine.arguments.contains("--background") { show() }
        model.start()
        refresh()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }
    private var resumeAfterWake = false
    @objc private func sleeping() {
        if model.running { resumeAfterWake = true; model.stop() }
    }
    @objc private func waking() {
        guard resumeAfterWake else { return }
        resumeAfterWake = false
        DispatchQueue.main.asyncAfter(deadline:.now()+1) { [weak self] in self?.model.start() }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model.running, let mic = Inputs.driver,
              Inputs.values(mic,kAudioDevicePropertyDeviceIsRunningSomewhere)?.first == 1 else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "An app is using TurnOff"
        alert.informativeText = "Quitting will silence that mic. Switch your call back to your usual microphone if you want to keep talking."
        alert.addButton(withTitle: "Keep Running")
        alert.addButton(withTitle: "Quit")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
    func windowWillClose(_ notification:Notification) { model.editIndicator = false }
    func windowWillMiniaturize(_ notification:Notification) { model.editIndicator = false }
    func applicationWillTerminate(_ notification: Notification) { model.stop() }
    @objc func toggle() { model.toggleManual() }
    @objc func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
    private var lastIcon = ""
    private func refresh() {
        badge.update(model)
        let icon = !model.running ? "mic.slash" : model.snap.muted ? "mic.slash.fill" : "waveform.circle"
        let key = icon + model.headline + String(model.manual)
        guard key != lastIcon else { return }
        lastIcon = key
        let image = NSImage(systemSymbolName: icon, accessibilityDescription: model.headline)
        image?.isTemplate = true
        item.button?.image = image
        status.title = "TurnOff · " + model.headline
        item.button?.toolTip = status.title
        manual.title = model.manual ? "Release manual mute" : "Mute now"
    }
}

@main enum TurnOff {
    static func main() {
        // A second process must never mix unmuted audio into a muted feed.
        do { try Store.prepare() } catch { fputs("TurnOff configuration unavailable.\n", stderr); exit(1) }
        let lock = open(Store.root.appendingPathComponent("writer.lock").path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            let other = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "wtf.zayd.offcomms")
                .first { $0.processIdentifier != getpid() }
            if let other { other.activate(options: []) }
            if other?.bundleURL != Bundle.main.bundleURL && !CommandLine.arguments.contains("--background") {
                app.activate(ignoringOtherApps:true)
                let alert = NSAlert()
                alert.messageText = other == nil ? "Can’t start TurnOff" : "Another copy is running"
                alert.informativeText = other?.bundleURL.map { "After your call, turn off Open at login and quit the copy at " + $0.path + ". Then open TurnOff." } ?? "Check access to the settings folder and try again."
                alert.runModal()
            }
            exit(1)
        }
        defer { close(lock) }
        let app = NSApplication.shared
        let delegate = Delegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
