import Foundation
import CoreAudio

private func require(_ value: @autoclosure () -> Bool, _ note: String, line: UInt = #line) {
    if !value() { fputs("FAIL Behavior.swift:\(line): \(note)\n", stderr); exit(1) }
}

private func decisionChecks() {
    var decision = Decision()
    func muted(_ now: Double, _ hex: String? = "idle", _ fn: Bool = false,
               _ active: Set<String> = [], uncertain: Bool = false) -> Bool {
        decision.update(now: now, hex: hex, fn: fn, active: active, uncertain: uncertain)
    }
    require(muted(0, "unknown", uncertain: true), "startup while a probe is unresolved")
    require(!muted(1), "known idle")
    require(muted(2, "idle", true), "Fn early close")
    require(muted(2.49), "Fn released early before Hex reports")
    require(!muted(2.51), "cancelled Fn must recover")
    require(muted(3, "recording"), "Hex button without Fn")
    require(muted(4, "recording", false, ["Claude", "Web"]), "overlapping sources")
    require(muted(5, "transcribing", false, ["Web"]), "last source remains")
    require(muted(5.19, nil), "trailing protection")
    require(!muted(5.21, "transcribing"), "release during transcription")
    require(muted(6, "unexpected"), "unknown Hex state fails closed")
    require(muted(7, nil, false, [], uncertain: true), "incomplete app scan fails closed")
    require(muted(7.15, nil), "uncertainty protection")
    require(!muted(8, nil, true), "Fn alone while Hex is disabled")
    require(muted(9, nil, false, ["session A", "session B"]), "two independent hooks")
    require(muted(10, nil, false, ["session B"]), "first hook released")
    require(!muted(11, nil), "all hooks finished")
    let profile = Profile(name: "Demo", bundleID: "net.example.Demo", enabled: true)
    require(profile.matches("NET.example.demo.helper"), "helper process")
    require(!profile.matches("net.example.DemoCopy"), "unrelated app with same prefix")
    require(!Store.builtin.contains { $0.matches("com.hnc.DiscordCanary") || $0.matches("com.obsproject.obs-studio") },
            "calls and stream must not close their own gate")
    print("PASS detection: early Fn, cancellation, capture, overlaps, unknown states, trailing protection, helper matching")
}

private extension AudioGate {
    func send(_ samples: [Float]) { samples.withUnsafeBufferPointer { push($0) } }
    func take(_ n: Int) -> [Float] {
        var out = [Float](repeating: .nan, count: n)
        out.withUnsafeMutableBufferPointer { pull($0) }
        return out
    }
}

private func gateChecks() {
    let gate = AudioGate()
    let delay = 5_760
    let privateMarker: Float = -0.75
    let publicMarker: Float = 0.5
    func burst(_ marker: Float, _ n: Int) { gate.send([Float](repeating: marker, count: n)) }
    func silence(_ n: Int) -> Bool { gate.take(n).allSatisfy { $0 == 0 } }
    burst(privateMarker, 30_000)
    require(silence(30_000), "startup closed")
    gate.setMuted(false)
    burst(publicMarker, delay)
    require(silence(delay), "guard delay")
    gate.setMuted(false)
    burst(publicMarker, 256)
    require(gate.take(256).allSatisfy { $0 == publicMarker }, "repeated open must not reset delay")
    // Worst legal detection time. The entire private prefix is waiting in the delay.
    burst(privateMarker, delay)
    require(gate.take(delay).allSatisfy { $0 == publicMarker }, "first syllable escaped within guard window")
    gate.setMuted(true)
    burst(privateMarker, 8000)
    require(silence(12000), "mute must discard delayed samples")
    gate.setMuted(false)
    burst(publicMarker, delay)
    require(silence(512), "reopen did not reset delay")
    burst(publicMarker, 512)
    require(gate.take(512).allSatisfy { $0 == publicMarker }, "stale tail on reopen")
    // Positive control: prove the test is sensitive to detection that arrives too late.
    burst(privateMarker, delay + 1)
    let tooLate = gate.take(delay + 1)
    require(tooLate.last == privateMarker && tooLate.dropLast().allSatisfy { $0 == publicMarker },
            "expected the first private frame to escape just beyond the delay")
    gate.setMuted(true)
    gate.setMuted(false)
    burst(privateMarker, 100_000)
    gate.setMuted(true)
    gate.setMuted(false)
    burst(publicMarker, 100_000)
    let afterOverflow = gate.take(100_000)
    require(afterOverflow.contains(publicMarker) && afterOverflow.allSatisfy { $0 == publicMarker || $0 == 0 }, "overflow retained private audio")
    print("PASS default gate: startup, exact guard boundary, one-frame-late control, mute, resume, overflow")
}

private func modelChecks() {
    // Deterministic varying producer and consumer chunk sizes cross ring wrap repeatedly.
    var seed: UInt64 = 1
    func next(_ bound: Int) -> Int {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Int(seed >> 32) % bound
    }
    for delay in [0, 1, 127, 512, 5760] {
        let gate = AudioGate(delayFrames: delay)
        var model = [Float]()
        var muted = true
        for step in 0..<3000 {
            if next(30) == 0 || step == 0 {
                let state = step == 0 ? false : next(2) == 1
                gate.setMuted(state)
                if state != muted { model.removeAll(keepingCapacity: true) }
                muted = state
            }
            let n = next(1025)
            let samples = [Float](repeating: Float(step + 1) / 3000, count: n)
            gate.send(samples)
            if !muted {
                model.append(contentsOf: samples)
                if model.count > delay + 16384 { model.removeFirst(model.count - delay - 16384) }
            }
            let requested = next(1025)
            let available = min(requested, max(0, model.count - delay))
            let expected = Array(model.prefix(available)) + [Float](repeating: 0, count: requested - available)
            require(gate.take(requested) == expected, "model delay=\(delay), step=\(step)")
            model.removeFirst(available)
        }
    }
    print("PASS gate reference model: 15,000 variable-block cycles across five delays")
}

@main private enum Behavior {
    static func main() {
        decisionChecks()
        gateChecks()
        modelChecks()
        converterChecks()
        watchdogChecks()
    }
}

private func converterChecks() {
    for rate in [8000, 16000, 24000, 44100, 48000, 96000, 192000, 384000] {
        for channels in [1, 2] {
            let converter = MicConverter(rate: Double(rate))
            let gate = AudioGate(delayFrames: 0)
            gate.setMuted(false)
            var count = 0
            var inputFrames = 0
            while inputFrames < rate {
                let chunk = min(rate - inputFrames, 1021)
                var data = [Float](repeating: -0.25, count: channels * chunk)
                for i in 0..<chunk { data[i * channels] = 0.5 }
                data.withUnsafeMutableBytes { bytes in
                    let buffer = AudioBuffer(mNumberChannels: UInt32(channels),
                                             mDataByteSize: UInt32(bytes.count),
                                             mData: bytes.baseAddress)
                    converter.consume(buffer, at: .max, into: gate)
                }
                let values = gate.take(6500)
                require(values.allSatisfy { $0 == 0.5 || $0 == 0 }, "channel crossover at \(rate)")
                count += values.prefix(while: { $0 != 0 }).count
                inputFrames += chunk
            }
            require(abs(count - 48000) <= 1, "\(rate)Hz × \(channels) channels yielded \(count) frames")
        }
    }
    print("PASS 8 input rates, mono and stereo, 48 kHz conversion over irregular input packets")
}

private func watchdogChecks() {
    let gate = AudioGate(delayFrames: 0, watchdogMS: 90)
    let speech = [Float](repeating: 0.25, count: 256)
    let silence = [Float](repeating: 0, count: 256)
    gate.setMuted(false)
    speech.withUnsafeBufferPointer { gate.push($0, capturedAt: 1) }
    require(gate.take(256) == silence, "packet captured before unmute must be rejected")
    gate.send(speech)
    require(gate.take(256) == speech, "watchdog baseline")
    for _ in 0..<6 {
        gate.send(speech)
        _ = gate.take(1)
        Thread.sleep(forTimeInterval: 0.020)
    }
    require(gate.take(256) == silence, "no new control heartbeat")
    gate.setMuted(false)
    require(gate.take(256) == silence, "old packet survived watchdog reset")
    gate.send(speech)
    for _ in 0..<6 {
        gate.setMuted(false)
        _ = gate.take(1)
        Thread.sleep(forTimeInterval: 0.020)
    }
    require(gate.take(256) == silence, "no new input heartbeat")
    let stalled = AudioGate(delayFrames: 0, watchdogMS: 90)
    stalled.setMuted(false)
    stalled.send(speech)
    for _ in 0..<6 {
        stalled.setMuted(false)
        stalled.send(silence)
        Thread.sleep(forTimeInterval: 0.020)
    }
    require(stalled.take(256) == silence, "stale packet replayed after output stall")
    gate.setMuted(false)
    gate.send(speech)
    require(gate.take(256) == speech, "failed to recover with fresh input")
    print("PASS watchdog: detector stall, mic stall, sink stall, stale timestamps and recovery")
}
