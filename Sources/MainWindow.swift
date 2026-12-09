import AppKit
import WebKit

/// The one main window: no title bar, web content full-size, traffic lights moved into
/// the top row of Monarch's sidebar.
final class MainWindowController: NSWindowController, NSWindowDelegate {
    let webView: AppWebView

    /// Top-left of the close button, measured from the window's top-left corner.
    static let trafficLightOrigin = NSPoint(x: 22, y: 26)
    private static let zoomKey = "PageZoom"

    init() {
        let config = WebCoordinator.makeConfiguration()
        let content = config.userContentController
        // Debug builds can leave out the page tweaks to compare performance: -PageChrome none|css|js
        var parts = "all"
        #if DEBUG
        parts = UserDefaults.standard.string(forKey: "PageChrome") ?? "all"
        var debugFlags = "window.__chromeDebug = true;"
        if UserDefaults.standard.string(forKey: "ResizeHold") == "NO" { debugFlags += " window.__noResizeHold = true;" }
        content.addUserScript(WKUserScript(source: debugFlags, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // Lets a test open a window from inside a cross-origin frame (e.g. a bank-link iframe).
        content.addUserScript(WKUserScript(source: "addEventListener('message', (e) => { if (e.data && e.data.__debugOpen) window.open(e.data.__debugOpen, '_blank', 'width=520,height=760'); });",
                                           injectionTime: .atDocumentStart, forMainFrameOnly: false))
        #endif
        // Before any page script, so Monarch's ResizeObservers are the held kind.
        content.addUserScript(WKUserScript(source: Self.resource("resize", "js"), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        if parts == "all" || parts == "css" {
            content.addUserScript(WKUserScript(source: Self.styleInjector, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        if parts == "all" || parts == "js" {
            content.addUserScript(WKUserScript(source: Self.resource("chrome", "js"), injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }

        webView = AppWebView(frame: NSRect(x: 0, y: 0, width: 1400, height: 900), configuration: config)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1400, height: 900),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.title = AppInfo.name
        window.minSize = NSSize(width: 800, height: 600)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.collectionBehavior.insert(.fullScreenPrimary)

        let container = LayoutHookView()
        container.addSubview(webView)
        webView.frame = container.bounds
        webView.autoresizingMask = [.width, .height]
        window.contentView = container

        super.init(window: window)
        window.delegate = self
        container.onLayout = { [weak self] in self?.layoutTrafficLights() }

        if !window.setFrameUsingName("Main") { window.center() }
        window.setFrameAutosaveName("Main")

        content.add(ScriptMessageProxy(self), name: "chrome")
        WebCoordinator.shared.attach(webView)
        let zoom = UserDefaults.standard.double(forKey: Self.zoomKey)
        if zoom > 0 { webView.pageZoom = zoom }
        webView.load(URLRequest(url: Policy.startURL))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(sender)
        layoutTrafficLights()
    }

    // MARK: - Page chrome

    private static func resource(_ name: String, _ ext: String) -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return text
    }

    /// Adds chrome.css as early as possible so the sidebar logo never flashes.
    private static var styleInjector: String {
        let css = resource("chrome", "css")
        let literal = String(data: try! JSONSerialization.data(withJSONObject: [css]), encoding: .utf8)!
        return """
        (() => { const css = \(literal)[0];
          const add = () => { if (document.getElementById('__chromecss')) return;
            const s = document.createElement('style'); s.id = '__chromecss'; s.textContent = css;
            (document.head || document.documentElement).appendChild(s); };
          if (document.documentElement) add(); else document.addEventListener('readystatechange', add, { once: true });
        })();
        """
    }

    func toggleSidebar() {
        showWindow(nil)
        webView.evaluateJavaScript("""
        (() => { const btns = [...document.querySelectorAll('button[aria-label]')];
          const find = (re) => btns.find(b => re.test(b.getAttribute('aria-label')));
          const b = find(/^(Collapse|Unpin) navigation$/i) || find(/^Pin navigation$/i) || find(/^Expand navigation$/i);
          if (b) b.click(); return !!b; })()
        """)
    }

    func setZoom(_ value: CGFloat) {
        let zoom = min(3, max(0.5, (value * 10).rounded() / 10))
        webView.pageZoom = zoom
        UserDefaults.standard.set(Double(zoom), forKey: Self.zoomKey)
    }

    fileprivate func handle(message: Any) {
        #if DEBUG
        DebugHook.shared.log("message \(message)")
        #endif
        guard let body = message as? [String: Any], body["type"] as? String == "drag",
              let window, let event = webView.lastMouseDown else { return }
        if event.clickCount >= 2 {
            Self.titleBarDoubleClick(window)
        } else {
            window.performDrag(with: event)
        }
    }

    /// Double-clicking empty header space does what double-clicking a title bar does
    /// (System Settings › Desktop & Dock › "Double-click a window's title bar to").
    private static func titleBarDoubleClick(_ window: NSWindow) {
        let action = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleActionOnDoubleClick"] as? String
        switch action {
        case "Minimize": window.performMiniaturize(nil)
        case "None": break
        default: window.performZoom(nil)  // "Maximize", "Fill", or unset
        }
    }

    // MARK: - Traffic lights

    /// Moves the close/minimize/zoom buttons to `trafficLightOrigin` by growing the title bar
    /// container and centring the buttons in it (the same approach Electron uses).
    func layoutTrafficLights() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "NoTitlebarTweak") { return }
        #endif
        guard let window, !window.styleMask.contains(.fullScreen),
              let close = window.standardWindowButton(.closeButton),
              let mini = window.standardWindowButton(.miniaturizeButton),
              let zoom = window.standardWindowButton(.zoomButton),
              let container = close.superview?.superview else { return }
        let margin = Self.trafficLightOrigin
        let height = close.frame.height
        var frame = container.frame
        frame.size.height = height + 2 * margin.y
        frame.origin.y = window.frame.height - frame.height
        if container.frame != frame { container.frame = frame }
        let spacing = max(mini.frame.minX - close.frame.minX, 20)
        for (index, button) in [close, mini, zoom].enumerated() {
            let origin = NSPoint(x: margin.x + CGFloat(index) * spacing, y: (frame.height - height) / 2)
            if button.frame.origin != origin { button.setFrameOrigin(origin) }
        }
    }

    // MARK: - NSWindowDelegate

    /// Closing hides the window; Cmd+Q quits and the Dock icon brings it back.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }

    func windowDidResize(_ notification: Notification) { layoutTrafficLights() }
    func windowDidEndLiveResize(_ notification: Notification) { layoutTrafficLights() }

    func windowDidEnterFullScreen(_ notification: Notification) {
        webView.evaluateJavaScript("document.documentElement.classList.add('__fullscreen')")
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        webView.evaluateJavaScript("document.documentElement.classList.remove('__fullscreen')")
        layoutTrafficLights()
    }
}

/// Content view that reports every layout pass, since AppKit puts the traffic lights back
/// whenever it relays out the title bar.
private final class LayoutHookView: NSView {
    var onLayout: (() -> Void)?
    override func layout() {
        super.layout()
        onLayout?()
    }
}

/// Breaks the retain cycle between WKUserContentController and its handler.
private final class ScriptMessageProxy: NSObject, WKScriptMessageHandler {
    weak var owner: MainWindowController?
    init(_ owner: MainWindowController) { self.owner = owner }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame else { return }
        owner?.handle(message: message.body)
    }
}
