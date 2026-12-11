# shellcheck shell=bash
# Valori e funzioni condivise da build-app.sh, install.sh e uninstall.sh. Da includere con `source`.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

APP_NAME="XeneonAIDashboard"
APP_BUNDLE="${APP_NAME}.app"
APP_EXECUTABLE="$APP_NAME"
HOOK_NAME="xeneon-ai-dashboard-hook"
LAUNCH_AGENT_LABEL="com.maurosala.xeneon-ai-dashboard"
DIST_DIR="$REPO_ROOT/dist"
DIST_APP="$DIST_DIR/$APP_BUNDLE"
ICON_NAME="AppIcon"
ICON_FILE="$REPO_ROOT/resources/$ICON_NAME.icns"
# Sorgente dell'icona (Illustrator) e master PNG 1024 px da cui make-icon.sh crea l'.icns.
ICON_SVG="$REPO_ROOT/resources/$ICON_NAME.svg"
ICON_AI="$REPO_ROOT/resources/$ICON_NAME.ai"
ICON_MASTER_PNG="$REPO_ROOT/resources/$ICON_NAME.png"

# Destinazioni, sovrascrivibili (per provare gli script senza toccare il sistema reale).
APPS_DIR="${XENEON_AI_DASHBOARD_APPS_DIR:-$HOME/Applications}"
LAUNCH_AGENTS_DIR="${XENEON_AI_DASHBOARD_LAUNCH_AGENTS_DIR:-$HOME/Library/LaunchAgents}"
LOG_FILE="${XENEON_AI_DASHBOARD_LOG_FILE:-$HOME/Library/Logs/XeneonAIDashboard.log}"
# Letti anche dal CLI xeneon-ai-dashboard-hook, che legge da solo anche XENEON_AI_DASHBOARD_CODEX_HOOKS ed
# XENEON_AI_DASHBOARD_ANTIGRAVITY_HOOKS (i file hooks.json di Codex e di Antigravity): ereditati da questi script.
SETTINGS_FILE="${XENEON_AI_DASHBOARD_CLAUDE_SETTINGS:-$HOME/.claude/settings.json}"
DATA_DIR="${XENEON_AI_DASHBOARD_DATA_DIR:-$HOME/Library/Application Support/XeneonAIDashboard}"
export XENEON_AI_DASHBOARD_CLAUDE_SETTINGS="$SETTINGS_FILE"
export XENEON_AI_DASHBOARD_DATA_DIR="$DATA_DIR"
# Solo per i messaggi: gli stessi percorsi che il CLI risolve da solo (non esportati, il CLI legge le variabili originali).
CODEX_HOOKS_FILE="${XENEON_AI_DASHBOARD_CODEX_HOOKS:-$HOME/.codex/hooks.json}"
ANTIGRAVITY_HOOKS_FILE="${XENEON_AI_DASHBOARD_ANTIGRAVITY_HOOKS:-$HOME/.gemini/config/hooks.json}"
# Solo per provare gli script: un launchctl finto al posto di quello di sistema.
LAUNCHCTL="${XENEON_AI_DASHBOARD_LAUNCHCTL:-launchctl}"

INSTALLED_APP="$APPS_DIR/$APP_BUNDLE"
INSTALLED_HOOK="$INSTALLED_APP/Contents/Resources/bin/$HOOK_NAME"
LAUNCH_AGENT_PLIST="$LAUNCH_AGENTS_DIR/$LAUNCH_AGENT_LABEL.plist"

DRY_RUN=0

die() { echo "Error: $*" >&2; exit 1; }
info() { echo "==> $*"; }

# Esegue il comando, oppure lo stampa soltanto con --dry-run.
act() {
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run]'; printf ' %q' "$@"; printf '\n'
    else
        "$@"
    fi
}

# Chiede conferma [y/N] (accetta y o yes, maiuscole o minuscole); con stdin chiuso o vuoto risponde "no".
# Minuscole con tr: la bash 3.2 di macOS non ha ${answer,,}.
confirm() {
    local answer=""
    printf '%s [y/N] ' "$1"
    read -r answer || { echo; return 1; }
    answer="$(printf '%s' "$answer" | tr '[:upper:]' '[:lower:]')"
    case "$answer" in
        y | yes) return 0 ;;
        *) return 1 ;;
    esac
}
