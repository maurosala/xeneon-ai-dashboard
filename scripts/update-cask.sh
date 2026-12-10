#!/usr/bin/env bash
# Scrive versione e sha256 della release in Casks/xeneon-ai-dashboard.rb. Uso: scripts/update-cask.sh 1.2.3 <sha256>
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

[ "$#" -eq 2 ] || die "usage: $0 <version> <sha256>"
NEW_VERSION="$1"
NEW_SHA="$2"
[[ "$NEW_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "version is not SemVer MAJOR.MINOR.PATCH: $NEW_VERSION"
[[ "$NEW_SHA" =~ ^[0-9a-f]{64}$ ]] || die "invalid sha256: $NEW_SHA"

CASK="$REPO_ROOT/Casks/xeneon-ai-dashboard.rb"
[ -f "$CASK" ] || die "$CASK is missing"

sed -i '' -E \
    -e "s/^  version \"[^\"]*\"/  version \"$NEW_VERSION\"/" \
    -e "s/^  sha256 \"[^\"]*\"/  sha256 \"$NEW_SHA\"/" \
    "$CASK"

grep -q "^  version \"$NEW_VERSION\"$" "$CASK" || die "version not written to $CASK"
grep -q "^  sha256 \"$NEW_SHA\"$" "$CASK" || die "sha256 not written to $CASK"
info "$CASK -> $NEW_VERSION"
