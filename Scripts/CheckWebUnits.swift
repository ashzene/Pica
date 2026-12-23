import WebKit

/// An offline page rendered by the OS. The app target does not import WebKit.
/// Run from this repo with the Xcode toolchain:
/// xcrun swiftc -O -swift-version 6 Pica/Core/*.swift Scripts/CheckWebUnits.swift -o /tmp/check-pica
@MainActor
@main
enum CheckWebUnits {
    static func main() async throws {
        _ = NSApplication.shared
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 520, height: 342), configuration: configuration)
        let document = """
            <!doctype html><meta charset="utf-8">
            <style>
            html { font-size:20px; background:white }
            body { margin:0 }
            div { position:absolute; left:32px; height:24px; background:black }
            </style>
            <div style="width:160px;top:32px"></div>
            <div style="width:10rem;top:80px"></div>
            <div style="width:6pc;top:128px"></div>
            <div style="width:17px;left:240px;top:32px"></div>
            """
        let delegate = LoadObserver()
        view.navigationDelegate = delegate
        defer { view.navigationDelegate = nil; withExtendedLifetime(delegate) {} }
        try await delegate.load(view, html: document)

        for zoom: CGFloat in [0.75, 1, 1.25, 1.5, 2] {
            view.pageZoom = zoom
            let snapshot = WKSnapshotConfiguration()
            snapshot.afterScreenUpdates = true
            let picture = try await view.takeSnapshot(configuration: snapshot)
            let raw = try require(picture.cgImage(forProposedRect: nil, context: nil, hints: nil))
            let raster = try Raster(raw)
            let density = raster.size.width / view.bounds.width
            try check(density, raster.size.height / view.bounds.height)
            let scale = Calibration(pixelsPerPoint: density, browserZoom: zoom, rootFont: 20)
            let ratio = density * zoom
            func measure(row: CGFloat, width: CGFloat) throws -> CGFloat {
                let cursor = CGPoint(x: (32 + width / 2) * ratio, y: row * ratio)
                let gap = try require(GapFinder.resolve(cursor, raster: raster, zoom: 1, alternate: true))
                try check(gap.horizontal, true)
                try check(gap.line.start.x, 32 * ratio)
                try check(gap.line.end.x, (32 + width) * ratio)
                return gap.line.length
            }
            let fixed = try measure(row: 44, width: 160)
            let relative = try measure(row: 92, width: 200)
            let typography = try measure(row: 140, width: 96)
            try check(scale.convert(fixed, to: .css), 160)
            try check(scale.convert(relative, to: .rem), 10)
            try check(scale.convert(typography, to: .pica), 6)
            let probe = CGPoint(x: 248 * ratio, y: 44 * ratio)
            let narrow = try require(GapFinder.resolve(probe, raster: raster, zoom: 1))
            try check(narrow.horizontal, true)
            let observed = narrow.line.length
            // A CSS edge can fall between image pixels. Check the real rendering
            // tolerance without rounding the measurement to the intended CSS size.
            let uncertainty = abs(observed - 17 * ratio)
            guard uncertainty <= max(density, 1) else { throw Failure("Unexpected rounding of 17 CSS px.") }
            let css = try require(scale.convert(observed, to: .css))
            print("WebKit \(density)× at \(Int(zoom * 100))%: \(fixed), \(relative), \(typography) px",
                  "· 17 CSS px rasterized as \(observed) px (\(Readout.number(css, digits: 6)) CSS px)")
        }
        try await checkPracticeImage()
    }

    /// Read the actual download from the offline guide, including its scale hint.
    /// A one-pixel regression should be visible even at a very small canvas zoom.
    private static func checkPracticeImage() async throws {
        let html = try String(contentsOfFile: "Notes/Pica-Guide.html", encoding: .utf8)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let page = WKWebView(frame: CGRect(x: 0, y: 0, width: 912, height: 640), configuration: config)
        let delegate = LoadObserver()
        page.navigationDelegate = delegate
        defer { page.navigationDelegate = nil; withExtendedLifetime(delegate) {} }
        try await delegate.load(page, html: html)
        let file = try await page.evaluateJavaScript("""
            (() => {
                const link = document.getElementById('gap-file')
                return {name: link.download, payload: link.href.split(',')[1]}
            })()
            """) as? [String: String]
        let payload = try require(file?["payload"])
        let image = try ImportedImage.decode(require(Data(base64Encoded: payload)), name: require(file?["name"]))
        try check(image.scale, 2)
        try check(image.raster.size, CGSize(width: 512, height: 456))
        let scale = Calibration(pixelsPerPoint: image.scale)
        let source = UUID()
        for zoom: CGFloat in [0.125, 0.25, 0.5, 1, 2, 4, 8, 16, 32, 64] {
            var journal = Journal()
            for (index, pixels) in [52, 53, 40].enumerated() {
                let cursor = CGPoint(x: 280, y: 88 + index * 140)
                let gap = try require(GapFinder.resolve(cursor, raster: image.raster, zoom: zoom))
                try check(gap.horizontal, true)
                try check(gap.line.start.x, 260)
                try check(gap.line.length, CGFloat(pixels))
                try check(scale.convert(gap.line.length, to: .point), CGFloat(pixels) / 2)
                journal.add(gap.line, source: source)
            }
            func difference(_ index: Int, in lines: Journal) -> CGFloat? {
                lines.comparison(for: lines.readings[index], unit: .pixel, scale: { _ in scale })?.difference
            }
            try check(difference(1, in: journal), 1)
            try check(difference(2, in: journal), -13)
            journal.useReference(journal.readings[0].id)
            try check(difference(2, in: journal), -12)
        }
        print("Guide PNG at 2× · 52, 53 and 40 px · previous and pinned comparisons passed at 10 scales")
    }
}

private struct Failure: Error, CustomStringConvertible {
    var description: String
    init(_ text: String) { description = text }
}

private func require<T>(_ value: T?, at line: UInt = #line) throws -> T {
    guard let value else { throw Failure("Missing value at line \(line).") }
    return value
}

private func check<T: Equatable>(_ actual: T, _ expected: T, at line: UInt = #line) throws {
    if actual != expected { throw Failure("Line \(line): got \(actual), expected \(expected)") }
}

@MainActor
private final class LoadObserver: NSObject, WKNavigationDelegate {
    private var completion: CheckedContinuation<Void, Error>?
    func load(_ view: WKWebView, html: String) async throws {
        try await withCheckedThrowingContinuation { continuation in
            completion = continuation
            view.loadHTMLString(html, baseURL: nil)
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(10))
                self?.end(Failure("WebKit did not render the offline page."))
            }
        }
    }
    private func end(_ error: Error? = nil) {
        if let error { completion?.resume(throwing: error) }
        else { completion?.resume() }
        completion = nil
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { end() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { end(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        end(error)
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { end(Failure("WebKit process stopped.")) }
}
