#!/bin/bash
# Build the app on a Mac (Xcode or the Command Line Tools; no Xcode project needed).
#
#   scripts/build.sh                 release build, signed if an identity is available, else ad-hoc
#   scripts/build.sh --debug         debug build (".debug" bundle id, Web Inspector, test hook)
#   scripts/build.sh --notarize      release build, notarized, in a notarized disk image (build/<Name>-<version>.dmg)
#   scripts/build.sh --monarch-icon  use Monarch's own logo as the icon (downloaded now, never committed)
#   scripts/build.sh --install       copy the result to /Applications
#
# Signing and notarization come from the environment or a git-ignored local.env:
#   SIGN_IDENTITY       e.g. "Developer ID Application: Jane Doe (TEAMID)"; unset = ad-hoc
#   SIGN_KEYCHAIN       keychain holding that identity (optional)
#   SIGN_KEYCHAIN_PASSWORD_FILE   file with its password, to unlock it over ssh (optional)
#   NOTARY_PROFILE      a `notarytool store-credentials` profile, or instead:
#   NOTARY_KEY, NOTARY_KEY_ID, NOTARY_ISSUER   an App Store Connect API key
set -euo pipefail
cd "$(dirname "$0")/.."
source app.env
[ -f local.env ] && source local.env

DEBUG=0 NOTARIZE=0 MONARCH_ICON=0 INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --debug) DEBUG=1 ;;
    --notarize) NOTARIZE=1 ;;
    --monarch-icon) MONARCH_ICON=1 ;;
    --install) INSTALL=1 ;;
    *) echo "unknown option $arg" >&2; exit 2 ;;
  esac
done
[ $DEBUG = 1 ] && [ $NOTARIZE = 1 ] && { echo "--notarize is for release builds" >&2; exit 2; }

NAME="$APP_NAME"
ID="$BUNDLE_ID"
if [ $DEBUG = 1 ]; then NAME="$APP_NAME Debug"; ID="$BUNDLE_ID.debug"; fi
VERSION=$(tr -d '[:space:]' < VERSION)
BUILD=$(date -u +%y%m%d.%H%M)
OUT=build
APP="$OUT/$NAME.app"
mkdir -p "$OUT"

# 1. Compile a universal binary.
if [ $DEBUG = 1 ]; then FLAGS=(-Onone -g -D DEBUG); else FLAGS=(-O); fi
for arch in arm64 x86_64; do
  xcrun swiftc "${FLAGS[@]}" -swift-version 5 -target "$arch-apple-macos$MIN_MACOS" \
    -module-name App Sources/*.swift -o "$OUT/app-$arch"
done
lipo -create "$OUT/app-arm64" "$OUT/app-x86_64" -output "$OUT/app"

# 2. Assemble the bundle.
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
mv "$OUT/app" "$APP/Contents/MacOS/$NAME"
rm -rf "$OUT"/app-*
sed -e "s|__NAME__|$NAME|g" -e "s|__BUNDLE_ID__|$ID|g" -e "s|__VERSION__|$VERSION|g" \
    -e "s|__BUILD__|$BUILD|g" -e "s|__MIN_MACOS__|$MIN_MACOS|g" -e "s|__REPO_URL__|$REPO_URL|g" \
    Resources/Info.plist > "$APP/Contents/Info.plist"
cp Resources/chrome.js Resources/chrome.css Resources/resize.js "$APP/Contents/Resources/"

# 3. Icon: the app's own artwork, or Monarch's logo for a personal build.
ICON_SRC=Resources/AppIcon-1024.png
if [ $MONARCH_ICON = 1 ]; then
  scripts/monarch-icon.sh "$OUT/monarch-icon-1024.png"
  ICON_SRC="$OUT/monarch-icon-1024.png"
fi
if [ -f "$ICON_SRC" ]; then
  SET="$OUT/AppIcon.iconset"
  rm -rf "$SET"; mkdir -p "$SET"
  for s in 16 32 128 256 512; do
    sips -z $s $s "$ICON_SRC" --out "$SET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s * 2)) $((s * 2)) "$ICON_SRC" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$SET" -o "$APP/Contents/Resources/AppIcon.icns"
  rm -rf "$SET"
fi
# macOS 26+: the layered icon (light, dark, tinted and clear appearances) from AppIcon.icon.
# Needs Xcode 26 or later; older Macs keep using AppIcon.icns above.
if [ $MONARCH_ICON = 0 ] && [ -d Resources/AppIcon.icon ] && xcrun --find actool >/dev/null 2>&1; then
  if xcrun actool Resources/AppIcon.icon --compile "$APP/Contents/Resources" --platform macosx \
       --minimum-deployment-target "$MIN_MACOS" --app-icon AppIcon --target-device mac \
       --output-partial-info-plist "$OUT/icon-partial.plist" >/dev/null 2>&1; then
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconName string AppIcon" "$APP/Contents/Info.plist"
  else
    echo "note: actool couldn't compile AppIcon.icon; using AppIcon.icns only"
  fi
  rm -f "$OUT/icon-partial.plist"
fi

# 4. Sign (hardened runtime; WKWebView needs no entitlements).
KC_ARGS=()
if [ -n "${SIGN_KEYCHAIN:-}" ]; then
  [ -n "${SIGN_KEYCHAIN_PASSWORD_FILE:-}" ] && security unlock-keychain -p "$(cat "$SIGN_KEYCHAIN_PASSWORD_FILE")" "$SIGN_KEYCHAIN"
  KC_ARGS=(--keychain "$SIGN_KEYCHAIN")
fi
if [ -n "${SIGN_IDENTITY:-}" ]; then
  codesign --force --options runtime --timestamp ${KC_ARGS[@]+"${KC_ARGS[@]}"} --sign "$SIGN_IDENTITY" "$APP"
  echo "Signed: $SIGN_IDENTITY"
else
  [ $NOTARIZE = 1 ] && { echo "--notarize needs SIGN_IDENTITY (a Developer ID Application identity)" >&2; exit 1; }
  codesign --force --sign - "$APP"
  echo "Signed ad-hoc (no SIGN_IDENTITY)"
fi
codesign --verify --strict "$APP"

# 5. Notarize and staple the app, then wrap it in a signed, notarized disk image.
if [ $NOTARIZE = 1 ]; then
  if [ -n "${NOTARY_PROFILE:-}" ]; then NOTARY=(--keychain-profile "$NOTARY_PROFILE")
  else NOTARY=(--key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER"); fi
  ZIP="$OUT/notarize.zip"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "Notarizing the app…"
  xcrun notarytool submit "$ZIP" "${NOTARY[@]}" --wait --timeout 30m
  rm -f "$ZIP"
  xcrun stapler staple "$APP"
  spctl -a -vv "$APP"

  # The disk image: the app next to a shortcut to /Applications, laid out over a background
  # (scripts/dmg-background.swift) by dmgbuild. Without dmgbuild, a plain image.
  DMG="$OUT/$NAME-$VERSION.dmg"
  rm -f "$DMG"
  DMGBUILD="$(command -v dmgbuild || true)"
  if [ -z "$DMGBUILD" ]; then
    [ -x "$OUT/.venv/bin/dmgbuild" ] || { python3 -m venv "$OUT/.venv" && "$OUT/.venv/bin/pip" -q install dmgbuild; } || true
    [ -x "$OUT/.venv/bin/dmgbuild" ] && DMGBUILD="$OUT/.venv/bin/dmgbuild"
  fi
  if [ -n "$DMGBUILD" ]; then
    xcrun swift scripts/dmg-background.swift "$OUT/background.png" "$OUT/background@2x.png" >/dev/null
    "$DMGBUILD" -s scripts/dmg-settings.py -D app="$APP" -D background="$OUT/background.png" \
      -D volume_icon="$APP/Contents/Resources/AppIcon.icns" "$NAME" "$DMG" >/dev/null
  else
    echo "note: dmgbuild not available (pip install dmgbuild); making a plain disk image"
    STAGE="$OUT/dmg"
    rm -rf "$STAGE"
    mkdir -p "$STAGE"
    ditto "$APP" "$STAGE/$NAME.app"
    ln -s /Applications "$STAGE/Applications"
    hdiutil create -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format ULFO -ov "$DMG" >/dev/null
    rm -rf "$STAGE"
  fi
  codesign --force --timestamp ${KC_ARGS[@]+"${KC_ARGS[@]}"} --sign "$SIGN_IDENTITY" "$DMG"
  echo "Notarizing the disk image…"
  xcrun notarytool submit "$DMG" "${NOTARY[@]}" --wait --timeout 30m
  xcrun stapler staple "$DMG"
  spctl -a -vv -t open --context context:primary-signature "$DMG"
  shasum -a 256 "$DMG"
fi

if [ $INSTALL = 1 ]; then
  DEST="/Applications/$NAME.app"
  osascript -e "tell application id \"$ID\" to quit" >/dev/null 2>&1 || true
  rm -rf "$DEST"
  ditto "$APP" "$DEST"
  echo "Installed $DEST"
fi
echo "Built $APP $VERSION ($BUILD)"
