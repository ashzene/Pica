import SwiftUI

enum MeterAction: CaseIterable {
    case save, switchMouse, freeze, end

    func title(through: Bool, popup: Bool = false, held: Bool = false, text: AppText) -> String {
        switch self {
        case .save: text("Save to Library")
        case .switchMouse: text(through ? (popup ? "Measure Popup" : "Resume Measuring") : "Use Other Apps")
        case .freeze: text(held ? "Go Live" : "Freeze Screen")
        case .end: text("Clear & Exit")
        }
    }

    func key(registered: Bool) -> String {
        switch self {
        case .save: "⌘S"
        case .switchMouse: ScreenShortcut.Command.live.key(registered: registered)
        case .freeze: ScreenShortcut.Command.freeze.key(registered: registered)
        case .end: "Esc"
        }
    }
}

extension RulerModel {
    var showSaveInFooter: Bool {
        live?.isDesktop == true && (savingScreen || toast == text("Saved to Library"))
    }
}

/// The visible button and its shortcut always describe the next action.
struct MeterActions: View {
    let model: RulerModel
    let live: LiveMeasurement

    var body: some View {
        HStack(spacing: 6) {
            action(.save)
            action(.switchMouse).frame(width: 116)
            action(.freeze)
            action(.end)
        }
        .padding(.horizontal, 8)
        .frame(height: 54)
    }

    private func action(_ item: MeterAction) -> some View {
        let saving = item == .save && model.showSaveInFooter
        let title = saving ? model.text(model.savingScreen ? "Saving…" : "Saved to Library") :
            item.title(through: live.passesClicks, popup: live.meterPopup != nil, held: live.isHoldingImage, text: model.text)
        let shortcut = item.key(registered: item == .freeze ? model.shortcutRegistered : model.liveShortcutRegistered)
        return Button {
            switch item {
            case .save: model.liveControl.requestSaveScreen()
            case .switchMouse: model.liveControl.toggle()
            case .freeze: model.liveControl.freezePopup()
            case .end: model.liveControl.finish()
            }
        } label: {
            VStack(spacing: 2) {
                Text(shortTitle(item, full: title, saving: saving))
                    .font(.system(size: 13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.9)
                Text(verbatim: shortcut).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 34)
            .contentShape(.rect)
        }
        .buttonStyle(.bordered)
        .disabled((item == .save && (model.isSaving || live.popupCountdown != nil)) ||
                  (item == .freeze && live.previewing) || (item != .end && live.isStarting))
        .accessibilityLabel(title)
        .accessibilityValue(shortcut)
        .help(help(for: item))
    }

    private func shortTitle(_ item: MeterAction, full: String, saving: Bool) -> String {
        if saving { return model.text(model.savingScreen ? "Saving…" : "Saved") }
        switch item {
        case .save: return model.text("Save")
        case .switchMouse where live.passesClicks && live.meterPopup == nil: return model.text("Resume")
        case .freeze where !live.isHoldingImage: return model.text("Freeze")
        case .end: return model.text("Exit")
        default: return full
        }
    }

    private func help(for item: MeterAction) -> String {
        switch item {
        case .save: model.text("Save the full display and all its lines to Pica Library. Keep measuring afterward.")
        case .switchMouse: model.text(live.passesClicks ? "Measure again without removing your lines." :
            "Keep the lines visible and let clicks reach other apps.")
        case .freeze: model.text(live.isHoldingImage ? "Resume the live image and keep all lines (F)." :
            "Pause the screen to measure a menu before it disappears.")
        case .end: model.text("Clear onscreen lines, stop the preview and return mouse control.")
        }
    }
}
