import SwiftUI
import ServiceManagement

struct SourcePicker: View {
    @ObservedObject var model: Controller
    @Environment(\.dismiss) private var dismiss
    @State private var apps = [Discovery.App]()
    @State private var loading = true
    @State private var query = ""
    @State private var selected = Set<String>()
    private var visible: [Discovery.App] {
        let existing = Set(model.profiles.filter(\.enabled).map(\.id))
        return apps.filter { !existing.contains($0.id) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query)) }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            Text("What do you dictate into?").font(.title2.bold())
            Text("Choose what should silence the call. TurnOff checks microphone activity on this Mac.").foregroundStyle(.secondary)
            TextField("Search installed apps and commands",text:$query).textFieldStyle(.roundedBorder)
            if loading {
                ProgressView("Looking for apps…").frame(maxWidth:.infinity,maxHeight:.infinity)
            } else if visible.isEmpty {
                Text("No more matches. Choose an app manually below.").frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:6) {
                        ForEach(Discovery.Kind.allCases,id:\.rawValue) { kind in
                            let matches = visible.filter { $0.kind == kind && !$0.id.hasPrefix("cli:") }
                            if !matches.isEmpty { group(kind.label,kind.hint,matches) }
                            if kind == .assistant {
                                let tools = visible.filter { $0.id.hasPrefix("cli:") }
                                if !tools.isEmpty {
                                    group("Command line","Matches a command or its recording helper. Shared interpreters can hide the command. Test it before a call.",tools)
                                }
                            }
                        }
                    }
                }
            }
            Divider()
            HStack {
                Button("Browse…") {
                    dismiss()
                    DispatchQueue.main.async { model.add() }
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(selected.isEmpty ? "Add" : "Add \(selected.count)") {
                    let choices = apps.filter { selected.contains($0.id) }
                    var list = Discovery.merging(choices,into:model.profiles)
                    for i in list.indices where selected.contains(list[i].id) { list[i].enabled = true }
                    model.change(list)
                    dismiss()
                }.disabled(selected.isEmpty || model.configError != nil).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20).frame(width:415,height:min(570,(NSScreen.main?.visibleFrame.height ?? 800)-90))
        .preferredColorScheme(.dark).tint(.mint)
        .task {
            apps = await Task.detached(priority:.userInitiated) {
                let cli = CommandSources.installed().map { Discovery.App(name:$0.name,bundleID:$0.bundleID,kind:.terminal) }
                return Discovery.scan() + cli
            }.value
            loading = false
        }
    }
    @ViewBuilder private func group(_ name:String,_ hint:String,_ rows:[Discovery.App]) -> some View {
        Text(name).font(.headline).padding(.top,7)
        Text(hint).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        ForEach(rows) { app in
            Toggle(isOn:Binding(get:{selected.contains(app.id)},set:{value in
                if value {selected.insert(app.id)} else {selected.remove(app.id)}
            })) {
                HStack {
                    Text(app.name).lineLimit(1)
                    Spacer()
                    Text(app.id).foregroundStyle(.secondary).font(.caption).lineLimit(1).truncationMode(.middle)
                }.frame(height:24)
            }.toggleStyle(.checkbox).help(app.id)
        }
    }
}

struct SetupCheck: View {
    @ObservedObject var model: Controller
    @Environment(\.dismiss) private var dismiss
    @State private var login = SMAppService.mainApp.status
    @State private var issue: String?
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            Text("Check your setup").font(.title2.bold())
            Label(model.running ? "Using \(model.input)" : "Start TurnOff to check the microphone",
                  systemImage:model.running ? "mic.fill" : "exclamationmark.triangle")
            Text("1. Keep your usual mic in your dictation app and OBS. Choose TurnOff as the mic in the call app.")
            ForEach(CallApp.allCases,id:\.rawValue) { app in
                let route = model.running ? (model.snap.routes[app] ?? .inactive) : .unknown
                HStack {
                    Text(app.rawValue)
                    Spacer()
                    switch route {
                    case .other: Text("Another mic · unprotected").foregroundStyle(.orange)
                    case .unknown: Text("Can’t verify input").foregroundStyle(.orange)
                    case .inactive: Text("No active input detected").foregroundStyle(.secondary)
                    case .turnoff: Text("Using TurnOff").foregroundStyle(.mint)
                    }
                }
            }
            Text("2. Open a private mic test in your call app. Speak, then dictate. Its meter should go quiet while you dictate and come back afterward.")
            Text(model.running ? model.snap.reason : "TurnOff is stopped").fontWeight(.medium).foregroundStyle(.mint)
            Text("A quiet input here can’t confirm what another person hears. Test both ends of a sentence before relying on it.")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            Link("Setup guide and updates", destination:URL(string:"https://github.com/zaydiscold/TurnOff#install")!)
            if FileManager.default.fileExists(atPath:"/Applications/OffComms.app") {
                Text("Remove the old OffComms app after your call. If it opened at login, switch that off there before enabling it here.")
                    .font(.caption).foregroundStyle(.orange)
                Button("Show old copy") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:"/Applications/OffComms.app")])
                }
            }
            Toggle("Open TurnOff at login",isOn:Binding(get:{ login == .enabled || login == .requiresApproval },set:{ enable in
                do {
                    if enable { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    issue = nil
                } catch { issue = error.localizedDescription }
                login = SMAppService.mainApp.status
            }))
            if login == .requiresApproval {
                Button("Approve in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let issue { Text(issue).font(.caption).foregroundStyle(.orange) }
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }.padding(20).frame(width:405).fixedSize(horizontal:false,vertical:true).preferredColorScheme(.dark).tint(.mint)
    }
}
