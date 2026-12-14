import os
import Darwin

/// The call side lags the microphone by a short, fixed number of samples.
/// Muting discards that delay immediately, including the beginning of a word
/// captured before the detector fired. No queued samples survive reopening.
final class AudioGate {
    private let lock = OSAllocatedUnfairLock()
    private var muted = true
    private var silentFrames = 0
    var confirmedSilence: Bool {
        lock.withLock {
            muted && silentFrames >= 1920 && mach_continuous_time() &- outputCallback < ticksPerSecond / 10
        }
    }
    private var opened: UInt64 = 0
    private let watchdogTicks: UInt64
    private let ticksPerSecond: UInt64
    private let created = mach_continuous_time()
    private var inputCallback: UInt64 = 0
    private var outputCallback: UInt64 = 0
    private var lastDecision: UInt64 = 0
    private var lastInput: UInt64 = 0
    private var lastOutput: UInt64 = 0
    private var read = 0
    private var count = 0
    private let delay: Int
    private let capacity: Int
    private let samples: UnsafeMutablePointer<Float>

    init(delayFrames: Int = 5_760, watchdogMS: Int = 0) {
        precondition(delayFrames >= 0 && watchdogMS >= 0)
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        ticksPerSecond = 1_000_000_000 * UInt64(timebase.denom) / UInt64(timebase.numer)
        watchdogTicks = UInt64(watchdogMS) * ticksPerSecond / 1000
        delay = delayFrames
        capacity = delayFrames + 16_384
        samples = .allocate(capacity: capacity)
        samples.initialize(repeating: 0, count: capacity)
    }

    deinit {
        samples.deinitialize(count: capacity)
        samples.deallocate()
    }

    // The UI checks for abandoned callbacks independently of the 90 ms
    // privacy cutoff. Callback arrival is tracked even during an intentional mute.
    var hardwareResponsive: Bool {
        lock.withLock {
            let now = mach_continuous_time()
            if now &- created < 2 * ticksPerSecond { return true }
            return inputCallback != 0 && outputCallback != 0 &&
                now &- inputCallback < ticksPerSecond && now &- outputCallback < ticksPerSecond
        }
    }

    // A stalled detector, sleep/wake or stalled mic must not let delayed
    // speech emerge later. Check even on the heartbeat that resumes service.
    private func expireIfNeeded() {
        guard watchdogTicks > 0, !muted else { return }
        let now = mach_continuous_time()
        if now &- lastDecision >= watchdogTicks || now &- lastInput >= watchdogTicks ||
            now &- lastOutput >= watchdogTicks {
            muted = true
            silentFrames = 0
            count = 0
            read = 0
        }
    }

    func setMuted(_ value: Bool, evidenceAge: Double = 0) {
        lock.withLock {
            expireIfNeeded()
            let now = mach_continuous_time()
            // A delayed poll and a scheduling stall share ONE timeout budget.
            let age = UInt64(min(1, max(0, evidenceAge)) * Double(ticksPerSecond))
            lastDecision = now &- age
            let close = value || (watchdogTicks > 0 && age >= watchdogTicks)
            guard muted != close else { return }
            lastInput = now
            lastOutput = now
            silentFrames = 0
            muted = close
            opened = mach_absolute_time()
            count = 0
            read = 0
        }
    }

    // Only the control thread may wait on a lock. A busy gate drops input
    // or supplies silence. Neither callback allocates memory or performs I/O.
    func push(_ source: UnsafeBufferPointer<Float>, capturedAt: UInt64 = .max) {
        guard let src = source.baseAddress, !source.isEmpty, lock.lockIfAvailable() else { return }
        defer { lock.unlock() }
        expireIfNeeded()
        inputCallback = mach_continuous_time()
        guard !muted, capturedAt >= opened else { return }
        lastInput = inputCallback
        let n = min(source.count, capacity)
        let offset = source.count - n
        let skipped = max(0, count + n - capacity)
        read = (read + skipped) % capacity
        count -= skipped
        let write = (read + count) % capacity
        let first = min(n, capacity - write)
        (samples + write).update(from: src + offset, count: first)
        if first < n { samples.update(from: src + offset + first, count: n - first) }
        count += n
    }

    func pull(_ destination: UnsafeMutableBufferPointer<Float>) {
        guard let dst = destination.baseAddress, !destination.isEmpty else { return }
        dst.update(repeating: 0, count: destination.count)
        guard lock.lockIfAvailable() else { return }
        defer { lock.unlock() }
        expireIfNeeded()
        outputCallback = mach_continuous_time()
        guard !muted else {
            // The callback has already zero-filled the destination.
            silentFrames = min(1920, silentFrames + destination.count)
            return
        }
        lastOutput = outputCallback
        guard count > delay else { return }
        // Hardware clocks may drift apart. Trim a growing queue to within
        // 40 ms of target, preserving a full upcoming device callback.
        if watchdogTicks > 0 {
            let extra = count - delay - destination.count - 1_920
            if extra > 0 {
                read = (read + extra) % capacity
                count -= extra
            }
        }
        let n = min(destination.count, count - delay)
        let first = min(n, capacity - read)
        dst.update(from: samples + read, count: first)
        if first < n { (dst + first).update(from: samples, count: n - first) }
        read = (read + n) % capacity
        count -= n
    }
}
