import SwiftUI

struct MicrophoneSetup: View {
    @ObservedObject var model: Controller
    @State private var files = DriverFiles.inspect()
    private var title: String {
        switch files {
        case .duplicate: return "Remove the extra driver"
        case .legacy: return "Replace the old driver"
        case .missing: return "Install the virtual microphone"
        case .current: return "Waiting for the call mic"
        }
    }

    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack(spacing:12) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:60,height:60)
                VStack(alignment:.leading,spacing:4) {
                    Text("TurnOff").font(.title.bold())
                    Text("Dictate without the whole call hearing it.").foregroundStyle(.secondary)
                }
            }
            VStack(alignment:.leading,spacing:12) {
                Label(title, systemImage:"mic.badge.plus")
                    .font(.headline).foregroundStyle(.mint)
                Text(files.instructions)
                    .fixedSize(horizontal:false,vertical:true)
                Divider()
                Text("Keep your usual microphone in macOS, your dictation apps and OBS. Your stream will still hear you.")
                    .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }.padding(16).modifier(Surface())
            HStack {
                Link("Setup guide",destination:URL(string:"https://github.com/zaydiscold/TurnOff#install")!)
                Spacer()
                Button("Open driver folder") {
                    if files == .duplicate || files == .legacy {
                        NSWorkspace.shared.activateFileViewerSelecting([DriverFiles.folder.appendingPathComponent("OffComms.driver")])
                    } else { NSWorkspace.shared.open(DriverFiles.folder) }
                }
                Button("Check again") { files = DriverFiles.inspect(); model.start() }.keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width:438)
            .task { @MainActor in
                while !Task.isCancelled && !model.running && !model.waiting {
                    files = DriverFiles.inspect()
                    if files != .duplicate && Inputs.driver != nil {
                        model.start()
                        return
                    }
                    do { try await Task.sleep(for: .seconds(2)) } catch { return }
                }
            }
            .background(Color(red:0.057,green:0.062,blue:0.069)).tint(.mint).preferredColorScheme(.dark)
    }
}
