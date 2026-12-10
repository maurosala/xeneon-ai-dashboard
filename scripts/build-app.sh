#!/usr/bin/env bash
# Compila in release e assembla dist/XeneonAIDashboard.app (firma ad-hoc).
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

cd "$REPO_ROOT"
VERSION="$(tr -d '[:space:]' < "$REPO_ROOT/VERSION")"

info "Release build"
swift build -c release --product "$APP_NAME"
swift build -c release --product "$HOOK_NAME"
BIN_DIR="$(swift build -c release --show-bin-path)"

info "Assembling $DIST_APP"
rm -rf "$DIST_APP"
mkdir -p "$DIST_APP/Contents/MacOS" "$DIST_APP/Contents/Resources/bin"
cp "$BIN_DIR/$APP_NAME" "$DIST_APP/Contents/MacOS/$APP_EXECUTABLE"
cp "$BIN_DIR/$HOOK_NAME" "$DIST_APP/Contents/Resources/bin/$HOOK_NAME"
mkdir -p "$DIST_APP/Contents/Resources/Fonts"
cp "$REPO_ROOT"/resources/fonts/* "$DIST_APP/Contents/Resources/Fonts/"
cp "$ICON_FILE" "$DIST_APP/Contents/Resources/$ICON_NAME.icns"
sed "s|@VERSION@|$VERSION|g" "$REPO_ROOT/resources/Info.plist" > "$DIST_APP/Contents/Info.plist"
plutil -lint "$DIST_APP/Contents/Info.plist" > /dev/null

info "Ad-hoc signing"
codesign --force --deep -s - "$DIST_APP"

echo "$DIST_APP"
