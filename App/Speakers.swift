import AudioToolbox
import Foundation

protocol VolumeControl {
    var current: String? { get }
    func read(_ uid: String) -> Float?
    func write(_ value: Float, to uid: String) -> Bool
}

struct MacVolume: VolumeControl {
    var current: String? {
        Inputs.values(Inputs.system, kAudioHardwarePropertyDefaultOutputDevice)?.first.flatMap(Inputs.uid)
    }
    // Virtual main preserves stereo balance when the device has per-channel gain.
    private func control(_ uid: String) -> (UInt32, AudioObjectPropertyAddress)? {
        guard let id = Inputs.values(Inputs.system, kAudioHardwarePropertyDevices)?.first(where: { Inputs.uid($0) == uid }) else { return nil }
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyVolumeScalar] {
            var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: 0)
            var writable = DarwinBoolean(false)
            if AudioObjectIsPropertySettable(id, &address, &writable) == noErr && writable.boolValue { return (id, address) }
        }
        return nil
    }
    func read(_ uid: String) -> Float? {
        guard let (id, original) = control(uid) else { return nil }
        var address = original
        var value: Float = 0
        var size: UInt32 = 4
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr,
              size == 4, (0...1).contains(value) else { return nil }
        return value
    }
    func write(_ value: Float, to uid: String) -> Bool {
        guard let (id, original) = control(uid), (0...1).contains(value) else { return false }
        var address = original
        var level = value
        return AudioObjectSetPropertyData(id, &address, 0, nil, 4, &level) == noErr
    }
}

final class Speakers {
    private struct Change: Codable {
        let uid: String
        let original: Float
        var applied: Float
    }
    private let device: VolumeControl
    private let defaults: UserDefaults?
    private let key = "pendingVolumeRestore"
    private var pending = [String: Change]()
    private var active: String?
    private var override: String?
    private var lastPercent: Int?

    init(_ device: VolumeControl = MacVolume(), defaults: UserDefaults? = .standard) {
        self.device = device
        self.defaults = defaults
        if let data = defaults?.data(forKey: key), let saved = try? JSONDecoder().decode([String:Change].self, from: data) {
            pending = saved
        }
    }
    private func save() {
        if pending.isEmpty { defaults?.removeObject(forKey:key) }
        else { defaults?.set(try? JSONEncoder().encode(pending), forKey:key) }
    }
    private func restore(except: String?) {
        for (uid, value) in pending where uid != except {
            guard let level = device.read(uid) else { continue }
            if abs(level - value.applied) < 0.0005 && !device.write(value.original, to: uid) { continue }
            pending[uid] = nil
            save()
        }
    }
    @discardableResult func update(percent: Int?) -> String? {
        let requested = percent.map { min(100, max(0, $0)) }
        let uid = requested == nil || requested == 100 ? nil : device.current
        if active != uid { override = nil; lastPercent = nil }
        active = uid
        restore(except: uid)
        guard let percent = requested, percent < 100 else {
            return pending.isEmpty ? nil : "Waiting to restore previous output"
        }
        guard let uid, let level = device.read(uid) else { return "Output volume unavailable" }
        if let prior = pending[uid], abs(level - prior.applied) >= 0.0005 {
            pending[uid] = nil
            save()
            override = uid
        }
        if override == uid { return "Using your volume change" }
        if lastPercent != percent {
            let baseline = pending[uid]?.original ?? level
            let target = baseline * Float(percent) / 100
            guard device.write(target, to: uid) else { return "Output volume unavailable" }
            let actual = device.read(uid) ?? target
            let applied = actual == level && abs(level - target) > 0.0005 ? target : actual
            pending[uid] = Change(uid:uid, original:baseline, applied:applied)
            save()
            lastPercent = percent
        }
        if percent == 0 && level > 0 && device.read(uid) != 0 { return "Checking output mute" }
        return percent == 0 ? "Output muted" : "Output at \(percent)%"
    }
}
