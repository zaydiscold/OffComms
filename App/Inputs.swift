import CoreAudio
import AppKit

enum Inputs {
    static let micUID = "wtf.zayd.offcomms.microphone"
    static let system = AudioObjectID(kAudioObjectSystemObject)
    struct Process {
        let bundle: String
        let devices: [String]
        var parents: [String] = []
        var call: CallApp? { CallApp.identify(bundle) }
        var discord: Bool { call == .discord }
        func triggers(_ profile: Profile) -> Bool {
            guard call == nil else { return false }
            return profile.matches(bundle) || parents.contains(where:profile.matches)
        }
    }
    static func values(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [UInt32]? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: 0)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr else { return nil }
        if size == 0 { return [] }
        guard size % 4 == 0 else { return nil }
        var result = [UInt32](repeating: 0, count: Int(size) / 4)
        let status = result.withUnsafeMutableBytes { AudioObjectGetPropertyData(id, &address, 0, nil, &size, $0.baseAddress!) }
        guard status == noErr, size % 4 == 0, Int(size) / 4 <= result.count else { return nil }
        return Int(size) / 4 == result.count ? result : Array(result.prefix(Int(size) / 4))
    }
    static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var result: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: result))
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &result) == noErr else { return nil }
        return result?.takeRetainedValue() as String?
    }
    static func uid(_ id: UInt32) -> String? { string(id, kAudioDevicePropertyDeviceUID) }
    static var driver: UInt32? {
        values(system,kAudioHardwarePropertyDevices)?.first { uid($0) == micUID }
    }
    static var input: UInt32? { values(system, kAudioHardwarePropertyDefaultInputDevice)?.first }
    // Confined to the scan queue. Cache only which HAL objects need inspection,
    // never their recording state or their route. Unidentified objects stay in the scan.
    struct WatchList {
        private var prior: [UInt32] = []
        private var selected: [UInt32] = []
        private var rules: [Profile] = []
        private var refreshed = -Double.infinity

        mutating func scan(_ profiles: [Profile], now: Double) -> [Process]? {
            guard let ids = values(system, kAudioHardwarePropertyProcessObjectList) else { return nil }
            if ids != prior || profiles != rules || now - refreshed >= 1 {
                selected = ids.filter { id in
                    guard let name = string(id, kAudioProcessPropertyBundleID), !name.isEmpty else { return true }
                    return CallApp.identify(name) != nil || profiles.contains { $0.matches(name) }
                }
                prior = ids
                rules = profiles
                refreshed = now
            }
            return Inputs.scan(selected, routesForAll:false)
        }
    }
    static func scan() -> [Process]? {
        guard let ids = values(system, kAudioHardwarePropertyProcessObjectList) else { return nil }
        return scan(ids, routesForAll:true)
    }
    private static func scan(_ ids: [UInt32], routesForAll: Bool) -> [Process]? {
        var processes: [Process] = []
        for id in ids {
            var address = AudioObjectPropertyAddress(mSelector:kAudioProcessPropertyIsRunningInput,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
            var active: UInt32 = 0, size: UInt32 = 4
            let status = AudioObjectGetPropertyData(id,&address,0,nil,&size,&active)
            if status == kAudioHardwareBadObjectError,
               let current = values(system,kAudioHardwarePropertyProcessObjectList), !current.contains(id) { continue }
            guard status == noErr, size == 4 else { return nil }
            guard active != 0 else { continue }
            var bundle = string(id, kAudioProcessPropertyBundleID) ?? ""
            var parents: [String] = []
            if bundle.isEmpty {
                guard let raw = values(id,kAudioProcessPropertyPID)?.first else { return nil }
                let pid = pid_t(bitPattern:raw)
                bundle = NSRunningApplication(processIdentifier:pid)?.bundleIdentifier ?? ""
                if bundle.isEmpty {
                    let names = CommandSources.identities(pid:pid)
                    guard let first = names.first else { return nil }
                    bundle = first
                    parents = Array(names.dropFirst())
                    if let call = names.first(where:{ CallApp.identify($0) != nil }) { bundle = call }
                }
            }
            let needRoute = routesForAll || CallApp.identify(bundle) != nil
            let devices = needRoute ? values(id, kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeInput)?.map { uid($0) ?? "unresolved" } ?? [] : []
            processes.append(Process(bundle: bundle, devices: devices, parents: parents))
        }
        return processes
    }
}

enum CallApp: String, CaseIterable {
    case discord = "Discord", teams = "Teams", zoom = "Zoom", slack = "Slack", webex = "Webex"
    var roots: [String] {
        switch self {
        case .discord: return ["com.hnc.discord","com.hnc.discordcanary","com.hnc.discordptb","com.discord"]
        case .teams: return ["com.microsoft.teams2","com.microsoft.teams","com.microsoft.teams2canary"]
        case .zoom: return ["us.zoom.xos"]
        case .slack: return ["com.tinyspeck.slackmacgap"]
        case .webex: return ["com.cisco.webex","com.cisco.webexmeetingsapp","com.webex.meetingmanager"]
        }
    }
    static func identify(_ name: String) -> Self? {
        let id = name.lowercased()
        return allCases.first { app in app.roots.contains { id == $0 || id.hasPrefix($0 + ".") } }
    }
}

enum CommandSources {
    static let names = ["claude":"Claude Code","grok":"Grok CLI","codex":"Codex CLI","opencode":"OpenCode CLI","hermes":"Hermes CLI"]
    static func paths(_ binary:String) -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let dirs = ["/usr/local/bin","/opt/homebrew/bin",home+"/.local/bin",home+"/.grok/bin",home+"/.opencode/bin",home+"/.claude/local"]
        return dirs.map { URL(fileURLWithPath:$0).appendingPathComponent(binary) }
            .filter { FileManager.default.isExecutableFile(atPath:$0.path) }
    }
    // Auto-updating tools (Claude Code, Grok) repoint their symlink at a new
    // versioned binary. Resolve again on a miss, at most once a second, and keep
    // earlier targets so a session started before the update still matches.
    struct AliasCache {
        private(set) var known: [String:String]
        private var refreshed: Double
        init(_ known: [String:String], at now: Double) { self.known = known; refreshed = now }
        mutating func lookup(_ path: String, now: Double, resolve: () -> [String:String]) -> String? {
            if let hit = known[path] { return hit }
            guard now - refreshed >= 1 else { return nil }
            refreshed = now
            known.merge(resolve()) { _, latest in latest }
            return known[path]
        }
    }
    private static let aliasLock = NSLock()
    private static var aliases = AliasCache(resolveAliases(), at: ProcessInfo.processInfo.systemUptime)
    static var nativeAliases: [String:String] { aliasLock.withLock { aliases.known } }
    static func alias(_ path: String) -> String? {
        aliasLock.withLock {
            aliases.lookup(path, now: ProcessInfo.processInfo.systemUptime) { resolveAliases() }
        }
    }
    // A script's interpreter is shared with other commands and must never become a global alias.
    static func resolveAliases(_ candidates: (String) -> [URL] = paths) -> [String:String] {
        var result = [String:String]()
        for binary in names.keys {
            for path in candidates(binary) {
                let real = path.resolvingSymlinksInPath()
                guard !["node","bun","sh","zsh","bash","deno","ruby"].contains(real.lastPathComponent),
                      !real.lastPathComponent.hasPrefix("python"),
                      let file = try? FileHandle(forReadingFrom:real) else { continue }
                defer { try? file.close() }
                guard let magic = try? file.read(upToCount:4),
                      [[0xcf,0xfa,0xed,0xfe],[0xca,0xfe,0xba,0xbe],[0xca,0xfe,0xba,0xbf]].contains(Array(magic)) else { continue }
                result[real.path] = binary
            }
        }
        return result
    }
    // PROC_PIDTBSDINFO is refused (EPERM) for root-owned processes such as
    // /usr/bin/login, which Terminal, iTerm and Ghostty place between the app
    // and its shell. The short form carries the parent and works for any user.
    static func parent(of pid: pid_t) -> pid_t? {
        var info = proc_bsdshortinfo()
        let bytes = Int32(MemoryLayout.size(ofValue:info))
        guard proc_pidinfo(pid,PROC_PIDT_SHORTBSDINFO,0,&info,bytes) == bytes else { return nil }
        return pid_t(bitPattern:info.pbsi_ppid)
    }
    static func installed() -> [Profile] {
        return names.compactMap { binary,name in
            guard !paths(binary).isEmpty else { return nil }
            return Profile(name:name,bundleID:"cli:"+binary,enabled:false)
        }.sorted { $0.name < $1.name }
    }
    // Walk the process tree only for mic users without a bundle ID. Never read
    // arguments, environment, terminal text, browser URLs or keystrokes.
    static func identities(pid:pid_t) -> [String] {
        var current = pid, result = [String]()
        var path = [CChar](repeating:0,count:4096)
        for _ in 0..<12 where current > 1 {
            guard let next = parent(of:current),
                  proc_pidpath(current,&path,UInt32(path.count)) > 0 else { break }
            let url = URL(fileURLWithPath:String(cString:path))
            let executable = url.lastPathComponent.lowercased()
            if executable.hasPrefix("python") && url.path.contains("/.hermes/") { result.append("cli:hermes") }
            let name = alias(url.path) ?? (executable == "claude.exe" ? "claude" : executable)
            if !name.isEmpty { result.append("cli:" + name) }
            if let host = NSRunningApplication(processIdentifier:current),
               let app = host.bundleIdentifier, !app.isEmpty {
                // A command launched by an editor is not that editor's recorder.
                // Only an explicit terminal rule applies to all its commands.
                if CallApp.identify(app) != nil || Discovery.isTerminal(app,name:host.localizedName ?? "") {
                    result.append(app)
                }
                break
            }
            current = next
        }
        return result
    }
}

enum CallRoute: Equatable {
    case unknown, inactive, other, offcomms

    static func classify(_ processes: [Inputs.Process]?, for app: CallApp = .discord) -> Self {
        guard let processes else { return .unknown }
        let calls = processes.filter { $0.call == app }
        guard !calls.isEmpty else { return .inactive }
        let devices = calls.flatMap(\.devices)
        if devices.contains(where: { $0 != Inputs.micUID && $0 != "unresolved" }) { return .other }
        if calls.contains(where: { $0.devices.isEmpty }) || devices.contains("unresolved") { return .unknown }
        return .offcomms
    }
}
