// A second process opens only OffComms. Monitor should identify it automatically.
// The test process receives no shortcuts, hooks or app-specific notifications.
import Foundation
import CoreAudio

@main private enum SelectedAppTest {
    static func main() {
        do { try withTestInput(run) }
        catch { fputs("FAIL selected app: \(error)\n", stderr); exit(1) }
    }

    static func run(_ probe: Probe) throws {
        try FileManager.default.createDirectory(at: Store.hooks, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard try Store.sessionIDs().isEmpty else { throw Failure("An external session is active") }
        let bridge = AudioBridge()
        try bridge.startTestTone()
        defer { bridge.stop() }
        let monitor = Monitor()
        let selected = Profile(name: "Test Reader", bundleID: "wtf.zayd.offcomms.test-reader", enabled: true)
        let detected = DispatchSemaphore(value: 0)
        monitor.start(profiles: [selected], configError: nil, manual: false, realAudio: false,
                      gate: { bridge.setMuted($0) }, deliver: { snapshot in
            print("Monitor: \(snapshot.reason)")
            if snapshot.active.contains(selected.name) && snapshot.muted { detected.signal() }
        })
        defer { monitor.stop() }
        try probe.measure("reader absent", tone: true, settling: 0.60)
        let reader = Process()
        let pipe = Pipe()
        reader.executableURL = URL(fileURLWithPath: CommandLine.arguments[1])
        reader.standardInput = pipe
        try reader.run()
        defer { if reader.isRunning { pipe.fileHandleForWriting.closeFile(); reader.waitUntilExit() } }
        guard detected.wait(timeout: .now() + 3) == .success else {
            let ids = Inputs.values(Inputs.system, kAudioHardwarePropertyProcessObjectList) ?? []
            let id = ids.first { Inputs.values($0, kAudioProcessPropertyPID)?.first == UInt32(reader.processIdentifier) }
            let bundle = id.flatMap { Inputs.string($0, kAudioProcessPropertyBundleID) }
            throw Failure("Reader not detected. Running=\(reader.isRunning), Core Audio bundle ID=\(bundle ?? "missing")")
        }
        try probe.measure("reader active", tone: false, settling: 0.10)
        guard reader.isRunning else { throw Failure("Reader unexpectedly exited") }
        pipe.fileHandleForWriting.closeFile()
        reader.waitUntilExit()
        guard reader.terminationStatus == 0 else { throw Failure("Test reader exited \(reader.terminationStatus)") }
        try probe.measure("reader exited", tone: true, settling: 0.65)
        print("PASS second-process capture automatically silenced and restored the virtual microphone")
    }
}
