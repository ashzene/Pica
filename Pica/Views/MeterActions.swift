import SwiftUI

enum MeterAction: CaseIterable {
    case save, switchMouse, end

    func title(through: Bool, popup: Bool = false, text: AppText) -> String {
        switch self {
        case .save: text("Save to Library")
        case .switchMouse: text(through ? (popup ? "Measure Popup" : "Resume Measuring") : "Use Other Apps")
        case .end: text("Clear & Exit")
        }
    }

    func key(registered: Bool) -> String {
        switch self {
        case .save: "⌘S"
        case .switchMouse: ScreenShortcut.Command.live.key(registered: registered)
        case .end: "Esc"
        }
    }
}

extension RulerModel {
    var showSaveInFooter: Bool {
        live?.isDesktop == true && (savingScreen || toast == text("Saved to Library"))
    }
}

/// Use the same surface for discovering, clicking, and learning each shortcut.
struct MeterActions: View {
    let model: RulerModel
    let live: LiveMeasurement
    @State private var hover: MeterAction?

    var body: some View {
        HStack(spacing: 0) {
            action(.save)
            separator
            action(.switchMouse)
            separator
            action(.end)
        }
        .padding(.horizontal, 5)
        .frame(height: 54)
    }

    private var separator: some View {
        Divider().frame(height: 24)
    }

    private func action(_ item: MeterAction) -> some View {
        let saving = item == .save && model.showSaveInFooter
        let title = saving ? model.text(model.savingScreen ? "Saving…" : "Saved to Library") :
            item.title(through: live.passesClicks, popup: live.meterPopup != nil, text: model.text)
        let shortcut = item.key(registered: model.liveShortcutRegistered)
        return Button {
            switch item {
            case .save: model.liveControl.requestSaveScreen()
            case .switchMouse: model.liveControl.toggle()
            case .end: model.liveControl.finish()
            }
        } label: {
            VStack(spacing: 3) {
                HStack(spacing: 3) {
                    if saving && !model.savingScreen { Image(systemName: "checkmark").font(.caption.bold()) }
                    Text(title).font(.system(size: 13, weight: .medium))
                }
                Text(verbatim: shortcut).font(.system(size: 12)).foregroundStyle(.primary.opacity(0.76))
            }
            .lineLimit(1).minimumScaleFactor(0.87)
            .frame(maxWidth: .infinity).frame(height: 44)
            .background(.primary.opacity(hover == item ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 7))
            .contentShape(.rect)
        }
        .frame(width: item == .switchMouse ? 146 : 109)
        .buttonStyle(.plain)
        .disabled((item == .save && (model.isSaving || live.popupCountdown != nil)) || (item != .end && live.isStarting))
        .onHover { inside in
            if inside { hover = item }
            else if hover == item { hover = nil }
        }
        .accessibilityLabel(title)
        .accessibilityValue(shortcut)
        .help(help(for: item))
    }

    private func help(for item: MeterAction) -> String {
        switch item {
        case .save: model.text("Save the full display and all its lines to Pica Library. Keep measuring afterward.")
        case .switchMouse: model.text(live.passesClicks ? "Measure again without removing your lines." :
            "Keep the lines visible and let clicks reach other apps.")
        case .end: model.text("Clear onscreen lines, stop the preview and return mouse control.")
        }
    }
}
