#!/bin/bash
# Download BeeWare's Python 3.13 iOS support package (Python.xcframework) if it is not already here.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/Python.xcframework"
TAG="${PYTHON_APPLE_TAG:-3.13-b20}"
ASSET="Python-3.13-iOS-support.b20.tar.gz"
URL="https://github.com/beeware/Python-Apple-support/releases/download/${TAG}/${ASSET}"

if [ -d "$DEST/ios-arm64/Python.framework" ] || [ -d "$DEST" ]; then
  if [ -f "$DEST/build/utils.sh" ]; then
    echo "Python.xcframework already present"
    exit 0
  fi
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
echo "Downloading $URL"
curl -L --fail --retry 4 --retry-delay 4 -o "$TMP/$ASSET" "$URL"
tar -xzf "$TMP/$ASSET" -C "$TMP"
# The tarball contains Python.xcframework at the top or under a versioned folder.
FOUND="$(find "$TMP" -type d -name Python.xcframework | head -n 1)"
if [ -z "$FOUND" ]; then
  echo "Python.xcframework was not in the support package" >&2
  exit 1
fi
rm -rf "$DEST"
mv "$FOUND" "$DEST"
echo "Installed $DEST"
