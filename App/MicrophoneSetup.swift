import SwiftUI

struct MicrophoneSetup: View {
    @ObservedObject var model: Controller
    private let folder = URL(fileURLWithPath:"/Library/Audio/Plug-Ins/HAL",isDirectory:true)
    @State private var refresh = false

    var body: some View {
        let installed = FileManager.default.fileExists(atPath:folder.appendingPathComponent("OffComms.driver").path)
        VStack(alignment:.leading,spacing:18) {
            HStack(spacing:12) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:60,height:60)
                VStack(alignment:.leading,spacing:4) {
                    Text("OffComms").font(.title.bold())
                    Text("Dictate without the whole call hearing it.").foregroundStyle(.secondary)
                }
            }
            VStack(alignment:.leading,spacing:12) {
                Label(installed ? "Restart your Mac to finish setup" : "Install the virtual microphone",systemImage:installed ? "arrow.clockwise" : "mic.badge.plus")
                    .font(.headline).foregroundStyle(.mint)
                Text(installed
                    ? "The driver is installed. macOS hasn’t loaded it yet. After restarting, open OffComms and choose it as the microphone in your call app."
                    : "Open the disk image. Drag OffComms.driver to the Audio Drivers folder, approve the copy, then click Check again.")
                    .fixedSize(horizontal:false,vertical:true)
                Divider()
                Text("Keep your usual microphone in macOS, your dictation apps and OBS. Your stream will still hear you.")
                    .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }.padding(16).modifier(Surface())
            HStack {
                Link("Setup guide",destination:URL(string:"https://github.com/zaydiscold/OffComms#install")!)
                Spacer()
                Button("Open driver folder") { NSWorkspace.shared.open(folder) }
                Button("Check again") { refresh.toggle(); model.start() }.keyboardShortcut(.defaultAction)
            }
        }.id(refresh).padding(22).frame(width:438)
            .background(Color(red:0.057,green:0.062,blue:0.069)).tint(.mint).preferredColorScheme(.dark)
    }
}
