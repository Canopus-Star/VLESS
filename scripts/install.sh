#!/bin/bash
# Install the built app into /Applications (falls back to ~/Applications).
# Pass --open to launch it right after installing.
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="VLESS代理"
SRC="dist/$APP_NAME.app"

if [ ! -d "$SRC" ]; then
  echo "==> App not built yet, building first..."
  ./scripts/build.sh
fi

DEST_DIR="${INSTALL_DIR:-/Applications}"
if [ ! -w "$DEST_DIR" ]; then
  DEST_DIR="$HOME/Applications"
  mkdir -p "$DEST_DIR"
fi

DEST="$DEST_DIR/$APP_NAME.app"
echo "==> Installing to $DEST"
rm -rf "$DEST"
ditto "$SRC" "$DEST"
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true
codesign --verify --deep --strict "$DEST"

cat <<EOF

Installed: $DEST

First run:
  1. Open "$APP_NAME" from Launchpad / Applications / Desktop.
  2. If macOS warns it is from an unidentified developer: right-click the app -> Open (only needed once).
  3. Click "+" and paste your own vless:// link, then press 开始连接.
     On the very first connection the app downloads the official Xray core (~15 MB)
     from GitHub into ~/Library/Application Support/xray-client/.

Data locations:
  ~/Library/Application Support/xray-client/nodes.json   nodes you added
  ~/Library/Application Support/xray-client/config.json  generated Xray config
  ~/Library/Application Support/xray-client/xray.log     core log
EOF

if [ "${1:-}" = "--open" ]; then
  open "$DEST"
fi
