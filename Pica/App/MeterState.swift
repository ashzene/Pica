import AppKit
import Observation

/// The two window sizes share one board. This object only owns the presentation:
/// never a second copy of an image, a measurement or the undo history.
@MainActor @Observable
final class MeterState {
    enum Screen { case workspace, opening, requesting, needsAccess, stopped }
    var screen = Screen.workspace
    @ObservationIgnored var pendingActivation: Task<Void, Never>?
    @ObservationIgnored var askedForScreen = false
    static let width: CGFloat = 452
    static let height: CGFloat = 188
    static let desktopSize = CGSize(width: 376, height: 169)
    static let expanded = CGSize(width: 1080, height: 666)
    /// Fit is the first stop. Every other stop is in display pixels per source pixel.
    static let powers: [CGFloat] = [0, 2, 4, 6, 8, 12, 16, 20, 24, 32, 48, 64]
    static let loupePowers = powers.dropFirst(2).map(Int.init)

    var compact = true
    var onTop = true
    var power: CGFloat = 4
    var tracking: Tracking?
    @ObservationIgnored private var meterPosition: CGPoint?
    @ObservationIgnored private var expandedFrame: CGRect?
    @ObservationIgnored private var frameRequest: Task<Void, Never>?
    @ObservationIgnored private weak var floatingWindow: NSWindow?
    @ObservationIgnored private var normalBehavior: NSWindow.CollectionBehavior = []
    @ObservationIgnored var canvasPosition: (source: UUID, viewport: Viewport)?

    struct Tracking: Equatable {
        let source: UUID
        let hit: SnapResult?
        let draft: Segment?
        let editing: Int?
        let gap: Bool
        var inspectedEnd: Segment.End?
    }

    /// Preserve both placements independently. If a display has gone away, the
    /// entire title bar and as much content as possible must still be reachable.
    static func placed(size: CGSize, topLeft: CGPoint, inside area: CGRect) -> CGRect {
        let width = min(size.width, area.width), height = min(size.height, area.height)
        return CGRect(x: max(area.minX, min(area.maxX - width, topLeft.x)),
                      y: max(area.minY, min(area.maxY - height, topLeft.y - height)),
                      width: width, height: height)
    }

    func remember(window: NSWindow?, canvas: RulerCanvas?) {
        guard let window else { return }
        if compact {
            meterPosition = CGPoint(x: window.frame.minX, y: window.frame.maxY)
        } else {
            expandedFrame = window.frame
            if let canvas, let viewport = canvas.viewport, !canvas.isFitted {
                canvasPosition = (canvas.picture.id, viewport)
            } else { canvasPosition = nil }
        }
    }

    func setFloatingLevel(in window: NSWindow, measuring: Bool = false) {
        if compact && (onTop || measuring) {
            if floatingWindow !== window {
                normalBehavior = window.collectionBehavior
                floatingWindow = window
            }
            var mode = normalBehavior
            mode.subtract([.moveToActiveSpace, .primary, .auxiliary, .fullScreenPrimary, .fullScreenNone])
            mode.formUnion([.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary])
            if window.collectionBehavior != mode { window.collectionBehavior = mode }
            window.level = measuring ? LivePanel.meterLevel : .floating
        } else {
            if floatingWindow === window {
                window.collectionBehavior = normalBehavior
                floatingWindow = nil
            }
            window.level = .normal
        }
    }

    func present(in window: NSWindow, restore: Bool) {
        frameRequest?.cancel()
        setFloatingLevel(in: window)
        guard restore else { return }
        frameRequest = Task { @MainActor [weak self, weak window] in
            // Let SwiftUI install the new toolbar and the correct content size constraints.
            await Task.yield()
            guard !Task.isCancelled, let self, let window, !window.styleMask.contains(.fullScreen) else { return }
            window.contentView?.layoutSubtreeIfNeeded()
            let area = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? window.frame
            let previous = self.expandedFrame
            let meterSize = window.contentMinSize
            let preferred = self.compact ? meterSize : previous?.size ?? Self.expanded
            let fallback = CGPoint(x: area.midX - preferred.width / 2, y: area.midY + preferred.height / 2)
            let origin = self.compact ? self.meterPosition : previous.map { CGPoint(x: $0.minX, y: $0.maxY) }
            let point = origin ?? fallback
            let screen = NSScreen.screens.first { $0.visibleFrame.contains(CGPoint(x: point.x, y: point.y - 1)) }
            let frame = Self.placed(size: preferred, topLeft: point, inside: screen?.visibleFrame ?? area)
            window.setFrame(frame, display: true)
        }
    }
}

extension RulerModel {
    func stepMagnification(up: Bool) {
        let stops = MeterState.loupePowers
        let next = up ? stops.first { $0 > lensPower } : stops.last { $0 < lensPower }
        if let next { lensPower = next }
    }

    func showMeter(_ compact: Bool) {
        guard compact != meter.compact, !inOverlay else { return }
        guard compact || hasDocument else { return }
        if let live {
            guard !live.dragging else { return }
            liveControl.finish()
        }
        if mainWindow?.styleMask.contains(.fullScreen) == true {
            announce(text("Exit full screen to switch views."), symbol: "arrow.down.right.and.arrow.up.left")
            return
        }
        if workCanvas?.anchor != nil {
            announce(text("Finish the line or press Esc first."), symbol: "ruler")
            return
        }
        meter.remember(window: mainWindow, canvas: workCanvas)
        meter.tracking = nil
        if !compact {
            inspector = true
            meter.screen = .workspace
        }
        meter.compact = compact
        if !compact, backgroundMeter.panel != nil { showMain() }
    }

    /// A toolbar click must not discard a two-click measurement in progress.
    @discardableResult
    func finishScreenMeasurement() -> Bool {
        guard inOverlay, canvas?.anchor == nil else {
            if inOverlay { announce(text("Finish the line or press Esc first."), symbol: "ruler") }
            return false
        }
        capture.finish()
        return !inOverlay
    }

    /// New lines and in-progress edits use the same source-aware reference
    /// rules as the inspector. Nothing is appended until the gesture commits.
    var meterReading: MeterReading {
        let state = meter.tracking
        let tracking = state?.source == board.currentID ? state : nil
        var reading = tracking?.gap == true ? nil : board.selected
        if let draft = tracking?.draft {
            if let editing = board.journal.reading(tracking?.editing) {
                reading = editing
                reading?.line = draft
            } else {
                reading = Reading(id: board.journal.nextID, source: board.currentID, line: draft)
            }
        }
        let comparison = reading.flatMap { board.comparison($0, in: unit) }
        let point = tracking?.hit?.point ?? reading?.line[board.activeEnd]
        return MeterReading(line: reading, comparison: comparison, point: point,
                            hit: tracking?.hit, isPreview: tracking?.draft != nil,
                            gap: tracking?.gap == true, inspectedEnd: tracking?.inspectedEnd)
    }
}

struct MeterReading: Equatable {
    let line: Reading?
    let comparison: Comparison?
    let point: CGPoint?
    let hit: SnapResult?
    let isPreview: Bool
    let gap: Bool
    let inspectedEnd: Segment.End?

    var activity: String {
        if gap { return isPreview ? "Gap" : "No edge pair" }
        if let end = inspectedEnd { return end.rawValue }
        if let hit, isPreview || hit.hasSnap { return hit.hint }
        if isPreview { return "Measuring" }
        if let line { return line.title }
        return "Measure Screen"
    }
}
