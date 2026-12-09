#!/usr/bin/env bash
# Scrive versione e sha256 della release in Casks/edge-dashboard.rb. Uso: scripts/update-cask.sh 1.2.3 <sha256>
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

[ "$#" -eq 2 ] || die "uso: $0 <versione> <sha256>"
NEW_VERSION="$1"
NEW_SHA="$2"
[[ "$NEW_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "versione non SemVer MAJOR.MINOR.PATCH: $NEW_VERSION"
[[ "$NEW_SHA" =~ ^[0-9a-f]{64}$ ]] || die "sha256 non valido: $NEW_SHA"

CASK="$REPO_ROOT/Casks/edge-dashboard.rb"
[ -f "$CASK" ] || die "manca $CASK"

sed -i '' -E \
    -e "s/^  version \"[^\"]*\"/  version \"$NEW_VERSION\"/" \
    -e "s/^  sha256 \"[^\"]*\"/  sha256 \"$NEW_SHA\"/" \
    "$CASK"

grep -q "^  version \"$NEW_VERSION\"$" "$CASK" || die "versione non scritta in $CASK"
grep -q "^  sha256 \"$NEW_SHA\"$" "$CASK" || die "sha256 non scritto in $CASK"
info "$CASK -> $NEW_VERSION"
