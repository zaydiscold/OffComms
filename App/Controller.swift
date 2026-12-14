import SwiftUI
import AppKit
import AVFoundation
import CoreAudio
import UniformTypeIdentifiers

final class Controller: ObservableObject {
    @Published var profiles = [Profile]()
    @Published var snap = Snapshot()
    @Published var running = false
    @Published var legacyDriver = false
    @Published var duplicateDriver = false
    @Published var waiting = false
    @Published var manual = UserDefaults.standard.bool(forKey: "manual")
    @Published var error: String?
    @Published var configError: String?
    @Published var input = ""
    @Published var indicator = UserDefaults.standard.object(forKey:"indicator") as? Bool ?? true {
        didSet { UserDefaults.standard.set(indicator, forKey:"indicator"); didChange?() }
    }
    @Published var compact = UserDefaults.standard.object(forKey:"compact") as? Bool ?? true {
        didSet { UserDefaults.standard.set(compact, forKey:"compact"); didChange?() }
    }
    @Published var opacity = UserDefaults.standard.object(forKey:"opacity") as? Double ?? 85 {
        didSet { UserDefaults.standard.set(opacity, forKey:"opacity"); didChange?() }
    }
    @Published var editIndicator = false { didSet { didChange?() } }
    var resetIndicator = 0 { didSet { didChange?() } }
    @Published var listening = Listening.saved {
        didSet { UserDefaults.standard.set(listening.rawValue, forKey:"listening"); applyExtras() }
    }
    @Published var customID = UserDefaults.standard.string(forKey:"customID") ?? ""
    @Published var customName = UserDefaults.standard.string(forKey:"customName") ?? "Selected app"
    var target: PlaybackTarget {
        if listening == .teams { return .teams }
        if listening == .custom { return PlaybackTarget(name:customName,roots:customID.isEmpty ? [] : [customID]) }
        return .discord
    }
    func choosePlayback() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath:"/Applications")
        panel.prompt = "Choose for playback"
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url:url)?.bundleIdentifier,
              id != Bundle.main.bundleIdentifier, !id.isEmpty else { return }
        customID = id.lowercased()
        customName = url.deletingPathExtension().lastPathComponent
        UserDefaults.standard.set(customID,forKey:"customID")
        UserDefaults.standard.set(customName,forKey:"customName")
        listening = .custom
    }
    private let playback = PlaybackMixer()
    @Published var percent = UserDefaults.standard.object(forKey:"percent") as? Int ?? 50 {
        didSet { UserDefaults.standard.set(percent, forKey:"percent"); applyExtras() }
    }
    @Published var nativeEnabled = UserDefaults.standard.bool(forKey:"nativeEnabled") {
        didSet {
            UserDefaults.standard.set(nativeEnabled, forKey:"nativeEnabled")
            nativeOwned = false
            nativeNote = "Ready"
            didChange?()
            if nativeEnabled && !DiscordButton.trusted { setup.show() }
            if !nativeEnabled { setup.close() }
            applyExtras()
        }
    }
    let setup = AccessGuide()
    private(set) var nativeOwned = false
    @Published var nativeNote = "Ready"
    @Published var speakerNote: String?
    private let speakers = Speakers()
    private let discord = DiscordSync()
    private var refreshTimer: Timer?
    private var dictationUntil = -Double.infinity

    private func applyExtras() {
        let now = ProcessInfo.processInfo.systemUptime
        let recording = running && (snap.dictating || now < dictationUntil)
        let levels = listening.levels(recording:recording,percent:percent)
        let local = speakers.update(percent:levels.mac)
        let output = playback.update(percent:levels.app,target:target) ?? local
        if output != speakerNote { speakerNote = output; didChange?() }
        let allowed = nativeEnabled && DiscordButton.trusted
        if allowed && setup.visible { setup.close() }
        if !allowed { nativeOwned = false }
        if nativeEnabled && !allowed {
            if nativeNote != "Allow Accessibility" { nativeNote = "Allow Accessibility" }
        } else if nativeNote == "Allow Accessibility" { nativeNote = "Ready" }
        discord.update(requested: recording && allowed, route: snap.discord) { [weak self] note, owned in
            guard let self else { return }
            // A release can finish after the option or Accessibility was turned off. Say so.
            if note == "Check Discord mute" && !(self.nativeEnabled && DiscordButton.trusted) {
                self.error = "Check Discord’s mute button. TurnOff couldn’t confirm its state."
            }
            guard self.nativeEnabled, DiscordButton.trusted else { return }
            if self.nativeNote != note || self.nativeOwned != owned {
                self.nativeOwned = owned
                self.nativeNote = note
                self.didChange?()
            }
        }
    }
    private let bridge = AudioBridge()
    private let monitor = Monitor()
    private var runID = 0
    private var lastRetry = -Double.infinity
    private var startedUID: String?
    var didChange: (() -> Void)?

    var headline: String {
        if waiting { return "Allow mic access" }
        if !running { return error == nil ? "Microphone off" : "Needs attention" }
        return snap.headline
    }
    var routeHelp: String {
        if !running { return "Start TurnOff, then select it as the microphone in your call app." }
        switch snap.route {
        case .other: return "Your voice may still reach the call. Choose TurnOff in the call app’s microphone settings."
        case .unknown: return "Can’t verify the call input yet. Check the selected microphone before speaking."
        case .inactive: return "Select TurnOff as the mic in Discord, Teams or your call app. Dictation still mutes the virtual mic when no call is detected."
        case .turnoff: return "TurnOff silences this input while you dictate. Other apps can still use your usual microphone."
        }
    }
    var denied: Bool {
        [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .audio))
    }
    func reload() {
        do {
            try Store.prepare()
            profiles = try Store.load()
            configError = nil
        } catch { configError = "Invalid apps.json" }
        configure()
    }
    func configure() {
        monitor.configure(profiles, error: configError, manual: manual)
        didChange?()
    }
    func toggleManual() {
        manual.toggle()
        UserDefaults.standard.set(manual, forKey: "manual")
        configure()
    }
    func change(_ list: [Profile]) {
        do {
            try Store.save(list)
            reload()
        } catch { self.error = error.localizedDescription }
    }
    func add() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Watch Microphone"
        panel.message = "Choose an app that uses your mic for dictation. Calls and streaming apps should stay off this list."
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        let name = url.deletingPathExtension().lastPathComponent
        if Discovery.isCallOrStream(id) || id == Bundle.main.bundleIdentifier {
            error = "Choose the app you dictate into."
            return
        }
        error = nil
        if let i = profiles.firstIndex(where: { $0.id == id.lowercased() }) {
            var list = profiles
            list[i].enabled = true
            change(list)
        } else { change(profiles + [Profile(name: name, bundleID: id, enabled: true)]) }
    }
    func start() {
        guard !running && !waiting else { return }
        reload()
        error = nil
        speakerNote = speakers.update(percent:nil)
        duplicateDriver = DriverFiles.inspect() == .duplicate
        guard !duplicateDriver else { error = DriverFiles.duplicate.instructions; return }
        guard let mic = Inputs.driver else { error = "TurnOff driver unavailable. Check the installation."; return }
        legacyDriver = Inputs.string(mic, kAudioObjectPropertyName) == "OffComms"
        if denied {
            error = "Allow TurnOff under Privacy & Security → Microphone, then restart the app."
            return
        }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            waiting = true
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in
                DispatchQueue.main.async {
                    self?.waiting = false
                    self?.start()
                }
            }
            return
        }
        do {
            try bridge.start()
            startedUID = Inputs.input.flatMap(Inputs.uid)
            input = Inputs.input.flatMap { Inputs.string($0, kAudioObjectPropertyName) } ?? "System microphone"
            running = true
            // Common modes keep releases and the dictation tail running while a menu is open.
            let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.applyExtras() }
            RunLoop.main.add(timer, forMode: .common)
            refreshTimer = timer
            runID += 1
            let ticket = runID
            monitor.start(profiles: profiles, configError: configError, manual: manual, realAudio: true,
                checkRoute: { [bridge] in bridge.routeValid() },
                checkSilence: { [bridge] in bridge.confirmedSilence },
                gate: { [bridge, weak monitor] value in bridge.setMuted(value, evidenceAge: monitor?.evidenceAge ?? 1) }) { [weak self] next in
                    DispatchQueue.main.async {
                        guard let self, self.runID == ticket else { return }
                        if next.hardwareChanged {
                            self.stop()
                            let device = Inputs.input
                            let newUID = device.flatMap(Inputs.uid)
                            let switched = newUID != nil && newUID != self.startedUID
                            if switched {
                                let name = device.flatMap { Inputs.string($0, kAudioObjectPropertyName) } ?? "another microphone"
                                self.error = "Input changed to " + name + ". Press Start to use it."
                            } else {
                                self.error = "The microphone stopped responding. Check your input or press Start."
                            }
                            let idle = Inputs.driver.flatMap { Inputs.values($0,kAudioDevicePropertyDeviceIsRunningSomewhere)?.first } == 0
                            guard !switched || idle else { return }
                            let now = ProcessInfo.processInfo.systemUptime
                            if now - self.lastRetry > 5, let uid = newUID ?? self.startedUID {
                                self.lastRetry = now
                                let stopped = self.runID
                                DispatchQueue.main.asyncAfter(deadline:.now()+0.5) {
                                    guard self.runID == stopped, Inputs.input.flatMap(Inputs.uid) == uid else { return }
                                    if switched && Inputs.driver.flatMap({ Inputs.values($0,kAudioDevicePropertyDeviceIsRunningSomewhere)?.first }) != 0 { return }
                                    self.start()
                                }
                            }
                            return
                        }
                        if self.snap.dictating && !next.dictating {
                            self.dictationUntil = ProcessInfo.processInfo.systemUptime + 0.17
                        }
                        self.snap = next
                        self.applyExtras()
                        self.didChange?()
                    }
                }
        } catch {
            bridge.stop()
            self.error = error.localizedDescription
        }
        didChange?()
    }
    func stop() {
        runID += 1
        refreshTimer?.invalidate()
        refreshTimer = nil
        dictationUntil = -Double.infinity
        monitor.stop()
        bridge.stop()
        running = false
        _ = playback.update(percent:nil)
        speakerNote = speakers.update(percent:nil)
        let released = discord.stop()
        nativeOwned = false
        nativeNote = released == "Check Discord mute" ? released : "Ready"
        snap = Snapshot()
        didChange?()
    }
}
