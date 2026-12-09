#!/bin/bash
# Build on a Mac over ssh from another machine: copies the source to $BUILD_HOST (set in
# local.env or the environment), runs scripts/build.sh there with the same arguments, and
# copies back the release disk image into dist/.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f local.env ] && BUILD_HOST="${BUILD_HOST:-$(bash -c 'source local.env; echo "$BUILD_HOST"')}"
: "${BUILD_HOST:?set BUILD_HOST}"
REMOTE_DIR="${REMOTE_DIR:-src/$(basename "$PWD")}"
SSH=(timeout "${SSH_TIMEOUT:-2400}" ssh -o BatchMode=yes -o ConnectTimeout=15 "$BUILD_HOST")

tar --exclude=.git --exclude=build --exclude=dist --exclude=reference -cf - . \
  | "${SSH[@]}" "mkdir -p ~/$REMOTE_DIR && cd ~/$REMOTE_DIR && find . -mindepth 1 -maxdepth 1 ! -name build -exec rm -rf {} + && tar -xf -"
"${SSH[@]}" "cd ~/$REMOTE_DIR && scripts/build.sh $*"
if [[ " $* " == *" --notarize "* ]]; then
  mkdir -p dist
  "${SSH[@]}" "cd ~/$REMOTE_DIR/build && COPYFILE_DISABLE=1 tar -cf - *.dmg" | tar -C dist -xf -
  ls -la dist
fi
