import AppKit
import CoreAudio

struct Snapshot: Equatable {
    var muted = true
    var reason: String {
        if let problem { return problem }
        if active.contains("Manual mute") { return "Manual mute is on" }
        if active.contains("Hex") && hex == "Recording" { return "Hex is recording" }
        if active.contains("External session") { return "A dictation session is active" }
        if let first = active.sorted().first {
            return active.count == 1 ? "\(first) is using the mic" : "\(active.count) apps are using the mic"
        }
        if muted { return "Brief pause around dictation" }
        return route == .offcomms ? "Mic audio goes to the call input" : "Ready when an app uses OffComms"
    }
    var hex = "Waiting"
    var active = Set<String>()
    var routes: [CallApp:CallRoute] = [:]
    static let unknownRoutes = Dictionary(uniqueKeysWithValues: CallApp.allCases.map { ($0, CallRoute.unknown) })
    var discord: CallRoute {
        get { routes[.discord] ?? .inactive }
        set { routes[.discord] = newValue }
    }
    var route: CallRoute {
        if routes.values.contains(.other) { return .other }
        if routes.values.contains(.unknown) { return .unknown }
        return routes.values.contains(.offcomms) ? .offcomms : .inactive
    }
    var target: String {
        let names = CallApp.allCases.filter { routes[$0] == route }.map(\.rawValue)
        return names.count == 1 ? names[0] : "Call"
    }
    var routeLabel: String {
        let names = CallApp.allCases.filter { routes[$0] == route }.map(\.rawValue)
        let title = names.joined(separator:" + ")
        switch route {
        case .inactive: return "No active call mic detected"
        case .unknown: return "Checking call inputs"
        case .other: return title + (names.count == 1 ? " uses another mic" : " use other mics")
        case .offcomms: return title + (names.count == 1 ? " uses OffComms" : " use OffComms")
        }
    }
    var outputSilent = false
    var dictating = false
    enum Banner { case checking, silent, wrongInput, unknown }
    var banner: Banner? {
        switch route {
        case .other: return .wrongInput
        case .unknown: return .unknown
        case .inactive: return nil
        case .offcomms: return muted ? (outputSilent ? .silent : .checking) : nil
        }
    }
    var headline: String {
        switch banner {
        case .wrongInput: return "Check \(target) input"
        case .unknown: return "Checking call inputs"
        case .checking: return "Silencing \(target)…"
        case .silent: return "\(target) input silent"
        case nil:
            if route == .offcomms { return "\(target) input open" }
            return muted ? "Call feed muted" : "Call feed ready"
        }
    }
    var hardwareChanged = false
    var hookCount = 0
    var problem: String?
}

/// The audio gate gets a heartbeat even while a menu or file picker is open.
final class Monitor {
    private let queue = DispatchQueue(label: "wtf.zayd.offcomms.monitor", qos: .userInteractive)
    private let scanner = DispatchQueue(label: "wtf.zayd.offcomms.scan", qos: .userInitiated)
    private var watchList = Inputs.WatchList()
    private var scanning = false
    private var scanTime = -Double.infinity
    private var routeCheck = -Double.infinity
    private var generation = 0
    private lazy var hex = HexProbe(queue: queue)
    private var timer: DispatchSourceTimer?
    private var decision = Decision()
    private var last = Snapshot()
    // Consumed synchronously on this queue when refreshing the hardware gate.
    private(set) var evidenceAge: Double = 1
    private var profiles: [Profile] = []
    private var manual = false
    private var configError: String?
    private var inputs: [Inputs.Process]?
    private var sessions: Set<String>?
    private var lastScan = -Double.infinity
    private var lastPID = -Double.infinity
    private var hexPID: pid_t?
    private var source: UInt32?
    private var device: UInt32?
    private var checkSilence: (() -> Bool)?
    private var checkRoute: (() -> Bool)?
    private var control: ((Bool) -> Void)?
    private var deliver: ((Snapshot) -> Void)?
    private var lastAcknowledged = Set<String>()
    private var changed = false

    func start(profiles: [Profile], configError: String?, manual: Bool, realAudio: Bool,
               checkRoute: (() -> Bool)? = nil, checkSilence: (() -> Bool)? = nil, gate: @escaping (Bool) -> Void, deliver: @escaping (Snapshot) -> Void) {
        stop()
        queue.sync {
            self.profiles = profiles.filter(\.enabled)
            self.configError = configError
            self.manual = manual
            self.source = realAudio ? Inputs.input : nil
            self.device = realAudio ? Inputs.driver : nil
            self.checkRoute = checkRoute
            self.checkSilence = checkSilence
            self.control = gate
            self.deliver = deliver
            self.last = Snapshot()
            scanning = false
            sessions = nil
            inputs = nil
            scanTime = -Double.infinity
            routeCheck = -Double.infinity
            decision = Decision()
            // systemUptime pauses during sleep, so a Hex reply from before a
            // stop can look fresh after a restart. Begin with no Hex evidence.
            hex = HexProbe(queue: queue)
            hexPID = nil
            self.lastScan = -Double.infinity
            self.lastPID = -Double.infinity
            self.changed = realAudio && (source == nil || device == nil)
            self.lastAcknowledged = []
            let timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
            timer.setEventHandler { [weak self] in autoreleasepool { self?.sample() } }
            timer.schedule(deadline: .now(), repeating: .milliseconds(10), leeway: .milliseconds(1))
            self.timer = timer
            timer.resume()
        }
    }
    func configure(_ profiles: [Profile], error: String?, manual: Bool) {
        queue.sync {
            let previous = self.profiles
            self.profiles = profiles.filter(\.enabled)
            self.configError = error
            self.manual = manual
            if timer != nil && previous != self.profiles {
                generation += 1
                scanning = false
                inputs = nil
                scanTime = -Double.infinity
            }
            self.lastPID = -Double.infinity
            self.lastScan = -Double.infinity
            if timer != nil { sample() }
        }
    }
    func stop() {
        queue.sync {
            generation += 1
            timer?.cancel()
            timer = nil
            control?(true)
            control = nil
            checkRoute = nil
            checkSilence = nil
            deliver = nil
        }
    }
    private func sample() {
        guard let control else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let fn = CGEventSource.flagsState(.combinedSessionState).contains(.maskSecondaryFn)
        if now - lastScan >= 0.029 {
            if !scanning {
                scanning = true
                let ticket = generation
                scanner.async { [weak self, profiles] in
                    let processes = self?.watchList.scan(profiles,now:now)
                    let sessions = try? Store.sessionIDs()
                    self?.queue.async { [weak self] in
                        guard let self, self.generation == ticket else { return }
                        self.inputs = processes
                        self.sessions = sessions
                        self.scanTime = now
                        self.scanning = false
                    }
                }
            }
            lastScan = now
        }
        if now - routeCheck > 0.24 {
            if checkRoute?() == false { changed = true }
            routeCheck = now
        }
        let watchHex = profiles.contains(where: \.isHex)
        let hexInput = inputs?.contains { $0.bundle == "anomaly.hex" } == true
        if now - lastPID >= 0.20 || (hexPID == nil && hexInput) {
            hexPID = watchHex ? NSRunningApplication.runningApplications(withBundleIdentifier: "anomaly.hex").first?.processIdentifier : nil
            lastPID = now
        }
        let state = hex.read(now: now, process: watchHex ? hexPID : nil) ?? (watchHex && hexInput ? "unknown" : nil)
        var result = Snapshot()
        result.hex = state?.capitalized ?? (watchHex ? "Closed" : "Off")
        let running = inputs ?? []
        for profile in profiles where !profile.isHex && running.contains(where: { $0.triggers(profile) }) {
            result.active.insert(profile.name)
        }
        if state == "recording" { result.active.insert("Hex") }
        result.dictating = !result.active.isEmpty || !(sessions?.isEmpty ?? true)
        if manual { result.active.insert("Manual mute") }
        result.hookCount = sessions?.count ?? 0
        if result.hookCount > 0 { result.active.insert("External session") }
        if let inputs {
            for app in Set(inputs.compactMap(\.call)) { result.routes[app] = CallRoute.classify(inputs,for:app) }
        } else { result.routes = Snapshot.unknownRoutes }
        result.hardwareChanged = changed
        if changed { result.problem = "Audio device changed" }
        else if let configError { result.problem = configError }
        else if inputs == nil { result.problem = "Checking audio devices" }
        else if sessions == nil { result.problem = "Check session folder" }
        else if let state, !["idle", "recording", "transcribing"].contains(state) { result.problem = "Waiting for Hex" }
        let finished = ProcessInfo.processInfo.systemUptime
        if finished - scanTime > 0.090 || finished - now > 0.020 {
            result.problem = "Rechecking inputs"
            result.routes = Snapshot.unknownRoutes
            lastScan = -Double.infinity
        }
        result.muted = decision.update(now: finished, hex: state, fn: fn, active: result.active, uncertain: result.problem != nil)
        let oldest = min(scanTime, lastScan, state == nil ? now : hex.lastSuccess)
        evidenceAge = max(0, ProcessInfo.processInfo.systemUptime - oldest)
        control(result.muted)
        result.outputSilent = result.muted && checkSilence?() == true
        if let sessions, sessions != lastAcknowledged {
            for id in sessions.subtracting(lastAcknowledged) {
                let url = Store.hooks.appendingPathComponent(id)
                if FileManager.default.fileExists(atPath: url.path) {
                    try? Data("muted".utf8).write(to: url.appendingPathComponent("ack"), options: .atomic)
                }
            }
            lastAcknowledged = sessions
        }
        if result != last {
            last = result
            deliver?(result)
        }
    }
}
