import AppKit
import WebKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var main: MainWindowController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MenuBuilder.build(target: self)
        main = MainWindowController()
        main.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        #if DEBUG
        DebugHook.shared.start(main: main)
        #endif
    }

    // Closing the window only hides it (like Mail); clicking the Dock icon brings it back.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        main.showWindow(nil)
        return true
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    // MARK: - Menu actions

    /// The web view of the frontmost window (main window or a sign-in popup).
    private var activeWebView: WKWebView? {
        (NSApp.keyWindow ?? NSApp.mainWindow)?.contentView.flatMap(Self.findWebView) ?? main.webView
    }

    private static func findWebView(in view: NSView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for sub in view.subviews { if let web = findWebView(in: sub) { return web } }
        return nil
    }

    @objc func showAbout(_ sender: Any?) {
        // Short lines: the About panel is narrow and wraps anything longer.
        let credits = NSMutableAttributedString(string: "A Mac app for Monarch Money\n", attributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
        credits.append(NSAttributedString(string: "Source code", attributes: [
            .font: NSFont.systemFont(ofSize: 11), .link: AppInfo.repoURL]))
        credits.setAlignment(.center, range: NSRange(location: 0, length: credits.length))
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func openRepo(_ sender: Any?) { NSWorkspace.shared.open(AppInfo.repoURL) }

    @objc func showMainWindow(_ sender: Any?) { main.showWindow(nil) }

    @objc func reload(_ sender: Any?) { activeWebView?.reload() }
    @objc func forceReload(_ sender: Any?) { activeWebView?.reloadFromOrigin() }

    @objc func goBack(_ sender: Any?) { activeWebView?.goBack() }
    @objc func goForward(_ sender: Any?) { activeWebView?.goForward() }
    @objc func goHome(_ sender: Any?) {
        main.showWindow(nil)
        main.webView.load(URLRequest(url: Policy.startURL))
    }

    @objc func copyPageURL(_ sender: Any?) {
        guard let url = activeWebView?.url else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    @objc func openInBrowser(_ sender: Any?) {
        if let url = activeWebView?.url { NSWorkspace.shared.open(url) }
    }

    @objc func toggleSidebar(_ sender: Any?) { main.toggleSidebar() }

    @objc func actualSize(_ sender: Any?) { main.setZoom(1) }
    @objc func zoomIn(_ sender: Any?) { main.setZoom(main.webView.pageZoom + 0.1) }
    @objc func zoomOut(_ sender: Any?) { main.setZoom(main.webView.pageZoom - 0.1) }
}

extension AppDelegate: NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(goBack(_:)): return activeWebView?.canGoBack ?? false
        case #selector(goForward(_:)): return activeWebView?.canGoForward ?? false
        case #selector(copyPageURL(_:)), #selector(openInBrowser(_:)): return activeWebView?.url != nil
        default: return true
        }
    }
}

enum AppInfo {
    static var name: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "App"
    }
    static var repoURL: URL {
        URL(string: Bundle.main.object(forInfoDictionaryKey: "AppRepositoryURL") as? String ?? "https://github.com")!
    }
}
