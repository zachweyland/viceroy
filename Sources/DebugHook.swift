#if DEBUG
import AppKit
import WebKit

/// Debug builds only: lets a script drive the app without Screen Recording or Accessibility
/// permission. Drop `<id>.json` into ~/Library/Application Support/<bundle id>/debug/ with any of
///   {"action": "info" | "toggleSidebar" | "reload" | "show" | "hide" | "fullscreen",
///    "resize": [w, h], "click": [x, y], "js": "return document.title", "snapshot": true}
/// `js` runs as an async function body; `click` sends a native mouse down/up at a point in
/// page coordinates (top-left origin). The answer is written to `<id>.out.json`, and
/// `<id>.png` for a snapshot. The command file is deleted as soon as it is read.
final class DebugHook {
    static let shared = DebugHook()
    private weak var main: MainWindowController?
    private var timer: Timer?
    private var events: [String] = []
    private lazy var dir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent(Bundle.main.bundleIdentifier ?? "app").appendingPathComponent("debug")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    func start(main: MainWindowController) {
        self.main = main
        // Keep rendering and animating when the window is covered, so snapshots taken while
        // someone is using the Mac aren't of a half-drawn page. Private WebKit switch; debug only.
        let setter = NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")
        if main.webView.responds(to: setter), let method = class_getInstanceMethod(type(of: main.webView), setter) {
            typealias SetBool = @convention(c) (AnyObject, Selector, Bool) -> Void
            unsafeBitCast(method_getImplementation(method), to: SetBool.self)(main.webView, setter, false)
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in self?.poll() }
    }

    func log(_ event: String) {
        events.append(event)
        if events.count > 50 { events.removeFirst() }
    }

    private func poll() {
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        for file in files where file.pathExtension == "json" && !file.lastPathComponent.hasSuffix(".out.json") {
            guard let data = try? Data(contentsOf: file) else { continue }
            try? FileManager.default.removeItem(at: file)
            let id = file.deletingPathExtension().lastPathComponent
            let cmd = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            run(cmd, id: id)
        }
    }

    private func run(_ cmd: [String: Any], id: String) {
        guard let main, let window = main.window else { return }
        let web = main.webView
        var out: [String: Any] = [:]

        switch cmd["action"] as? String {
        case "toggleSidebar": main.toggleSidebar()
        case "reload": web.reload()
        case "show": main.showWindow(nil)
        case "hide": window.performClose(nil)
        case "fullscreen": window.toggleFullScreen(nil)
        case "closePopups": WebCoordinator.shared.closeAllPopups()
        default: break
        }
        if let size = cmd["resize"] as? [Double], size.count == 2 {
            var frame = window.frame
            frame.origin.y += frame.height - size[1]
            frame.size = NSSize(width: size[0], height: size[1])
            window.setFrame(frame, display: true)
        }
        // "record": [frames, intervalSeconds] saves <id>-000.png, <id>-001.png, … in the background
        // (started after `js` below has been kicked off, so it captures what the script does).
        if let rec = cmd["record"] as? [Double], rec.count == 2 {
            let frames = Int(rec[0]), interval = rec[1]
            let scale = cmd["snapshotScale"] as? Double ?? 1
            for i in 0..<frames {
                DispatchQueue.main.asyncAfter(deadline: .now() + interval * Double(i)) { [self] in
                    let config = WKSnapshotConfiguration()
                    config.snapshotWidth = NSNumber(value: Double(web.bounds.width) * scale)
                    web.takeSnapshot(with: config) { image, _ in
                        guard let image, let png = Self.png(image, pixelWidth: Int(web.bounds.width * scale)) else { return }
                        try? png.write(to: self.dir.appendingPathComponent(String(format: "%@-%03d.png", id, i)))
                    }
                }
            }
        }
        if let point = cmd["click"] as? [Double], point.count == 2 {
            click(at: NSPoint(x: point[0], y: point[1]), in: window)
        }

        let finish: () -> Void = { [self] in
            out["url"] = web.url?.absoluteString ?? ""
            out["windowFrame"] = NSStringFromRect(window.frame)
            out["visible"] = window.isVisible
            out["zoom"] = web.pageZoom
            out["userAgent"] = web.value(forKey: "userAgent") as? String ?? ""
            out["trafficLights"] = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { type -> String? in
                guard let b = window.standardWindowButton(type), let sv = b.superview else { return nil }
                let r = sv.convert(b.frame, to: nil)
                return "x=\(Int(r.minX)) top=\(Int(window.frame.height - r.maxY)) w=\(Int(r.width)) h=\(Int(r.height))"
            }
            out["popups"] = WebCoordinator.shared.popupSummary
            out["events"] = events
            events.removeAll()
            if let json = try? JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys]) {
                try? json.write(to: dir.appendingPathComponent("\(id).out.json"))
            }
        }

        let afterJS = { [self] in
            if cmd["snapshot"] as? Bool == true {
                // "snapshotScale": 2 renders at Retina resolution (for README screenshots).
                let scale = cmd["snapshotScale"] as? Double ?? 1
                let config = WKSnapshotConfiguration()
                config.snapshotWidth = NSNumber(value: Double(web.bounds.width) * scale)
                web.takeSnapshot(with: config) { image, error in
                    if let image, let png = Self.png(image, pixelWidth: Int(web.bounds.width * scale)) {
                        try? png.write(to: self.dir.appendingPathComponent("\(id).png"))
                    } else {
                        out["snapshotError"] = error?.localizedDescription ?? "no image"
                    }
                    finish()
                }
            } else {
                finish()
            }
        }

        if let js = cmd["js"] as? String {
            web.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { result in
                switch result {
                case .success(let value):
                    out["result"] = JSONSerialization.isValidJSONObject([value]) ? value : "\(value)"
                case .failure(let error): out["error"] = "\(error)"
                }
                afterJS()
            }
        } else {
            // Give layout/animations a moment before reporting or snapshotting.
            DispatchQueue.main.asyncAfter(deadline: .now() + (cmd["wait"] as? Double ?? 0.2)) { afterJS() }
        }
    }

    /// Rasterises `image` at exactly `pixelWidth` pixels wide.
    private static func png(_ image: NSImage, pixelWidth: Int) -> Data? {
        let height = Int((CGFloat(pixelWidth) * image.size.height / image.size.width).rounded())
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixelWidth, pixelsHigh: height,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(x: 0, y: 0, width: pixelWidth, height: height))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    private func click(at point: NSPoint, in window: NSWindow) {
        let windowPoint = NSPoint(x: point.x, y: window.frame.height - point.y)
        for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            if let event = NSEvent.mouseEvent(with: kind, location: windowPoint, modifierFlags: [],
                                              timestamp: ProcessInfo.processInfo.systemUptime,
                                              windowNumber: window.windowNumber, context: nil,
                                              eventNumber: 0, clickCount: 1, pressure: kind == .leftMouseDown ? 1 : 0) {
                let hit = window.contentView?.superview?.hitTest(windowPoint)
                log("\(kind == .leftMouseDown ? "down" : "up") at \(Int(point.x)),\(Int(point.y)) hits \(hit.map { String(describing: type(of: $0)) } ?? "nil")")
                window.sendEvent(event)
            }
        }
    }
}
#endif
