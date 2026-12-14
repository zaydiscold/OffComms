// Opt-in installed-driver test. No default audio endpoint, physical input or recording file.
import Foundation
import CoreAudio

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

private func check(_ result: OSStatus, _ call: String) throws {
    if result != noErr { throw Failure("\(call) returned \(result)") }
}

private func idleDevice(_ id: String) throws -> AudioDeviceID {
    var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslateUIDToDevice,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var uid = id as CFString
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    var device = AudioDeviceID(kAudioObjectUnknown)
    try withUnsafePointer(to: &uid) { p in
        try check(AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr,
            UInt32(MemoryLayout<CFString>.size), p, &size, &device), "Resolve \(id)")
    }
    guard device != kAudioObjectUnknown else { throw Failure("Missing installed device \(id)") }
    var running: UInt32 = 0
    addr.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
    try check(AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &running), "Check \(id)")
    guard running == 0 else { throw Failure("Device \(id) is in use. Quit OffComms and disconnect all call apps.") }
    return device
}

private struct Measurement {
    var frames = 0
    var energy = 0.0
    var peak: Float = 0
    var invalid = 0
    var crossings = 0
    var previous: Float = 0
}

final class Probe {
    private let lock = NSLock()
    private var current = Measurement()

    func append(_ buffers: UnsafePointer<AudioBufferList>) {
        let b = buffers.pointee.mBuffers
        lock.lock()
        defer { lock.unlock() }
        guard buffers.pointee.mNumberBuffers == 1, b.mNumberChannels == 1, let data = b.mData else {
            current.invalid += 1
            return
        }
        let frames = Int(b.mDataByteSize) / MemoryLayout<Float>.stride
        let samples = data.assumingMemoryBound(to: Float.self)
        for i in 0..<frames {
            let v = samples[i]
            if !v.isFinite { current.invalid += 1; continue }
            if current.previous <= 0 && v > 0 { current.crossings += 1 }
            current.previous = v
            current.peak = max(current.peak, abs(v))
            current.energy += Double(v * v)
        }
        current.frames += frames
    }

    private func snapshot() -> Measurement {
        lock.lock()
        defer { lock.unlock() }
        let m = current
        current = Measurement()
        return m
    }

    func measure(_ phase: String, tone: Bool, settling: Double) throws {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: settling))
        _ = snapshot()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.50))
        let m = snapshot()
        guard m.invalid == 0, m.frames >= 16000 else {
            throw Failure("\(phase): \(m.invalid) invalid buffers/samples, \(m.frames) frames. Check macOS input permission.")
        }
        let rms = sqrt(m.energy / Double(m.frames))
        let hz = Double(m.crossings) * 48000 / Double(m.frames)
        print(String(format: "%@: %d frames, RMS %.7f, peak %.7f, %.1f Hz", phase, m.frames, rms, m.peak, hz))
        if tone {
            guard rms > 0.002, (395...485).contains(hz) else {
                throw Failure("\(phase): expected 440 Hz tone, check macOS input permission and routing")
            }
        } else if m.peak != 0 { throw Failure("\(phase): expected digital silence") }
    }
}

func withTestInput(_ test: (Probe) throws -> Void) throws {
    let mic = try idleDevice("wtf.zayd.offcomms.microphone")
    _ = try idleDevice("wtf.zayd.offcomms.microphone.sink")
    let probe = Probe()
    var proc: AudioDeviceIOProcID?
    try check(AudioDeviceCreateIOProcIDWithBlock(&proc, mic, nil) { _, input, _, _, _ in
        probe.append(input)
    }, "Create monitor")
    guard let proc else { throw Failure("Missing IOProcID") }
    defer { AudioDeviceDestroyIOProcID(mic, proc) }
    try check(AudioDeviceStart(mic, proc), "Start monitor")
    defer { AudioDeviceStop(mic, proc) }
    try test(probe)
}
