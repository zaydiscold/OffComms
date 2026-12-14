import AppKit

@main enum StatusCost {
    static func main() {
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier:"anomaly.hex").first?.processIdentifier else { exit(2) }
        let q = DispatchQueue(label:"measure")
        let probe = HexProbe(queue:q)
        let start = ProcessInfo.processInfo.systemUptime
        var retries = 0
        let cpu = clock()
        for _ in 0..<250 {
            let state = q.sync { probe.read(now:ProcessInfo.processInfo.systemUptime, process:pid) }
            if state == "unknown" { retries += 1 }
            Thread.sleep(forTimeInterval:0.041)
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        let seconds = Double(clock() - cpu) / Double(CLOCKS_PER_SEC)
        print(String(format:"250 checks, %.2fs elapsed, %.3fs CPU, %.2f%% of one core, %d unknown including startup",elapsed,seconds,100*seconds/elapsed,retries))
        if retries > 3 { exit(1) }
    }
}
