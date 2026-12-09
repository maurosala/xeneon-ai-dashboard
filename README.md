# Edge Agent Dashboard

App nativa per macOS che mostra, su un Corsair Xeneon Edge (o in una finestra su qualsiasi schermo), la console degli agenti di questo Mac: quote residue degli abbonamenti, sessioni che aspettano te o sono al lavoro, dettaglio della richiesta piu' urgente e token degli ultimi 14 giorni.

Provider: **Claude Code**, **Codex** e **Antigravity** (quest'ultimo per ora solo "Da configurare"). Ognuno si puo' nascondere dalle Impostazioni ("Mostra Claude", "Mostra Codex", "Mostra Antigravity"): nasconderlo filtra schede, righe, conteggi, ticker e dettaglio, ma non ferma la raccolta dei dati.

![Dashboard sul Xeneon Edge (2560x720)](docs/screenshots/dashboard-2560x720.jpg)

## Schermate

In `docs/screenshots/`, generate con `--render-preview` (vedi Risoluzione problemi) su dati di esempio, a 1 pixel per punto:

| File | Cosa mostra |
|---|---|
| `dashboard-2560x720.jpg` | Edge, layout largo a tre zone (quote, sessioni, dettaglio), fermo |
| `dashboard-2560x720-pulse.jpg` | come sopra, al picco della pulsazione delle righe che aspettano te |
| `dashboard-2560x720-detail-request.jpg` | dettaglio fissato su una domanda, gruppo "Inattive e concluse" chiuso |
| `dashboard-2560x720-unavailable.jpg` | dati non disponibili o non aggiornati |
| `dashboard-1280x360.jpg` | Edge a meta' misura |
| `dashboard-1440x900.jpg` | layout medio: quote e sessioni |
| `dashboard-1440x900-detail.jpg` | layout medio con il dettaglio (Statistiche) sopra le sessioni |
| `dashboard-600x900.jpg` | layout stretto a una colonna |
| `dashboard-600x900-detail.jpg` | layout stretto con il dettaglio a tutta altezza |
| `dashboard-500x600.jpg` | dimensione minima della finestra |

## Capacità (fase 1)

| Provider | Sessioni | Quote | Stato |
|---|---|---|---|
| Claude | da `claude agents --json --all` (ogni 2 s con la finestra visibile, 15 s nascosta, sospeso con gli schermi spenti) piu' gli hook di Claude Code | dalla status line e, se attivata, dall'endpoint Anthropic (non documentato) | pronto. Se `claude agents` fallisce resta l'ultimo elenco, con le righe segnate "dati datati", mai "zero sessioni". Se gli hook sentono la sessione dopo l'ultima lettura riuscita prevale quello che sanno loro (una chiusura la mostra "processo terminato") e la riga non e' piu' segnata; senza letture riuscite per 24 ore le sessioni elencate escono. Le quote mostrano fonte e ora della lettura |
| Codex | dai rollout in `~/.codex/sessions` (solo *Al lavoro*, *Risposta pronta*, *Inattiva*: le richieste di permesso non sono rilevate) | dai rollout (passive: si aggiornano solo quando Codex lavora) | parziale: hook di Codex e `codex app-server` arrivano in fase 2 |
| Antigravity | nessuna | nessuna | "Da configurare: installa la CLI agy"; l'integrazione arriva in fase 3 |

## Requisiti

- macOS 27 o successivo
- Per compilare: Xcode con SDK macOS 27 e Swift 6.4. Le sole Command Line Tools non bastano: non hanno il plugin `SwiftUIMacros` (`@State`, `@Entry`). Per installare con Homebrew non serve nulla di tutto questo.
- Nessuna dipendenza esterna: solo SDK Apple

## Compilare

```sh
scripts/build-app.sh
```

Crea `dist/EdgeDashboard.app` (firma ad-hoc, cartella ignorata da git). La versione si cambia nel file `VERSION`.

L'icona (`resources/AppIcon.icns`) è disegnata in codice da `scripts/generate-icon.swift`; per rigenerarla dopo una modifica: `scripts/make-icon.sh`.

## Installare con Homebrew

```sh
brew tap maurosala/edge-dashboard https://github.com/maurosala/xeneon-ai-dashboard
brew trust maurosala/edge-dashboard
brew install --cask edge-dashboard
edge-dashboard-hook install
```

Il cask scarica l'app gia' compilata dall'ultima release, la mette in `/Applications`, collega `edge-dashboard-hook` nel `bin` di Homebrew e installa e carica il LaunchAgent (come `scripts/install.sh`). `brew trust` serve una volta sola: Homebrew non carica i cask di tap di terzi finche' non li segni come fidati. L'app ha solo la firma ad-hoc: il cask le toglie l'attributo di quarantena, altrimenti Gatekeeper la blocca.

`edge-dashboard-hook install` collega la dashboard a Claude Code (vedi [Cosa modifica in Claude Code](#cosa-modifica-in-claude-code)); il cask non tocca `settings.json` da solo. Il percorso scritto e' quello dentro l'app, che resta lo stesso dopo ogni `brew upgrade`.

Aggiornare: `brew upgrade --cask edge-dashboard` (chiude l'app, la sostituisce e la riavvia).

Disinstallare: **prima** `edge-dashboard-hook uninstall`, poi `brew uninstall --cask edge-dashboard`. Con `--zap` cancella anche storico e log.

Se l'avevi installata con `scripts/install.sh`, disinstallala prima con `scripts/uninstall.sh`: le due installazioni usano lo stesso LaunchAgent.

## Installare dal sorgente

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

Al primo avvio l'app importa tutto lo storico dei log (circa un minuto con molti GB di transcript): finche' non ha finito mostra "Primo import dei log…". Le sessioni elencate da `claude agents` compaiono subito; statistiche e quote arrivano a import finito (ai riavvii successivi si vedono subito quelle gia' in archivio). Dopo, ogni aggiornamento legge solo le righe nuove.

## Rilasciare una versione

1. Aggiorna `VERSION` (SemVer `MAJOR.MINOR.PATCH`, senza `v`) e fai il merge su `main`.
2. Crea e invia il tag con lo stesso valore:

   ```sh
   git tag 1.2.3 && git push origin 1.2.3
   ```

Il workflow `Release` (`.github/workflows/release.yml`) controlla che il tag corrisponda a `VERSION` e che sia su `main`, esegue i test, compila l'app, pubblica la release GitHub con `EdgeDashboard-<versione>.zip` e aggiorna versione e sha256 in `Casks/edge-dashboard.rb` con un commit su `main`. Il workflow `CI` compila e testa ogni push su `main` e ogni pull request.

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

Si sceglie dal menu, dalle Impostazioni ("Finestra": Edge / Standard / Flottante) o dal pulsante in alto a destra della dashboard.

- **Edge**: senza bordi a tutto schermo sullo schermo che contiene `XENEON EDGE` nel nome o ha 2560x720 pixel. E' la predefinita se l'Edge e' collegato; se l'Edge si scollega la finestra passa a Standard e ci torna quando lo ricolleghi.
- **Standard**: finestra normale ridimensionabile su qualsiasi schermo, con posizione ricordata. Usata se l'Edge manca all'avvio. Se l'Edge viene collegato dopo non c'e' nessun salto automatico: si cambia dal menu.
- **Flottante**: come Standard, ma resta sopra le altre finestre senza rubare il focus. Non implica "Su tutte le Scrivanie"; a tutto schermo smette di galleggiare e riprende all'uscita.
- **Tutto schermo**: da Standard o Flottante, con il pulsante verde o con "Tutto schermo" (⌃⌘F) nel menu; la stessa voce la riporta in finestra. Il layout si adatta alla nuova misura. Con Semitrasparente, a tutto schermo dietro c'e' il nero della Scrivania dedicata. Se da tutto schermo si passa alla modalita' Edge, la finestra prima esce dal tutto schermo e poi va sull'Edge. La modalita' Edge resta una striscia senza bordi.

Se lo schermo di una finestra sparisce, la finestra viene spostata su uno schermo disponibile.

Il layout segue la misura: **largo** (quote, sessioni e dettaglio affiancati al 20/50/30 sotto la barra in alto), **medio** (quote e sessioni; il dettaglio si apre sopra le sessioni toccando una riga) e **stretto** (una colonna; il dettaglio a tutta altezza con "‹ Sessioni" per tornare). Ogni zona scorre per conto suo.

## Menu nella barra

- Modalita' (Edge / Standard / Flottante), con la corrente spuntata; Edge solo se e' collegato
- Mostra finestra
- Tutto schermo (⌃⌘F), solo in Standard e Flottante
- Schermi sempre accesi (attiva/sospende il blocco dello spegnimento schermo)
- Aggiorna ora
- Leggi limiti da Anthropic (attiva/disattiva la lettura dei limiti, vedi Privacy), con sotto lo stato della lettura:
  - `aggiornati alle 09:05` (oppure `ieri alle 23:59`, `il 30/11 alle 14:07` se non e' di oggi);
  - `in attesa…` prima della prima lettura, `disattivati` con la spunta tolta;
  - `token di Claude Code non trovato`, `token scaduto` o `accesso rifiutato`: avvia `claude` per rinnovare il login;
  - `rete non disponibile, riprovo` (rete assente, server occupato o troppe richieste) e `risposta non riconosciuta`.

  Se una lettura fallisce dopo una riuscita compare una seconda riga, `Ultimo aggiornamento alle ...`, cosi' si vede quanto sono vecchi i limiti mostrati. Dopo il risveglio dal riposo l'app aspetta 5 secondi prima di leggere, e se la rete non e' ancora pronta riprova una volta dopo 30 secondi.
- Impostazioni… (⌘,): aspetto, modalita' della finestra e provider mostrati (vedi Aspetto)
- Esci

Le scorciatoie ⌃⌘F e ⌘, funzionano anche a menu chiuso, mentre la finestra della dashboard o delle impostazioni e' in primo piano.

## Aspetto

"Impostazioni…" nel menu apre una piccola finestra con l'aspetto della dashboard, la modalita' della finestra e i provider mostrati. Le scelte valgono subito, in ogni modalita', e restano salvate nelle preferenze dell'app.

- **Sfondo**: `Pieno` (predefinito) o `Semitrasparente`. Semitrasparente lascia vedere cio' che c'e' dietro, come il profilo "Pro" del Terminale; griglia, banda di scansione, testi e pannelli restano pieni.
- **Opacita'**: da 30% a 100% (predefinito 80%), quanto e' scuro il fondo semitrasparente; "Opacità piena" la riporta al 100%. Attiva solo con Semitrasparente.
- **Sfocatura**: attiva di default, sfoca cio' che sta dietro la finestra. Spenta, resta solo il fondo traslucido, che per leggibilita' non scende sotto il 60% di opacita' (la finestra lo ricorda con una nota). Attiva solo con Semitrasparente.
- **Animazioni**: `Vive` (predefinito) o `Statiche`. Statiche ferma ogni movimento.
  - Il fondo, la griglia, la banda di scansione, i pannelli e il grafico sono sempre fermi.
  - Con `Vive` si muovono solo tre cose: la rotazione degli anelli delle quote, la pulsazione arancio delle righe che aspettano te e il ticker in basso. Le muove Core Animation, non SwiftUI: l'app non ridisegna nulla a ogni fotogramma. L'app chiede 20 fotogrammi al secondo, ma macOS puo' non rispettarlo.
  - Con `Vive` i cambiamenti (una riga che cambia stato, il valore di un anello, il dettaglio che passa a un'altra sessione, una richiesta appena arrivata che si illumina una volta) hanno una transizione di 0,2 s; l'aggiornamento ogni 5 s non anima nulla se non cambia un valore.
  - `Statiche` e "Riduci movimento" di macOS fermano tutto: le animazioni continue, le transizioni e l'illuminazione delle richieste appena arrivate. Le animazioni continue si fermano anche con la finestra coperta o nascosta e con gli schermi spenti.
  - Consumo misurato (build release, finestra Standard visibile, una richiesta in attesa, `top` ogni 5 s): circa 0,4% di CPU per l'app sia con `Vive` sia con `Statiche` (obiettivo: sotto il 5%). Con `Vive` il lavoro dei fotogrammi passa al WindowServer di macOS, che compone la finestra: nelle stesse prove consumava 15–20 punti in piu' che con `Statiche`. Su un Mac sempre acceso `Statiche` resta la scelta piu' leggera.
  - Costo complessivo con la finestra visibile: app circa 0,4%; letture di `claude agents` ogni 2 s circa il 3,5% di un core, nei processi figli (circa 0,07 s di CPU a lettura, non contati nello 0,4% dell'app); WindowServer 15–20 punti in piu' con `Vive`.

Accessibilita': "Riduci trasparenza" di macOS rende i pannelli opachi (senza cambiare la preferenza salvata), "Aumenta contrasto" rinforza bordi e testi.

## Privacy

Tutto resta sul Mac, con una sola eccezione: ogni 5 minuti l'app fa una richiesta GET a `api.anthropic.com` per leggere i tuoi limiti (5 ore e settimana), usando il tuo token. Il token viene letto dal Portachiavi (voce di Claude Code) a ogni richiesta, non viene mai salvato su disco, nei log o altrove, e non viene mai usato il refresh token. I redirect non vengono seguiti (il token non puo' finire su un altro indirizzo) e viene accettata solo una risposta da `api.anthropic.com`; la sessione di rete e' effimera, senza cache ne' cookie su disco. Per disattivare la lettura togli la spunta a "Leggi limiti da Anthropic" nel menu: da quel momento l'app non legge il Portachiavi e non fa richieste di rete. Nient'altro lascia il Mac. `hook-events.jsonl` conserva solo i campi che servono alla dashboard: `session_id`, `cwd` (cartella del progetto), nome dell'evento, nome dello strumento (`tool_name`), messaggio e tipo delle notifiche, `agent_id` dei subagent, piu' l'orario. **Mai il testo dei prompt ne' l'input degli strumenti** (comandi, file, contenuti). Viene ruotato a 5 MB (resta un solo file `.1`).

Per cancellare gli eventi basta rimuovere `hook-events.jsonl*` nella cartella dati. **Non cancellare l'intera cartella dati mentre l'integrazione e' installata**: contiene `original-statusline.json`, che serve a ripristinare la status line. Per togliere tutto usa `scripts/uninstall.sh`, che alla fine chiede se cancellare anche lo storico.

## Fonti delle quote

Ogni scheda mostra la quota **residua** ("RESIDUO 38%") e sotto la fonte e l'ora della lettura: "rilevata dalle sessioni" (status line di Claude, rollout di Codex) o "letta da Anthropic · endpoint non documentato", poi "letta alle 14:47" o "ultimo dato: ieri 23:40".

Le letture restano separate per fonte, mai mescolate. Si mostra quella dell'ultima lettura dal provider: la lettura da Anthropic, quando e' attiva e l'ultima e' riuscita, vince; altrimenti la status line o il rollout piu' recente. Se le fonti differiscono di oltre 5 punti la scheda dice "fonti divergenti". Una finestra il cui reset e' gia' passato mostra "in attesa di aggiornamento" senza percentuale.

## Risoluzione problemi

- L'app non parte al login: controlla `~/Library/Logs/EdgeDashboard.log` e `launchctl print gui/$UID/com.maurosala.edge-dashboard`.
- Verificare l'aspetto senza schermo: `dist/EdgeDashboard.app/Contents/MacOS/EdgeDashboard --render-preview <cartella>` salva le anteprime JPEG elencate in Schermate (animazioni ferme su una fase fissa, quindi riproducibili). Non scrive nelle preferenze dell'app.
- Claude Code non aggiorna la dashboard: verifica che `settings.json` contenga le voci `edge-dashboard-hook` e che il percorso esista ancora (reinstalla dopo aver spostato l'app).

## Limiti noti

- Antigravity non e' ancora integrato: la scheda dice solo "Da configurare" (fase 3).
- Codex: quote solo dai rollout, quindi ferme finche' Codex non lavora; l'app server arriva in fase 2.
- Codex: le richieste di permesso non sono rilevate (i rollout non le scrivono in modo affidabile, spec §8). Una sessione Codex e' solo *Al lavoro*, *Risposta pronta* o *Inattiva*.
- Per le sessioni elencate da `claude agents` lo stato viene da li' e si aggiorna a ogni lettura. Per una sessione nota solo dagli hook, dopo che approvi un permesso la riga resta arancio ("Attende autorizzazione") finche' lo strumento approvato non finisce e Claude passa allo strumento successivo o si ferma: per un comando lento (test, build) puo' durare minuti.
- Il dettaglio di una richiesta di permesso mostra lo strumento ("Strumento: Bash"), non il comando: gli hook non ne salvano il testo.
- Una richiesta di permesso o una domanda nota solo dagli hook, senza risposta, passa a *Inattiva* dopo 12 ore senza eventi di quella sessione.
- L'attivita' dei subagent non chiude un'attesa di permesso della sessione principale.
- I limiti di Claude sono "n/d" se la status line non li fornisce: in quel caso si vedono solo i token effettivi delle ultime 5 ore, mai percentuali stimate.
