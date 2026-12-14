import Foundation

@main private enum LiveTest {
    static func main() {
        do { try withTestInput(run) }
        catch { fputs("FAIL Live: \(error)\n", stderr); exit(1) }
    }

    static func run(_ probe: Probe) throws {
        try probe.measure("no writer", tone: false, settling: 0.25)
        let bridge = AudioBridge()
        try bridge.startTestTone()
        defer { bridge.stop() }
        bridge.setMuted(true)
        try probe.measure("initial mute", tone: false, settling: 0.25)
        bridge.setMuted(false)
        try probe.measure("conversation", tone: true, settling: 0.40)
        bridge.setMuted(true)
        try probe.measure("dictating", tone: false, settling: 0.10)
        bridge.setMuted(false)
        try probe.measure("resumed", tone: true, settling: 0.40)
        bridge.stop()
        try probe.measure("writer stopped", tone: false, settling: 0.10)
        print("PASS installed virtual input with synthetic tone and digital silence")
    }
}
