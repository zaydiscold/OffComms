import CoreAudio
import Foundation
import os

enum Listening: String {
    case off, discord, teams, custom, mac
    static var saved: Listening {
        let d = UserDefaults.standard
        if let raw = d.string(forKey:"listening"), let choice = Listening(rawValue:raw) { return choice }
        return d.bool(forKey:"lowerOutput") ? .mac : .off
    }
    func levels(recording:Bool, percent:Int) -> (mac:Int?,app:Int?) {
        guard recording, percent < 100 else { return (nil,nil) }
        return (self == .mac ? max(0,percent) : nil, self == .discord || self == .teams || self == .custom ? max(0,percent) : nil)
    }
}

struct PlaybackTarget: Equatable {
    var name: String
    var roots: [String]
    static let discord = Self(name:"Discord",roots:["com.hnc.discord","com.hnc.discordcanary","com.hnc.discordptb"])
    static let teams = Self(name:"Teams",roots:["com.microsoft.teams2","com.microsoft.teams"])
}

struct AppPlayback: Equatable {
    let clients: [AudioObjectID]
    let device: AudioObjectID
    let uid: String
    static func matches(_ name: String, roots: [String] = PlaybackTarget.discord.roots) -> Bool {
        let lower = name.lowercased()
        return roots.contains {
            lower == $0 || lower.hasPrefix($0 + ".")
        }
    }
    static func current(_ target:PlaybackTarget) -> Self? {
        guard let ids = Inputs.values(Inputs.system,kAudioHardwarePropertyProcessObjectList) else { return nil }
        var clients = [UInt32]()
        var devices = Set<UInt32>()
        for id in ids {
            guard let name = Inputs.string(id,kAudioProcessPropertyBundleID), matches(name,roots:target.roots),
                  Inputs.values(id,kAudioProcessPropertyIsRunningOutput)?.first == 1 else { continue }
            guard let route = Inputs.values(id,kAudioProcessPropertyDevices,scope:kAudioObjectPropertyScopeOutput),
                  route.count == 1 else { return nil }
            clients.append(id)
            devices.insert(route[0])
        }
        guard devices.count == 1, let device = devices.first, let uid = Inputs.uid(device),
              !uid.hasPrefix("wtf.zayd.offcomms") else { return nil }
        return Self(clients:clients.sorted(),device:device,uid:uid)
    }
}

// Only the selected app’s output stream enters the private aggregate. Never route a
// hardware mic into playback, or send headphones to the default speakers.
private final class PlaybackTap {
    let route: AppPlayback
    private var tap: AudioObjectID = 0
    private var aggregate: AudioObjectID = 0
    private var proc: AudioDeviceIOProcID?
    private let gain = OSAllocatedUnfairLock(initialState:Float(0))
    private let rendered = OSAllocatedUnfairLock(initialState:false)
    var ready: Bool { rendered.withLock { $0 } }
    func set(_ percent: Int) { gain.withLock { $0 = Float(percent)/100 } }
    init(_ route:AppPlayback) { self.route = route }
    func start() -> Bool {
        guard !route.clients.isEmpty,
              Inputs.values(route.device,kAudioDevicePropertyStreams,scope:kAudioObjectPropertyScopeOutput)?.count == 1,
              Inputs.values(route.device,kAudioDevicePropertyStreams,scope:kAudioObjectPropertyScopeInput) == [] else { return false }
        let desc = CATapDescription(processes:route.clients,deviceUID:route.uid,stream:0)
        desc.name = "OffComms · Selected app"
        desc.isPrivate = true
        desc.muteBehavior = .mutedWhenTapped
        guard AudioHardwareCreateProcessTap(desc,&tap) == noErr else { return false }
        let properties: [String:Any] = [
            kAudioAggregateDeviceNameKey:"OffComms · Playback",
            kAudioAggregateDeviceUIDKey:"wtf.zayd.offcomms.playback." + UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey:true,
            kAudioAggregateDeviceMainSubDeviceKey:route.uid,
            kAudioAggregateDeviceSubDeviceListKey:[[kAudioSubDeviceUIDKey:route.uid,kAudioSubDeviceInputChannelsKey:0] as [String:Any]],
            kAudioAggregateDeviceTapListKey:[[kAudioSubTapUIDKey:desc.uuid.uuidString,kAudioSubTapDriftCompensationKey:true] as [String:Any]],
            kAudioAggregateDeviceTapAutoStartKey:true
        ]
        guard AudioHardwareCreateAggregateDevice(properties as CFDictionary,&aggregate) == noErr,
              let input = format(kAudioObjectPropertyScopeInput), let output = format(kAudioObjectPropertyScopeOutput),
              input.mChannelsPerFrame == output.mChannelsPerFrame, input.mSampleRate == output.mSampleRate else { return false }
        let status = AudioDeviceCreateIOProcIDWithBlock(&proc,aggregate,nil) { [gain,rendered] _,src,_,dst,_ in
            let level = gain.withLockIfAvailable { $0 } ?? 0
            let ok = AppPlayback.render(src,dst,level)
            _ = rendered.withLockIfAvailable { $0 = ok }
        }
        guard status == noErr, let proc else { return false }
        return AudioDeviceStart(aggregate,proc) == noErr
    }
    private func format(_ scope: AudioObjectPropertyScope) -> AudioStreamBasicDescription? {
        guard let streams = Inputs.values(aggregate,kAudioDevicePropertyStreams,scope:scope), streams.count == 1 else { return nil }
        var a = AudioObjectPropertyAddress(mSelector:kAudioStreamPropertyVirtualFormat,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
        var f = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout.size(ofValue:f))
        guard AudioObjectGetPropertyData(streams[0],&a,0,nil,&size,&f) == noErr,
              f.mFormatID == kAudioFormatLinearPCM, f.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              f.mBitsPerChannel == 32, (1...2).contains(f.mChannelsPerFrame) else { return nil }
        return f
    }
    deinit {
        if let proc { AudioDeviceStop(aggregate,proc); AudioDeviceDestroyIOProcID(aggregate,proc) }
        if aggregate != 0 { AudioHardwareDestroyAggregateDevice(aggregate) }
        if tap != 0 { AudioHardwareDestroyProcessTap(tap) }
    }
}

extension AppPlayback {
    static func render(_ src:UnsafePointer<AudioBufferList>,_ dst:UnsafeMutablePointer<AudioBufferList>,_ gain:Float) -> Bool {
        let ins = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating:src))
        let outs = UnsafeMutableAudioBufferListPointer(dst)
        for b in outs { if let p = b.mData { memset(p,0,Int(b.mDataByteSize)) } }
        guard ins.count == outs.count, (1...2).contains(ins.count), (0...1).contains(gain) else { return false }
        for i in outs.indices {
            guard let source = ins[i].mData?.assumingMemoryBound(to:Float.self),
                  let target = outs[i].mData?.assumingMemoryBound(to:Float.self),
                  ins[i].mNumberChannels == outs[i].mNumberChannels,
                  ins[i].mDataByteSize == outs[i].mDataByteSize else { return false }
            if gain > 0 {
                for j in 0..<(Int(outs[i].mDataByteSize)/4) { target[j] = source[j] * gain }
            }
        }
        return true
    }
}

final class PlaybackMixer {
    private var live: PlaybackTap?
    private var failure: (route: AppPlayback, note: String)?
    private var started = 0.0
    private var last: PlaybackTarget?
    func update(percent:Int?, target:PlaybackTarget = .discord) -> String? {
        if target != last { live = nil; failure = nil; last = target }
        guard let percent else { live = nil; failure = nil; return nil }
        guard let route = AppPlayback.current(target) else { live = nil; return "Waiting for \(target.name) audio" }
        // A failure belongs to one route. A rejoin or new output device gets a fresh try.
        if let failure, failure.route == route { return failure.note }
        failure = nil
        let now = ProcessInfo.processInfo.systemUptime
        if live?.route != route {
            live = nil
            let fresh = PlaybackTap(route)
            fresh.set(percent)
            guard fresh.start() else { return fail(route, target) }
            live = fresh
            started = now
        }
        live?.set(percent)
        guard live?.ready == true else {
            if now - started < 1 { return "Checking \(target.name) audio" }
            live = nil
            return fail(route, target)
        }
        return percent == 0 ? "\(target.name) audio off" : "\(target.name) at \(percent)%"
    }
    private func fail(_ route: AppPlayback, _ target: PlaybackTarget) -> String {
        let note = "\(target.name) audio unavailable"
        failure = (route, note)
        return note
    }
}
