#!/bin/bash
# Personal builds only (scripts/build.sh --monarch-icon): download Monarch's logo and place it
# in a macOS-style squircle. The logo belongs to Monarch Money, Inc. It is fetched at build time
# and never committed or shipped in release builds.
#   scripts/monarch-icon.sh <output 1024px png>
set -euo pipefail
OUT="${1:?output path}"
DIR="$(cd "$(dirname "$0")" && pwd)"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
curl -fsSL -m 30 https://static.monarch.com/logo512.png -o "$TMP/logo.png"
xcrun swift "$DIR/make-icon.swift" "$OUT" --logo "$TMP/logo.png" >/dev/null
echo "Monarch-logo icon: $OUT"
