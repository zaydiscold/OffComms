import AppKit
import Foundation

enum Discovery {
    enum Kind: Int, CaseIterable {
        case dictation, assistant, browser, terminal, other

        var label: String {
            switch self {
            case .dictation: return "Dictation"
            case .assistant: return "Assistants and editors"
            case .browser: return "Browsers"
            case .terminal: return "Terminals"
            case .other: return "Other mic-capable apps"
            }
        }

        var hint: String {
            switch self {
            case .dictation: return "Check that the mic turns off between recordings. Some apps keep it open."
            case .assistant: return "Any mic use can mute the call, including voice chats and meetings."
            case .browser: return "Watches the whole browser. A call in another tab can keep you muted. Shared helpers like WebKit can hide mic use. Test first."
            case .terminal: return "Applies to all tabs. Tools such as Claude Code may record in a separate process. Use a session hook for one command."
            case .other: return "This app declares microphone use. Test it before relying on it for dictation."
            }
        }
    }

    struct App: Identifiable, Equatable {
        let name: String
        let bundleID: String
        let kind: Kind
        var id: String { bundleID.lowercased() }
        var profile: Profile { Profile(name: name, bundleID: bundleID, enabled: false) }
    }

    static func isCallOrStream(_ bundleID: String) -> Bool {
        let id = bundleID.lowercased()
        let roots = [
            "wtf.zayd.offcomms", "com.hnc.discord", "com.hnc.discordcanary", "com.hnc.discordptb",
            "com.discord", "com.microsoft.teams", "com.microsoft.teams2", "com.microsoft.teams2canary",
            "us.zoom.xos", "com.tinyspeck.slackmacgap", "com.apple.facetime", "com.apple.ichat",
            "com.obsproject.obs-studio", "com.streamlabs.slobs", "com.cisco.webex", "com.cisco.webexmeetingsapp",
            "net.whatsapp.whatsapp", "ru.keepcoder.telegram", "org.telegram.desktop", "org.whispersystems.signal-desktop",
            "com.skype.skype", "com.webex.meetingmanager", "com.valvesoftware.steam"
        ]
        return roots.contains { id == $0 || id.hasPrefix($0 + ".") }
    }

    private static let known: [Kind: Set<String>] = [
        .dictation: ["anomaly.hex", "com.electron.wispr-flow"],
        .assistant: ["com.openai.codex", "com.openai.chat", "com.anthropic.claudefordesktop",
                     "com.anthropic.operon", "com.nousresearch.hermes", "com.anysphere.sand",
                     "com.raycast.macos", "com.t3tools.t3code", "com.todesktop.230313mzl4w4u92",
                     "com.microsoft.vscode", "dev.zed.zed", "dev.kiro.desktop",
                     "com.google.antigravity", "com.google.antigravity-ide", "ai.elementlabs.lmstudio"],
        .browser: ["com.google.chrome", "com.brave.browser", "org.mozilla.firefox", "com.apple.safari",
                   "com.microsoft.edgemac", "at.studio.asidebrowser", "com.google.disco"],
        .terminal: ["com.apple.terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty",
                    "dev.warp.warp-stable", "com.cmuxterm.app"],
        .other: ["org.hammerspoon.hammerspoon"]
    ]

    // Names only help sort a suggestion. A rule always uses the installed bundle's own ID.
    private static let names: [Kind: Set<String>] = [
        .dictation: ["wispr flow", "superwhisper", "super whisper", "macwhisper", "voiceink",
                     "handy", "aqua voice", "willow", "willow voice", "typewhisper", "voibe", "monologue",
                     "buzz", "fluidvoice", "voicenotes", "whispertalk", "whispering", "whisper writer"],
        .assistant: ["hermes", "chatgpt", "claude", "grok", "grok bot", "raycast", "cursor",
                     "opencode", "codex", "windsurf", "perplexity", "t3 code", "copilot", "gemini"],
        .browser: ["chrome", "google chrome", "chromium", "firefox", "firefox nightly", "firefox developer edition",
                   "firefox esr", "brave", "brave browser", "safari", "safari technology preview", "microsoft edge",
                   "vivaldi", "opera", "opera gx", "arc", "dia", "zen", "zen browser", "waterfox",
                   "duckduckgo", "comet", "chatgpt atlas", "aside", "orion", "tor browser"],
        .terminal: ["terminal", "iterm", "iterm2", "warp", "ghostty", "cmux", "alacritty", "kitty",
                    "wezterm", "hyper", "rio", "tabby", "terminus", "wave", "wave terminal"]
    ]

    static func isTerminal(_ bundleID: String, name: String) -> Bool {
        known[.terminal]?.contains(bundleID.lowercased()) == true ||
            names[.terminal]?.contains(name.lowercased()) == true
    }

    static func candidate(name: String, bundleID: String, declaresMic: Bool, handlesWeb: Bool) -> App? {
        let id = bundleID.lowercased()
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !title.contains(where: { $0.isNewline }),
              !id.isEmpty, !id.contains("/"), !id.contains(where: { $0.isWhitespace }),
              !isCallOrStream(id) else { return nil }
        let lower = title.lowercased()
        let kind = Kind.allCases.first { known[$0]?.contains(id) == true }
            ?? Kind.allCases.first { names[$0]?.contains(lower) == true }
            ?? (handlesWeb ? .browser : declaresMic ? .other : nil)
        guard let kind else { return nil }
        return App(name:title, bundleID:bundleID, kind:kind)
    }

    static func scan() -> [App] {
        let roots = [URL(fileURLWithPath:"/Applications"),
                     FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
                     URL(fileURLWithPath:"/System/Applications")]
        let running = NSWorkspace.shared.runningApplications.compactMap {
            $0.activationPolicy == .regular ? $0.bundleURL : nil
        }
        return scan(roots: roots, running: running)
    }

    // Do this on demand, away from the audio and monitor queues. Skip embedded app bundles.
    static func scan(roots: [URL], running: [URL]) -> [App] {
        var found = [String: App]()
        var seen = Set<URL>()
        func inspect(_ url: URL) {
            guard url.pathExtension.lowercased() == "app", seen.insert(url.standardizedFileURL).inserted,
                  let data = try? Data(contentsOf: url.appendingPathComponent("Contents/Info.plist")),
                  let info = try? PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any],
                  let id = info["CFBundleIdentifier"] as? String else { return }
            let handlers = info["CFBundleURLTypes"] as? [[String:Any]] ?? []
            let schemes = Set(handlers.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }.map { $0.lowercased() })
            guard let result = candidate(name:url.deletingPathExtension().lastPathComponent, bundleID:id,
                                         declaresMic:info["NSMicrophoneUsageDescription"] is String,
                                         handlesWeb:schemes.isSuperset(of:["http","https"])),
                  found[result.id] == nil else { return }
            found[result.id] = result
        }
        func visit(_ directory: URL, depth: Int) {
            let keys: Set<URLResourceKey> = [.isDirectoryKey,.isPackageKey,.isSymbolicLinkKey]
            guard let files = try? FileManager.default.contentsOfDirectory(at:directory,
                includingPropertiesForKeys:Array(keys),options:[.skipsHiddenFiles]) else { return }
            for url in files.sorted(by: { $0.path < $1.path }) {
                if url.pathExtension.lowercased() == "app" { inspect(url); continue }
                guard depth > 0, let values = try? url.resourceValues(forKeys:keys),
                      values.isDirectory == true, values.isPackage == false, values.isSymbolicLink == false else { continue }
                visit(url, depth:depth-1)
            }
        }
        for root in roots { visit(root, depth:1) }
        for url in running { inspect(url) }
        return found.values.sorted {
            if $0.kind != $1.kind { return $0.kind.rawValue < $1.kind.rawValue }
            let compared = $0.name.localizedStandardCompare($1.name)
            return compared == .orderedSame ? $0.id < $1.id : compared == .orderedAscending
        }
    }

    static func merging(_ installed: [App], into current: [Profile]) -> [Profile] {
        var ids = Set(current.map(\.id))
        return current + installed.compactMap {
            guard !isCallOrStream($0.id), ids.insert($0.id).inserted else { return nil }
            return $0.profile
        }
    }
}
