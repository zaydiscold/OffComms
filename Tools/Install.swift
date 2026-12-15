import AppKit
import CryptoKit

func shellQuote(_ value: String) -> String {
    "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

func installation(_ payload: URL) -> NSAppleScript? {
    let script = "/bin/bash -c " + shellQuote(installScript) + " turnoff " +
        shellQuote(payload.path) + " " + shellQuote(payloadDigest)
    let literal = script.replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
    return NSAppleScript(source: "do shell script \"" + literal + "\" with administrator privileges")
}

func show(_ title: String, _ message: String, action: String? = nil) -> Bool {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message
    if let action {
        alert.addButton(withTitle: action)
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
    }
    return alert.runModal() == .alertFirstButtonReturn
}

@main enum InstallTurnOff {
    static func main() {
        let check = CommandLine.arguments.contains("--verify")
        guard let payload = Bundle.main.url(forResource:"TurnOff", withExtension:"zip"),
              let bytes = try? Data(contentsOf: payload, options:.mappedIfSafe),
              SHA256.hash(data:bytes).map({String(format:"%02x",$0)}).joined() == payloadDigest,
              let task = installation(payload), task.compileAndReturnError(nil) else {
            if !check { _ = show("Couldn’t verify TurnOff", "Download a fresh copy from the TurnOff release page.") }
            exit(1)
        }
        if check { return }
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.activate(ignoringOtherApps:true)
        let target = URL(fileURLWithPath:"/Applications/TurnOff.app", isDirectory:true)
        if NSWorkspace.shared.runningApplications.contains(where: { $0.bundleURL == target }) {
            _ = show("TurnOff is running", "Quit TurnOff after your call, then open this installer again.")
            return
        }
        guard show("Install TurnOff?", "TurnOff adds a microphone for calls. Installation briefly restarts Mac audio. Finish any calls or recordings first.", action:"Install & Open") else { return }
        var error: NSDictionary?
        task.executeAndReturnError(&error)
        if let error {
            if error[NSAppleScript.errorNumber] as? Int != -128 {
                _ = show("Couldn’t install TurnOff", "Check that you have administrator access and enough disk space, then try again.")
            }
            return
        }
        NSWorkspace.shared.openApplication(at:target, configuration:.init()) { _, error in
            DispatchQueue.main.async {
                if error != nil { _ = show("TurnOff is installed", "Open TurnOff from Applications.") }
                app.terminate(nil)
            }
        }
        app.run()
    }
}
