import Foundation

@main enum DemandTest {
    static func main() throws {
        let bridge = AudioBridge()
        func closed() {
            precondition(!bridge.running && devicesOpen() == 0 && allocated() == 0)
        }
        try bridge.start()
        for _ in 0..<20 { precondition(bridge.routeValid()) }
        closed()
        precondition(totalStarts() == 0)
        simulate(0,5,0)
        precondition(!bridge.routeValid())
        closed()
        bridge.stop()
        simulate(0,4,0)
        try bridge.start()
        precondition(bridge.routeValid() && totalStarts() == 0)
        for i in 1...25 {
            for n: Int32 in [1,2,1] {
                simulate(n,4,0)
                precondition(bridge.routeValid() && bridge.running && devicesOpen() == 24)
            }
            simulate(0,4,0)
            precondition(bridge.routeValid() && totalStarts() == UInt32(i * 2))
            closed()
        }
        for fail: Int32 in [3,4] {
            simulate(1,4,fail)
            precondition(!bridge.routeValid())
            closed()
        }
        simulate(1,4,0)
        precondition(bridge.routeValid())
        simulate(-1,4,0)
        precondition(!bridge.routeValid())
        closed()
        simulate(1,4,0)
        precondition(bridge.routeValid())
        simulate(1,5,0)
        precondition(!bridge.routeValid())
        closed()
        bridge.stop()
        closed()
        print("PASS on-demand mic lifecycle with simulated HAL, multiple readers, 25 reconnects, start failures, missing state and device switch")
    }
}
