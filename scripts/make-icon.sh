#!/usr/bin/env bash
# Rigenera resources/AppIcon.icns dal master PNG 1024 px esportato da Illustrator (scripts/export-icon.sh).
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
ICONSET="$WORK_DIR/$ICON_NAME.iconset"

[ -f "$ICON_MASTER_PNG" ] || die "missing $ICON_MASTER_PNG: run scripts/export-icon.sh first"
MASTER="$ICON_MASTER_PNG"

info "Creating the iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    double=$((size * 2))
    sips -z "$size" "$size" "$MASTER" --out "$ICONSET/icon_${size}x${size}.png" > /dev/null
    sips -z "$double" "$double" "$MASTER" --out "$ICONSET/icon_${size}x${size}@2x.png" > /dev/null
done

iconutil -c icns "$ICONSET" -o "$ICON_FILE"
echo "$ICON_FILE"
