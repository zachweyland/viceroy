import Foundation

/// Which URLs stay inside the app. Everything else opens in the default browser.
enum Policy {
    static let startURL = URL(string: "https://app.monarch.com/")!

    /// Monarch itself, plus the bank-linking (Plaid, MX, Finicity), payment and
    /// Google/Apple sign-in pages it opens in popups.
    private static let inAppDomains = [
        "monarch.com", "monarchmoney.com",
        "plaid.com", "mx.com", "mxcdn.net", "moneydesktop.com", "finicity.com", "akoya.com",
        "google.com", "apple.com", "stripe.com",
    ]

    static func isInApp(_ url: URL?) -> Bool {
        guard let url else { return false }
        switch url.scheme?.lowercased() {
        case "about", "blob", "data": return true
        case "http", "https": break
        default: return false
        }
        guard let host = url.host?.lowercased() else { return false }
        return inAppDomains.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// Monarch hosts that are the app itself. The rest of monarch.com (www, help, blog…) is
    /// Monarch's website, which reads better in a real browser than in a popup window.
    private static let monarchAppHosts = ["app.monarch.com", "api.monarch.com"]

    /// Whether a new window (target=_blank, window.open) may open inside the app: sign-in,
    /// bank linking, payments and the app's own pages. Everything else goes to the browser.
    static func allowsPopup(_ url: URL?) -> Bool {
        guard isInApp(url), let host = url?.host?.lowercased() else { return isInApp(url) }
        if host == "monarch.com" || host.hasSuffix(".monarch.com") {
            return monarchAppHosts.contains(host)
        }
        return true
    }

    /// Bank-linking services. A window they open (the bank's own sign-in, for OAuth banks like
    /// Wells Fargo) must stay in the app and may go anywhere until it closes, since the bank
    /// redirects back to the service when you're done.
    private static let bankLinkDomains = [
        "plaid.com", "finicity.com", "mx.com", "mxcdn.net", "moneydesktop.com", "akoya.com",
    ]

    static func isBankLink(host: String?) -> Bool {
        guard let host = host?.lowercased(), !host.isEmpty else { return false }
        return bankLinkDomains.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// Look like Safari, so Google sign-in doesn't refuse us as an embedded browser.
    /// Appended to WebKit's own user agent, which already matches Safari's apart from this tail.
    static var safariApplicationName: String {
        let plist = URL(fileURLWithPath: "/Applications/Safari.app/Contents/Info.plist")
        let version = (NSDictionary(contentsOf: plist)?["CFBundleShortVersionString"] as? String)
            ?? ProcessInfo.processInfo.operatingSystemVersion.majorVersion.description + ".0"
        return "Version/\(version) Safari/605.1.15"
    }
}
