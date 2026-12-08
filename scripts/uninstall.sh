#!/usr/bin/env bash
# Disinstalla Edge Dashboard. Opzioni: --dry-run, --skip-launchctl. Stessi override di install.sh.
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

USE_LAUNCHCTL=1
for argument in "$@"; do
    case "$argument" in
        --dry-run) DRY_RUN=1 ;;
        --skip-launchctl) USE_LAUNCHCTL=0 ;;
        *) die "opzione sconosciuta: $argument (usa --dry-run, --skip-launchctl)" ;;
    esac
done

[ "$DRY_RUN" -eq 1 ] && info "Modalita' dry-run: nessuna modifica verra' fatta"

# 1. Integrazione con Claude Code (usa il binario dell'app installata, altrimenti dist/ o la cartella di build)
HOOK=""
for candidate in "$INSTALLED_HOOK" "$DIST_APP/Contents/Resources/bin/$HOOK_NAME" "$REPO_ROOT/.build/release/$HOOK_NAME"; do
    if [ -x "$candidate" ]; then HOOK="$candidate"; break; fi
done
if [ -n "$HOOK" ]; then
    info "Rimozione dell'integrazione da $SETTINGS_FILE"
    act "$HOOK" uninstall
else
    echo "Attenzione: nessun binario $HOOK_NAME trovato, $SETTINGS_FILE non e' stato ripristinato." >&2
    echo "Esegui scripts/build-app.sh e riprova, oppure ripristina il backup $SETTINGS_FILE.edge-dashboard.bak." >&2
fi

# 2. LaunchAgent
if [ "$USE_LAUNCHCTL" -eq 1 ]; then
    info "Scaricamento del LaunchAgent"
    if [ "$DRY_RUN" -eq 1 ]; then
        act "$LAUNCHCTL" bootout "gui/$UID/$LAUNCH_AGENT_LABEL"
    else
        "$LAUNCHCTL" bootout "gui/$UID/$LAUNCH_AGENT_LABEL" 2> /dev/null || true
    fi
else
    info "launchctl saltato (--skip-launchctl)"
fi
act rm -f "$LAUNCH_AGENT_PLIST"

# 3. Chiusura dell'app (solo il processo di QUESTA installazione, riconosciuto dal percorso)
info "Chiusura dell'app in esecuzione"
if [ "$DRY_RUN" -eq 1 ]; then
    act pkill -f "$INSTALLED_APP/Contents/MacOS/$APP_EXECUTABLE"
else
    pkill -f "$INSTALLED_APP/Contents/MacOS/$APP_EXECUTABLE" 2> /dev/null || true
fi

# 4. App
info "Rimozione di $INSTALLED_APP"
act rm -rf "$INSTALLED_APP"

# 5. Dati
if [ -d "$DATA_DIR" ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
        info "[dry-run] chiederei: Cancellare anche lo storico in $DATA_DIR ?"
    elif confirm "Cancellare anche lo storico in $DATA_DIR ?"; then
        rm -rf "$DATA_DIR"
        info "Storico cancellato"
    else
        echo
        info "Storico conservato in $DATA_DIR"
    fi
fi
info "Disinstallazione completata"
