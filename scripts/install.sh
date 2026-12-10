#!/usr/bin/env bash
# Installa Xeneon AI Dashboard: app, LaunchAgent (avvio al login) e integrazione con Claude Code.
# Opzioni: --dry-run (stampa tutto, non cambia nulla), --no-build, --skip-launchctl.
# Override: XENEON_AI_DASHBOARD_APPS_DIR, XENEON_AI_DASHBOARD_LAUNCH_AGENTS_DIR, XENEON_AI_DASHBOARD_LOG_FILE,
#           XENEON_AI_DASHBOARD_CLAUDE_SETTINGS, XENEON_AI_DASHBOARD_DATA_DIR.
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

BUILD=1
USE_LAUNCHCTL=1
for argument in "$@"; do
    case "$argument" in
        --dry-run) DRY_RUN=1 ;;
        --no-build) BUILD=0 ;;
        --skip-launchctl) USE_LAUNCHCTL=0 ;;
        *) die "unknown option: $argument (use --dry-run, --no-build, --skip-launchctl)" ;;
    esac
done

[ "$DRY_RUN" -eq 1 ] && info "Dry-run mode: nothing will be changed"

# 1. Build
if [ "$BUILD" -eq 1 ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
        info "[dry-run] would run scripts/build-app.sh"
    else
        info "Build"
        "$REPO_ROOT/scripts/build-app.sh"
    fi
fi
[ -d "$DIST_APP" ] || [ "$DRY_RUN" -eq 1 ] || die "$DIST_APP is missing: run scripts/build-app.sh (or drop --no-build)"

# 2. App
info "Copying the app to $INSTALLED_APP"
act mkdir -p "$APPS_DIR"
act rm -rf "$INSTALLED_APP"
act ditto "$DIST_APP" "$INSTALLED_APP"

# 3. LaunchAgent con il percorso reale
info "LaunchAgent: $LAUNCH_AGENT_PLIST"
EXECUTABLE="$INSTALLED_APP/Contents/MacOS/$APP_EXECUTABLE"
if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] would write the LaunchAgent with ProgramArguments=$EXECUTABLE and the log in $LOG_FILE"
else
    mkdir -p "$LAUNCH_AGENTS_DIR" "$(dirname "$LOG_FILE")"
    sed -e "s|@EXECUTABLE@|$EXECUTABLE|g" -e "s|@LOG@|$LOG_FILE|g" \
        "$REPO_ROOT/resources/$LAUNCH_AGENT_LABEL.plist" > "$LAUNCH_AGENT_PLIST"
    plutil -lint "$LAUNCH_AGENT_PLIST" > /dev/null
fi

# 4. launchctl
# bootout e' asincrono: si attende che launchd abbia davvero scaricato il servizio (al massimo
# BOOTOUT_WAIT_TRIES x BOOTOUT_POLL_SECONDS, circa 5 s) prima del bootstrap, che si ritenta una volta.
BOOTOUT_WAIT_TRIES=50
BOOTOUT_POLL_SECONDS=0.1
BOOTSTRAP_RETRY_SECONDS=1
SERVICE_TARGET="gui/$UID/$LAUNCH_AGENT_LABEL"

wait_for_bootout() {
    local tries=0
    while "$LAUNCHCTL" print "$SERVICE_TARGET" > /dev/null 2>&1; do
        tries=$((tries + 1))
        if [ "$tries" -ge "$BOOTOUT_WAIT_TRIES" ]; then
            info "the service still looks loaded after bootout: trying anyway"
            return 0
        fi
        sleep "$BOOTOUT_POLL_SECONDS"
    done
}

bootstrap_launch_agent() {
    "$LAUNCHCTL" bootstrap "gui/$UID" "$LAUNCH_AGENT_PLIST" && return 0
    info "bootstrap failed, retrying in $BOOTSTRAP_RETRY_SECONDS s"
    sleep "$BOOTSTRAP_RETRY_SECONDS"
    "$LAUNCHCTL" bootstrap "gui/$UID" "$LAUNCH_AGENT_PLIST"
}

if [ "$USE_LAUNCHCTL" -eq 1 ]; then
    info "Loading the LaunchAgent"
    if [ "$DRY_RUN" -eq 1 ]; then
        act "$LAUNCHCTL" bootout "$SERVICE_TARGET"
        act "$LAUNCHCTL" bootstrap "gui/$UID" "$LAUNCH_AGENT_PLIST"
    else
        "$LAUNCHCTL" bootout "$SERVICE_TARGET" 2> /dev/null || true
        wait_for_bootout
        bootstrap_launch_agent
    fi
else
    info "launchctl skipped (--skip-launchctl)"
fi

# 5. Diff di settings.json, calcolato su una copia temporanea (con una cartella dati temporanea)
if [ "$DRY_RUN" -eq 1 ] || [ ! -x "$INSTALLED_HOOK" ]; then
    PREVIEW_HOOK="$DIST_APP/Contents/Resources/bin/$HOOK_NAME"
else
    PREVIEW_HOOK="$INSTALLED_HOOK"
fi
if [ ! -x "$PREVIEW_HOOK" ]; then
    info "[dry-run] no hook binary available (build missing): cannot show the diff of $SETTINGS_FILE"
    exit 0
fi

PREVIEW_DIR="$(mktemp -d)"
trap 'rm -rf "$PREVIEW_DIR"' EXIT
PREVIEW_SETTINGS="$PREVIEW_DIR/settings.json"
[ ! -f "$SETTINGS_FILE" ] || cp "$SETTINGS_FILE" "$PREVIEW_SETTINGS"
# `setup --dry-run` stampa solo il diff minimo (o "already configured") e non riscrive il file.
PREVIEW_OUTPUT="$(XENEON_AI_DASHBOARD_CLAUDE_SETTINGS="$PREVIEW_SETTINGS" XENEON_AI_DASHBOARD_DATA_DIR="$PREVIEW_DIR/data" \
    "$PREVIEW_HOOK" setup --only claude --dry-run)" || die "could not compute the changes to $SETTINGS_FILE"
if [[ "$PREVIEW_OUTPUT" == *"already configured"* ]]; then
    info "Claude Code integration already up to date"
    exit 0
fi
info "Planned changes to $SETTINGS_FILE"
# Il binario di anteprima puo' stare in dist/ e il file e' una copia temporanea: nel diff mostra i percorsi veri.
printf '%s\n' "$PREVIEW_OUTPUT" | sed -e "s|$PREVIEW_HOOK|$INSTALLED_HOOK|g" -e "s|$PREVIEW_SETTINGS|$SETTINGS_FILE|g"

APPLY_HINT="To apply them later: \"$INSTALLED_HOOK\" setup --only claude"
if [ "$DRY_RUN" -eq 1 ]; then
    info "[dry-run] no changes applied to $SETTINGS_FILE"
    exit 0
fi
if confirm "Apply these changes to ~/.claude/settings.json?"; then
    "$INSTALLED_HOOK" setup --only claude --yes
    info "Claude Code integration installed (one-time backup of the original: $SETTINGS_FILE.xeneon-ai-dashboard.bak)"
else
    echo
    info "Changes NOT applied. $APPLY_HINT"
fi
