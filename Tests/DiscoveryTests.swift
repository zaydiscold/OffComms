import Foundation

@main enum DiscoveryTests {
    static func main() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at:root) }
        let old = root.appendingPathComponent("OffComms.driver")
        let new = root.appendingPathComponent("TurnOff.driver")
        precondition(DriverFiles.inspect(root) == .missing)
        try files.createDirectory(at:old, withIntermediateDirectories:true)
        precondition(DriverFiles.inspect(root) == .legacy)
        try files.createDirectory(at:new, withIntermediateDirectories:true)
        precondition(DriverFiles.inspect(root) == .duplicate)
        try files.removeItem(at:old)
        precondition(DriverFiles.inspect(root) == .current)
        print("PASS missing, prior, duplicate and upgraded driver layouts")
        let installed = root.appendingPathComponent("Applications")
        @discardableResult func app(_ path: String, _ bundle: String, mic: Bool = false,
                                    web: Bool = false, under: URL? = nil) throws -> URL {
            let url = (under ?? installed).appendingPathComponent(path + ".app")
            let contents = url.appendingPathComponent("Contents")
            try files.createDirectory(at:contents, withIntermediateDirectories:true)
            var dictionary: [String:Any] = ["CFBundleIdentifier": bundle]
            if mic { dictionary["NSMicrophoneUsageDescription"] = "Record" }
            if web { dictionary["CFBundleURLTypes"] = [["CFBundleURLSchemes": ["https","HTTP"]]] }
            let data = try PropertyListSerialization.data(fromPropertyList:dictionary,format:.binary,options:0)
            try data.write(to:contents.appendingPathComponent("Info.plist"))
            return url
        }
        let wispr = try app("Wispr Flow","com.electron.wispr-flow")
        try app("Contents/Frameworks/Wispr Helper","com.electron.wispr-flow.helper",mic:true,under:wispr)
        try app("superwhisper","test.voice")
        try app("Hermes","com.nousresearch.hermes",mic:true)
        try app("Raycast","com.raycast.macos",mic:true)
        try app("Grok Bot","com.anysphere.sand")
        try app("Renamed browser","com.google.Chrome")
        try app("Brave Browser","com.brave.Browser")
        try app("Firefox","org.mozilla.firefox")
        try app("Browser XYZ","test.browser",web:true)
        try app("Utilities/Terminal","com.apple.Terminal")
        try app("iTerm","com.googlecode.iterm2",web:true)
        try app("Ghostty","com.mitchellh.ghostty")
        try app("Unknown Recorder","test.mic",mic:true)
        try app("Unrelated","test.game")
        try app("Teams","com.microsoft.teams2",mic:true)
        try app("Discord Canary","com.hnc.DiscordCanary",mic:true)
        try app("OBS","com.obsproject.obs-studio",mic:true)
        try app("TurnOff","wtf.zayd.offcomms",mic:true)
        let duplicate = try app("Another copy","COM.NousResearch.HERMES",mic:true,under:root)
        let outside = try app("Running","test.external",mic:true,under:root)
        let apps = Discovery.scan(roots:[installed],running:[wispr,duplicate,outside])
        let dict = Dictionary(uniqueKeysWithValues:apps.map { ($0.name,$0.kind) })
        precondition(apps.count == 14 && apps.allSatisfy { !$0.profile.enabled })
        precondition(dict["Wispr Flow"] == .dictation && dict["superwhisper"] == .dictation)
        precondition(dict["Raycast"] == .assistant && dict["Hermes"] == .assistant && dict["Grok Bot"] == .assistant)
        for key in ["Firefox","Brave Browser","Renamed browser","Browser XYZ"] { precondition(dict[key] == .browser) }
        for key in ["Terminal","iTerm","Ghostty"] { precondition(dict[key] == .terminal) }
        precondition(dict["Running"] == .other && dict["Unknown Recorder"] == .other)
        precondition(Discovery.isCallOrStream("com.microsoft.teams2.helper"))
        precondition(Discovery.isCallOrStream("com.hnc.DiscordCanary.helper.Renderer"))
        precondition(!Discovery.isCallOrStream("com.microsoft.teams2ish"))
        precondition(Discovery.isTerminal("com.mitchellh.ghostty", name:"Renamed"))
        precondition(!Discovery.isTerminal("com.t3tools.t3code",name:"T3 Code"))
        precondition(!Discovery.isTerminal("com.openai.codex",name:"ChatGPT"))
        let saved = [Profile(name:"My own label",bundleID:"COM.NOUSRESEARCH.HERMES",enabled:true),
                     Profile(name:"Left off",bundleID:"test.voice",enabled:false)]
        let merged = Discovery.merging(apps + apps,into:saved)
        precondition(merged.count == apps.count && Array(merged.prefix(2)) == saved)
        precondition(Discovery.merging(apps,into:merged) == merged)
        precondition(merged[0].matches("com.nousresearch.hermes.helper.Renderer"))
        precondition(!merged[0].matches("com.nousresearch.hermesExtra"))
        print("PASS app discovery, helper matching, call exclusions, opt-in rules and profile preservation")
        if CommandLine.arguments.contains("--installed") {
            let actual = Discovery.scan()
            for kind in Discovery.Kind.allCases {
                let group = actual.filter { $0.kind == kind }
                print(kind.label, group.count)
                if kind != .other { for app in group { print("  ",app.name,app.bundleID) } }
            }
        }
    }
}
