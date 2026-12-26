import AppKit
import SwiftUI
import XCTest
@testable import Pica

@MainActor
final class ScreenAccessTests: XCTestCase {
    private func dragTarget(in view: NSView) -> NSView? {
        if view is NSDraggingSource, view.accessibilityLabel() == "将 Pica 拖到录屏列表" { return view }
        for child in view.subviews {
            if let match = dragTarget(in: child) { return match }
        }
        return nil
    }

    private func assertDragReachable(_ icon: NSView, in root: NSView, file: StaticString = #filePath, line: UInt = #line) {
        let frame = icon.convert(icon.bounds, to: root)
        XCTAssertTrue(root.bounds.contains(frame), "Drag area \(frame) outside \(root.bounds)", file: file, line: line)
        let hit = root.hitTest(root.convert(CGPoint(x: frame.midX, y: frame.midY), to: root.superview))
        XCTAssertTrue(hit === icon, "Another view covers the icon", file: file, line: line)
        XCTAssertTrue(icon.acceptsFirstMouse(for: nil), file: file, line: line)
        XCTAssertFalse(icon.mouseDownCanMoveWindow, file: file, line: line)
        XCTAssertEqual(icon.accessibilityRole(), .button, file: file, line: line)
    }

    func testDeniedMeterOffersADraggableCopyWithoutAskingForScreenAccessAgain() async throws {
        let model = RulerModel(preferredLanguages: ["zh-Hans"], startOnDesktop: true)
        var requests = 0
        let permission = DesktopPermission(check: { false }, request: { requests += 1; return false })
        model.activateMeter(permission: permission) { XCTFail("Screen capture must remain off") }
        let host = NSHostingView(rootView: DesktopStandby(model: model).environment(\.locale, model.text.locale))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: MeterState.desktopSize),
                              styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(80))
        let icon = try XCTUnwrap(dragTarget(in: host))
        XCTAssertGreaterThanOrEqual(icon.bounds.width, 44)
        XCTAssertGreaterThanOrEqual(icon.bounds.height, 44)
        assertDragReachable(icon, in: host)
        XCTAssertEqual(host.bounds.size, MeterState.desktopSize)
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(model.meter.screen, .needsAccess)
        XCTAssertNil(model.live)
    }

    func testDragOffersOnlyTheRunningApplicationFileToAnExternalReceiver() throws {
        let icon = AppBundleIcon()
        let item = icon.dragItem(at: CGPoint(x: 18, y: 30))
        XCTAssertEqual(item.draggingFrame.midX, 18)
        XCTAssertEqual(item.draggingFrame.midY, 30)
        let receiver = NSPasteboard.withUniqueName()
        defer { receiver.releaseGlobally() }
        XCTAssertTrue(receiver.writeObjects([try XCTUnwrap(item.item as? NSPasteboardWriting)]))
        XCTAssertEqual(receiver.pasteboardItems?.count, 1)
        let files = receiver.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        XCTAssertEqual(files, [Bundle.main.bundleURL])
        XCTAssertEqual(files?.first?.pathExtension, "app")
        XCTAssertNil(receiver.data(forType: .png))
        XCTAssertNil(receiver.data(forType: .tiff))
    }

    func testSettingsGuideFitsBesideTheListOnEitherScreen() throws {
        let panel = CGSize(width: 208, height: 250)
        let main = CGRect(x: 0, y: 70, width: 1440, height: 800)
        let left = CGRect(x: -1200, y: -320, width: 1200, height: 850)
        let cases = [
            CGRect(x: 296, y: 94, width: 720, height: 680),
            CGRect(x: 4, y: 52, width: 720, height: 752),
            CGRect(x: -1030, y: -304, width: 720, height: 850),
            CGRect(x: -1200, y: -320, width: 1200, height: 850),
            CGRect(x: 0, y: 0, width: 1440, height: 900)
        ]
        for window in cases {
            let visible = window.midX < 0 ? left : main
            let frame = try XCTUnwrap(RecordingGuide.placement(nextTo: window, size: panel, screens: [main, left]))
            XCTAssertTrue(visible.contains(frame))
            XCTAssertEqual(frame.size, panel)
            if window.width == 720 {
                XCTAssertFalse(window.intersects(frame), "Prefer the free space beside Settings")
            } else {
                XCTAssertLessThanOrEqual(frame.maxX, window.minX + 228, "Keep the permission controls clear")
            }
        }
        XCTAssertNil(RecordingGuide.placement(nextTo: main, size: panel, screens: [left]))
        XCTAssertNil(RecordingGuide.placement(nextTo: main, size: panel, screens: []))
    }

    func testGuideFollowsSettingsWithoutMovingTheMeterOrTakingKeyFocus() async throws {
        let screen = try XCTUnwrap(NSScreen.main?.visibleFrame)
        let model = RulerModel()
        let guide = model.recordingGuide
        let meter = NSWindow(contentRect: CGRect(origin: screen.origin, size: MeterState.desktopSize),
                             styleMask: .titled, backing: .buffered, defer: false)
        meter.isReleasedWhenClosed = false
        meter.level = .floating
        let original = meter.frame
        defer { guide.dismiss(); meter.close() }
        @MainActor final class Settings { var frame: CGRect? }
        let settings = Settings()
        guide.followSettings(host: meter, text: .chinese) { settings.frame }
        XCTAssertNil(guide.panel, "No floating card over unrelated apps")
        XCTAssertEqual(meter.level, .floating)
        settings.frame = screen.insetBy(dx: 88, dy: 40)
        for _ in 0..<40 where guide.panel == nil { try await Task.sleep(for: .milliseconds(20)) }
        let panel = try XCTUnwrap(guide.panel)
        XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
        XCTAssertTrue(panel.isVisible)
        XCTAssertFalse(panel.isKeyWindow)
        XCTAssertFalse(panel.hidesOnDeactivate)
        XCTAssertTrue(screen.contains(panel.frame))
        let root = try XCTUnwrap(panel.contentView)
        let icon = try XCTUnwrap(dragTarget(in: root))
        assertDragReachable(icon, in: root)
        XCTAssertEqual(meter.frame, original)
        XCTAssertEqual(meter.level, .normal)
        settings.frame = nil
        for _ in 0..<40 where guide.panel != nil { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertNil(guide.panel)
        XCTAssertFalse(panel.isVisible)
        XCTAssertEqual(meter.level, .floating)
        XCTAssertEqual(meter.frame, original)
        guide.followSettings(host: meter, text: .english) { screen }
        let next = try XCTUnwrap(guide.panel)
        next.performClose(nil)
        XCTAssertNil(guide.panel)
        XCTAssertEqual(meter.level, .floating)
        XCTAssertEqual(meter.frame, original)
    }

    func testCloseStopsTrackingAndNeverOverridesAnApplicationLevelChange() async throws {
        let screen = try XCTUnwrap(NSScreen.main?.visibleFrame)
        let guide = RecordingGuide()
        let host = NSWindow(contentRect: CGRect(origin: .zero, size: MeterState.desktopSize),
                            styleMask: .titled, backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        defer { guide.dismiss(); host.close() }
        host.level = .normal
        guide.followSettings(host: host, text: .chinese) { screen }
        let old = try XCTUnwrap(guide.panel)
        guide.followSettings(host: host, text: .english) { screen }
        XCTAssertFalse(old.isVisible)
        XCTAssertFalse(guide.panel === old)
        guide.dismiss()
        XCTAssertEqual(host.level, .normal)
        host.level = .floating
        guide.followSettings(host: host, text: .english) { screen }
        host.level = LivePanel.meterLevel
        guide.dismiss()
        try await Task.sleep(for: .milliseconds(260))
        XCTAssertEqual(host.level, LivePanel.meterLevel)
        XCTAssertNil(guide.panel)
    }
}
