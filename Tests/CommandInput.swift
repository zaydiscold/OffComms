import Foundation

@main
enum CommandInput {
    static func main() throws {
        for (path, binary) in CommandSources.nativeAliases.sorted(by:{ $0.key < $1.key }) {
            precondition(CommandSources.paths(binary).contains { $0.resolvingSymlinksInPath().path == path })
            print("Native executable alias verified for",binary)
        }
        let reader = Process(), pipe = Pipe()
        reader.executableURL = URL(fileURLWithPath:CommandLine.arguments[1])
        reader.standardInput = pipe
        let profile = Profile(name:"Reader",bundleID:"cli:offcomms-reader",enabled:true)
        var watch = Inputs.WatchList()
        func waitFor(_ expected: Bool) -> Bool {
            for _ in 0..<100 {
                if let inputs = watch.scan([profile], now:ProcessInfo.processInfo.systemUptime),
                   inputs.contains(where: { $0.triggers(profile) }) == expected { return true }
                Thread.sleep(forTimeInterval:0.025)
            }
            return false
        }
        precondition(waitFor(false))
        try reader.run()
        let found = waitFor(true)
        if found {
            let input = Inputs.scan()?.first(where: { $0.triggers(profile) })
            let editor = Profile(name:"T3 Code",bundleID:"com.t3tools.t3code",enabled:true)
            precondition(input?.triggers(editor) == false, "A child command is not an editor recording")
        }
        if !found {
            print("Virtual input clients:", Inputs.scan()?.filter { $0.devices.contains(Inputs.micUID) }.map(\.bundle) ?? [])
        }
        try pipe.fileHandleForWriting.close()
        reader.waitUntilExit()
        guard found, reader.terminationStatus == 0, waitFor(false) else { exit(1) }
        print("PASS command opened the virtual input, matched the live watch list and cleared on exit")
    }
}
