import AppKit
import ApplicationServices

enum PressResult { case refused, pending, confirmed }

protocol MuteButton: AnyObject {
    var isMuted: Bool? { get }
    var voiceConnected: Bool? { get }
    func press(ifMuted expected: Bool) -> PressResult
}

// Never use a blind hotkey. A changed or inaccessible control loses ownership.
// Each transition gets at most one press. An unconfirmed press is only observed
// afterwards, because Discord can apply it late and a second press would toggle back.
final class NativeMute {
    /// How long a release may wait for a readable control, or an unconfirmed press may
    /// take effect. After this, ownership expires without another press.
    static let settle = 1.5
    private(set) var owner: MuteButton?
    private var attempted = false
    private var note = "Ready"
    private var unconfirmed: (button: MuteButton, since: Double)?
    private var releasing: Double?
    private var releasePressed: Double?
    private let find: () -> MuteButton?
    private let now: () -> Double
    init(find: @escaping () -> MuteButton? = DiscordButton.locate,
         now: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime }) {
        self.find = find
        self.now = now
    }
    /// OffComms holds a mute it must release, or waits on a press it sent.
    var busy: Bool { owner != nil || unconfirmed != nil }
    private func drop() {
        owner = nil
        releasing = nil
        releasePressed = nil
    }

    func update(requested: Bool, route: CallRoute, stillWanted: () -> Bool = { true }) -> String {
        if let (button, since) = unconfirmed {
            let state = button.isMuted
            if state == true && now() - since <= Self.settle {
                // The mute press landed late. It is ours to release.
                unconfirmed = nil
                owner = button
            } else if now() - since > Self.settle {
                unconfirmed = nil
                note = state == nil ? "Check Discord mute" : "No change"
                return note
            } else {
                return note
            }
        }
        if let button = owner {
            guard let muted = button.isMuted else {
                note = "Check Discord mute"
                if !requested {
                    // A momentary unreadable control must not strand the user muted, and
                    // it must never authorize a press either. Wait briefly, then give up.
                    let start = releasing ?? now()
                    releasing = start
                    if now() - start > Self.settle { drop(); attempted = false }
                }
                return note
            }
            if !muted {
                let released = releasing != nil && !requested
                drop()
                attempted = requested
                note = released ? "Ready" : "Discord control changed"
                return note
            }
            if requested {
                // Hold through a disconnect or rejoin. Leaving the call mid-dictation and
                // joining again must not reopen the mic before the dictation ends.
                if releasePressed == nil { releasing = nil }
                note = "Muted in Discord"
                return note
            }
            let start = releasing ?? now()
            releasing = start
            if let pressed = releasePressed {
                if now() - pressed > Self.settle { drop(); attempted = false; note = "Check Discord mute" }
                return note
            }
            if now() - start > Self.settle {
                // Ownership expired, perhaps across sleep. The mute may now be the user's.
                drop()
                attempted = false
                note = "Check Discord mute"
                return note
            }
            guard stillWanted() else { return note }
            guard button.press(ifMuted:true) == .confirmed, button.isMuted == false else {
                releasePressed = now()
                note = "Check Discord mute"
                return note
            }
            drop()
            attempted = false
            note = "Ready"
            return note
        }
        if !requested || route != .offcomms {
            if !requested || route == .inactive { attempted = false }
            if note == "Check Discord mute" { return note }
            note = route == .inactive ? "No active call" : route == .offcomms ? "Ready" : "Check call input"
            return note
        }
        guard !attempted else { return note }
        attempted = true
        guard let button = find(), button.voiceConnected == true, let muted = button.isMuted else { note = "Mute button unavailable"; return note }
        guard !muted else { note = "Already muted"; return note }
        // A cancelled attempt pressed nothing, so a later valid request may try again.
        guard stillWanted() else { attempted = false; note = "No change"; return note }
        guard button.voiceConnected == true, button.isMuted == false else { note = "No change"; return note }
        let result = button.press(ifMuted:false)
        guard result != .refused else { note = "Check Discord mute"; return note }
        guard result == .confirmed, button.isMuted == true else {
            unconfirmed = (button, now())
            note = "Check Discord mute"
            return note
        }
        owner = button
        note = "Muted in Discord"
        return note
    }
}

final class DiscordButton: MuteButton {
    private let mute: AXUIElement
    private let deafen: AXUIElement
    private let voice: AXUIElement
    private init(_ mute: AXUIElement, _ deafen: AXUIElement, _ voice: AXUIElement) {
        self.mute = mute; self.deafen = deafen; self.voice = voice
    }
    static var trusted: Bool { AXIsProcessTrusted() }
    private static func attr(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }
    private static func label(_ e: AXUIElement) -> String {
        let desc = attr(e, "AXDescription") as? String ?? ""
        return desc.isEmpty ? (attr(e, "AXTitle") as? String ?? "") : desc
    }
    static func locate() -> MuteButton? {
        guard trusted else { return nil }
        let clients = ["com.hnc.Discord", "com.hnc.DiscordCanary", "com.hnc.DiscordPTB"]
        let apps = clients.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier:$0) }
        guard apps.count == 1, let app = apps.first else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.12)
        guard let windows = attr(root, "AXWindows") as? [AXUIElement] else { return nil }
        let deadline = ProcessInfo.processInfo.systemUptime + 1.5
        for window in windows {
            var queue = [window]
            var i = 0
            var mute, deafen, voice: AXUIElement?
            while i < queue.count && i < 4000 && ProcessInfo.processInfo.systemUptime < deadline {
                let element = queue[i]
                i += 1
                let role = attr(element, "AXRole") as? String
                if role == "AXCheckBox" || role == "AXButton" {
                    let name = label(element)
                    if role == "AXCheckBox" && ["Mute","Unmute"].contains(name) { mute = element }
                    if role == "AXCheckBox" && ["Deafen","Undeafen"].contains(name) { deafen = element }
                    if role == "AXButton" && name.contains("Voice Connected") { voice = element }
                    if let mute, let deafen, let voice { return DiscordButton(mute,deafen,voice) }
                } else if role != "AXStaticText" && role != "AXImage",
                          let children = attr(element, "AXChildren") as? [AXUIElement] {
                    queue.append(contentsOf: children)
                }
            }
        }
        return nil
    }
    var voiceConnected: Bool? {
        let status = Self.label(voice)
        if status.contains("Voice Connected") { return true }
        if status.contains("Voice Disconnected") { return false }
        return nil
    }
    var isMuted: Bool? {
        guard ["Mute","Unmute"].contains(Self.label(mute)),
              ["Deafen","Undeafen"].contains(Self.label(deafen)),
              (Self.attr(deafen,"AXValue") as? NSNumber)?.intValue == 0,
              let value = Self.attr(mute,"AXValue") as? NSNumber, [0,1].contains(value.intValue)
        else { return nil }
        return value.boolValue
    }
    func press(ifMuted expected: Bool) -> PressResult {
        guard expected || voiceConnected == true, let before = isMuted, before == expected, AXUIElementPerformAction(mute, kAXPressAction as CFString) == .success else { return .refused }
        for _ in 0..<12 {
            Thread.sleep(forTimeInterval:0.025)
            if isMuted == !before { return .confirmed }
        }
        return .pending
    }
}

/// Accessibility is slower than audio. Invalidate pending work on cancellation.
final class DiscordSync {
    private let queue = DispatchQueue(label: "wtf.zayd.offcomms.discord")
    private let lock = NSLock()
    private var revision = 0
    private var last: Request?
    private var pending: Int?
    private var held = false
    private let native: NativeMute
    init(native: NativeMute = NativeMute()) { self.native = native }
    private struct Request: Equatable {
        let wanted: Bool
        let route: CallRoute
    }
    private func valid(_ ticket: Int) -> Bool {
        lock.lock(); defer {lock.unlock()}
        return revision == ticket
    }
    func update(requested: Bool, route: CallRoute, report: @escaping (String, Bool) -> Void) {
        let request = Request(wanted: requested, route: route)
        let same = last == request
        // Keep polling while a release or an unconfirmed press is still settling.
        if same && (pending != nil || (!requested && !held)) { return }
        last = request
        lock.lock()
        if !same { revision += 1 }
        let ticket = revision
        lock.unlock()
        pending = ticket
        queue.async { [weak self] in
            guard let self, self.valid(ticket) else { return }
            let result = self.native.update(requested: requested, route: route) {
                self.valid(ticket)
            }
            let owned = self.native.owner != nil && result == "Muted in Discord"
            let busy = self.native.busy
            DispatchQueue.main.async {
                guard self.valid(ticket) else { return }
                self.pending = nil
                self.held = busy
                report(result,owned)
            }
        }
    }
    /// Releases synchronously for stop, sleep and quit. Waits only within the settle window.
    @discardableResult func stop() -> String {
        lock.lock(); revision += 1; lock.unlock()
        last = nil
        pending = nil
        held = false
        let result = queue.sync { () -> (String, Bool) in
            let deadline = ProcessInfo.processInfo.systemUptime + NativeMute.settle + 0.1
            var note = native.update(requested: false, route: .inactive)
            while native.busy && ProcessInfo.processInfo.systemUptime < deadline {
                Thread.sleep(forTimeInterval: 0.05)
                note = native.update(requested: false, route: .inactive)
            }
            return (note, native.busy)
        }
        held = result.1
        return result.0
    }
}
