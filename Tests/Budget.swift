import Foundation
@main struct Check {
    static func main() {
        let gate = AudioGate(delayFrames: 0, watchdogMS: 90)
        let signal = [Float](repeating:0.25,count:128)
        func pulse(_ age: Double, pause: Double = 0) -> Float {
            gate.setMuted(false, evidenceAge: age)
            signal.withUnsafeBufferPointer { gate.push($0) }
            if pause > 0 { Thread.sleep(forTimeInterval:pause) }
            var buffer = [Float](repeating:1,count:128)
            buffer.withUnsafeMutableBufferPointer { gate.pull($0) }
            return buffer.max()!
        }
        precondition(pulse(0)==0.25)
        precondition(pulse(0.095)==0)
        precondition(pulse(0.070, pause: 0.035)==0)
        precondition(pulse(0)==0.25)
        print("PASS stale evidence plus delayed heartbeat share a 90 ms limit")
    }
}
