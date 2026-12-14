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

enum Store {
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
            throw NSError(domain: "OffComms", code: 1, userInfo: [NSLocalizedDescriptionKey: "Check apps.json for missing or duplicate app IDs."])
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
