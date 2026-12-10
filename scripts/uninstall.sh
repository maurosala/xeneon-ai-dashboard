#!/usr/bin/env bash
# Disinstalla Xeneon AI Dashboard. Opzioni: --dry-run, --skip-launchctl. Stessi override di install.sh.
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

USE_LAUNCHCTL=1
for argument in "$@"; do
    case "$argument" in
        --dry-run) DRY_RUN=1 ;;
        --skip-launchctl) USE_LAUNCHCTL=0 ;;
        *) die "unknown option: $argument (use --dry-run, --skip-launchctl)" ;;
    esac
done

[ "$DRY_RUN" -eq 1 ] && info "Dry-run mode: nothing will be changed"

# 1. Integrazione con Claude Code (usa il binario dell'app installata, altrimenti dist/ o la cartella di build)
HOOK=""
DIST_HOOK="$DIST_APP/Contents/Resources/bin/$HOOK_NAME"
for candidate in "$INSTALLED_HOOK" "$DIST_HOOK" "$REPO_ROOT/.build/release/$HOOK_NAME"; do
    if [ -x "$candidate" ]; then HOOK="$candidate"; break; fi
done
if [ -n "$HOOK" ]; then
    info "Removing the integration from $SETTINGS_FILE"
    act "$HOOK" uninstall
else
    echo "Warning: no $HOOK_NAME binary found, $SETTINGS_FILE was not restored." >&2
    echo "Run scripts/build-app.sh and try again, or restore the backup $SETTINGS_FILE.xeneon-ai-dashboard.bak." >&2
fi

# 2. Hook di Codex e di Antigravity: prima di rimuovere il binario, che altrimenti gli agenti continuerebbero a lanciare
# a ogni evento. teardown mostra il diff e chiede conferma; con --dry-run lo mostra soltanto. Un errore non ferma la
# disinstallazione.
for agent in codex antigravity; do
    case "$agent" in
        codex)
            agent_name="Codex"
            hooks_file="$CODEX_HOOKS_FILE"
            manual_step="the entries whose command contains $HOOK_NAME"
            ;;
        antigravity)
            agent_name="Antigravity"
            hooks_file="$ANTIGRAVITY_HOOKS_FILE"
            manual_step="the \"xeneon-ai-dashboard\" key"
            ;;
    esac
    if [ -n "$HOOK" ]; then
        info "Removing the $agent_name hooks from $hooks_file"
        teardown_args=(teardown --only "$agent")
        [ "$DRY_RUN" -eq 1 ] && teardown_args+=(--dry-run)
        if ! "$HOOK" "${teardown_args[@]}"; then
            echo "Warning: $agent_name hooks not removed. Remove $manual_step from $hooks_file by hand," >&2
            echo "or restore the backup $hooks_file.xeneon-ai-dashboard.bak." >&2
        fi
    else
        echo "Warning: no $HOOK_NAME binary found, the $agent_name hooks were not removed from $hooks_file." >&2
        echo "Run scripts/build-app.sh, then: $(printf '%q' "$DIST_HOOK") teardown --only $agent" >&2
    fi
done

# 3. LaunchAgent
if [ "$USE_LAUNCHCTL" -eq 1 ]; then
    info "Unloading the LaunchAgent"
    if [ "$DRY_RUN" -eq 1 ]; then
        act "$LAUNCHCTL" bootout "gui/$UID/$LAUNCH_AGENT_LABEL"
    else
        "$LAUNCHCTL" bootout "gui/$UID/$LAUNCH_AGENT_LABEL" 2> /dev/null || true
    fi
else
    info "launchctl skipped (--skip-launchctl)"
fi
act rm -f "$LAUNCH_AGENT_PLIST"

# 4. Chiusura dell'app (solo il processo di QUESTA installazione, riconosciuto dal percorso)
info "Quitting the running app"
if [ "$DRY_RUN" -eq 1 ]; then
    act pkill -f "$INSTALLED_APP/Contents/MacOS/$APP_EXECUTABLE"
else
    pkill -f "$INSTALLED_APP/Contents/MacOS/$APP_EXECUTABLE" 2> /dev/null || true
fi

# 5. App
info "Removing $INSTALLED_APP"
act rm -rf "$INSTALLED_APP"

# 6. Dati
if [ -d "$DATA_DIR" ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
        info "[dry-run] would ask: Also delete the history in $DATA_DIR?"
    elif confirm "Also delete the history in $DATA_DIR?"; then
        rm -rf "$DATA_DIR"
        info "History deleted"
    else
        echo
        info "History kept in $DATA_DIR"
    fi
fi
info "Uninstall complete"
