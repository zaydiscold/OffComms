// Read ONLY the virtual mic. Count frames, never persist audio or touch the call.
import AppKit
import CoreAudio
import os

private struct Counts {
    var frames = 0
    var nonzero = 0
}

@main enum Observe {
    static func main() {
        do { try observe() }
        catch { fputs("\(error)\n",stderr); exit(2) }
    }
    static func observe() throws {
        guard let input = Inputs.driver, Inputs.uid(input) == Inputs.micUID else { throw Failure("OffComms missing") }
        let hooks = CommandLine.arguments.dropFirst().first == "--hooks"
        if hooks {
            guard let inputs = Inputs.scan(), inputs.allSatisfy({ ["wtf.zayd.offcomms","anomaly.hex"].contains($0.bundle) }),
                  NSRunningApplication.runningApplications(withBundleIdentifier:"wtf.zayd.offcomms").count == 1, try Store.sessionIDs().isEmpty,
                  Inputs.values(input,kAudioDevicePropertyDeviceIsRunningSomewhere)?.first == 0 else {
                throw Failure("Requires OffComms with no calls, other recording apps or sessions")
            }
        }
        let counts = OSAllocatedUnfairLock(initialState: Counts())
        var id: AudioDeviceIOProcID?
        let result = AudioDeviceCreateIOProcIDWithBlock(&id, input, nil) { _, buffers, _, _, _ in
            let b = buffers.pointee.mBuffers
            guard b.mNumberChannels == 1, let raw = b.mData else {return}
            let n = Int(b.mDataByteSize) / MemoryLayout<Float>.size
            let p = raw.assumingMemoryBound(to: Float.self)
            var nonzero = 0
            for i in 0..<n where p[i] != 0 { nonzero += 1 }
            counts.withLock { [nonzero] in $0.frames += n; $0.nonzero += nonzero }
        }
        guard result == 0, let id else {throw Failure("Cannot observe virtual input")}
        defer { AudioDeviceDestroyIOProcID(input, id) }
        guard AudioDeviceStart(input, id) == noErr else { throw Failure("Cannot start virtual input") }
        defer { AudioDeviceStop(input,id) }
        if hooks {
            func window(_ label: String, silent: Bool) throws {
                Thread.sleep(forTimeInterval:0.6)
                counts.withLock { $0 = Counts() }
                Thread.sleep(forTimeInterval:0.85)
                let result = counts.withLock { $0 }
                print("\(label) frames=\(result.frames) nonzero=\(result.nonzero)")
                guard result.frames > 24000, silent == (result.nonzero == 0) else { throw Failure("Unexpected virtual mic output") }
            }
            try window("before",silent:false)
            let command = Process()
            command.executableURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("offcomms")
            command.arguments = ["run","/bin/sleep","2.5"]
            try command.run()
            do {
                defer { command.waitUntilExit() }
                try window("during",silent:true)
                guard command.isRunning else { throw Failure("Command ended early") }
            }
            guard command.terminationStatus == 0, try Store.sessionIDs().isEmpty else { throw Failure("Command or cleanup failed") }
            try window("after",silent:false)
            print("PASS local command silence and recovery")
            return
        }
        let queue = DispatchQueue(label:"observe")
        let probe = HexProbe(queue:queue)
        let deadline = Date(timeIntervalSinceNow: Double(CommandLine.arguments.dropFirst().first ?? "20") ?? 20)
        var previous = ""
        var windows = 0
        var off = Counts(), on = Counts()
        while Date() < deadline {
            let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "anomaly.hex").first?.processIdentifier
            let state = queue.sync { probe.read(now:ProcessInfo.processInfo.systemUptime, process:pid) ?? "closed" }
            let discord = (Inputs.scan() ?? []).filter(\.discord)
            let routed = !discord.isEmpty && discord.allSatisfy { Set($0.devices) == [Inputs.micUID] }
            let key = "\(state), Discord routed=\(routed)"
            let chunk = counts.withLock { s in let copy = s; s = Counts(); return copy }
            if key != previous {
                print(key)
                previous = key
                windows = 0
            }
            windows += 1
            // Exclude transition windows. The separate offline test covers the buffer edge.
            if windows >= 9 && routed {
                if state == "recording" { off.frames += chunk.frames; off.nonzero += chunk.nonzero }
                if state == "idle" { on.frames += chunk.frames; on.nonzero += chunk.nonzero }
            }
            if windows == 10 {print("sample frames=\(chunk.frames) nonzero=\(chunk.nonzero)"); fflush(stdout)}
            RunLoop.current.run(until: Date(timeIntervalSinceNow:0.05))
        }
        print("Discord input while Hex idle: \(on.frames) frames, \(on.nonzero) nonzero")
        print("Discord input during Hex recording: \(off.frames) frames, \(off.nonzero) nonzero")
        if off.nonzero > 0 { exit(1) }
        if off.frames < 24000 || on.nonzero == 0 { exit(2) }
    }
}
