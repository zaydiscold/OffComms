import Foundation
import CoreAudio

private final class MockButton: MuteButton {
    var isMuted: Bool? = false
    var voiceConnected: Bool? = true
    var presses = 0
    var works = true
    /// Discord accepted the press but applies it after verification gave up.
    var late = false
    var queued: Bool?
    func press(ifMuted expected: Bool) -> PressResult {
        guard isMuted == expected else { return .refused }
        presses += 1
        if late { queued = !expected; return .pending }
        if works { isMuted?.toggle() }
        return works ? .confirmed : .refused
    }
    func land() { if let queued { isMuted = queued; self.queued = nil } }
}
private final class Clock { var t = 100.0 }
private final class Mixer: VolumeControl {
    var current: String? = "speaker"
    var values: [String:Float] = ["speaker":0.8, "buds":0.4]
    var steps: Float?
    var writable = true
    var writes = 0
    func read(_ uid:String) -> Float? { values[uid] }
    func write(_ value:Float,to uid:String) -> Bool {
        if !writable { return false }
        values[uid] = steps.map { (value * $0).rounded() / $0 } ?? value
        writes += 1
        return true
    }
}
@main struct Options {
    static func main() {
        let only = Listening.discord.levels(recording:true, percent:50)
        precondition(only.mac == nil && only.app == 50)
        let mac = Listening.mac.levels(recording:true, percent:0)
        precondition(mac.mac == 0 && mac.app == nil)
        for mode in [Listening.off,.mac,.discord,.teams,.custom] {
            let stopped = mode.levels(recording:false,percent:50)
            precondition(stopped.mac == nil && stopped.app == nil)
        }
        precondition(AppPlayback.matches("com.hnc.DiscordCanary.helper.Renderer"))
        precondition(!AppPlayback.matches("com.hnc.Discordish"))
        precondition(AppPlayback.matches("com.microsoft.teams2.helper",roots:PlaybackTarget.teams.roots))
        precondition(!AppPlayback.matches("com.microsoft.teams2.helper"))
        precondition(!AppPlayback.matches("com.hnc.discord",roots:PlaybackTarget.teams.roots))
        let teams = Listening.teams.levels(recording:true,percent:30)
        precondition(teams.mac == nil && teams.app == 30)
        var input: [Float] = [0.2,-0.4,0.6,-0.8]
        var output = [Float](repeating:1,count:4)
        input.withUnsafeMutableBytes { src in
            output.withUnsafeMutableBytes { dst in
                var a = AudioBufferList(mNumberBuffers:1, mBuffers:AudioBuffer(mNumberChannels:2,mDataByteSize:16,mData:src.baseAddress))
                var b = AudioBufferList(mNumberBuffers:1, mBuffers:AudioBuffer(mNumberChannels:2,mDataByteSize:16,mData:dst.baseAddress))
                precondition(AppPlayback.render(&a,&b,0.5))
                precondition(Array(dst.bindMemory(to:Float.self)) == [0.1,-0.2,0.3,-0.4])
                precondition(AppPlayback.render(&a,&b,0))
                precondition(dst.allSatisfy { $0 == 0 })
                a.mBuffers.mNumberChannels = 1
                precondition(!AppPlayback.render(&a,&b,1))
            }
        }
        print("PASS Discord playback isolation, process identity, stereo half, mute and format mismatch")
        let b = MockButton()
        let controller = NativeMute(find: { b })
        func update(_ on:Bool, _ connected:Bool = true) { _ = controller.update(requested:on, route:connected ? .offcomms : .inactive) }
        update(true);update(true)
        precondition(b.isMuted == true && b.presses == 1)
        update(false);update(false)
        precondition(b.isMuted == false && b.presses == 2)
        b.isMuted = true
        update(true);update(false)
        precondition(b.isMuted == true && b.presses == 2)
        b.isMuted = nil
        update(true);update(false)
        precondition(b.presses == 2)
        b.isMuted = false
        update(true); b.isMuted = false; update(true); b.isMuted = true; update(false)
        precondition(b.presses == 3 && b.isMuted == true)
        b.isMuted = false
        _ = controller.update(requested:true,route:.offcomms,stillWanted:{false})
        update(false)
        precondition(b.presses == 3)
        update(true); update(true,false)
        precondition(b.presses == 4 && b.isMuted == true)
        b.voiceConnected = false
        update(true,false); update(true,false); update(false,false)
        precondition(b.presses == 5 && b.isMuted == false && controller.owner == nil)
        b.isMuted = true
        update(true,false); update(false,false)
        precondition(b.presses == 5 && b.isMuted == true)
        b.voiceConnected = true
        b.isMuted = false
        b.works = false
        update(true); update(true); update(false)
        precondition(b.presses == 6 && b.isMuted == false)
        print("PASS Discord control model: existing mute, manual override, cancellation, connection loss, inaccessible and failed controls")
        let temporary = MockButton()
        let guarded = NativeMute(find:{temporary})
        _ = guarded.update(requested:true,route:.offcomms)
        temporary.voiceConnected = nil
        for route: CallRoute in [.unknown,.other,.inactive] {
            _ = guarded.update(requested:true,route:route)
            precondition(temporary.presses == 1 && temporary.isMuted == true)
        }
        temporary.isMuted = nil
        precondition(guarded.update(requested:true,route:.unknown) == "Check Discord mute")
        temporary.isMuted = true
        _ = guarded.update(requested:false,route:.inactive)
        precondition(temporary.presses == 2 && temporary.isMuted == false)
        print("PASS no early unmute on route or AX uncertainty, ownership survives transient reads")
        nativeEdges()
        syncEdges()
        let mixer = Mixer()
        let s = Speakers(mixer,defaults:nil)
        s.update(percent:50);s.update(percent:50)
        precondition(mixer.values["speaker"] == 0.4 && mixer.writes == 1)
        s.update(percent:0)
        precondition(mixer.values["speaker"] == 0)
        s.update(percent:25)
        precondition(mixer.values["speaker"] == 0.2)
        mixer.current = "buds"
        s.update(percent:50)
        precondition(mixer.values["speaker"] == 0.8 && mixer.values["buds"] == 0.2)
        mixer.values["buds"] = 0.32
        s.update(percent:50); s.update(percent:nil)
        precondition(mixer.values["buds"] == 0.32)
        mixer.writable = false
        precondition(s.update(percent:0) == "Output volume unavailable")
        mixer.writable = true
        s.update(percent:0);s.update(percent:nil)
        precondition(mixer.values["buds"] == 0.32)
        let headset = Mixer()
        headset.steps = 16
        headset.values["speaker"] = 0.8125
        let stepped = Speakers(headset,defaults:nil)
        stepped.update(percent:50); stepped.update(percent:50)
        precondition(headset.values["speaker"] == 0.4375)
        stepped.update(percent:nil)
        precondition(headset.values["speaker"] == 0.8125)
        print("PASS stepped headset restores after volume quantization")
        let domain = "wtf.zayd.offcomms.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName:domain)!
        defer {defaults.removePersistentDomain(forName:domain)}
        Speakers(mixer,defaults:defaults).update(percent:0)
        precondition(mixer.values["buds"] == 0)
        Speakers(mixer,defaults:defaults).update(percent:nil)
        precondition(mixer.values["buds"] == 0.32)
        print("PASS output model: half, mute, change, unmute, manual override, output switch, read-only and restart recovery")
    }

    static func nativeEdges() {
        let clock = Clock()
        func make(_ b: MockButton) -> NativeMute { NativeMute(find:{b}, now:{clock.t}) }

        // Leaving and rejoining mid-dictation keeps the mute until the dictation ends.
        let rejoin = MockButton()
        let r = make(rejoin)
        _ = r.update(requested:true, route:.offcomms)
        rejoin.voiceConnected = false
        _ = r.update(requested:true, route:.inactive); _ = r.update(requested:true, route:.inactive)
        precondition(rejoin.presses == 1 && rejoin.isMuted == true)
        rejoin.voiceConnected = true
        _ = r.update(requested:true, route:.offcomms)
        precondition(rejoin.presses == 1 && rejoin.isMuted == true && r.owner != nil)
        _ = r.update(requested:false, route:.offcomms)
        precondition(rejoin.presses == 2 && rejoin.isMuted == false && !r.busy)
        print("PASS disconnect and rejoin hold the mute until dictation ends")

        // A transient unreadable control on release waits, then releases once readable.
        let blip = MockButton()
        let x = make(blip)
        _ = x.update(requested:true, route:.offcomms)
        blip.isMuted = nil
        precondition(x.update(requested:false, route:.offcomms) == "Check Discord mute")
        precondition(blip.presses == 1 && x.busy)
        clock.t += 0.5
        blip.isMuted = true
        precondition(x.update(requested:false, route:.offcomms) == "Ready")
        precondition(blip.presses == 2 && blip.isMuted == false && !x.busy)

        // Unreadable past the settle window: give up without pressing.
        _ = x.update(requested:true, route:.offcomms)
        precondition(blip.presses == 3 && x.owner != nil)
        blip.isMuted = nil
        _ = x.update(requested:false, route:.inactive)
        clock.t += NativeMute.settle + 0.1
        precondition(x.update(requested:false, route:.inactive) == "Check Discord mute")
        precondition(!x.busy && blip.presses == 3)
        blip.isMuted = true
        _ = x.update(requested:false, route:.inactive)
        precondition(blip.presses == 3 && blip.isMuted == true)
        print("PASS transient AX failure on release retries, expiry never presses")

        let refused = MockButton()
        refused.works = false
        let noPress = NativeMute(find:{refused})
        _ = noPress.update(requested:true,route:.offcomms)
        refused.isMuted = true
        refused.works = true
        _ = noPress.update(requested:false,route:.inactive)
        precondition(!noPress.busy && refused.presses == 1 && refused.isMuted == true)
        print("PASS a refused press cannot claim a later manual mute")

        // A mute press that lands late is adopted, then released with one press.
        let slow = MockButton()
        slow.late = true
        let s = make(slow)
        precondition(s.update(requested:true, route:.offcomms) == "Check Discord mute")
        precondition(slow.presses == 1 && s.owner == nil && s.busy)
        _ = s.update(requested:true, route:.offcomms)
        precondition(slow.presses == 1)
        slow.land()
        precondition(s.update(requested:true, route:.offcomms) == "Muted in Discord" && s.owner != nil)
        // The release lands late too: observe, never press a second time.
        _ = s.update(requested:false, route:.offcomms)
        precondition(slow.presses == 2 && s.busy)
        for _ in 0..<4 { clock.t += 0.2; _ = s.update(requested:false, route:.offcomms) }
        precondition(slow.presses == 2, "no double toggle while the release is in flight")
        _ = s.update(requested:true, route:.offcomms); _ = s.update(requested:false, route:.offcomms)
        precondition(slow.presses == 2, "a flicker of the request does not re-press")
        slow.land()
        precondition(s.update(requested:false, route:.offcomms) == "Ready" && !s.busy && slow.isMuted == false)

        // A press that never lands is not adopted later: a later mute is the user's.
        let never = MockButton()
        never.late = true
        let n = make(never)
        _ = n.update(requested:true, route:.offcomms)
        clock.t += NativeMute.settle + 0.1
        _ = n.update(requested:true, route:.offcomms)
        precondition(!n.busy)
        never.isMuted = true
        _ = n.update(requested:true, route:.offcomms); _ = n.update(requested:false, route:.offcomms)
        precondition(never.presses == 1 && never.isMuted == true)
        print("PASS late presses: adopt within the window, no double toggle, no late adoption")

        // An unconfirmed release press that never lands expires without a second press.
        let stuck = MockButton()
        let k = make(stuck)
        _ = k.update(requested:true, route:.offcomms)
        stuck.late = true
        _ = k.update(requested:false, route:.offcomms)
        clock.t += NativeMute.settle + 0.1
        precondition(k.update(requested:false, route:.offcomms) == "Check Discord mute" && !k.busy)
        _ = k.update(requested:false, route:.offcomms)
        precondition(stuck.presses == 2 && stuck.isMuted == true)

        // Ownership that outlived its window (sleep or quit) is never used to unmute later.
        let asleep = MockButton()
        let z = make(asleep)
        _ = z.update(requested:true, route:.offcomms)
        asleep.isMuted = nil
        _ = z.update(requested:false, route:.inactive)
        clock.t += 3600
        asleep.isMuted = true
        precondition(z.update(requested:false, route:.inactive) == "Check Discord mute")
        precondition(asleep.presses == 1 && asleep.isMuted == true && !z.busy)
        print("PASS stuck release and expired ownership never toggle")

        // A cancelled attempt pressed nothing, so the next valid request still mutes.
        let flicker = MockButton()
        let f = make(flicker)
        _ = f.update(requested:true, route:.offcomms, stillWanted:{false})
        precondition(flicker.presses == 0)
        _ = f.update(requested:true, route:.unknown)
        _ = f.update(requested:true, route:.offcomms)
        precondition(flicker.presses == 1 && flicker.isMuted == true)
        // The user's own unmute mid-dictation is respected for the rest of it.
        flicker.isMuted = false
        _ = f.update(requested:true, route:.offcomms); _ = f.update(requested:true, route:.offcomms)
        _ = f.update(requested:false, route:.offcomms)
        precondition(flicker.presses == 1 && flicker.isMuted == false)
        // Existing mute is never touched, before or after.
        flicker.isMuted = true
        _ = f.update(requested:true, route:.offcomms); _ = f.update(requested:false, route:.offcomms)
        precondition(flicker.presses == 1 && flicker.isMuted == true)
        print("PASS cancellation does not consume the attempt, user unmute and existing mute respected")
    }

    static func syncEdges() {
        func spin(_ done: () -> Bool) {
            let end = Date().addingTimeInterval(3)
            while !done() && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            precondition(done(), "DiscordSync did not report")
        }
        let b = MockButton()
        let sync = DiscordSync(native: NativeMute(find:{b}))
        var notes = [String]()
        let report: (String, Bool) -> Void = { note, _ in notes.append(note) }
        sync.update(requested:true, route:.offcomms, report:report)
        spin { notes.last == "Muted in Discord" }
        // The first release read fails; the same request must still be retried.
        b.isMuted = nil
        sync.update(requested:false, route:.offcomms, report:report)
        spin { notes.last == "Check Discord mute" }
        b.isMuted = true
        let count = notes.count
        sync.update(requested:false, route:.offcomms, report:report)
        spin { notes.count > count }
        precondition(notes.last == "Ready" && b.isMuted == false && b.presses == 2)
        // Once released, identical requests stop polling.
        let settled = notes.count
        sync.update(requested:false, route:.offcomms, report:report)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        precondition(notes.count == settled)
        // Stop releases synchronously, retrying a transient read within the window.
        sync.update(requested:true, route:.offcomms, report:report)
        spin { notes.last == "Muted in Discord" && b.isMuted == true }
        b.isMuted = nil
        DispatchQueue.global().asyncAfter(deadline:.now() + 0.2) { b.isMuted = true }
        precondition(sync.stop() == "Ready" && b.isMuted == false && b.presses == 4)
        print("PASS DiscordSync retries a pending release, stops polling when settled, stop releases synchronously")
    }
}
