# Viceroy

**An unofficial Mac app for [Monarch Money](https://www.monarch.com).**

> Viceroy is an independent open-source project. It is not made, endorsed or supported by
> Monarch Money, Inc. "Monarch" and "Monarch Money" are trademarks of their owner. Viceroy
> just shows the Monarch web app (app.monarch.com) in a native Mac window.

![Viceroy showing the Monarch dashboard](docs/screenshot.png)
<sub>Names and numbers in the screenshots are made up.</sub>

Monarch has no Mac app, and its iPad app isn't available on the Mac App Store. Viceroy is a
small native wrapper (Swift + WKWebView, under 3 MB) that makes the web app feel at home on macOS:

- **Native window, no title bar.** The window controls sit in the top corner of Monarch's
  sidebar. Drag the window by any empty part of the page header; double-click it to zoom
  (or whatever your "double-click a title bar" setting says).
- **Stays signed in**, and remembers its window size and position.
- **Bank linking and sign-in work in the app.** Plaid, MX and Finicity connection flows and
  Google and Apple sign-in open in app windows. Every other link opens in your default browser.
- **Downloads** (CSV exports, statements) go straight to your Downloads folder.
- **Close hides the window**, like Mail; click the Dock icon to bring it back. ⌘Q quits.

<details>
<summary>With the sidebar collapsed</summary>

![Viceroy with Monarch's sidebar collapsed](docs/screenshot-collapsed.png)
</details>

| Shortcut | Action |
| --- | --- |
| ⌃⌘S | Toggle sidebar |
| ⌘[ / ⌘] | Back / Forward |
| ⇧⌘H | Home (dashboard) |
| ⇧⌘C | Copy page URL |
| ⇧⌘O | Open page in your browser |
| ⌘R / ⇧⌘R | Reload / reload ignoring cache |
| ⌘0 / ⌘= / ⌘- | Actual size / zoom in / zoom out |
| ⌃⌘F | Full screen |

## Install

Download `Viceroy-x.y.z.dmg` from [Releases](https://github.com/zachweyland/viceroy/releases),
open it and drag Viceroy to Applications. It's signed and notarized by Apple, runs natively on
Apple Silicon and Intel Macs, and needs macOS 13 Ventura or later.

## Privacy

Viceroy has no servers, analytics or telemetry of its own. It loads app.monarch.com in Apple's
WebKit, exactly as Safari would, and your session is stored in WebKit's own website data for
the app. Viceroy identifies itself to websites as Safari, because Google refuses sign-in from
browsers it doesn't recognise.

## Build from source

Needs a Mac with Xcode or the Command Line Tools. There's no Xcode project; one script does it all:

```sh
scripts/build.sh                # build/Viceroy.app (ad-hoc signed unless SIGN_IDENTITY is set)
scripts/build.sh --install      # …and copy it to /Applications
scripts/build.sh --debug        # debug build with the Web Inspector enabled
```

To sign and notarize your own build, set these in the environment or in a `local.env` file
(git-ignored), then run `scripts/build.sh --notarize` to get a notarized `build/Viceroy-x.y.z.dmg`:

```sh
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
NOTARY_PROFILE="my-notary-profile"     # from `xcrun notarytool store-credentials`
# or an App Store Connect API key instead of a profile:
# NOTARY_KEY=~/keys/AuthKey_XXXX.p8  NOTARY_KEY_ID=XXXX  NOTARY_ISSUER=<issuer uuid>
```

**Monarch-logo icon (personal builds only).** `scripts/build.sh --monarch-icon` downloads
Monarch's logo at build time and uses it for the app icon. The logo is never stored in this
repository, and official releases use Viceroy's own icon.

### How it works

- `Sources/`: the app. `MainWindow.swift` holds the window, the title-bar-less layout and the
  drag handling; `WebViews.swift` holds link routing, popups, dialogs and file uploads;
  `Policy.swift` decides which sites stay in the app.
- `Resources/chrome.js` and `chrome.css` are injected into the page. They move Monarch's logo
  from the sidebar to the page header (the window controls took its spot), make room for the
  controls when the sidebar is collapsed, and tell the app when a mouse-down lands on empty
  header space so it can drag the window natively. They use one throttled MutationObserver
  and no `:has()` or universal selectors, to keep the page fast.
- `Resources/resize.js` batches the page's resize events while the sidebar opens or closes,
  so charts redraw once at the end instead of on every frame of the animation.

Monarch changes its web app from time to time. If the header or sidebar tweaks stop working,
the selectors in `Resources/chrome.js` and `chrome.css` are where to look; the app itself
keeps working either way.

## License

[MIT](LICENSE). This license covers Viceroy's own code and icon, not Monarch's service, name or logo.
