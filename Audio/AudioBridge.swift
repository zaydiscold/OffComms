import CoreAudio
import Foundation

private struct BridgeError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

private enum Devices {
    static let system = AudioObjectID(kAudioObjectSystemObject)
    static let uid = "wtf.zayd.offcomms.microphone"

    static func lookup(_ uid: String) -> AudioDeviceID {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslateUIDToDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout.size(ofValue: device))
        var qualifier = uid as CFString
        let status = withUnsafePointer(to: &qualifier) {
            AudioObjectGetPropertyData(system, &address, UInt32(MemoryLayout<CFString>.size),
                                       $0, &size, &device)
        }
        return status == noErr ? device : 0
    }

    static func read<T>(_ device: AudioDeviceID, _ selector: AudioObjectPropertySelector,
                        _ initial: T, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) throws -> T {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope,
                                                 mElement: kAudioObjectPropertyElementMain)
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        let result = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, $0)
        }
        guard result == noErr, size == MemoryLayout<T>.size else {
            throw BridgeError("Audio device unavailable (\(result))")
        }
        return value
    }

    static func defaultInput() throws -> AudioDeviceID {
        try read(system, kAudioHardwarePropertyDefaultInputDevice, AudioDeviceID(0))
    }

    static func inputRate(_ device: AudioDeviceID) throws -> Double {
        let asbd = try read(device, kAudioDevicePropertyStreamFormat, AudioStreamBasicDescription(),
                            scope: kAudioObjectPropertyScopeInput)
        guard asbd.mFormatID == kAudioFormatLinearPCM, asbd.mBitsPerChannel == 32,
              asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              (8000...384000).contains(asbd.mSampleRate) else {
            throw BridgeError("Unsupported microphone format")
        }
        return asbd.mSampleRate
    }
}

/// Installed once per device. AudioDeviceStop quiesces its callbacks before
/// destroying the proc and releasing its associated buffers.
private final class DeviceIO {
    let device: AudioDeviceID
    private var proc: AudioDeviceIOProcID?

    init(_ device: AudioDeviceID, callback: @escaping AudioDeviceIOBlock) throws {
        self.device = device
        let created = AudioDeviceCreateIOProcIDWithBlock(&proc, device, nil, callback)
        guard created == noErr, let id = proc else {
            throw BridgeError("Could not attach audio device (\(created))")
        }
        let started = AudioDeviceStart(device, id)
        if started != noErr {
            AudioDeviceDestroyIOProcID(device, id)
            proc = nil
            throw BridgeError("Could not start audio device (\(started))")
        }
    }

    deinit {
        if let proc {
            AudioDeviceStop(device, proc)
            AudioDeviceDestroyIOProcID(device, proc)
        }
    }
}

/// Normalize the first input channel into the driver's mono 48 kHz stream.
/// A persistent fractional position prevents drift at fractional rates, e.g.
/// 44.1 kHz. No audio from the previous packet is needed after a mute.
final class MicConverter {
    private let stride: Double
    private var position = 0.0
    private let scratch = UnsafeMutablePointer<Float>.allocate(capacity: 4096)
    init(rate: Double) {
        stride = rate / 48_000
        scratch.initialize(repeating: 0, count: 4096)
    }

    deinit {
        scratch.deinitialize(count: 4096)
        scratch.deallocate()
    }

    func consume(_ buffer: AudioBuffer, at timestamp: UInt64, into gate: AudioGate) {
        guard let data = buffer.mData, buffer.mNumberChannels > 0 else { return }
        let channels = Int(buffer.mNumberChannels)
        let frames = Int(buffer.mDataByteSize) / MemoryLayout<Float>.stride / channels
        guard frames > 0 else { return }
        let src = data.assumingMemoryBound(to: Float.self)
        if channels == 1 && stride == 1 {
            gate.push(.init(start: src, count: frames), capturedAt: timestamp)
            return
        }
        while position < Double(frames) {
            var count = 0
            while count < 4096 && position < Double(frames) {
                let index = Int(position)
                let first = src[index * channels]
                let next = src[min(index + 1, frames - 1) * channels]
                scratch[count] = first + Float(position - Double(index)) * (next - first)
                count += 1
                position += stride
            }
            gate.push(.init(start: scratch, count: count), capturedAt: timestamp)
        }
        position -= Double(frames)
    }
}

private final class TestTone {
    private var phase = 0.0
    func fill(_ output: UnsafeMutableBufferPointer<Float>, gate: AudioGate) {
        for i in output.indices {
            output[i] = 0.16 * Float(sin(phase))
            phase += 2 * Double.pi * 440 / 48_000
            if phase >= 2 * Double.pi { phase -= 2 * Double.pi }
        }
        gate.push(.init(output))
    }
}

/// Call controls from a single serial queue. The two devices exchange audio through AudioGate.
/// Leaving the physical input as the system default keeps OBS and dictation
/// on the original signal. Only clients selecting OffComms hear this route.
final class AudioBridge {
    private var input: DeviceIO?
    private var sink: DeviceIO?
    private var gate = AudioGate()
    private var rate = 0.0
    private var muted = true

    var confirmedSilence: Bool { gate.confirmedSilence }
    var running: Bool { sink != nil }
    var status: String {
        guard running else { return "Audio stopped" }
        let source = input == nil ? "Test tone" : "Microphone"
        return muted ? "\(source) silenced" : "\(source) → OffComms"
    }

    private var demand: (mic:AudioDeviceID, source:AudioDeviceID)?

    func start() throws {
        stop()
        let mic = Devices.lookup(Devices.uid)
        let sink = Devices.lookup(Devices.uid + ".sink")
        guard mic != 0, sink != 0 else { throw BridgeError("Install the OffComms microphone first") }
        let source = try Devices.defaultInput()
        guard source != 0, source != mic, source != sink else {
            throw BridgeError("Choose a physical microphone in macOS Sound settings")
        }
        _ = try Devices.inputRate(source)
        demand = (mic,source)
    }
    func startTestTone() throws { try start(tone: TestTone()) }

    private func start(tone: TestTone?) throws {
        releaseDevices()
        let sinkID = Devices.lookup(Devices.uid + ".sink")
        let micID = Devices.lookup(Devices.uid)
        guard sinkID != 0, micID != 0 else {
            throw BridgeError("Install the OffComms audio driver first")
        }
        let fresh = AudioGate(watchdogMS: tone == nil ? 90 : 0)
        let output = try DeviceIO(sinkID) { _, _, _, list, _ in
            guard list.pointee.mNumberBuffers == 1 else { return }
            let buffer = list.pointee.mBuffers
            guard buffer.mNumberChannels == 1, let raw = buffer.mData else { return }
            let samples = UnsafeMutableBufferPointer(
                start: raw.assumingMemoryBound(to: Float.self),
                count: Int(buffer.mDataByteSize) / MemoryLayout<Float>.stride)
            tone?.fill(samples, gate: fresh)
            fresh.pull(samples)
        }
        if tone == nil {
            let source = try Devices.defaultInput()
            guard source != 0, source != micID, source != sinkID else {
                throw BridgeError("Choose a physical microphone in macOS Sound settings")
            }
            rate = try Devices.inputRate(source)
            let converter = MicConverter(rate: rate)
            input = try DeviceIO(source) { _, buffers, time, _, _ in
                guard buffers.pointee.mNumberBuffers > 0 else { return }
                let stamp = time.pointee
                // Unknown timestamps cannot prove the packet started after unmute.
                guard stamp.mFlags.contains(.hostTimeValid), stamp.mHostTime != 0 else { return }
                let when = stamp.mHostTime
                converter.consume(buffers.pointee.mBuffers, at: when, into: fresh)
            }
        }
        gate = fresh
        sink = output
    }

    /// Hardware mode requires a fresh decision every 90 ms, even when unchanged.
    func setMuted(_ value: Bool, evidenceAge: Double = 0) {
        muted = value
        gate.setMuted(value, evidenceAge: evidenceAge)
    }

    func stop() {
        demand = nil
        releaseDevices()
    }

    private func releaseDevices() {
        setMuted(true)
        input = nil
        sink = nil
    }

    /// Run on the control thread, never in an IO callback. A device change
    /// invalidates the selected input and its sample-rate converter.
    func routeValid() -> Bool {
        if let demand {
            guard (try? Devices.defaultInput()) == demand.source,
                  Devices.lookup(Devices.uid) == demand.mic,
                  let active = try? Devices.read(demand.mic, kAudioDevicePropertyDeviceIsRunningSomewhere, UInt32(0))
            else { releaseDevices(); return false }
            if active == 0 {
                if running { releaseDevices() }
                return true
            }
            if !running {
                do { try start(tone:nil) } catch { releaseDevices(); return false }
            }
            guard input?.device == demand.source else { releaseDevices(); return false }
        }
        guard let sink, Devices.lookup(Devices.uid + ".sink") == sink.device,
              Devices.lookup(Devices.uid) != 0 else { return false }
        guard let input else { return true }
        return gate.hardwareResponsive && (try? Devices.defaultInput()) == input.device &&
            (try? Devices.inputRate(input.device)) == rate
    }
}
