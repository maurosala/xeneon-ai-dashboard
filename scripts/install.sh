#!/usr/bin/env bash
# Installa Edge Dashboard: app, LaunchAgent (avvio al login) e integrazione con Claude Code.
# Opzioni: --dry-run (stampa tutto, non cambia nulla), --no-build, --skip-launchctl.
# Override: EDGE_DASHBOARD_APPS_DIR, EDGE_DASHBOARD_LAUNCH_AGENTS_DIR, EDGE_DASHBOARD_LOG_FILE,
#           EDGE_DASHBOARD_CLAUDE_SETTINGS, EDGE_DASHBOARD_DATA_DIR.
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
        *) die "opzione sconosciuta: $argument (usa --dry-run, --no-build, --skip-launchctl)" ;;
    esac
done

[ "$DRY_RUN" -eq 1 ] && info "Modalita' dry-run: nessuna modifica verra' fatta"

# 1. Build
if [ "$BUILD" -eq 1 ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
        info "[dry-run] eseguirei scripts/build-app.sh"
    else
        info "Build"
        "$REPO_ROOT/scripts/build-app.sh"
    fi
fi
[ -d "$DIST_APP" ] || [ "$DRY_RUN" -eq 1 ] || die "manca $DIST_APP: esegui scripts/build-app.sh (o togli --no-build)"

# 2. App
info "Copia dell'app in $INSTALLED_APP"
act mkdir -p "$APPS_DIR"
act rm -rf "$INSTALLED_APP"
act ditto "$DIST_APP" "$INSTALLED_APP"

# 3. LaunchAgent con il percorso reale
info "LaunchAgent: $LAUNCH_AGENT_PLIST"
EXECUTABLE="$INSTALLED_APP/Contents/MacOS/$APP_EXECUTABLE"
if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] scriverei il LaunchAgent con ProgramArguments=$EXECUTABLE e log in $LOG_FILE"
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
            info "il servizio risulta ancora caricato dopo il bootout: provo comunque"
            return 0
        fi
        sleep "$BOOTOUT_POLL_SECONDS"
    done
}

bootstrap_launch_agent() {
    "$LAUNCHCTL" bootstrap "gui/$UID" "$LAUNCH_AGENT_PLIST" && return 0
    info "bootstrap non riuscito, nuovo tentativo tra $BOOTSTRAP_RETRY_SECONDS s"
    sleep "$BOOTSTRAP_RETRY_SECONDS"
    "$LAUNCHCTL" bootstrap "gui/$UID" "$LAUNCH_AGENT_PLIST"
}

if [ "$USE_LAUNCHCTL" -eq 1 ]; then
    info "Caricamento del LaunchAgent"
    if [ "$DRY_RUN" -eq 1 ]; then
        act "$LAUNCHCTL" bootout "$SERVICE_TARGET"
        act "$LAUNCHCTL" bootstrap "gui/$UID" "$LAUNCH_AGENT_PLIST"
    else
        "$LAUNCHCTL" bootout "$SERVICE_TARGET" 2> /dev/null || true
        wait_for_bootout
        bootstrap_launch_agent
    fi
else
    info "launchctl saltato (--skip-launchctl)"
fi

# 5. Diff di settings.json, calcolato su una copia temporanea (con una cartella dati temporanea)
if [ "$DRY_RUN" -eq 1 ] || [ ! -x "$INSTALLED_HOOK" ]; then
    PREVIEW_HOOK="$DIST_APP/Contents/Resources/bin/$HOOK_NAME"
else
    PREVIEW_HOOK="$INSTALLED_HOOK"
fi
if [ ! -x "$PREVIEW_HOOK" ]; then
    info "[dry-run] nessun binario hook disponibile (build mancante): non posso mostrare il diff di $SETTINGS_FILE"
    exit 0
fi

PREVIEW_DIR="$(mktemp -d)"
trap 'rm -rf "$PREVIEW_DIR"' EXIT
PREVIEW_SETTINGS="$PREVIEW_DIR/settings.json"
BEFORE="$SETTINGS_FILE"
if [ -f "$SETTINGS_FILE" ]; then
    cp "$SETTINGS_FILE" "$PREVIEW_SETTINGS"
else
    BEFORE=/dev/null
fi
EDGE_DASHBOARD_CLAUDE_SETTINGS="$PREVIEW_SETTINGS" EDGE_DASHBOARD_DATA_DIR="$PREVIEW_DIR/data" \
    "$PREVIEW_HOOK" install
info "Modifiche previste a $SETTINGS_FILE"
# Il binario di anteprima puo' stare in dist/: nel diff mostra il percorso che verra' scritto davvero.
diff -u --label "$SETTINGS_FILE (attuale)" --label "$SETTINGS_FILE (dopo l'installazione)" \
    "$BEFORE" <(sed "s|$PREVIEW_HOOK|$INSTALLED_HOOK|g" "$PREVIEW_SETTINGS") || true

APPLY_HINT="Per applicarle piu' tardi: \"$INSTALLED_HOOK\" install"
if [ "$DRY_RUN" -eq 1 ]; then
    info "[dry-run] nessuna modifica applicata a $SETTINGS_FILE"
    exit 0
fi
if confirm "Applicare queste modifiche a ~/.claude/settings.json?"; then
    "$INSTALLED_HOOK" install
    info "Integrazione con Claude Code installata (backup: $SETTINGS_FILE.edge-dashboard.bak)"
else
    echo
    info "Modifiche NON applicate. $APPLY_HINT"
fi
