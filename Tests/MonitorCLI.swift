// Integrates the installed Hex discovery/transport, regular profiles and command hooks.
// No audio device is opened. Use while Hex is open and idle.
import AppKit

@main enum MonitorCLI {
    static func main() throws {
        try Store.prepare()
        guard try Store.sessionIDs().isEmpty else { exit(2) }
        let monitor = Monitor()
        let profiles = try Store.load()
        let queue = DispatchQueue(label:"test-observer")
        var last = Snapshot()
        monitor.start(profiles: profiles, configError: nil, manual: false, realAudio: false,
            gate: { _ in }, deliver: { snapshot in
                queue.sync { last = snapshot }
                print(snapshot.hex, snapshot.reason, snapshot.muted)
            })
        defer { monitor.stop() }
        func check(_ muted: Bool, _ count: Int) {
            let deadline = Date(timeIntervalSinceNow: 2)
            repeat {
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.025))
                if queue.sync(execute: { last.hex == "Idle" && last.hookCount == count && last.muted == muted }) { return }
            } while Date() < deadline
            fputs("Unexpected monitor state. Check that Hex is running and no profile is recording.\n",stderr)
            exit(1)
        }
        func command(_ args: [String]) throws -> String {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("offcomms")
            let pipe = Pipe()
            p.standardOutput = pipe
            p.arguments = args
            try p.run()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else { exit(1) }
            return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        check(false, 0)
        let first = try command(["begin"])
        check(true,1)
        let second = try command(["begin"])
        check(true,2)
        _ = try command(["end",first])
        _ = try command(["end",first])
        check(true,1)
        _ = try command(["end",second])
        check(false,0)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 3))
        check(false,0)
        print("PASS live Hex status plus begin / end / duplicate end / overlap")
    }
}
