import Foundation

@main private enum IntegrationTest {
    static func main() {
        do { try withTestInput(run) }
        catch { fputs("FAIL integration: \(error)\n", stderr); exit(1) }
    }

    // Only detector inputs are session files and the explicit manual switch.
    // Do not start any dictation app or open the default microphone.
    static func run(_ probe: Probe) throws {
        let fs = FileManager.default
        try fs.createDirectory(at: Store.hooks, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard try Store.sessionIDs().isEmpty else { throw Failure("An external dictation session is already active.") }
        let bridge = AudioBridge()
        try bridge.startTestTone()
        defer { bridge.stop() }
        let monitor = Monitor()
        monitor.start(profiles: [], configError: nil, manual: false, realAudio: false,
                      gate: { bridge.setMuted($0) }, deliver: { snapshot in
            print("Monitor: \(snapshot.reason), sessions=\(snapshot.hookCount)")
        })
        defer { monitor.stop() }
        func session() throws -> URL {
            let url = Store.hooks.appendingPathComponent(UUID().uuidString)
            let start = ProcessInfo.processInfo.systemUptime
            try fs.createDirectory(at: url, withIntermediateDirectories: false)
            repeat {
                if let ack = try? String(contentsOf: url.appendingPathComponent("ack"), encoding: .utf8),
                   ack == "muted" {
                    let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1_000
                    print(String(format: "Hook acknowledged in %.1f ms", elapsed))
                    return url
                }
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.005))
            } while ProcessInfo.processInfo.systemUptime - start < 2
            try? fs.removeItem(at: url)
            throw Failure("Missing acknowledgement for a session")
        }
        try probe.measure("conversation", tone: true, settling: 0.60)
        let first = try session()
        defer { try? fs.removeItem(at: first) }
        try probe.measure("first session", tone: false, settling: 0.10)
        let second = try session()
        defer { try? fs.removeItem(at: second) }
        try probe.measure("two sessions", tone: false, settling: 0.10)
        try fs.removeItem(at: first)
        try probe.measure("second remains", tone: false, settling: 0.40)
        try fs.removeItem(at: second)
        try probe.measure("last session ended", tone: true, settling: 0.60)
        monitor.configure([], error: nil, manual: true)
        try probe.measure("manual mute", tone: false, settling: 0.10)
        monitor.configure([], error: "Simulated profile error", manual: false)
        try probe.measure("invalid config", tone: false, settling: 0.40)
        monitor.configure([], error: nil, manual: false)
        try probe.measure("profiles valid", tone: true, settling: 0.60)
        monitor.stop()
        try probe.measure("monitor stopped", tone: false, settling: 0.10)
        print("PASS installed driver + Monitor, two acknowledged sessions, manual mute, error recovery and shutdown")
    }
}
