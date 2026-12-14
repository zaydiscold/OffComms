import SwiftUI

private let mint = Color(red: 0.35, green: 0.91, blue: 0.76)
private let amber = Color(red: 1, green: 0.72, blue: 0.34)

struct Panel: View {
    @ObservedObject var model: Controller
    private var color: Color { !model.running ? .secondary : model.snap.muted || model.snap.route == .other ? amber : mint }
    @State private var showInfo = false
    @State private var showSessions = false
    @State private var choosing = false
    @State private var setup = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var launching = !CommandLine.arguments.contains("--background")

    @ViewBuilder var body: some View {
        if !model.running && model.error != nil && (model.duplicateDriver || Inputs.driver == nil) {
            MicrophoneSetup(model:model)
        } else {
            controls
        }
    }
    private var controls: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 12) {
                Image(systemName: !model.running ? "mic" : model.snap.muted ? "mic.slash.fill" : "waveform")
                    .font(.system(size: 23, weight: .medium)).foregroundStyle(color)
                    .frame(width: 51, height: 51).background(color.opacity(0.11), in: .circle)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.headline).font(.system(size: 20, weight: .semibold)).minimumScaleFactor(0.8).lineLimit(1)
                    Text(model.running ? model.snap.reason : "Start to protect your call audio")
                        .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85).help(model.snap.reason)
                }
                Spacer()
                Button(model.running ? "Stop" : "Start") {
                    if model.running { model.stop() } else { model.start() }
                }.controlSize(.large).disabled(model.waiting)
            }
            if model.legacyDriver {
                Text("Your call mic still appears as OffComms. Keep it selected. To rename it, replace the old driver after your call and restart.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false, vertical:true)
            }
            if let issue = model.configError ?? model.error {
                HStack {
                    Text(issue).foregroundStyle(amber).fixedSize(horizontal: false, vertical: true)
                    if model.denied {
                        Button("Settings") {
                            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "mic").foregroundStyle(.secondary)
                    Text(model.running ? model.input : "Mac default mic").help("Uses the first channel of your Mac’s default input").lineLimit(1)
                    Spacer()
                    Image(systemName: "arrow.right").foregroundStyle(.tertiary)
                    Spacer()
                    Image(systemName: "mic.circle").foregroundStyle(color)
                    Text("TurnOff").fontWeight(.medium)
                }
                Divider()
                HStack {
                    Image(systemName: "bubble.left.and.bubble.right")
                    Text(model.running ? model.snap.routeLabel : "Call input").font(.system(size: 12))
                    Spacer()
                    Button(model.manual ? "End manual mute" : "Mute now") { model.toggleManual() }
                        .buttonStyle(.bordered).disabled(!model.running)
                }
                Text(model.routeHelp).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }.padding(13).modifier(Surface())
            DuringDictation(model:model)

            HStack {
                Text("Mute when these apps record").font(.system(size: 14, weight: .semibold))
                Spacer()
                Button { choosing = true } label: { Label("Add app", systemImage:"plus") }
                    .disabled(model.configError != nil)
                    .sheet(isPresented:$choosing) { SourcePicker(model:model) }
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.profiles) { profile in
                        HStack(spacing: 10) {
                            AppBadge(id: profile.bundleID)
                            Text(profile.name).lineLimit(1)
                            Spacer()
                            Text(label(profile)).font(.caption)
                                .foregroundStyle(model.snap.active.contains(profile.name) ? amber : Color.secondary)
                            if !Store.builtin.contains(where: { $0.id == profile.id }) {
                                Button { model.change(model.profiles.filter { $0.id != profile.id }) } label: {
                                    Image(systemName: "minus.circle")
                                }.buttonStyle(.plain).help("Remove app")
                            }
                            Toggle("", isOn: Binding(get: { profile.enabled }, set: { value in
                                var updated = model.profiles
                                if let i = updated.firstIndex(where: { $0.id == profile.id }) {
                                    updated[i].enabled = value
                                    model.change(updated)
                                }
                            })).toggleStyle(.switch).labelsHidden().controlSize(.small)
                                .accessibilityLabel(profile.name)
                        }.frame(height: 38).padding(.horizontal, 8)
                            .background(model.snap.active.contains(profile.name) ? amber.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 8))
                    }
                }.disabled(model.configError != nil)
            }.frame(height: max(65,min(158,(NSScreen.main?.visibleFrame.height ?? 850) - (model.error == nil && model.configError == nil ? 685 : 740))))
            Divider()
            HStack {
                Button("Check setup") { setup = true }.sheet(isPresented:$setup) { SetupCheck(model:model) }
                Button("Edit rules") { NSWorkspace.shared.activateFileViewerSelecting([Store.profiles]) }
                Button("Reload") { model.reload() }
                Button { showInfo.toggle() } label: { Image(systemName:"info.circle") }.buttonStyle(.plain)
                    .popover(isPresented: $showInfo) {
                        Text("Hex uses Fn and recording status. Other apps trigger on any detected mic use, including voice calls. Use a session hook for tools that always keep their mic open. TurnOff adds 120 ms of delay to the call feed. Always test before sharing sensitive audio.").padding().frame(width: 300)
                    }
                Spacer()
                if model.snap.hookCount > 0 {
                    Button("×\(model.snap.hookCount)") { showSessions = true }
                        .foregroundStyle(amber).accessibilityLabel("Inspect recording sessions")
                        .popover(isPresented:$showSessions) { SessionList() }
                }
                Button("Quit TurnOff") { NSApp.terminate(nil) }.buttonStyle(.plain).foregroundStyle(.secondary)
            }.controlSize(.small)
        }.padding(22).frame(width: 438)
             .background(Color(red:0.057,green:0.062,blue:0.069)).tint(mint).preferredColorScheme(.dark)
            .overlay {
                if launching && !reduceMotion && !model.waiting && model.error == nil {
                    Intro().transition(.opacity).onTapGesture { launching = false }
                }
            }.onAppear {
                guard launching else { return }
                DispatchQueue.main.asyncAfter(deadline:.now()+0.95) {
                    withAnimation(.easeOut(duration:0.22)) { launching = false }
                }
            }
    }
    func label(_ profile: Profile) -> String {
        if !model.running || !profile.enabled { return "" }
        if profile.isHex { return model.snap.hex == "Recording" ? "Recording" : "Fn · " + model.snap.hex }
        return model.snap.active.contains(profile.name) ? "Mic in use" : ""
    }
}

private struct AppBadge: View {
    let id: String
    @State private var icon: NSImage?
    var body: some View {
        Group {
            if let icon { Image(nsImage: icon).resizable() }
            else { Image(systemName: "app.dashed").foregroundStyle(.secondary) }
        }.frame(width: 23, height: 23).onAppear {
            if id.hasPrefix("cli:") { icon = NSImage(systemSymbolName:"terminal",accessibilityDescription:"Command line") }
            else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                icon = NSWorkspace.shared.icon(forFile: url.path)
            }
        }
    }
}


private struct DuringDictation: View {
    private var playbackHelp: String {
        switch model.listening {
        case .off: return "Keep your usual volume, or turn down one app or all Mac audio while you dictate."
        case .discord,.teams,.custom: return "Only \(model.target.name) gets quieter. Allow system audio access when asked. Other apps keep their volume."
        case .mac: return "Turn down every app on your default output. Your previous volume returns after dictation."
        }
    }
    @ObservedObject var model: Controller
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("While dictating").font(.system(size:14,weight:.semibold))
            VStack(alignment:.leading, spacing:10) {
                if model.editIndicator {
                    HStack {
                        Label("Drag the pill to move it",systemImage:"arrow.up.and.down.and.arrow.left.and.right").fontWeight(.semibold)
                        Spacer()
                        Button("Done") { model.editIndicator = false }.keyboardShortcut(.defaultAction)
                    }
                    Picker("Size",selection:$model.compact) {
                        Text("Compact").tag(true)
                        Text("Detailed").tag(false)
                    }.pickerStyle(.segmented)
                    HStack {
                        Text("Opacity")
                        Slider(value:$model.opacity,in:20...100,step:5).accessibilityLabel("Pill opacity")
                        Text("\(Int(model.opacity))%").monospacedDigit().frame(width:40)
                    }
                    HStack {
                        Button("Reset position") { model.resetIndicator += 1 }
                        Spacer()
                        Text("Clicks pass through after Done.").font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    HStack {
                        Label("Show indicator",systemImage:"rectangle.topthird.inset.filled")
                        Spacer()
                        Button("Customize…") { model.editIndicator = true }.disabled(!model.indicator)
                        Toggle("Show indicator",isOn:$model.indicator).labelsHidden()
                    }
                    HStack {
                        Label("Mute in Discord",systemImage:"mic.slash")
                        Spacer()
                        if model.nativeEnabled {
                            if model.nativeNote == "Allow Accessibility" {
                                Button("Allow Accessibility") {
                                    model.setup.show()
                                }
                            } else {
                                Text(model.nativeNote).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Toggle("Mute in Discord",isOn:$model.nativeEnabled).labelsHidden()
                            .help("Also press Discord’s mute control. Requires Accessibility access and an English Discord desktop app.")
                    }
                    Text("For Discord’s mute icon, select TurnOff as its mic and allow Accessibility.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    Divider()
                    HStack {
                        Label("Lower playback",systemImage:"speaker.wave.2")
                        Spacer()
                        Menu {
                            Button("Off") { model.listening = .off }
                            Button("Discord only") { model.listening = .discord }
                            Button("Teams only") { model.listening = .teams }
                            if !model.customID.isEmpty {
                                Button(model.customName) { model.listening = .custom }
                            }
                            Button("Choose app…") { model.choosePlayback() }
                            Divider()
                            Button("All Mac audio") { model.listening = .mac }
                        } label: {
                            Text(model.listening == .off ? "Off" : model.listening == .mac ? "All Mac audio" : model.target.name + " only").lineLimit(1)
                        }.frame(width:148).accessibilityLabel("Lower playback")
                    }
                    if model.listening != .off {
                        HStack(spacing:10) {
                            Button("Mute") { model.percent = 0 }
                            Slider(value:Binding(get:{Double(model.percent)},set:{model.percent=Int($0)}), in:0...100,step:5)
                                .accessibilityLabel("Playback volume during dictation")
                            Button("Half") { model.percent = 50 }
                            Text("\(model.percent)%").monospacedDigit().frame(width:39,alignment:.trailing)
                        }
                    }
                    Text(model.speakerNote ?? playbackHelp)
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
            }.toggleStyle(.switch).controlSize(.small)
             .padding(13).modifier(Surface())
        }
    }
}

private struct SessionList: View {
    @State private var ids = [String]()
    @State private var selected: String?
    @State private var failed = false

    private func refresh() {
        do { ids = try Store.sessionIDs().sorted() }
        catch { failed = true }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("Recording sessions").font(.headline)
            Text("Only end a session you started, after its recorder has stopped. Ending the last session can reopen the call mic.")
                .fixedSize(horizontal:false,vertical:true)
            ScrollView {
                ForEach(ids,id: \.self) { id in
                    VStack(alignment:.leading) {
                        Text(id).font(.system(.caption, design:.monospaced)).textSelection(.enabled)
                        HStack {
                            if let date = try? Store.hooks.appendingPathComponent(id).resourceValues(forKeys:[.creationDateKey]).creationDate {
                                Text(date,style:.relative).font(.caption)
                            }
                            Spacer()
                            Button("End…") { selected = id }
                        }
                    }
                }
            }.frame(maxHeight:160)
            if failed { Text("Couldn’t update sessions. Check the session folder.") }
        }.padding().frame(width:340).onAppear { refresh() }
        .alert("End this recording session?",isPresented:Binding(get:{ selected != nil },set:{ if !$0 { selected = nil } }),presenting:selected) { id in
            Button("Cancel",role:.cancel) {}
            Button("End session",role:.destructive) {
                guard let url = Bundle.main.url(forResource:"turnoff",withExtension:nil) else { failed = true; return }
                let process = Process()
                process.executableURL = url
                process.arguments = ["end",id]
                process.terminationHandler = { task in
                    DispatchQueue.main.async {
                        failed = task.terminationStatus != 0
                        refresh()
                    }
                }
                do { try process.run() } catch { failed = true }
            }
        } message: { id in Text(id + " may still be recording. Confirm that it has stopped first.") }
    }
}
