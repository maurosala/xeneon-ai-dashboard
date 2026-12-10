#!/usr/bin/env bash
# Rigenera resources/AppIcon.icns dall'arte procedurale di scripts/generate-icon.swift.
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
MASTER="$WORK_DIR/master.png"
ICONSET="$WORK_DIR/$ICON_NAME.iconset"

info "Drawing the 1024 px icon"
swift "$REPO_ROOT/scripts/generate-icon.swift" "$MASTER" > /dev/null

info "Creating the iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    double=$((size * 2))
    sips -z "$size" "$size" "$MASTER" --out "$ICONSET/icon_${size}x${size}.png" > /dev/null
    sips -z "$double" "$double" "$MASTER" --out "$ICONSET/icon_${size}x${size}@2x.png" > /dev/null
done

iconutil -c icns "$ICONSET" -o "$ICON_FILE"
echo "$ICON_FILE"
