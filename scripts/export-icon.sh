#!/usr/bin/env bash
# Esporta da Illustrator l'icona disegnata in resources/AppIcon.svg:
# salva resources/AppIcon.ai e il master PNG 1024 px usato da make-icon.sh.
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

ILLUSTRATOR_APP="${XENEON_AI_DASHBOARD_ILLUSTRATOR:-Adobe Illustrator}"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
SCRIPT="$WORK_DIR/export-icon.jsx"

[ -f "$ICON_SVG" ] || die "missing $ICON_SVG"
sed -e "s|__SVG__|$ICON_SVG|" -e "s|__AI__|$ICON_AI|" -e "s|__PNG__|$ICON_MASTER_PNG|" \
    "$REPO_ROOT/scripts/export-icon.jsx" > "$SCRIPT"

info "Exporting the icon with $ILLUSTRATOR_APP"
osascript -e "tell application \"$ILLUSTRATOR_APP\" to do javascript (POSIX file \"$SCRIPT\" as alias)"
[ -f "$ICON_MASTER_PNG" ] || die "Illustrator did not write $ICON_MASTER_PNG"
echo "$ICON_MASTER_PNG"
