<p align="center"><img src="resources/AppIcon.png" width="180" alt="Xeneon AI Dashboard icon"></p>

# Xeneon AI Dashboard

<p align="center"><a href="README.md">English</a> | <b>Italiano</b></p>

App nativa per macOS che mostra, su un Corsair Xeneon Edge (o in una finestra su qualsiasi schermo), la console degli agenti di questo Mac: quote residue degli abbonamenti, sessioni che aspettano te o sono al lavoro, dettaglio della richiesta piu' urgente e token degli ultimi 14 giorni.

Provider: **Claude Code**, **Codex** e **Antigravity**. Ognuno si puo' nascondere dalle Impostazioni ("Show Claude", "Show Codex", "Show Antigravity"): nasconderlo filtra schede, righe, conteggi, ticker e dettaglio, ma non ferma la raccolta dei dati.

L'app si chiama "Xeneon AI Dashboard": pacchetto `XeneonAIDashboard.app`, riga di comando `xeneon-ai-dashboard-hook`, LaunchAgent `com.maurosala.xeneon-ai-dashboard`.

![Dashboard sul Xeneon Edge (2560x720)](docs/screenshots/dashboard-2560x720.jpg)

*Sull'Edge: a sinistra le quote con `BURN`, al centro le sessioni su due righe, a destra il dettaglio che segue la richiesta piu' urgente; in basso il ticker colorato e `SYNCED`.*

## Aspetto

Una console scura: sfondo `#0E1416` con una griglia sottile, schede arrotondate su una superficie traslucida, barra in alto e ticker in basso a tutta larghezza. Lo stato si legge dal colore, mai dal solo colore (c'e' sempre anche il testo): ciano per `WORKING`, verde per `READY`, ambra per chi aspetta te, corallo per gli errori; i provider hanno i loro (Claude arancio, Codex viola, Antigravity azzurro). Solo in `Live` si muovono la pulsazione dei pallini `WAITING` e `WORKING`, l'alone di `NEW`, le transizioni degli eventi e il ticker; con `Still` o "Riduci movimento" sta tutto fermo.

- **Tre zone nel layout largo**, in proporzione 25/50/25: `ACCOUNT QUOTA` a sinistra, le sessioni al centro, `DETAIL` a destra.
- **Altezza minima 720**: la finestra non scende sotto 500 × 720 punti (la prima apertura e' 1440 × 720), cosi' `TECHNICAL` e le righe del dettaglio restano in vista. Sull'Edge la misura e' 2560 × 720.
- **`BURN`** (in ogni scheda quota): quanto della finestra mostrata (5 ore o 7 giorni) si consuma all'ora, in `%/h`, con uno sparkline delle ultime 3 ore. La velocita' e' la media degli ultimi 30 minuti e serve almeno due letture in quell'intervallo, altrimenti c'e' `—`; lo sparkline ha un punto ogni 10 minuti e salta quelli senza letture. Un calo della percentuale e' un azzeramento della finestra e conta come 0. Le letture (solo provider, finestra, percentuale e ora) restano 24 ore: dopo un riavvio o un lungo spegnimento la curva riparte da quelle. Non e' una previsione: non stima quando la quota finisce.
- **`● SYNCED` / `● STALE · <PROVIDER>`**: in fondo a destra, accanto al ticker. `SYNCED` se i dati dei provider mostrati sono aggiornati; altrimenti `STALE` con i nomi dei provider con dati vecchi o non leggibili, separati da `·` (per esempio `● STALE · CLAUDE · CODEX`).
- **"Aumenta contrasto"** di macOS: il testo secondario passa a `#DDE4E5`, bordi e superfici delle schede si fanno piu' densi; i colori di stato non cambiano (`dashboard-2560x720-contrast.jpg`).

## Schermate

Generate con `--render-preview` (vedi Risoluzione problemi) su dati di esempio, a 1 pixel per punto, in `docs/screenshots/`.

**Risposta pronta.** Il dettaglio mostra quando ha finito, i token di oggi e l'attivita' recente della sessione; niente anteprima della risposta.

![Risposta pronta](docs/screenshots/dashboard-2560x720-detail-ready.jpg)

**Riepilogo.** Senza una sessione da seguire: `ATTENTION REQUIRED` con i conteggi, le fonti, i token di oggi e gli ultimi cambi di stato.

![Riepilogo](docs/screenshots/dashboard-2560x720-overview.jpg)

**Finestra piu' alta di 720.** Le schede quota restano alla misura dell'Edge e lo spazio in piu' va sotto; le sessioni mostrano anche "Inactive and ended".

![Finestra alta](docs/screenshots/dashboard-2560x1000-tall.jpg)

**"Aumenta contrasto".** Testo secondario piu' chiaro e bordi piu' densi, stessi colori di stato.

![Aumenta contrasto](docs/screenshots/dashboard-2560x720-contrast.jpg)

Tutte le schermate:

| File | Cosa mostra |
|---|---|
| `dashboard-2560x720.jpg` | Edge, layout largo a tre zone (quote, sessioni, dettaglio), fermo |
| `dashboard-2560x720-detail-ready.jpg` | dettaglio di una risposta pronta |
| `dashboard-2560x720-overview.jpg` | riepilogo (`ATTENTION REQUIRED`) |
| `dashboard-2560x720-contrast.jpg` | come il primo, con "Aumenta contrasto" |
| `dashboard-2560x720-pulse.jpg` | come il primo, al picco della pulsazione delle righe che aspettano te |
| `dashboard-2560x720-detail-request.jpg` | dettaglio fissato su una domanda, gruppo "Inactive and ended" chiuso |
| `dashboard-2560x720-unavailable.jpg` | dati non disponibili o non aggiornati (`STALE`) |
| `dashboard-2560x1000-tall.jpg` | finestra piu' alta: schede quota ferme alla misura dell'Edge |
| `dashboard-1280x360.jpg` | Edge a meta' misura |
| `dashboard-1440x900.jpg` | layout medio: quote e sessioni |
| `dashboard-1440x900-detail.jpg` | layout medio con il dettaglio (Statistics) sopra le sessioni |
| `dashboard-600x900.jpg` | layout stretto a una colonna |
| `dashboard-600x900-detail.jpg` | layout stretto con il dettaglio a tutta altezza |
| `dashboard-500x720.jpg` | dimensione minima della finestra |

## Capacità

| Provider | Sessioni | Quote | Stato |
|---|---|---|---|
| Claude | da `claude agents --json --all` (ogni 2 s con la finestra visibile, 15 s nascosta, sospeso con gli schermi spenti) piu' gli hook di Claude Code | dalla status line e, se attivata, dall'endpoint Anthropic (non documentato) | pronto. Se `claude agents` fallisce resta l'ultimo elenco, con le righe segnate "stale data", mai "zero sessioni". Se gli hook sentono la sessione dopo l'ultima lettura riuscita prevale quello che sanno loro (una chiusura la mostra "process ended") e la riga non e' piu' segnata; senza letture riuscite per 24 ore le sessioni elencate escono. Le quote mostrano l'ora della lettura. Il dettaglio di una richiesta mostra le domande con le opzioni (`AskUserQuestion`), il piano proposto (`ExitPlanMode`, al massimo 10 righe) e il comando di un permesso ("Command" per `Bash`, "Request" per gli altri strumenti); una sessione chiusa da un errore dell'API mostra "Error" con la categoria (per esempio "Usage limit reached") e i dettagli: parziale, perche' l'evento `StopFailure` non e' ancora stato visto dal vivo |
| Codex | dagli hook di Codex (vedi [Configurare gli agenti](#configurare-gli-agenti)) piu' i rollout in `~/.codex/sessions`; le attese di permesso arrivano da `PermissionRequest` | dall'app server di Codex (`codex app-server`, bucket `codex`, finestre 5 h e 7 giorni) | parziale: gli altri bucket e le altre finestre non sono mostrati; le domande (`request_user_input`) non passano dagli hook e non sono rilevate; nessun controllo diretto delle sessioni |
| Antigravity | dagli hook utente in `~/.gemini/config/hooks.json` (vedi [Configurare gli agenti](#configurare-gli-agenti)); le domande arrivano da `ask_question` | da `agy usage --json` (gruppi di modelli con finestre 5 h e settimanale; l'anello mostra il primo gruppo gia' usato, gli altri sono elencati sotto), "Quota account Antigravity tramite CLI" | parziale: le richieste di permesso non sono rilevate; gli stati di accesso e di chiave API non sono distinti; i bucket con solo un conteggio e le finestre sconosciute non sono mostrati; non e' verificato se le quote di CLI e IDE siano lo stesso pool; nessun controllo diretto delle conversazioni |

## Requisiti

- macOS 27 o successivo
- Per compilare: Xcode con SDK macOS 27 e Swift 6.4. Le sole Command Line Tools non bastano: non hanno il plugin `SwiftUIMacros` (`@State`, `@Entry`). Per installare con Homebrew non serve nulla di tutto questo.
- Nessuna dipendenza esterna: solo SDK Apple

## Compilare

```sh
scripts/build-app.sh
```

Crea `dist/XeneonAIDashboard.app` (firma ad-hoc, cartella ignorata da git). La versione si cambia nel file `VERSION`.

L'icona è disegnata in Illustrator: il sorgente è `resources/AppIcon.svg` (e `resources/AppIcon.ai`). Dopo una modifica, `scripts/export-icon.sh` esporta da Illustrator il master 1024 px `resources/AppIcon.png` e `scripts/make-icon.sh` ne ricava `resources/AppIcon.icns`.

## Installare con Homebrew

```sh
brew tap maurosala/xeneon-ai-dashboard https://github.com/maurosala/xeneon-ai-dashboard
brew trust maurosala/xeneon-ai-dashboard
brew install --cask xeneon-ai-dashboard
xeneon-ai-dashboard-hook setup
```

Il cask scarica l'app gia' compilata dall'ultima release, la mette in `/Applications`, collega `xeneon-ai-dashboard-hook` nel `bin` di Homebrew e installa e carica il LaunchAgent (come `scripts/install.sh`). `brew trust` serve una volta sola: Homebrew non carica i cask di tap di terzi finche' non li segni come fidati. L'app ha solo la firma ad-hoc: il cask le toglie l'attributo di quarantena, altrimenti Gatekeeper la blocca.

`xeneon-ai-dashboard-hook setup` collega la dashboard a Claude Code, a Codex e ad Antigravity: mostra le modifiche a `~/.claude/settings.json`, `~/.codex/hooks.json` e `~/.gemini/config/hooks.json` e chiede conferma prima di scriverle (vedi [Configurare gli agenti](#configurare-gli-agenti)); poi apri Codex ed esegui `/hooks` per approvare i suoi hook. Il cask non tocca questi file da solo. Il percorso scritto e' quello dentro l'app, che resta lo stesso dopo ogni `brew upgrade`. `xeneon-ai-dashboard-hook install` / `uninstall` funzionano ancora, ma solo per Claude Code e senza mostrare il diff.

### Aggiornare con Homebrew

```sh
brew update
brew upgrade --cask xeneon-ai-dashboard
```

`brew update` scarica il tap, dove ogni rilascio aggiorna il cask; `brew outdated --cask` dice se c'e' una versione nuova. `brew upgrade` chiude l'app, la sostituisce in `/Applications` e la riavvia tramite il LaunchAgent. Non serve rilanciare `xeneon-ai-dashboard-hook setup`: gli hook puntano dentro l'app, un percorso che resta lo stesso tra un aggiornamento e l'altro. Impostazioni, storico e log restano dove sono.

### Disinstallare con Homebrew

**Prima** `xeneon-ai-dashboard-hook teardown`, poi `brew uninstall --cask xeneon-ai-dashboard`. Con `--zap` cancella anche storico e log. Se salti il teardown Claude Code, Codex e Antigravity continuano a funzionare: gli hook non fanno nulla (quelli di Antigravity rispondono solo `{"decision":"allow"}` a `PreToolUse` e `{}` agli altri eventi), ma la status line resta vuota invece di tornare alla tua.

Tieni una copia sola: un'installazione fatta con `scripts/install.sh` (app in `~/Applications`) va rimossa con `scripts/uninstall.sh` prima di installare con Homebrew (app in `/Applications`), e una fatta con Homebrew va rimossa come sopra prima di usare `scripts/install.sh`. Le due usano lo stesso LaunchAgent (`com.maurosala.xeneon-ai-dashboard`) e si contenderebbero l'avvio.

## Chiedere la quota residua

Qualsiasi agente o script puo' chiedere quanto resta della quota di ogni provider:

```sh
xeneon-ai-dashboard-hook quota
xeneon-ai-dashboard-hook quota --json
xeneon-ai-dashboard-hook quota --provider codex --json
```

```text
claude  (anthropicAPI, read 2 min ago)
  5h  87% left  resets 18:29
  7d  66% left  resets Wed 00:59
antigravity  (antigravityCLI, read 29 s ago)
  5h  100% left  resets 19:27
  7d  81.6% left  resets Thu 10:27
  Gemini Models          5h 100% left · 7d 81.6% left
  Claude and GPT models  5h 100% left (not used yet) · 7d 100% left (not used yet)
```

Con `--json` ogni provider ha `provider`, `source`, `observedAt`, `ageSeconds`, `sourcesDisagree`, `fiveHour`, `weekly` e `groups` (i gruppi di modelli di Antigravity); ogni finestra ha uno `status` e, quando li ha, `remainingPercent`, `usedPercent` e `resetsAt` (ISO 8601, UTC). `status` vale `official` (lettura recente), `estimated` (piu' vecchia di 30 minuti, mostrata con "~"), `notYetUsed` (tutta disponibile), `resetSinceObserved` (la finestra si e' azzerata dopo la lettura), `notOffered` (il piano non ha quella finestra: un piano Codex con il solo limite settimanale; nel testo `no limit on this plan`) o `unavailable` (nessun dato).

Il comando legge le quote già salvate nel database della dashboard in sola lettura. `ageSeconds` indica l'età della lettura. La CLI considera tutte le fonti archiviate e tutti i provider richiesti. Se disattivi “Read Limits from Anthropic”, la scheda Claude esclude quella fonte, mentre il comando può ancora scegliere una lettura Anthropic già salvata. Codici di uscita: `0` con risultato, `1` se non c'è ancora una lettura utilizzabile (stdout vuoto, messaggio su stderr), `2` per argomenti sbagliati.

Con Homebrew il comando e' nel PATH. Dopo `scripts/install.sh` sta dentro l'app: `~/Applications/XeneonAIDashboard.app/Contents/Resources/bin/xeneon-ai-dashboard-hook`.

## Installare dal sorgente

```sh
scripts/install.sh
```

Lo script, nell'ordine:

1. compila (salta con `--no-build`);
2. copia l'app in `~/Applications/XeneonAIDashboard.app`;
3. installa e carica il LaunchAgent `~/Library/LaunchAgents/com.maurosala.xeneon-ai-dashboard.plist` (l'app parte al login; se va in crash riparte, se esci dal menu con "Quit" no);
4. mostra il diff delle modifiche a `~/.claude/settings.json` e chiede conferma prima di applicarle. Se il file cambia mentre aspetta la conferma, lo script rifiuta la modifica e va rilanciato. Senza conferma salta l'integrazione.

Lo script collega solo Claude Code (con `xeneon-ai-dashboard-hook setup --only claude`). Per Codex e Antigravity esegui poi `~/Applications/XeneonAIDashboard.app/Contents/Resources/bin/xeneon-ai-dashboard-hook setup --only codex` (e approva gli hook con `/hooks` in Codex) e `setup --only antigravity`.

Opzioni: `--dry-run` (stampa ogni azione e il diff, non cambia nulla), `--no-build`, `--skip-launchctl`.
Per provare gli script senza toccare il sistema si possono spostare tutte le destinazioni: `XENEON_AI_DASHBOARD_APPS_DIR`, `XENEON_AI_DASHBOARD_LAUNCH_AGENTS_DIR`, `XENEON_AI_DASHBOARD_LOG_FILE`, `XENEON_AI_DASHBOARD_CLAUDE_SETTINGS`, `XENEON_AI_DASHBOARD_CODEX_HOOKS`, `XENEON_AI_DASHBOARD_ANTIGRAVITY_HOOKS`, `XENEON_AI_DASHBOARD_DATA_DIR` (e `XENEON_AI_DASHBOARD_LAUNCHCTL` per usare un launchctl finto).

Al primo avvio l'app importa tutto lo storico dei log (circa un minuto con molti GB di transcript): finche' non ha finito mostra "First import of the logs…". Le sessioni elencate da `claude agents` compaiono subito; statistiche e quote arrivano a import finito (ai riavvii successivi si vedono subito quelle gia' in archivio). Dopo, ogni aggiornamento legge solo le righe nuove.

### Font e licenze

I font stanno in `resources/fonts/` e `scripts/build-app.sh` li copia in `Contents/Resources/Fonts/`: l'app non scarica nulla. Se mancano, l'app scrive su stderr `fonts: bundled fonts unavailable, using system fonts` e usa i font di sistema. Sono Space Grotesk e Space Mono (SIL Open Font License, `OFL-SpaceGrotesk.txt` e `OFL-SpaceMono.txt`) e Ubuntu (Ubuntu Font Licence, `UFL.txt`); i testi delle licenze viaggiano con i file.

## Rilasciare una versione

1. Aggiorna `VERSION` (SemVer `MAJOR.MINOR.PATCH`, senza `v`) e `clientVersion` in [CodexAppServerKeys.swift](Sources/DashboardCore/Constants/CodexAppServerKeys.swift), poi fai il merge su `main`.
2. Crea e invia il tag con lo stesso valore:

   ```sh
   git tag 1.2.3 && git push origin 1.2.3
   ```

Il workflow `Release` (`.github/workflows/release.yml`) controlla che il tag corrisponda a `VERSION` e che sia su `main`, esegue i test, compila l'app, pubblica la release GitHub con `XeneonAIDashboard-<versione>.zip` e aggiorna versione e sha256 in `Casks/xeneon-ai-dashboard.rb` con un commit su `main`. Il workflow `CI` compila e testa ogni push su `main` e ogni pull request.

## Disinstallare

```sh
scripts/uninstall.sh
```

Ripristina `settings.json`, toglie gli hook della dashboard da `hooks.json` di Codex e di Antigravity (con `xeneon-ai-dashboard-hook teardown --only codex` e `--only antigravity`: mostra il diff e chiede conferma; con `--dry-run` mostra solo il diff), scarica e rimuove il LaunchAgent, chiude l'app, la rimuove e chiede se cancellare anche lo storico. Se uno dei due teardown non riesce lo script avvisa, indica come rifarlo a mano, e prosegue. Supporta `--dry-run`, `--skip-launchctl` e gli stessi override. I file di backup `settings.json.xeneon-ai-dashboard.bak` e `hooks.json.xeneon-ai-dashboard.bak` restano dove sono.

**Esegui sempre `scripts/uninstall.sh` prima di cancellare l'app a mano**: `settings.json` e i `hooks.json` di Codex e di Antigravity puntano al binario dentro l'app. Senza l'app quei comandi non fanno nulla (escono con codice 0, senza output; quelli di Antigravity stampano solo la risposta neutra, `{"decision":"allow"}` a `PreToolUse` e `{}` agli altri eventi): gli agenti continuano a funzionare, ma la status line originale non viene piu' mostrata finche' non disinstalli (o non esegui `xeneon-ai-dashboard-hook teardown` da un'altra copia del binario). Le versioni precedenti scrivevano comandi senza questa protezione: rilancia `xeneon-ai-dashboard-hook setup` per aggiornarli (in Codex poi riapprova gli hook con `/hooks`).

La status line originale si ripristina da `original-statusline.json`; se manca o e' illeggibile, da quella salvata in `settings.json.xeneon-ai-dashboard.bak`. Se non c'e' nessuna delle due, la status line della dashboard viene tolta senza sostituirla e lo script stampa un avviso.

## Configurare gli agenti

```sh
xeneon-ai-dashboard-hook setup [--only claude|codex|antigravity] [--dry-run] [--yes]
xeneon-ai-dashboard-hook teardown [--only claude|codex|antigravity] [--dry-run] [--yes]
```

`setup` aggiunge gli hook della dashboard, `teardown` li toglie. Per ogni agente, nell'ordine Claude, Codex e Antigravity, il comando mostra il diff del file che cambierebbe (`~/.claude/settings.json`, `~/.codex/hooks.json`, `~/.gemini/config/hooks.json`) e chiede "Apply to <percorso>? [y/N]": `y` o `yes`, maiuscole o minuscole, applicano; qualsiasi altra risposta (o nessuna, e anche `s` o `si`, accettati dalle versioni precedenti) salta quell'agente. Se il file e' gia' a posto stampa "<Nome>: already configured". Il file viene riscritto nel formato della dashboard (chiavi ordinate, rientro di 2 spazi, `"chiave" : valore`): se quello attuale e' scritto in un altro formato, il diff parte dal file gia' riformattato, cosi' mostra solo le modifiche reali, ed e' preceduto da "Note: the file will be reformatted."

- `--only claude|codex|antigravity`: un solo agente;
- `--dry-run`: stampa i diff e non scrive nulla;
- `--yes`: applica senza chiedere.

Prima della prima modifica il file viene copiato una sola volta in `<file>.xeneon-ai-dashboard.bak`; la scrittura e' atomica, segue i symlink e conserva i permessi. Se il file cambia tra il diff e la conferma non viene scritto: rilancia il comando. Un errore su un agente non annulla quelli gia' applicati (codice di uscita 70).

In Codex `setup` aggiunge a `hooks.json` un hook per `SessionStart`, `SessionEnd`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PermissionRequest`, `Stop`, `Interrupt`, `SubagentStart` e `SubagentStop` (comando `xeneon-ai-dashboard-hook hook codex <Evento>`, asincrono con timeout 5 s; `SessionEnd` sincrono con timeout 3 s). Codex esegue solo gli hook approvati: dopo il setup **apri Codex ed esegui `/hooks`** per approvarli. Se l'app viene rimossa i comandi non fanno nulla (escono con codice 0, senza output). `teardown` toglie solo le voci della dashboard; se in `hooks.json` non resta altro, cancella il file (se e' un symlink non lo cancella: scrive `{}` nel file a cui punta). `~/.codex/config.toml` non viene mai toccato.

In Antigravity `setup` aggiunge a `~/.gemini/config/hooks.json` una sola voce, con chiave `xeneon-ai-dashboard`, con un hook per `SessionStart`, `PreInvocation`, `PostInvocation`, `Stop`, `PreToolUse` e `PostToolUse` (comando `xeneon-ai-dashboard-hook hook antigravity <Evento>`, timeout 5 s; `PreToolUse` risponde sempre `{"decision":"allow"}`, non blocca mai uno strumento, gli altri eventi `{}`). Se l'app viene rimossa i comandi escono con codice 0 e danno la stessa risposta, senza registrare nulla. Quel file globale serve l'App, la CLI e l'IDE di Antigravity. Gli hook valgono per le conversazioni nuove, non per quelle gia' aperte. `setup` sostituisce per intero la voce `xeneon-ai-dashboard` (anche con un percorso vecchio) e non tocca nessun'altra chiave; se la voce non e' un oggetto, o il file non e' un oggetto JSON, rifiuta e non scrive. `teardown` toglie solo la chiave `xeneon-ai-dashboard`; se non resta altro cancella il file (se e' un symlink non lo cancella: scrive `{}` nel file a cui punta).

Per Claude `setup` / `teardown` fanno le stesse modifiche di `install` / `uninstall` (descritte sotto), ma mostrando prima il diff.

## Cosa modifica in Claude Code

In `~/.claude/settings.json` (backup una sola volta in `settings.json.xeneon-ai-dashboard.bak`):

- aggiunge un hook per ciascuno di questi 10 eventi: `UserPromptSubmit`, `Stop`, `SessionStart`, `SessionEnd` (sincroni, come prima), `PreToolUse`, `Notification`, `PermissionRequest`, `PostToolUse`, `PostToolUseFailure`, `StopFailure` (asincroni). Comando `xeneon-ai-dashboard-hook hook <Evento>`, timeout 5 s, esce sempre con codice 0;
- gli hook asincroni (`"async": true`) non rallentano mai Claude Code e non possono decidere nulla: niente permessi, blocchi o riscritture. `PostToolUse` e `PostToolUseFailure` usano il matcher `AskUserQuestion|ExitPlanMode` (solo domande e piani); gli altri non hanno matcher. Poiche' Claude Code non applica il timeout agli hook asincroni, il relay si ferma da solo dopo 2 s;
- chi aveva gia' installato la versione precedente viene aggiornato sul posto: `PreToolUse` e `Notification` diventano asincroni, i 4 eventi nuovi si aggiungono, nessun duplicato e le voci di altri non vengono toccate;
- incapsula la status line: `xeneon-ai-dashboard-hook statusline` salva i limiti e poi esegue il comando originale, restituendo lo stesso output. Il comando originale e' conservato nella cartella dati (`original-statusline.json`);
- i comandi sono protetti: se l'app viene rimossa senza disinstallare non fanno nulla (escono con codice 0, senza output) e Claude Code continua a funzionare, con la status line vuota;
- non rimuove ne' sostituisce nulla di quello che c'e'; la disinstallazione toglie solo le voci dell'app e ripristina la status line originale.

`~/.codex/config.toml` non viene toccato e `~/.codex/hooks.json` cambia solo con `setup` / `teardown` (anche quello lanciato da `scripts/uninstall.sh`); `~/.claude/projects` e `~/.codex/sessions` sono letti in sola lettura.

## Dove stanno i dati

`~/Library/Application Support/XeneonAIDashboard/`:

- `dashboard.sqlite` storico dei token, piu' 24 ore di campioni di quota (solo provider, finestra, percentuale e ora) per il BURN
- `hook-events.jsonl` eventi ricevuti dagli hook (ruotato a 5 MB in `.1`)
- `hook-events.jsonl.lock` file vuoto usato per coordinare le scritture con la rotazione del registro
- `claude-limits.json` ultimi limiti letti dalla status line
- `sessions.json` stato delle sessioni recenti (cosi' una richiesta di permesso resta visibile dopo un riavvio dell'app)
- `original-statusline.json` status line originale (solo mentre l'integrazione e' attiva): **serve alla disinstallazione**
- `requests.sock` socket locale da cui l'app riceve il testo delle richieste di Claude (solo mentre l'app e' aperta, nessun dato su disco)

Log dell'app: `~/Library/Logs/XeneonAIDashboard.log`.

## Modalita'

Si sceglie dal menu, dalle Impostazioni ("Window": Edge / Standard / Floating) o dal pulsante in alto a destra della dashboard.

- **Edge**: senza bordi a tutto schermo sullo schermo che contiene `XENEON EDGE` nel nome o ha 2560x720 pixel. E' la predefinita se l'Edge e' collegato; se l'Edge si scollega la finestra passa a Standard e ci torna quando lo ricolleghi.
- **Standard**: finestra normale ridimensionabile su qualsiasi schermo, con posizione ricordata. Usata se l'Edge manca all'avvio. Se l'Edge viene collegato dopo non c'e' nessun salto automatico: si cambia dal menu.
- **Floating**: come Standard, ma resta sopra le altre finestre senza rubare il focus. Non implica "Su tutte le Scrivanie"; a tutto schermo smette di galleggiare e riprende all'uscita.
- **Full Screen**: da Standard o Floating, con il pulsante verde o con "Full Screen" (⌃⌘F) nel menu; la stessa voce la riporta in finestra. Il layout si adatta alla nuova misura. Con `Translucent`, a tutto schermo dietro c'e' il nero della Scrivania dedicata. Se da tutto schermo si passa alla modalita' Edge, la finestra prima esce dal tutto schermo e poi va sull'Edge. La modalita' Edge resta una striscia senza bordi.

Se lo schermo di una finestra sparisce, la finestra viene spostata su uno schermo disponibile.

Il layout segue la misura: **largo** (quote, sessioni e dettaglio affiancati al 25/50/25 sotto la barra in alto), **medio** (quote e sessioni; il dettaglio si apre sopra le sessioni toccando una riga) e **stretto** (una colonna; il dettaglio a tutta altezza con "‹ Sessions" per tornare). Ogni zona scorre per conto suo. Il pulsante del grafico (STATISTICS) è un interruttore: un clic mostra le statistiche, un secondo clic nello stesso punto torna alle sessioni. Un clic su una riga fissa il dettaglio su quella sessione (la riga si contorna); per tornare a seguire da solo la richiesta più urgente: nel layout largo un secondo clic sulla riga fissata, nei layout medio e stretto la chiusura del dettaglio (✕ o "‹ Sessions"). Nei layout medio e stretto un clic su una riga apre sempre il dettaglio su quella sessione. Un clic su una scheda quota mostra solo le sessioni di quel provider: la scheda si illumina nel colore del provider e l'intestazione delle sessioni aggiunge "ONLY CLAUDE", con i conteggi della lista filtrata. Un secondo clic sulla stessa scheda, o sull'etichetta, le mostra di nuovo tutte; un clic su un'altra scheda passa a quel provider. Il filtro non viene salvato, e la barra in alto, il ticker e il dettaglio restano su tutte le sessioni, cosi' una richiesta di un altro provider resta in evidenza.

## Room

Premi **ROOM** nella barra superiore per passare dalla lista alla stanza. Le quote restano a sinistra. Seleziona una scheda per filtrare le sessioni. Claude ha la volpe, Codex il robot e Antigravity il pilota. Gli avatar sono fissi.

Il menu con l’orologio accanto a **ROOM** nella barra superiore imposta dopo quanti minuti nascondere le sessioni inattive, con risposta pronta, in errore o con stato sconosciuto. La soglia predefinita è 30 minuti. Puoi scegliere 15, 30, 60 o 120 minuti. Le sessioni al lavoro, in attesa di input o con un comando in background restano visibili. Room e Stream usano la stessa soglia. Nello Stream le sessioni più vecchie e quelle terminate restano consultabili in `Inactive and ended`. La priorità AUTO resta di 10 minuti. Quando cambi la soglia, la stanza si ridispone subito senza far passare gli avatar dalla porta.

Le nuove sessioni entrano dalla porta a destra. Cambiare filtro mostra le sessioni già aperte senza ripetere l’ingresso. La frequenza dei passi resta costante anche quando gli avatar si riducono per fare spazio. Gli avatar in Idle e in Error restano fermi. In Working le pause durano 2–5 secondi, per gli altri avatar in movimento durano il doppio (4–10 secondi). Durante il cammino possono incrociarsi. Si fermano nel punto raggiunto, anche se si sovrappongono. Gli avatar in Idle mostrano «z z z», quelli in Error un teschietto. Quando serve una risposta o un’approvazione, l’avatar si ferma sul posto e il fumetto resta visibile sopra la testa fino alla fine dell’attesa. Premi il fumetto o il personaggio per leggere i dettagli e rispondi nell’app del provider. Una risposta pronta lascia il personaggio nella stanza. Quando il processo termina o la sessione scompare, il personaggio esce dalla porta. Il cane indica un comando in background rilevato da Claude. Con Still o Riduci movimento le transizioni sono immediate.

## Supervisione

Il pannello di destra ("DETAIL") segue da solo la sessione che merita attenzione, oppure resta su quella che hai scelto tu.

- **AUTO**: in alto a destra del pannello compare `AUTO · SUPERVISING`, e la riga mostrata nell'elenco e' contornata e segnata con ◉. Le priorita':
  1. una richiesta (`Waiting for approval` / `Waiting for answer`): sempre la piu' vecchia;
  2. un errore degli ultimi 10 minuti;
  3. una risposta pronta degli ultimi 10 minuti;
  4. una sessione al lavoro.

  Il pannello non salta tra sessioni di pari priorita' e non cambia quando una sessione al lavoro cambia strumento. Una risposta pronta perde la precedenza su una sessione al lavoro dopo 10 minuti, anche senza nuovi eventi. Senza nulla di tutto questo mostra il riepilogo (`SYSTEM OPERATIONAL`).
- **MANUAL**: toccare una riga (dell'elenco o di "Recent activity") fissa il pannello su quella sessione. Al posto dell'indicatore compare il pulsante `SHOW MOST URGENT`, che torna in AUTO. Il secondo tocco sulla riga fissata (layout largo) e la chiusura del dettaglio (✕ o "‹ Sessions") tornano anch'essi in AUTO.
- **Richieste non viste**: se arriva una richiesta mentre sei in MANUAL, o con il dettaglio chiuso nei layout medio e stretto, la riga prende l'etichetta `NEW`, il conteggio `N NEEDS YOU` in alto si contorna di giallo e `SHOW MOST URGENT` diventa giallo. Tutto si spegne alla scelta successiva: le richieste visibili in quel momento contano come viste, quelle comparse dopo no. Con `Live` l'etichetta `NEW` si illumina una sola volta per richiesta, anche se la riga viene ridisegnata.
- **Elenco**: richieste, poi `ERRORS` (errori inclusi dal filtro della Room), risposte pronte, sessioni al lavoro, sessioni visibili in Idle o con stato sconosciuto e "Inactive and ended". Dentro ogni gruppo l'ordine non cambia quando cambia lo strumento.
- **Barra in alto**: il nome del Mac e le pillole `N WORKING` (ciano), `N NEEDS YOU` (ambra, in evidenza se maggiore di 0), `N READY` (verde) e `N ERRORS` (corallo, solo se ci sono errori inclusi dal filtro della Room); a destra il carico del Mac (`CPU 23% · MEM 41%`: quota di processore occupata e pressione della memoria, ambra o rosso sotto carico, letti ogni 2 secondi solo mentre la dashboard e' visibile, nascosti se la barra e' troppo stretta), STATISTICS, le impostazioni e la modalita' della finestra.
- **Recent activity**: sotto l'elenco, il registro degli eventi (richieste, risposte pronte, inizio del lavoro, cambi di strumento piu' tenui, errori con la categoria, fine delle sessioni), dal piu' recente, al massimo 200. Aperto, occupa tutta l'altezza che l'elenco lascia libera e scorre se gli eventi sono di piu'. Nel layout largo, se l'elenco lascia spazio, e' aperto; negli altri casi parte chiuso. La scelta di aprirlo o chiuderlo resta salvata. Un tocco su una riga fissa il dettaglio su quella sessione, se esiste ancora.
- **Ticker in basso**: gli ultimi 10 eventi principali (`14:05 // CLAUDE NEEDS YOU // 14:04 // CODEX ANSWER READY …`), ognuno nel colore del suo stato (ambra chi aspetta te, verde le risposte pronte, ciano il lavoro, corallo gli errori); a destra `● SYNCED` o `● STALE · <PROVIDER>`. Senza eventi mostra i conteggi (`2 WORKING // 1 NEEDS YOU // 3 READY`). Con `Still` o "Riduci movimento" non scorre: mostra gli eventi piu' recenti che entrano nella larghezza.
- **Dettaglio di una richiesta**: `NEEDS YOU · WAITING FOR APPROVAL` (o `WAITING FOR ANSWER`) con il tempo di attesa, il motivo, la domanda, il piano o il comando quando ci sono (strumento e comando in riquadri bordati d'ambra) e la cartella. Nessun pulsante approva, risponde o apre la sessione: la dashboard osserva soltanto, e alla sessione si va dall'app in cui gira.
- **Dettaglio di una sessione al lavoro**: durata, ultima operazione ("Last operation"), `Session tokens today` (solo se la sessione ha token oggi) e `RECENT ACTIVITY` con i suoi ultimi 5 eventi. Pid, percorso completo e stato del processo stanno in `TECHNICAL`, chiusa di default; la scelta resta salvata.
- **Risposta pronta**: l'ora del completamento ("Completed"). Nessuna anteprima della risposta: si legge nell'app della sessione.
- **Errore**: la categoria (per esempio "Usage limit reached"), quando Claude la manda, e l'ora ("Failed").
- Anche le risposte pronte e gli errori mostrano `Session tokens today` (se ci sono token oggi), `RECENT ACTIVITY` con gli ultimi 5 eventi della sessione e `TECHNICAL`, come una sessione al lavoro.
- **Riepilogo (`SYSTEM OPERATIONAL`)**: i conteggi di sessioni al lavoro, pronte e inattive (lo stesso numero di "Inactive and ended (N)" nell'elenco, sessioni terminate comprese); le fonti con un problema, con lo stesso testo della scheda quota (per esempio "agy CLI not found", oppure "data not updated: timeout" per una lettura fallita), oppure "All sources connected"; i token di oggi di questo Mac ("This Mac today"); gli ultimi 5 cambi di stato (i cambi di strumento restano nel dettaglio della sessione). Le statistiche restano sul pulsante STATISTICS.
- **Riepilogo `ATTENTION REQUIRED`**: lo stesso riepilogo quando ci sono richieste o errori inclusi dal filtro della Room (in MANUAL, o con la supervisione spenta). Il titolo diventa giallo e i conteggi iniziano con `N NEEDS YOU` (giallo) e `N ERRORS` (corallo).
- **Quote e token**: la zona a sinistra si chiama `ACCOUNT QUOTA` perche' mostra la quota degli account; "This Mac today" (statistiche e riepilogo) e' l'uso di questo Mac; `Session tokens today` (dettaglio) quello della sessione. L'occupazione del contesto non e' mostrata.
- **Impostazione**: in Settings…, sezione `Supervision`, la spunta `Follow the most urgent session automatically` (attiva di default). Spenta, l'app parte sul riepilogo (`SYSTEM OPERATIONAL`, o `ATTENTION REQUIRED` se c'e' qualcosa in attesa) e non entra mai in AUTO: `SHOW MOST URGENT` fissa la sessione piu' urgente (la richiesta piu' vecchia, poi l'errore piu' vecchio), e se la sessione fissata sparisce torna al riepilogo.

Un provider nascosto ("Show …" spento) non compare in nessuna di queste parti: ne' nelle priorita', ne' tra le richieste non viste, ne' nel registro o nel ticker.

## Menu nella barra

- Modalita' (Edge / Standard / Floating), con la corrente spuntata; Edge solo se e' collegato
- Show Window
- Full Screen (⌃⌘F), solo in Standard e Floating
- Keep Displays Awake (attiva/sospende il blocco dello spegnimento schermo)
- Refresh Now. Rilegge le fonti locali e anticipa le letture di Claude, Codex e Antigravity quando le impostazioni e gli intervalli di attesa lo consentono. Gli esiti sono in Settings… → Integrations.
- Read Limits from Anthropic (attiva/disattiva la lettura dei limiti e il rinnovo del token di Claude Code, vedi Privacy), con sotto lo stato della lettura, che inizia con `Anthropic limits:`:
  - `updated at 09:05` (oppure `updated yesterday at 23:59`, `updated on 30/11 at 14:07` se non e' di oggi);
  - `waiting…` prima della prima lettura, `off` con la spunta tolta;
  - `Claude Code token not found`, `` token expired, run `claude` to renew it `` o `` access denied, run `claude` to renew the login ``: avvia `claude` per rinnovare il login;
  - `` login expired, run `claude` in Terminal and log in ``: Anthropic ha rifiutato il rinnovo automatico del token (vedi Privacy);
  - `` token renewed but not saved, run `claude` in Terminal and log in ``: i limiti si aggiornano con un token rinnovato che la dashboard tiene solo in memoria, perche' non e' riuscita a salvarlo nel Portachiavi (vedi Privacy);
  - `cannot save the renewed token in the Keychain`: la voce del Portachiavi non si puo' riscrivere, quindi il token non viene rinnovato (vedi Privacy);
  - `network unavailable, retrying` (rete assente, server occupato o troppe richieste) e `unrecognized response`.

  Se una lettura fallisce dopo una riuscita compare una seconda riga, `Last update at ...`, cosi' si vede quanto sono vecchi i limiti mostrati. Dopo il risveglio dal riposo l'app aspetta 5 secondi prima di leggere, e se la rete non e' ancora pronta riprova una volta dopo 30 secondi.
- Settings… (⌘,): aspetto, modalita' della finestra, provider mostrati (vedi Impostazioni di aspetto), limiti Anthropic (la stessa spunta del menu, con il rinnovo del token spiegato) e supervisione (vedi Supervisione)
- Quit

Le scorciatoie ⌃⌘F e ⌘, funzionano anche a menu chiuso, mentre la finestra della dashboard o delle impostazioni e' in primo piano.

## Impostazioni di aspetto

"Settings…" nel menu apre una piccola finestra con l'aspetto della dashboard, la modalita' della finestra e i provider mostrati. Le scelte valgono subito, in ogni modalita', e restano salvate nelle preferenze dell'app.

- **Background**: `Solid` (predefinito) o `Translucent`. `Translucent` lascia vedere cio' che c'e' dietro, come il profilo "Pro" del Terminale; griglia, testi e pannelli restano pieni.
- **Opacity**: da 30% a 100% (predefinito 80%), quanto e' scuro il fondo semitrasparente; "Full Opacity" la riporta al 100%. Attiva solo con `Translucent`.
- **Blur**: attiva di default, sfoca cio' che sta dietro la finestra. Spenta, resta solo il fondo traslucido, che per leggibilita' non scende sotto il 60% di opacita' (la finestra lo ricorda con una nota). Attiva solo con `Translucent`.
- **Animations**: `Live` (predefinito) o `Still`. `Still` ferma ogni movimento.
  - Il fondo, la griglia, i pannelli e il grafico sono sempre fermi.
  - Con `Live` si muovono solo due cose in modo continuo: la pulsazione dei pallini `WAITING` e `WORKING` (con l'alone ambra delle righe che aspettano te) e il ticker in basso. Le muove Core Animation, non SwiftUI: l'app non ridisegna nulla a ogni fotogramma. L'app chiede 20 fotogrammi al secondo, ma macOS puo' non rispettarlo.
  - Con `Live` i cambiamenti (una riga che cambia stato, il valore di un anello, il dettaglio che passa a un'altra sessione, una richiesta appena arrivata che si illumina una volta) hanno una transizione di 0,2 s; l'aggiornamento ogni 5 s non anima nulla se non cambia un valore.
  - `Still` e "Riduci movimento" di macOS fermano tutto: le animazioni continue, le transizioni e l'illuminazione delle richieste appena arrivate. Le animazioni continue si fermano anche con la finestra coperta o nascosta e con gli schermi spenti.
  - Consumo misurato (build release, finestra Standard visibile, una richiesta in attesa, `top` ogni 5 s): circa 0,4% di CPU per l'app sia con `Live` sia con `Still` (obiettivo: sotto il 5%). Con `Live` il lavoro dei fotogrammi passa al WindowServer di macOS, che compone la finestra: nelle stesse prove consumava 15–20 punti in piu' che con `Still`. Su un Mac sempre acceso `Still` resta la scelta piu' leggera.
  - Costo complessivo con la finestra visibile: app circa 0,4%; letture di `claude agents` ogni 2 s circa il 3,5% di un core, nei processi figli (circa 0,07 s di CPU a lettura, non contati nello 0,4% dell'app); WindowServer 15–20 punti in piu' con `Live`.
  - Quote di Codex: l'app tiene aperto un proprio processo `codex app-server` (circa 75 MB di memoria residente, CPU quasi zero tra una lettura e l'altra), interrogato ogni 60 s con la finestra visibile e ogni 300 s nascosta. Con gli schermi spenti il processo viene chiuso e riparte al risveglio; se Codex non e' installato non parte nulla.

Accessibilita': "Riduci trasparenza" di macOS rende i pannelli opachi (senza cambiare la preferenza salvata), "Aumenta contrasto" rinforza bordi e testi.

## Integrazioni e notifiche

In Settings… → Integrations, espandi un provider per vedere l'esito e l'ora del controllo della CLI, l'ultimo hook osservato e l'ora della lettura di quota selezionata. Se in archivio non c'è un hook recente da mostrare, la sezione indica il comando di configurazione. Il pulsante Refresh Now avvia lo stesso aggiornamento del menu.

In Settings… → Supervision, attiva “Notify me of new requests when the dashboard is hidden” e autorizza le notifiche macOS. Una nuova richiesta di un provider visibile nelle impostazioni può mostrare una notifica mentre la dashboard è occlusa o chiusa. La notifica contiene il nome del provider e del progetto. Un clic riporta in primo piano la dashboard. L'opzione parte disattivata.

## Privacy

Tutto resta sul Mac, con tre eccezioni.

**Anthropic.** L'app contatta solo due indirizzi di Anthropic, sempre in HTTPS: `api.anthropic.com` per i limiti e `platform.claude.com` per rinnovare il login. Ogni 5 minuti, e quando una sessione Claude chiude un turno (al massimo una volta al minuto, mai mentre rallenta dopo un errore), fa una richiesta GET a `api.anthropic.com` per leggere i tuoi limiti (5 ore e settimana), usando il token di Claude Code, letto dal Portachiavi a ogni richiesta. **Rinnovo del token:** quando il token di Claude Code e' scaduto, o scade entro 5 minuti, e serve per leggere i limiti, la dashboard lo rinnova da sola come fa Claude Code: rilegge la voce del Portachiavi (se nel frattempo `claude` l'ha gia' rinnovata usa quella), controlla prima di tutto di poterla riscrivere (account della voce leggibile, dimensione che `security` accetta: se no il menu dice `cannot save the renewed token in the Keychain` e non invia nulla, cosi' il refresh token non viene consumato), invia il refresh token con una richiesta POST a `platform.claude.com`, riscrive nella voce "Claude Code-credentials" solo il nuovo token, il nuovo refresh token e la nuova scadenza (tutto il resto resta com'e') con `security`, e rilegge la voce per controllare che il salvataggio sia riuscito. Se Anthropic ha gia' dato il nuovo token ma il salvataggio non riesce, il vecchio refresh token non vale piu': la dashboard usa allora il nuovo token tenendolo solo in memoria fino alla chiusura (mai su disco), il menu dice `` token renewed but not saved, run `claude` in Terminal and log in ``, e il rinnovo successivo usa il refresh token in memoria, mai quello vecchio, finche' la voce del Portachiavi non cambia. Un rinnovo alla volta; dopo un errore riprova non prima di 15 minuti (subito dopo il risveglio dal riposo); se Anthropic rifiuta il rinnovo il menu dice `` login expired, run `claude` in Terminal and log in `` e l'app non riprova finche' la voce non cambia. In caso di errore non scrive mai nel Portachiavi. Token e refresh token stanno solo nella voce del Portachiavi (e, nel caso del token non salvato, nella memoria dell'app): mai in file, log o variabili d'ambiente. Per scrivere la voce l'app fa come Claude Code: se la voce sta in una riga di `security -i` (al massimo 4096 byte) la passa sullo standard input; se e' piu' lunga (succede quando la voce contiene anche gli accessi MCP, `mcpOAuth`) la passa, in esadecimale, come argomento di un singolo processo `security add-generic-password` di breve durata, avviato senza shell e con l'ambiente vuoto, scelta approvata da Mauro: per quei pochi istanti il valore e' visibile negli argomenti del processo agli altri programmi dello stesso utente, come quando lo scrive Claude Code. I redirect non vengono seguiti (il token non puo' finire su un altro indirizzo) e viene accettata solo una risposta dall'indirizzo chiamato; la sessione di rete e' effimera, senza cache ne' cookie su disco. Per disattivare lettura e rinnovo togli la spunta a "Read Limits from Anthropic" nel menu o nelle Impostazioni: da quel momento l'app non legge il Portachiavi, non rinnova il token e non fa richieste ad Anthropic.

**OpenAI (Codex).** Per leggere le quote di Codex l'app avvia un proprio `codex app-server`, che contatta OpenAI con l'accesso gia' fatto in Codex: ogni 60 s con la finestra visibile, ogni 300 s nascosta, nessuna lettura con gli schermi spenti. L'app non legge ne' salva le credenziali di Codex, non chiede mai di rinnovarle e usa solo la lettura dell'account e dei limiti (mai sessioni o richieste al modello). Se Codex non e' installato non parte nulla.

**Google (Antigravity).** Per leggere le quote l'app esegue `agy usage --json`, che contatta Google con l'accesso gia' fatto in Antigravity per leggere la quota dell'account: ogni 60 s con la finestra visibile, ogni 300 s nascosta, nessuna lettura con gli schermi spenti. Non invia mai un prompt ne' una richiesta al modello. Se `agy` non e' installata non parte nulla.

**Titoli delle sessioni (letture locali).** Il titolo di una riga e' il nome dato dal provider, poi la cartella del progetto, poi "Conversation" con le ultime sei cifre esadecimali dell'id (trattini esclusi). Per Codex l'app chiede al proprio `codex app-server`, solo mentre e' gia' avviato per le quote, il nome del thread (`thread/read` senza turni): legge solo `name`, mai l'anteprima ne' il primo messaggio. Se il thread non ha ancora un nome lo richiede alle letture successive, al massimo 5 volte e per 10 minuti dalla prima volta che vede la sessione; dopo 2 scambi falliti smette. Per Antigravity legge in sola lettura `~/.gemini/antigravity/conversation_summaries.db` (non documentato): solo `conversation_id`, `title`, `nesting_depth` e `parent_conversation_id` delle conversazioni gia' viste (una conversazione ancora senza titolo viene riletta al massimo ogni 45 secondi, per 10 minuti), mai `preview`, `raw_summary` o l'indice di ricerca. Il database viene letto senza mai scriverci: nessun byte cambia, nemmeno nei file `-wal` e `-shm`, e non viene creato alcun file in quella cartella. Le conversazioni dei subagent di Antigravity non compaiono come righe ne' nei conteggi. I titoli restano in memoria, non su disco.

Nient'altro lascia il Mac. `hook-events.jsonl` conserva solo i campi che servono alla dashboard: `session_id`, `cwd` (cartella del progetto), nome dell'evento, nome dello strumento (`tool_name`), messaggio e tipo delle notifiche (il messaggio e' registrato com'e', compresi quelli delle richieste MCP di elicitation), `agent_id` dei subagent, e per Codex `turn_id`, `source` (come e' partita la sessione) e `agent_type`, piu' l'orario. **Mai il testo dei prompt, l'input o l'output degli strumenti** (comandi, file, contenuti), ne' le risposte del modello, il percorso del transcript o il motivo (`reason`) delle richieste di permesso. Per Antigravity una riga conserva solo `conversationId`, nome dell'evento, `cwd`, `workspacePaths`, `modelName`, `stepIdx`, `invocationNum`, `fullyIdle`, `terminationReason`, `continuationActive`, di uno strumento solo `id` e nome, e la superficie derivata (`app`, `cli`, `ide`, oppure `unknown` se il percorso del transcript non e' riconosciuto): **mai** `lastUserInput`, gli argomenti degli strumenti (`toolCall.args`), `transcriptPath`, `artifactDirectoryPath` ne' `error`. Viene ruotato a 5 MB (resta un solo file `.1`).

**Testo delle richieste (Claude).** Le domande e le opzioni, i piani, il comando o il percorso di una richiesta di permesso, i messaggi delle notifiche e i dettagli degli errori dell'API servono al dettaglio. Il relay degli hook li manda all'app, un oggetto per connessione, sul socket locale `requests.sock` nella cartella dati: il socket e' accessibile solo al proprietario (permessi `0600`, la cartella dati viene resa `0700` all'avvio) e l'app accetta solo processi dello stesso utente. L'app li tiene solo in memoria, e li dimentica appena la sessione va avanti o l'app si chiude. Domande, opzioni, piani, comandi e dettagli degli errori non finiscono mai in un file (`hook-events.jsonl`, `sessions.json`, il database o altro) ne' nei log; se l'app non e' aperta il relay li scarta. Il messaggio di una notifica fa eccezione: come prima di questa versione, `hook-events.jsonl` lo registra comunque nella riga dell'evento `Notification` (vedi sopra).

**Registro degli eventi.** "Recent activity" e il ticker tengono per ogni evento solo provider, sessione, progetto, tipo di stato, nome dello strumento, categoria dell'errore, ora e fonte (`HOOKS` o `CLAUDE AGENTS`): mai il testo di richieste, prompt, messaggi o risposte. Il registro sta solo in memoria e non viene mai scritto su disco.

Per cancellare gli eventi salvati, rimuovi `hook-events.jsonl` e `hook-events.jsonl.1` dalla cartella dati e conserva il file di lock. **Non cancellare l'intera cartella dati mentre l'integrazione e' installata**: contiene `original-statusline.json`, che serve a ripristinare la status line. Per togliere tutto usa `scripts/uninstall.sh`, che alla fine chiede se cancellare anche lo storico.

## Fonti delle quote

La zona `ACCOUNT QUOTA` ha una scheda per provider. Ogni scheda mostra la quota **residua** ("REMAINING 38%") e in alto a destra l'ora dell'ultima lettura: "14:47" se e' di oggi, "yesterday 23:40", oppure "30/11 14:07"; senza nessuna lettura non c'e' l'ora. ⇄ in fondo a destra della riga `ACCOUNT QUOTA` porta nell'anello di tutte le schede insieme l'altra finestra (5 ore o 7 giorni); una scheda con la lettura di una sola finestra continua a mostrare quella. Le letture vengono dalle sessioni (status line di Claude, rollout di Codex), dall'endpoint Anthropic (non documentato, se attivo), dall'app server di Codex o dalla CLI `agy` di Antigravity.

Le letture restano separate per fonte, mai mescolate. Una lettura fresca dal provider (da Anthropic, se attiva, dall'app server Codex o dalla CLI `agy` di Antigravity, entro 30 minuti) vince sempre su quelle ricavate dalle sessioni (status line di Claude, rollout di Codex); altrimenti si mostra la lettura piu' recente, anche una dal provider ormai vecchia. Se le fonti differiscono di oltre 5 punti la scheda dice "sources disagree". Una finestra il cui reset e' gia' passato mostra "awaiting update" senza percentuale. Una finestra mai usata (Antigravity indica un reset al 1970) mostra il residuo, 100%, con "not yet used".

## Risoluzione problemi

- L'app non parte al login: controlla `~/Library/Logs/XeneonAIDashboard.log` e `launchctl print gui/$UID/com.maurosala.xeneon-ai-dashboard`.
- Verificare l'aspetto senza schermo: `dist/XeneonAIDashboard.app/Contents/MacOS/XeneonAIDashboard --render-preview <cartella>` salva le anteprime JPEG elencate in Schermate (animazioni ferme su una fase fissa, quindi riproducibili). Non scrive nelle preferenze dell'app.
- Claude Code non aggiorna la dashboard: verifica che `settings.json` contenga le voci `xeneon-ai-dashboard-hook` e che il percorso esista ancora (dopo aver spostato l'app rilancia `xeneon-ai-dashboard-hook setup` dalla nuova posizione: aggiorna il percorso in `settings.json`, in `~/.codex/hooks.json` di Codex e in `~/.gemini/config/hooks.json` di Antigravity).

## Verifica manuale

La suite `swift test` verifica il Core, la CLI, l'ingestione dagli hook, le azioni del pannello, il rendering e il ciclo di polling con processi di prova. Dopo la build, `python3 scripts/ci-smoke.py` verifica lo ZIP, le anteprime e l'installer in directory temporanee. Esegui i controlli sotto per verificare le interazioni reali con finestre, schermi, notifiche e account.

| Test | Cosa fare | Atteso |
|---|---|---|
| F | `Background` `Solid` e poi `Translucent` | Supervisione, registro e ticker funzionano allo stesso modo nei due casi |
| G | Muovere `Opacity`, chiudere e riaprire l'app; spegnere `Blur` | Applicata subito, ricordata al riavvio; senza sfocatura non scende sotto il 60% |
| H | Accendere e spegnere `Blur`, chiudere e riaprire l'app | Testi leggibili, nessun rallentamento visibile, scelta ricordata |
| I | `Animations` `Live` e poi `Still` (anche con "Riduci movimento") | Con `Still` niente pulsazione e ticker fermo, nessuna transizione; righe, conteggi, NEW e dettaglio si aggiornano comunque |
| J | Modalita' Standard: ridimensionare tra layout largo, medio e stretto | Layout corretto a ogni misura; AUTO, MANUAL e `SHOW MOST URGENT` funzionano; il dettaglio si apre e chiude con ✕ / "‹ Sessions" |
| K | Modalita' Floating | Resta sopra le altre finestre senza rubare il focus; trasparenza come in Standard; tocchi su righe e pulsanti funzionano |
| L | Con lo Xeneon Edge collegato | Riconosciuto; modalita' Edge attiva; occupa tutto lo schermo a 2560 × 720; AUTO/MANUAL funzionano; testi leggibili; scollegandolo la finestra passa a Standard e ricollegandolo torna sull'Edge |
| M | "Read Limits from Anthropic" attiva | Il menu dice `Anthropic limits: updated at …` e la scheda Claude mostra la lettura; un errore compare nel menu. Non forzare un rinnovo del token per provarlo |
| N | "Read Limits from Anthropic" spenta | Il menu dice `Anthropic limits: off`; nessuna richiesta ad `api.anthropic.com` o `platform.claude.com` (per esempio con un monitor di rete); le sessioni Claude continuano ad aggiornarsi |
| Q | Abilitare le notifiche, nascondere la dashboard e generare una richiesta | Una notifica con provider e progetto. Il clic riporta la finestra in primo piano. Una richiesta nuova con la dashboard visibile non notifica |
| R | Avviare una sessione per ciascun provider configurato e usare Refresh Now | In Integrations l'ultimo hook avanza e il controllo della CLI riporta l'esito. La quota selezionata avanza quando il servizio restituisce una lettura nuova |
| S | Con la finestra Standard in primo piano, usare ⌘, e ⌃⌘F. Provare Tab e VoiceOver sulla barra e sulle righe | Le scorciatoie aprono le impostazioni e alternano la modalità a tutto schermo. I controlli focalizzati hanno un nome e si possono attivare |

In ciascuna delle tre modalita' (Edge, Standard, Floating):
- con una sessione al lavoro, una nuova richiesta porta il dettaglio su di lei (`AUTO · SUPERVISING`);
- toccando un'altra riga il dettaglio resta li' e compare `SHOW MOST URGENT`; una nuova richiesta prende `NEW`, contorna `N NEEDS YOU` e colora di giallo il pulsante;
- `SHOW MOST URGENT` torna in AUTO sulla richiesta piu' vecchia;
- con la spunta `Follow the most urgent session automatically` spenta, l'app parte sul riepilogo (`SYSTEM OPERATIONAL`, o `ATTENTION REQUIRED` con richieste o errori) e il pulsante fissa la sessione senza tornare in AUTO.

## Limiti noti

- Antigravity: le richieste di permesso non sono rilevate (solo `ask_question` fa attendere una domanda); gli stati di accesso e di chiave API non sono distinti dagli errori temporanei; i bucket con solo un conteggio e le finestre diverse da 5 ore e settimana non compaiono; non e' verificato se CLI e IDE condividano la stessa quota. Gli hook valgono per le conversazioni nuove dopo `xeneon-ai-dashboard-hook setup --only antigravity`.
- Codex: le quote mostrano solo il bucket `codex` e le finestre di 5 ore e 7 giorni; gli altri bucket e finestre non compaiono.
- Codex: senza gli hook (`xeneon-ai-dashboard-hook setup --only codex`, poi `/hooks` in Codex) le sessioni vengono solo dai rollout e le richieste di permesso non sono rilevate. Le domande di Codex (`request_user_input`) non passano dagli hook in nessun caso.
- Per le sessioni elencate da `claude agents` lo stato viene da li' e si aggiorna a ogni lettura. Per una sessione nota solo dagli hook, dopo che approvi un permesso la riga resta gialla ("Waiting for approval") finche' lo strumento approvato non finisce e Claude passa allo strumento successivo o si ferma: per un comando lento (test, build) puo' durare minuti.
- Il testo delle richieste di Claude (domande, piani, comandi, messaggi, dettagli degli errori) arriva solo mentre l'app e' aperta e resta solo in memoria: con l'app chiusa, o dopo un riavvio, il dettaglio di una richiesta vista prima mostra solo lo strumento ("Tool: Bash"), o "The content is available in the source app". Le richieste di accesso di rete della sandbox mostrano solo il messaggio della notifica.
- Se un'altra copia dell'app sta gia' ricevendo il testo delle richieste, o il percorso della cartella dati e' troppo lungo per un socket (oltre 103 byte), questa copia funziona senza testo delle richieste e il dettaglio mostra solo lo strumento.
- Una richiesta di permesso o una domanda nota solo dagli hook, senza risposta, passa a *Idle* dopo 12 ore senza eventi di quella sessione.
- L'attivita' dei subagent non chiude un'attesa di permesso della sessione principale.
- I limiti di Claude mostrano "—" e "Not available" se la status line non li fornisce: in quel caso si vedono solo i token effettivi delle ultime 5 ore, mai percentuali stimate.
- BURN di Claude: la linea ha una risoluzione di pochi minuti, perche' l'API dei limiti viene letta ogni 5 minuti e a fine di ogni turno Claude (al massimo una volta al minuto).
- BURN di Antigravity: la linea puo' risultare a gradini; e' il comportamento atteso, da verificare dal vivo.
- Occupazione del contesto: non e' mostrata da nessuna parte, perche' nessuna fonte la fornisce.
- Anteprima della risposta: esclusa per privacy. Per leggerla si va nell'app della sessione.
- Registro degli eventi ("Recent activity" e ticker): sta solo in memoria. All'avvio viene ricostruito dagli ultimi 512 KB del log degli hook (`hook-events.jsonl`, piu' il file ruotato se serve), saltando le righe illeggibili. La ricostruzione parte da zero, quindi per una sessione iniziata prima di quella porzione puo' aggiungere una prima riga (per esempio "Working") che dal vivo non sarebbe comparsa.
- Le sessioni che arrivano solo da `claude agents` non hanno cronologia dopo un riavvio: il registro riparte dal primo cambio osservato. Per le sessioni note anche agli hook, da `claude agents` si registra solo la fine del processo; un evento visto solo da `claude agents` puo' arrivare in ritardo fino all'intervallo di lettura (2 s con la finestra visibile, 15 s nascosta).

## Licenza

[MIT](LICENSE). I font inclusi mantengono le proprie licenze (vedi [Font e licenze](#font-e-licenze)).
