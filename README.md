# Edge Agent Dashboard

App nativa per macOS che mostra, su un Corsair Xeneon Edge (o in una finestra su qualsiasi schermo), lo stato di Claude Code e Codex: limiti dell'abbonamento, sessioni in attesa o al lavoro, token degli ultimi 14 giorni.

![Dashboard sul Xeneon Edge (2560x720)](docs/screenshots/dashboard-2560x720.jpg)

## Requisiti

- macOS 27 o successivo
- Swift 6.4 (Xcode / Command Line Tools) per compilare
- Nessuna dipendenza esterna: solo SDK Apple

## Compilare

```sh
scripts/build-app.sh
```

Crea `dist/EdgeDashboard.app` (firma ad-hoc, cartella ignorata da git). La versione si cambia nel file `VERSION`.

L'icona (`resources/AppIcon.icns`) è disegnata in codice da `scripts/generate-icon.swift`; per rigenerarla dopo una modifica: `scripts/make-icon.sh`.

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
Per provare gli script senza toccare il sistema si possono spostare tutte le destinazioni: `EDGE_DASHBOARD_APPS_DIR`, `EDGE_DASHBOARD_LAUNCH_AGENTS_DIR`, `EDGE_DASHBOARD_LOG_FILE`, `EDGE_DASHBOARD_CLAUDE_SETTINGS`, `EDGE_DASHBOARD_DATA_DIR` (e `EDGE_DASHBOARD_LAUNCHCTL` per usare un launchctl finto).

Al primo avvio l'app importa tutto lo storico dei log (circa un minuto con molti GB di transcript): finche' non ha finito mostra "Primo import dei log…". Dopo, ogni aggiornamento legge solo le righe nuove.

## Disinstallare

```sh
scripts/uninstall.sh
```

Ripristina `settings.json`, scarica e rimuove il LaunchAgent, chiude l'app, la rimuove e chiede se cancellare anche lo storico. Supporta `--dry-run`, `--skip-launchctl` e gli stessi override. Il file di backup `settings.json.edge-dashboard.bak` resta dov'e'.

**Esegui sempre `scripts/uninstall.sh` prima di cancellare l'app a mano**: `settings.json` punta al binario dentro l'app (hook e status line). Senza l'app la status line originale non viene piu' mostrata finche' non disinstalli.

La status line originale si ripristina da `original-statusline.json`; se manca o e' illeggibile, da quella salvata in `settings.json.edge-dashboard.bak`. Se non c'e' nessuna delle due, la status line della dashboard viene tolta senza sostituirla e lo script stampa un avviso.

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
- `sessions.json` stato delle sessioni recenti (cosi' una richiesta di permesso resta visibile dopo un riavvio dell'app)
- `original-statusline.json` status line originale (solo mentre l'integrazione e' attiva): **serve alla disinstallazione**

Log dell'app: `~/Library/Logs/EdgeDashboard.log`.

## Modalita'

- **Edge**: senza bordi a tutto schermo sullo schermo che contiene `XENEON EDGE` nel nome o ha 2560x720 pixel. E' la predefinita se l'Edge e' collegato.
- **Finestra**: finestra normale ridimensionabile su qualsiasi schermo, con posizione ricordata. Usata se l'Edge manca. Se l'Edge viene collegato dopo non c'e' nessun salto automatico: si cambia dal menu. Puo' andare a tutto schermo (vedi Aspetto).

## Menu nella barra

- Modalita' corrente (Edge a tutto schermo / Finestra) e cambio modalita'
- Mostra finestra
- Tutto schermo (⌃⌘F), solo in modalita' Finestra
- Schermi sempre accesi (attiva/sospende il blocco dello spegnimento schermo)
- Aggiorna ora
- Leggi limiti da Anthropic (attiva/disattiva la lettura dei limiti, vedi Privacy), con sotto lo stato della lettura:
  - `aggiornati alle 09:05` (oppure `ieri alle 23:59`, `il 30/11 alle 14:07` se non e' di oggi);
  - `in attesa…` prima della prima lettura, `disattivati` con la spunta tolta;
  - `token di Claude Code non trovato`, `token scaduto` o `accesso rifiutato`: avvia `claude` per rinnovare il login;
  - `rete non disponibile, riprovo` (rete assente, server occupato o troppe richieste) e `risposta non riconosciuta`.

  Se una lettura fallisce dopo una riuscita compare una seconda riga, `Ultimo aggiornamento alle ...`, cosi' si vede quanto sono vecchi i limiti mostrati. Dopo il risveglio dal riposo l'app aspetta 5 secondi prima di leggere, e se la rete non e' ancora pronta riprova una volta dopo 30 secondi.
- Impostazioni… (⌘,), vedi Aspetto
- Esci

Le scorciatoie ⌃⌘F e ⌘, funzionano anche a menu chiuso, mentre la finestra della dashboard o delle impostazioni e' in primo piano.

## Aspetto

"Impostazioni…" nel menu apre una piccola finestra con l'aspetto della dashboard. Le scelte valgono subito, in modalita' Edge e Finestra, e restano salvate nelle preferenze dell'app.

- **Sfondo**: `Pieno` (predefinito) o `Semitrasparente`. Semitrasparente lascia vedere cio' che c'e' dietro, come il profilo "Pro" del Terminale; griglia, scansione, testi e pannelli restano pieni.
- **Opacita'**: da 30% a 100% (predefinito 80%), quanto e' scuro il fondo semitrasparente. Attiva solo con Semitrasparente.
- **Sfocatura**: attiva di default, sfoca cio' che sta dietro la finestra. Spenta, resta solo il fondo traslucido, che per leggibilita' non scende sotto il 60% di opacita' (la finestra lo ricorda con una nota). Attiva solo con Semitrasparente.
- **Animazioni**: `Vive` (predefinito) o `Statiche`. Statiche ferma ogni movimento, come "Riduci movimento" di macOS, e la dashboard non consuma CPU per le animazioni.

**Tutto schermo**: in modalita' Finestra la dashboard va a tutto schermo con il pulsante verde o con "Tutto schermo" (⌃⌘F) nel menu; la stessa voce la riporta in finestra. Il layout si adatta alla nuova misura. Con Semitrasparente, a tutto schermo dietro c'e' il nero della Scrivania dedicata. Se da tutto schermo si passa alla modalita' Edge, la finestra prima esce dal tutto schermo e poi va sull'Edge. La modalita' Edge resta una striscia senza bordi.

## Privacy

Tutto resta sul Mac, con una sola eccezione: ogni 5 minuti l'app fa una richiesta GET a `api.anthropic.com` per leggere i tuoi limiti (5 ore e settimana), usando il tuo token. Il token viene letto dal Portachiavi (voce di Claude Code) a ogni richiesta, non viene mai salvato su disco, nei log o altrove, e non viene mai usato il refresh token. I redirect non vengono seguiti (il token non puo' finire su un altro indirizzo) e viene accettata solo una risposta da `api.anthropic.com`; la sessione di rete e' effimera, senza cache ne' cookie su disco. Per disattivare la lettura togli la spunta a "Leggi limiti da Anthropic" nel menu: da quel momento l'app non legge il Portachiavi e non fa richieste di rete. Nient'altro lascia il Mac. `hook-events.jsonl` conserva solo i campi che servono alla dashboard: `session_id`, `cwd` (cartella del progetto), nome dell'evento, nome dello strumento (`tool_name`), messaggio e tipo delle notifiche, `agent_id` dei subagent, piu' l'orario. **Mai il testo dei prompt ne' l'input degli strumenti** (comandi, file, contenuti). Viene ruotato a 5 MB (resta un solo file `.1`).

Per cancellare gli eventi basta rimuovere `hook-events.jsonl*` nella cartella dati. **Non cancellare l'intera cartella dati mentre l'integrazione e' installata**: contiene `original-statusline.json`, che serve a ripristinare la status line. Per togliere tutto usa `scripts/uninstall.sh`, che alla fine chiede se cancellare anche lo storico.

## Fonti dei limiti

I limiti di Claude hanno due fonti: la status line (salvata in `claude-limits.json`) e la lettura diretta da Anthropic. Le due letture si uniscono finestra per finestra (5 ore, settimana) e vince la piu' recente. Con la lettura da Anthropic disattivata restano solo i valori della status line.

## Risoluzione problemi

- L'app non parte al login: controlla `~/Library/Logs/EdgeDashboard.log` e `launchctl print gui/$UID/com.maurosala.edge-dashboard`.
- Verificare l'aspetto senza schermo: `dist/EdgeDashboard.app/Contents/MacOS/EdgeDashboard --render-preview <cartella>` salva le anteprime JPEG (2560x720, 1280x360, 1440x900, 600x900, 500x600 = dimensione minima della finestra, dati non disponibili, 2560x720 al picco della pulsazione delle sessioni in attesa).
- Claude Code non aggiorna la dashboard: verifica che `settings.json` contenga le voci `edge-dashboard-hook` e che il percorso esista ancora (reinstalla dopo aver spostato l'app).

## Limiti noti

- Gemini non e' supportato.
- Codex: le richieste di permesso non sono rilevate (i rollout non le scrivono in modo affidabile, spec §8). Una sessione Codex e' solo *al lavoro*, *ha finito* o *ferma*.
- Dopo che approvi un permesso, la riga resta arancio ("chiede permesso") finche' lo strumento approvato non finisce e Claude passa allo strumento successivo o si ferma: per un comando lento (test, build) puo' durare minuti.
- Una richiesta di permesso o una domanda senza risposta passa a *ferma* dopo 12 ore senza eventi di quella sessione.
- L'attivita' dei subagent non chiude un'attesa di permesso della sessione principale.
- I limiti di Claude sono "n/d" se la status line non li fornisce: in quel caso si vedono solo i token effettivi delle ultime 5 ore, mai percentuali stimate.
