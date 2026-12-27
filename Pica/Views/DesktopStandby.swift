import SwiftUI

/// The content area has the same size before and after permission is granted.
/// It never draws the practice image or an old screenshot behind the prompt.
struct DesktopStandby: View {
    let model: RulerModel
    @State private var showingHelp = false

    var body: some View {
        Group {
            switch model.meter.screen {
            case .needsAccess:
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 14) {
                        ScreenAccessIcon(text: model.text).frame(width: 60, height: 60)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Allow Screen Recording").font(.headline)
                            Text("Turn on Pica to measure your screen. If it’s missing, drag this icon into the list.")
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    HStack(spacing: 12) {
                        Button("Open System Settings…") { model.openRecordingSettings() }
                            .keyboardShortcut(.defaultAction)
                        Button("Already allowed?") { showingHelp = true }
                            .buttonStyle(.link).popover(isPresented: $showingHelp) { RunningCopyHelp(text: model.text) }
                    }.padding(.top, 4)
                }.padding(.horizontal, 21)
            case .opening, .requesting:
                HStack(spacing: 10) {
                    if model.meter.screen == .requesting { ProgressView().controlSize(.small) }
                    Text(model.text(model.meter.screen == .opening ? "Starting live preview…" : "Waiting for screen access…"))
                        .foregroundStyle(.secondary)
                }
            case .stopped, .workspace:
                VStack(spacing: 13) {
                    Text("Screen preview stopped").foregroundStyle(.secondary)
                    Button { model.liveControl.begin() } label: {
                        Label("Start Measuring", systemImage: "ruler")
                    }
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.ready)
                    .help(model.text("Start Measuring") + " (" + ScreenShortcut.Command.live.key(registered: model.liveShortcutRegistered) + ")")
                    if model.hasDocument {
                        Button(model.reviewTitle + "  ⌘2") { model.showMeter(false) }
                            .buttonStyle(.link).disabled(!model.ready)
                    }
                }
            }
        }
        .frame(width: MeterState.desktopSize.width, height: MeterState.desktopSize.height)
        .background(MeterWindowLink(model: model))
    }
}
