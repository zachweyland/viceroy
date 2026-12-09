import AppKit

enum MenuBuilder {
    static func build(target: AppDelegate) -> NSMenu {
        let name = AppInfo.name
        let bar = NSMenu()

        func item(_ title: String, _ action: Selector?, _ key: String = "",
                  _ mods: NSEvent.ModifierFlags = .command, to t: AnyObject? = nil) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.keyEquivalentModifierMask = mods
            i.target = t
            return i
        }
        func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
            let m = NSMenu(title: title)
            items.forEach(m.addItem)
            let host = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            host.submenu = m
            bar.addItem(host)
            return m
        }
        let sep = { NSMenuItem.separator() }

        let services = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
        services.submenu = NSMenu(title: "Services")
        NSApp.servicesMenu = services.submenu
        _ = submenu(name, [
            item("About \(name)", #selector(AppDelegate.showAbout(_:)), to: target),
            sep(),
            services,
            sep(),
            item("Hide \(name)", #selector(NSApplication.hide(_:)), "h"),
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Show All", #selector(NSApplication.unhideAllApplications(_:))),
            sep(),
            item("Quit \(name)", #selector(NSApplication.terminate(_:)), "q"),
        ])

        _ = submenu("Edit", [
            item("Undo", Selector(("undo:")), "z"),
            item("Redo", Selector(("redo:")), "z", [.command, .shift]),
            sep(),
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Paste and Match Style", #selector(NSTextView.pasteAsPlainText(_:)), "v", [.command, .option, .shift]),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])

        _ = submenu("View", [
            item("Reload Page", #selector(AppDelegate.reload(_:)), "r", to: target),
            item("Force Reload", #selector(AppDelegate.forceReload(_:)), "r", [.command, .shift], to: target),
            sep(),
            item("Actual Size", #selector(AppDelegate.actualSize(_:)), "0", to: target),
            item("Zoom In", #selector(AppDelegate.zoomIn(_:)), "=", to: target),
            item("Zoom Out", #selector(AppDelegate.zoomOut(_:)), "-", to: target),
            sep(),
            item("Toggle Sidebar", #selector(AppDelegate.toggleSidebar(_:)), "s", [.control, .command], to: target),
            sep(),
            item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.control, .command]),
        ])

        _ = submenu("Go", [
            item("Back", #selector(AppDelegate.goBack(_:)), "[", to: target),
            item("Forward", #selector(AppDelegate.goForward(_:)), "]", to: target),
            item("Home", #selector(AppDelegate.goHome(_:)), "h", [.command, .shift], to: target),
            sep(),
            item("Copy Page URL", #selector(AppDelegate.copyPageURL(_:)), "c", [.command, .shift], to: target),
            item("Open Page in Browser", #selector(AppDelegate.openInBrowser(_:)), "o", [.command, .shift], to: target),
        ])

        let window = submenu("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:))),
            sep(),
            item(name, #selector(AppDelegate.showMainWindow(_:)), "1", to: target),
            sep(),
            item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:))),
        ])
        NSApp.windowsMenu = window

        let help = submenu("Help", [
            item("\(name) on GitHub", #selector(AppDelegate.openRepo(_:)), to: target),
        ])
        NSApp.helpMenu = help
        return bar
    }
}
