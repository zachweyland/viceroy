import AppKit
import WebKit

/// WKWebView that never moves the window by itself and remembers the last mouse-down,
/// so a drag request from the page script can hand it to `performDrag(with:)`.
final class AppWebView: WKWebView {
    private(set) var lastMouseDown: NSEvent?

    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        lastMouseDown = event
        super.mouseDown(with: event)
    }
}

/// Navigation, popup, dialog and download handling shared by the main window and its popups.
final class WebCoordinator: NSObject {
    static let shared = WebCoordinator()

    private var popups: Set<PopupWindowController> = []

    /// One configuration for every web view: the default (persistent) data store keeps the login.
    static func makeConfiguration() -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.applicationNameForUserAgent = Policy.safariApplicationName
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.preferences.isElementFullscreenEnabled = true
        return config
    }

    func attach(_ web: WKWebView) {
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.allowsMagnification = false
        #if DEBUG
        if #available(macOS 13.3, *) { web.isInspectable = true }
        #endif
    }

    func popupClosed(_ popup: PopupWindowController) { popups.remove(popup) }

    #if DEBUG
    var popupSummary: [String] { popups.map { "\($0.bankFlow ? "bank" : "plain") \($0.webView.url?.absoluteString ?? "-")" } }
    func closeAllPopups() { popups.forEach { $0.close() } }
    #endif

    private func openExternally(_ url: URL) {
        guard let scheme = url.scheme?.lowercased(),
              ["http", "https", "mailto", "tel"].contains(scheme) else { return }
        #if DEBUG
        // Testing over ssh: log instead of opening the browser on someone's screen.
        if UserDefaults.standard.bool(forKey: "NoExternalOpen") { return DebugHook.shared.log("external \(url.absoluteString)") }
        #endif
        NSWorkspace.shared.open(url)
    }

    private func popup(for web: WKWebView) -> PopupWindowController? {
        popups.first { $0.webView === web }
    }
}

extension WebCoordinator: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.shouldPerformDownload { return decisionHandler(.download) }
        // Subframes (Plaid's iframe, embedded widgets) load whatever they need.
        guard let frame = action.targetFrame, frame.isMainFrame, let url = action.request.url else {
            return decisionHandler(.allow)
        }
        let modifiedClick = action.navigationType == .linkActivated && action.modifierFlags.contains(.command)
        // Popups get the narrower rule: a sign-in or bank-link window that wanders onto
        // Monarch's website hands that page to the browser.
        let sourcePopup = popup(for: webView)
        let web = url.scheme?.lowercased() == "http" || url.scheme?.lowercased() == "https"
        let allowed = sourcePopup == nil ? Policy.isInApp(url) : (sourcePopup!.bankFlow && web) || Policy.allowsPopup(url)
        #if DEBUG
        DebugHook.shared.log("\(sourcePopup == nil ? "main" : sourcePopup!.bankFlow ? "bank popup" : "popup") nav \(url.absoluteString.prefix(120)) allowed=\(allowed)")
        #endif
        if modifiedClick || !allowed {
            openExternally(url)
            decisionHandler(.cancel)
            // A popup that was only ever going to show an outside page has nothing left to show.
            if let popup = sourcePopup, webView.url == nil || webView.url?.absoluteString == "about:blank" {
                popup.close()
            }
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let disposition = (response.response as? HTTPURLResponse)?
            .value(forHTTPHeaderField: "Content-Disposition")?.lowercased() ?? ""
        if !response.canShowMIMEType || disposition.hasPrefix("attachment") {
            return decisionHandler(.download)
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = Downloads.shared
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = Downloads.shared
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }
}

extension WebCoordinator: WKUIDelegate {
    /// window.open / target=_blank: sign-in and bank-link popups stay in the app, the rest go to the browser.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let url = action.request.url
        // Opened by a bank-link service (from its frame, or starting on its site): a bank sign-in.
        let bankFlow = Policy.isBankLink(host: action.sourceFrame.securityOrigin.host) || Policy.isBankLink(host: url?.host)
        #if DEBUG
        DebugHook.shared.log("new window \(url?.absoluteString ?? "nil") from \(action.sourceFrame.securityOrigin.host) bank=\(bankFlow) allowed=\(bankFlow || Policy.allowsPopup(url))")
        #endif
        let blank = url == nil || url?.absoluteString.isEmpty == true || url?.absoluteString == "about:blank"
        if !blank && !bankFlow && !Policy.allowsPopup(url) {
            if let url { openExternally(url) }
            return nil
        }
        let size = NSSize(width: windowFeatures.width?.doubleValue ?? 520,
                          height: windowFeatures.height?.doubleValue ?? 760)
        let opener = popup(for: webView)
        let window = PopupWindowController(configuration: configuration, size: size, parent: webView.window)
        window.bankFlow = bankFlow || (opener?.bankFlow ?? false)
        attach(window.webView)
        popups.insert(window)
        window.showWindow(nil)
        return window.webView
    }

    func webViewDidClose(_ webView: WKWebView) {
        popup(for: webView)?.close()
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: "OK")
        present(alert, over: webView) { _ in completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        present(alert, over: webView) { completionHandler($0 == .alertFirstButtonReturn) }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        let alert = NSAlert()
        alert.messageText = prompt
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = defaultText ?? ""
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        present(alert, over: webView) { completionHandler($0 == .alertFirstButtonReturn ? field.stringValue : nil) }
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        if let window = webView.window {
            panel.beginSheetModal(for: window) { completionHandler($0 == .OK ? panel.urls : nil) }
        } else {
            completionHandler(panel.runModal() == .OK ? panel.urls : nil)
        }
    }

    private func present(_ alert: NSAlert, over webView: WKWebView, done: @escaping (NSApplication.ModalResponse) -> Void) {
        if let window = webView.window {
            alert.beginSheetModal(for: window, completionHandler: done)
        } else {
            done(alert.runModal())
        }
    }
}

/// A sign-in or bank-link popup window.
final class PopupWindowController: NSWindowController, NSWindowDelegate {
    let webView: AppWebView
    /// A bank's sign-in opened by a bank-link service: it may navigate anywhere until it closes.
    var bankFlow = false

    init(configuration: WKWebViewConfiguration, size: NSSize, parent: NSWindow?) {
        webView = AppWebView(frame: NSRect(origin: .zero, size: size), configuration: configuration)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.contentView = webView
        window.isReleasedWhenClosed = false
        window.title = AppInfo.name
        if let parent {
            let p = parent.frame
            window.setFrameOrigin(NSPoint(x: p.midX - size.width / 2, y: p.midY - size.height / 2))
        } else {
            window.center()
        }
        super.init(window: window)
        window.delegate = self
        webView.addObserver(self, forKeyPath: "title", options: .new, context: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                               change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        if let title = webView.title, !title.isEmpty { window?.title = title }
    }

    func windowWillClose(_ notification: Notification) {
        webView.removeObserver(self, forKeyPath: "title")
        webView.stopLoading()
        WebCoordinator.shared.popupClosed(self)
    }
}
