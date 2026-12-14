import AppKit

@main struct FeedbackTests {
    static func main() {
        for screen in [CGRect(x:0,y:25,width:1440,height:845), CGRect(x:-1920,y:-300,width:1920,height:1080)] {
            for size in [CGSize(width:96,height:28), CGSize(width:310,height:42)] {
                for x in [-10000, 25, 10000] {
                    let rect = CGRect(origin: CGPoint(x:x,y:x),size:size)
                    let saved = Placement.moved(rect,within:screen,display:1)
                    let placed = saved.frame(size:size,within:screen)
                    precondition(screen.contains(placed))
                    precondition(Placement.moved(placed,within:screen,display:1) == saved)
                }
                let start = Placement.initial.frame(size:size,within:screen)
                precondition(start.midX == screen.midX && start.maxY == screen.maxY - 8)
            }
        }
        print("PASS badge position, reset, sizes and screen bounds")
        let screen = CGRect(x:0,y:41,width:1512,height:908)
        let settings = CGRect(x:772,y:97,width:740,height:625)
        let guide = GuideSlot.place(window:settings,visible:screen)
        precondition(!guide.beside && screen.contains(guide.frame))
        precondition(guide.frame.minX+27 == settings.minX+264 && guide.frame.maxY == settings.minY-2)
        let low = GuideSlot.place(window:settings.offsetBy(dx:-200,dy:-55),visible:screen)
        precondition(low.beside && low.frame.maxX < settings.minX-200+232 && screen.contains(low.frame))
        print("PASS permission guide tracks Settings, aligns with add and clears the Dock")
        var snap = Snapshot()
        snap.discord = .offcomms
        snap.muted = true
        snap.active = ["Hex"]
        snap.hex = "Recording"
        precondition(snap.reason == "Hex is recording")
        precondition(snap.banner == .checking, "A decision is not a confirmed silent buffer")
        snap.outputSilent = true
        precondition(snap.banner == .silent)
        precondition(snap.headline == "Discord input silent")
        snap.discord = .other
        precondition(snap.banner == .wrongInput && !snap.headline.contains("silent"))
        snap.discord = .unknown
        precondition(snap.banner == .unknown)
        snap.discord = .inactive
        precondition(snap.banner == nil)
        snap.discord = .offcomms
        snap.muted = false
        precondition(snap.banner == nil && snap.headline == "Discord input open")
        precondition(CallRoute.classify(nil) == .unknown)
        precondition(CallRoute.classify([]) == .inactive)
        let call = Inputs.Process(bundle: "com.hnc.DiscordCanary.helper.Renderer", devices: [Inputs.micUID])
        let bypass = Inputs.Process(bundle:"com.hnc.Discord",devices:["built-in"])
        precondition(CallRoute.classify([call]) == .offcomms)
        precondition(CallRoute.classify([call, bypass]) == .other)
        precondition(CallRoute.classify([.init(bundle:"com.hnc.Discord",devices:[])]) == .unknown)
        precondition(CallApp.identify("com.hnc.Discordish") == nil)
        let teams = Inputs.Process(bundle:"com.microsoft.teams2.helper",devices:[Inputs.micUID])
        let real = Inputs.Process(bundle:"com.microsoft.teams2",devices:["physical"])
        precondition(CallRoute.classify([teams,call],for:.teams) == .offcomms)
        precondition(CallRoute.classify([teams,real],for:.teams) == .other)
        snap.muted = true
        snap.outputSilent = true
        snap.routes = [.discord:.offcomms,.teams:.other]
        precondition(snap.banner == .wrongInput && snap.headline == "Check Teams input")
        snap.routes[.teams] = .unknown
        precondition(snap.banner == .unknown && !snap.headline.contains("silent"))
        snap.routes = [.teams:.offcomms]
        precondition(snap.headline == "Teams input silent" && snap.discord == .inactive)
        precondition(Snapshot.unknownRoutes.count == CallApp.allCases.count && Snapshot.unknownRoutes.values.allSatisfy { $0 == .unknown })
        precondition(!Profile(name:"Claude Code",bundleID:"cli:claude",enabled:true).matches("cli:claude.other"))
        let child = Inputs.Process(bundle:"cli:sox",devices:[],parents:["cli:claude","com.mitchellh.ghostty"])
        precondition(child.triggers(Profile(name:"Claude Code",bundleID:"cli:claude",enabled:true)))
        precondition(child.triggers(Profile(name:"Ghostty",bundleID:"com.mitchellh.ghostty",enabled:true)))
        precondition(!child.triggers(Profile(name:"Other",bundleID:"cli:grok",enabled:true)))
        precondition(!teams.triggers(Profile(name:"Teams",bundleID:"com.microsoft.teams2",enabled:true)))
        print("PASS distinct call routes, bypass priority, exact helper boundaries and command ancestry")
        commandIdentityChecks()
        let audio = AudioGate(delayFrames: 0)
        var block = [Float](repeating:1,count:512)
        precondition(!audio.confirmedSilence)
        for _ in 0..<5 { block.withUnsafeMutableBufferPointer { audio.pull($0) } }
        precondition(audio.confirmedSilence && block.allSatisfy { $0 == 0 })
        audio.setMuted(false)
        precondition(!audio.confirmedSilence)
        audio.setMuted(true)
        precondition(!audio.confirmedSilence)
        print("PASS feedback requires routed Discord and fresh silent output, clears on resume and warns on bypass")
    }

    static func commandIdentityChecks() {
        // Terminal, iTerm and Ghostty start shells through root-owned /usr/bin/login.
        // The walk must cross it to reach the terminal app; launchd stands in for it here.
        precondition(CommandSources.parent(of: 1) == 0, "parent lookup refused for a root-owned process")
        precondition(CommandSources.parent(of: getpid()) == getppid())
        let me = URL(fileURLWithPath: CommandLine.arguments[0]).lastPathComponent.lowercased()
        let names = CommandSources.identities(pid: getpid())
        precondition(names.first == "cli:" + me, "own identity: \(names)")
        var walk = getpid(), login = false
        while walk > 1, let next = CommandSources.parent(of: walk) {
            var path = [CChar](repeating: 0, count: 4096)
            if proc_pidpath(walk, &path, UInt32(path.count)) > 0, String(cString: path) == "/usr/bin/login" { login = true }
            if NSRunningApplication(processIdentifier: walk)?.bundleIdentifier != nil { break }
            walk = next
        }
        precondition(!login || names.contains("cli:login"), "ancestry stopped at /usr/bin/login: \(names)")

        // Auto-update: the symlink moves to a new versioned binary while OffComms runs.
        var calls = 0
        var table = ["/v1/claude": "claude"]
        var cache = CommandSources.AliasCache(table, at: 0)
        precondition(cache.lookup("/v1/claude", now: 0.1) { calls += 1; return table } == "claude" && calls == 0)
        table = ["/v2/2.1.333": "claude"]
        precondition(cache.lookup("/v2/2.1.333", now: 0.5) { calls += 1; return table } == nil && calls == 0,
                     "refresh is rate limited")
        precondition(cache.lookup("/v2/2.1.333", now: 1.0) { calls += 1; return table } == "claude" && calls == 1)
        precondition(cache.lookup("/v1/claude", now: 1.1) { calls += 1; return [:] } == "claude", "earlier session still matches")
        precondition(cache.lookup("/bin/zsh", now: 1.5) { calls += 1; return table } == nil && calls == 1)

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("offcomms-alias-\(getpid())")
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = FileManager.default
        try! fm.createDirectory(at: root.appendingPathComponent("versions"), withIntermediateDirectories: true)
        try! fm.createDirectory(at: root.appendingPathComponent("bin"), withIntermediateDirectories: true)
        for version in ["2.1.332", "2.1.333"] {
            try! fm.copyItem(atPath: "/usr/bin/true", toPath: root.appendingPathComponent("versions/\(version)").path)
        }
        try! Data("#!/bin/sh\n".utf8).write(to: root.appendingPathComponent("versions/script"))
        let link = root.appendingPathComponent("bin/claude")
        func point(_ target: String) -> [String:String] {
            try? fm.removeItem(at: link)
            try! fm.createSymbolicLink(at: link, withDestinationURL: root.appendingPathComponent("versions/\(target)"))
            return CommandSources.resolveAliases { $0 == "claude" ? [link] : [] }
        }
        let real = root.resolvingSymlinksInPath().path
        precondition(point("2.1.332") == [real + "/versions/2.1.332": "claude"])
        precondition(point("2.1.333") == [real + "/versions/2.1.333": "claude"], "updated target")
        precondition(point("script").isEmpty, "a script is never an alias")
        print("PASS command ancestry crosses root-owned login, aliases follow auto-updates and keep earlier sessions")
    }
}
