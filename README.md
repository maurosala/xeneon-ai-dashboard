# Edge Agent Dashboard

App nativa per macOS che mostra, su un Corsair Xeneon Edge (o in una finestra su qualsiasi schermo), lo stato di Claude Code e Codex: limiti dell'abbonamento, sessioni in attesa o al lavoro, token degli ultimi 14 giorni.

![Dashboard sul Xeneon Edge (2560x720)](docs/screenshots/dashboard-2560x720.png)

## Requisiti

- macOS 27 o successivo
- Swift 6.4 (Xcode / Command Line Tools) per compilare
- Nessuna dipendenza esterna: solo SDK Apple

## Compilare

```sh
scripts/build-app.sh
```

Crea `dist/EdgeDashboard.app` (firma ad-hoc, cartella ignorata da git). La versione si cambia nel file `VERSION`.

## Installare

```sh
scripts/install.sh
```

Lo script, nell'ordine:

1. compila (salta con `--no-build`);
2. copia l'app in `~/Applications/EdgeDashboard.app`;
3. installa e carica il LaunchAgent `~/Library/LaunchAgents/com.maurosala.edge-dashboard.plist` (l'app parte al login; se va in crash riparte, se esci dal menu con "Esci" no);
4. mostra il diff delle modifiche a `~/.claude/settings.json` e chiede conferma prima di applicarle. Senza risposta interattiva non applica nulla e stampa il comando per farlo dopo.

Opzioni: `--dry-run` (stampa ogni azione e il diff, non cambia nulla), `--no-build`, `--skip-launchctl`.
Per provare gli script senza toccare il sistema si possono spostare tutte le destinazioni: `EDGE_DASHBOARD_APPS_DIR`, `EDGE_DASHBOARD_LAUNCH_AGENTS_DIR`, `EDGE_DASHBOARD_LOG_FILE`, `EDGE_DASHBOARD_CLAUDE_SETTINGS`, `EDGE_DASHBOARD_DATA_DIR`.

## Disinstallare

```sh
scripts/uninstall.sh
```

Ripristina `settings.json`, scarica e rimuove il LaunchAgent, chiude l'app, la rimuove e chiede se cancellare anche lo storico. Supporta `--dry-run`, `--skip-launchctl` e gli stessi override. Il file di backup `settings.json.edge-dashboard.bak` resta dov'e'.

## Cosa modifica in Claude Code

In `~/.claude/settings.json` (backup una sola volta in `settings.json.edge-dashboard.bak`):

- aggiunge un hook per ciascuno di questi eventi: `UserPromptSubmit`, `PreToolUse`, `Notification`, `Stop`, `SessionStart`, `SessionEnd` (comando `edge-dashboard-hook hook <Evento>`, timeout 5 s, esce sempre con codice 0);
- incapsula la status line: `edge-dashboard-hook statusline` salva i limiti e poi esegue il comando originale, restituendo lo stesso output. Il comando originale e' conservato nella cartella dati (`original-statusline.json`);
- non rimuove ne' sostituisce nulla di quello che c'e'; la disinstallazione toglie solo le voci dell'app e ripristina la status line originale.

`~/.codex/config.toml` non viene toccato; `~/.claude/projects` e `~/.codex/sessions` sono letti in sola lettura.

## Dove stanno i dati

`~/Library/Application Support/EdgeDashboard/`:

- `dashboard.sqlite` storico dei token
- `hook-events.jsonl` eventi ricevuti dagli hook (ruotato a 5 MB in `.1`)
- `claude-limits.json` ultimi limiti letti dalla status line
- `original-statusline.json` status line originale (solo mentre l'integrazione e' attiva)

Log dell'app: `~/Library/Logs/EdgeDashboard.log`.

## Modalita'

- **Edge**: senza bordi a tutto schermo sullo schermo che contiene `XENEON EDGE` nel nome o ha 2560x720 pixel. E' la predefinita se l'Edge e' collegato.
- **Finestra**: finestra normale ridimensionabile su qualsiasi schermo, con posizione ricordata. Usata se l'Edge manca. Se l'Edge viene collegato dopo non c'e' nessun salto automatico: si cambia dal menu.

## Menu nella barra

- Modalita' corrente (Edge a tutto schermo / Finestra) e cambio modalita'
- Mostra finestra
- Schermi sempre accesi (attiva/sospende il blocco dello spegnimento schermo)
- Aggiorna ora
- Esci

## Privacy

Tutto resta sul Mac: nessuna chiamata di rete, nessun dato inviato fuori. Attenzione: `hook-events.jsonl` contiene i payload degli hook, quindi anche il testo dei prompt; viene ruotato a 5 MB (resta un solo file `.1`). Per cancellarlo basta rimuovere i file nella cartella dati.

## Risoluzione problemi

- L'app non parte al login: controlla `~/Library/Logs/EdgeDashboard.log` e `launchctl print gui/$UID/com.maurosala.edge-dashboard`.
- Verificare l'aspetto senza schermo: `dist/EdgeDashboard.app/Contents/MacOS/EdgeDashboard --render-preview <cartella>` salva le anteprime PNG (2560x720, 1280x360, 1440x900, 600x900, dati non disponibili).
- Claude Code non aggiorna la dashboard: verifica che `settings.json` contenga le voci `edge-dashboard-hook` e che il percorso esista ancora (reinstalla dopo aver spostato l'app).

## Limiti noti

- Gemini non e' supportato.
- I limiti di Claude sono "n/d" se la status line non li fornisce: in quel caso si vedono solo i token effettivi delle ultime 5 ore, mai percentuali stimate.
