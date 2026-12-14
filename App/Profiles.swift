import Foundation

struct Profile: Codable, Identifiable, Equatable {
    let name: String
    let bundleID: String
    var enabled: Bool
    var id: String { bundleID.lowercased() }
    var isHex: Bool { id == "anomaly.hex" }
    func matches(_ process: String) -> Bool {
        let lower = process.lowercased()
        return lower == id || (!id.hasPrefix("cli:") && lower.hasPrefix(id + "."))
    }
}

enum DriverFiles {
    static let folder = URL(fileURLWithPath:"/Library/Audio/Plug-Ins/HAL", isDirectory:true)
    case missing, legacy, current, duplicate
    static func inspect(_ folder: URL = folder) -> Self {
        let files = FileManager.default
        let old = files.fileExists(atPath:folder.appendingPathComponent("OffComms.driver").path)
        let new = files.fileExists(atPath:folder.appendingPathComponent("TurnOff.driver").path)
        return old ? (new ? .duplicate : .legacy) : (new ? .current : .missing)
    }
    var instructions: String {
        switch self {
        case .duplicate: return "Two copies of the same driver are installed. After your call, move only OffComms.driver to Trash. Keep TurnOff.driver and restart your Mac."
        case .legacy: return "After your call, move OffComms.driver to Trash. Copy TurnOff.driver from the disk image into Audio Drivers, then restart your Mac."
        case .current: return "The driver is installed. TurnOff will start when the mic appears. If it stays missing, restart your Mac after your call."
        case .missing: return "Drag TurnOff.driver from the disk image to Audio Drivers and approve the copy."
        }
    }
}

enum Store {
    // Keep the original lock, hooks and profiles shared across upgrades.
    static let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/OffComms")
    static let profiles = root.appendingPathComponent("apps.json")
    static let hooks = root.appendingPathComponent("sessions")
    static let builtin = [
        Profile(name: "Hex", bundleID: "anomaly.hex", enabled: true),
        Profile(name: "ChatGPT", bundleID: "com.openai.codex", enabled: true),
        Profile(name: "ChatGPT Classic", bundleID: "com.openai.chat", enabled: true),
        Profile(name: "Claude", bundleID: "com.anthropic.claudefordesktop", enabled: true),
        Profile(name: "Wispr Flow", bundleID: "com.electron.wispr-flow", enabled: true),
        Profile(name: "T3 Code", bundleID: "com.t3tools.t3code", enabled: false),
        Profile(name: "Cursor", bundleID: "com.todesktop.230313mzl4w4u92", enabled: false)
    ]
    static func prepare() throws {
        try FileManager.default.createDirectory(at: hooks, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if !FileManager.default.fileExists(atPath: profiles.path) { try save(builtin) }
    }
    static func load() throws -> [Profile] {
        let list = try JSONDecoder().decode([Profile].self, from: Data(contentsOf: profiles))
        guard Set(list.map(\.id)).count == list.count,
            list.allSatisfy({ !$0.name.isEmpty && !$0.id.isEmpty && !$0.id.contains("/") }) else {
            throw NSError(domain: "TurnOff", code: 1, userInfo: [NSLocalizedDescriptionKey: "Check apps.json for missing or duplicate app IDs."])
        }
        return list
    }
    static func save(_ list: [Profile]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(list).write(to: profiles, options: .atomic)
    }
    static func sessionIDs() throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: hooks.path).filter { UUID(uuidString: $0) != nil })
    }
}
