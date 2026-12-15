import SwiftUI

struct MicrophoneSetup: View {
    @ObservedObject var model: Controller

    var body: some View {
        VStack(spacing:16) {
            Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:70,height:70)
            Text("Waiting for the TurnOff mic").font(.title2.bold())
            Text("TurnOff will start as soon as macOS detects it. If it stays missing, restart your Mac after your call.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            Button("Check again") { model.start() }.keyboardShortcut(.defaultAction)
        }.padding(28).frame(width:438)
            .task { @MainActor in
                while !Task.isCancelled && !model.running && !model.waiting {
                    if Inputs.driver != nil { model.start(); return }
                    do { try await Task.sleep(for:.seconds(2)) } catch { return }
                }
            }
            .background(Color(red:0.057,green:0.062,blue:0.069)).tint(.mint).preferredColorScheme(.dark)
    }
}
