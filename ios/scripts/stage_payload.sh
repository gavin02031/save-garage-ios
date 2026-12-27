#!/bin/bash
# Copy the real Save Garage engine, UI and vendor tree into the iOS app payload.
set -euo pipefail
IOS="$(cd "$(dirname "$0")/.." && pwd)"
REPO="$(cd "$IOS/.." && pwd)"
STAGE="$IOS/stage"
APP="$STAGE/app"
rm -rf "$STAGE"
mkdir -p "$APP/engine" "$APP/ui" "$APP/vendor" "$STAGE/app_packages"

copy_tree() {
  local src="$1" dest="$2"
  mkdir -p "$dest"
  if command -v rsync >/dev/null 2>&1; then
    rsync -a --delete --exclude '__pycache__/' --exclude '*.pyc' --exclude '.DS_Store' "$src/" "$dest/"
  else
    (cd "$src" && tar --exclude='__pycache__' --exclude='*.pyc' --exclude='.DS_Store' -cf - .) | (cd "$dest" && tar -xf -)
  fi
}

copy_tree "$REPO/engine" "$APP/engine"
copy_tree "$REPO/ui" "$APP/ui"
copy_tree "$REPO/vendor" "$APP/vendor"
rm -rf "$APP/ui/mm-hq"
cp "$IOS/app/savegarage_ios.py" "$APP/savegarage_ios.py"

# Bundle root CA certificates so embedded CPython on iOS verifies HTTPS (Xbox Live, GitHub, Azure Blob).
CERT_FILE="$(python3 -c 'import certifi; print(certifi.where())' 2>/dev/null || true)"
if [ -n "$CERT_FILE" ] && [ -f "$CERT_FILE" ]; then
  cp "$CERT_FILE" "$APP/cacert.pem"
elif [ -f "/etc/ssl/cert.pem" ]; then
  cp "/etc/ssl/cert.pem" "$APP/cacert.pem"
elif [ -f "/etc/ssl/certs/ca-certificates.crt" ]; then
  cp "/etc/ssl/certs/ca-certificates.crt" "$APP/cacert.pem"
else
  echo "ERROR: Could not locate CA certificate bundle (install certifi)." >&2
  exit 1
fi

touch "$STAGE/app_packages/.keep"
echo "Staged engine payload at $APP (with cacert.pem)"
