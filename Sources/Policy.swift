import Foundation

/// Which URLs stay inside the app. Everything else opens in the default browser.
enum Policy {
    static let startURL = URL(string: "https://app.monarch.com/")!

    /// Monarch itself, plus the bank-linking (Plaid, MX, Finicity), payment and
    /// Google/Apple sign-in pages it opens in popups.
    private static let inAppDomains = [
        "monarch.com", "monarchmoney.com",
        "plaid.com", "mx.com", "mxcdn.net", "finicity.com",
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

    /// Look like Safari, so Google sign-in doesn't refuse us as an embedded browser.
    /// Appended to WebKit's own user agent, which already matches Safari's apart from this tail.
    static var safariApplicationName: String {
        let plist = URL(fileURLWithPath: "/Applications/Safari.app/Contents/Info.plist")
        let version = (NSDictionary(contentsOf: plist)?["CFBundleShortVersionString"] as? String)
            ?? ProcessInfo.processInfo.operatingSystemVersion.majorVersion.description + ".0"
        return "Version/\(version) Safari/605.1.15"
    }
}
