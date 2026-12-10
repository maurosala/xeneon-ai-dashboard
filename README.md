# Edge Agent Dashboard

App nativa per macOS che mostra, su un Corsair Xeneon Edge (o in una finestra su qualsiasi schermo), la console degli agenti di questo Mac: quote residue degli abbonamenti, sessioni che aspettano te o sono al lavoro, dettaglio della richiesta piu' urgente e token degli ultimi 14 giorni.

Provider: **Claude Code**, **Codex** e **Antigravity**. Ognuno si puo' nascondere dalle Impostazioni ("Mostra Claude", "Mostra Codex", "Mostra Antigravity"): nasconderlo filtra schede, righe, conteggi, ticker e dettaglio, ma non ferma la raccolta dei dati.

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

## Capacità

| Provider | Sessioni | Quote | Stato |
|---|---|---|---|
| Claude | da `claude agents --json --all` (ogni 2 s con la finestra visibile, 15 s nascosta, sospeso con gli schermi spenti) piu' gli hook di Claude Code | dalla status line e, se attivata, dall'endpoint Anthropic (non documentato) | pronto. Se `claude agents` fallisce resta l'ultimo elenco, con le righe segnate "dati datati", mai "zero sessioni". Se gli hook sentono la sessione dopo l'ultima lettura riuscita prevale quello che sanno loro (una chiusura la mostra "processo terminato") e la riga non e' piu' segnata; senza letture riuscite per 24 ore le sessioni elencate escono. Le quote mostrano l'ora della lettura. Il dettaglio di una richiesta mostra le domande con le opzioni (`AskUserQuestion`), il piano proposto (`ExitPlanMode`, al massimo 10 righe) e il comando di un permesso ("Comando" per `Bash`, "Richiesta" per gli altri strumenti); una sessione chiusa da un errore dell'API mostra "Errore" con la categoria (per esempio "Limite di utilizzo raggiunto") e i dettagli: parziale, perche' l'evento `StopFailure` non e' ancora stato visto dal vivo |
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

Crea `dist/EdgeDashboard.app` (firma ad-hoc, cartella ignorata da git). La versione si cambia nel file `VERSION`.

L'icona (`resources/AppIcon.icns`) è disegnata in codice da `scripts/generate-icon.swift`; per rigenerarla dopo una modifica: `scripts/make-icon.sh`.

## Installare con Homebrew

```sh
brew tap maurosala/edge-dashboard https://github.com/maurosala/xeneon-ai-dashboard
brew trust maurosala/edge-dashboard
brew install --cask edge-dashboard
edge-dashboard-hook setup
```

Il cask scarica l'app gia' compilata dall'ultima release, la mette in `/Applications`, collega `edge-dashboard-hook` nel `bin` di Homebrew e installa e carica il LaunchAgent (come `scripts/install.sh`). `brew trust` serve una volta sola: Homebrew non carica i cask di tap di terzi finche' non li segni come fidati. L'app ha solo la firma ad-hoc: il cask le toglie l'attributo di quarantena, altrimenti Gatekeeper la blocca.

`edge-dashboard-hook setup` collega la dashboard a Claude Code, a Codex e ad Antigravity: mostra le modifiche a `~/.claude/settings.json`, `~/.codex/hooks.json` e `~/.gemini/config/hooks.json` e chiede conferma prima di scriverle (vedi [Configurare gli agenti](#configurare-gli-agenti)); poi apri Codex ed esegui `/hooks` per approvare i suoi hook. Il cask non tocca questi file da solo. Il percorso scritto e' quello dentro l'app, che resta lo stesso dopo ogni `brew upgrade`. `edge-dashboard-hook install` / `uninstall` funzionano ancora, ma solo per Claude Code e senza mostrare il diff.

Aggiornare: `brew upgrade --cask edge-dashboard` (chiude l'app, la sostituisce e la riavvia).

Disinstallare: **prima** `edge-dashboard-hook teardown`, poi `brew uninstall --cask edge-dashboard`. Con `--zap` cancella anche storico e log. Se salti il teardown Claude Code, Codex e Antigravity continuano a funzionare: gli hook non fanno nulla (quelli di Antigravity rispondono solo `{"decision":"allow"}` a `PreToolUse` e `{}` agli altri eventi), ma la status line resta vuota invece di tornare alla tua.

Tieni una copia sola: un'installazione fatta con `scripts/install.sh` (app in `~/Applications`) va rimossa con `scripts/uninstall.sh` prima di installare con Homebrew (app in `/Applications`), e una fatta con Homebrew va rimossa come sopra prima di usare `scripts/install.sh`. Le due usano lo stesso LaunchAgent (`com.maurosala.edge-dashboard`) e si contenderebbero l'avvio.

## Installare dal sorgente

```sh
scripts/install.sh
```

Lo script, nell'ordine:

1. compila (salta con `--no-build`);
2. copia l'app in `~/Applications/EdgeDashboard.app`;
3. installa e carica il LaunchAgent `~/Library/LaunchAgents/com.maurosala.edge-dashboard.plist` (l'app parte al login; se va in crash riparte, se esci dal menu con "Esci" no);
4. mostra il diff delle modifiche a `~/.claude/settings.json` e chiede conferma prima di applicarle. Senza risposta interattiva non applica nulla e stampa il comando per farlo dopo.

Lo script collega solo Claude Code (con `edge-dashboard-hook install`). Per Codex e Antigravity esegui poi `~/Applications/EdgeDashboard.app/Contents/Resources/bin/edge-dashboard-hook setup --only codex` (e approva gli hook con `/hooks` in Codex) e `setup --only antigravity`.

Opzioni: `--dry-run` (stampa ogni azione e il diff, non cambia nulla), `--no-build`, `--skip-launchctl`.
Per provare gli script senza toccare il sistema si possono spostare tutte le destinazioni: `EDGE_DASHBOARD_APPS_DIR`, `EDGE_DASHBOARD_LAUNCH_AGENTS_DIR`, `EDGE_DASHBOARD_LOG_FILE`, `EDGE_DASHBOARD_CLAUDE_SETTINGS`, `EDGE_DASHBOARD_CODEX_HOOKS`, `EDGE_DASHBOARD_ANTIGRAVITY_HOOKS`, `EDGE_DASHBOARD_DATA_DIR` (e `EDGE_DASHBOARD_LAUNCHCTL` per usare un launchctl finto).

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

Ripristina `settings.json`, toglie gli hook della dashboard da `hooks.json` di Codex e di Antigravity (con `edge-dashboard-hook teardown --only codex` e `--only antigravity`: mostra il diff e chiede conferma; con `--dry-run` mostra solo il diff), scarica e rimuove il LaunchAgent, chiude l'app, la rimuove e chiede se cancellare anche lo storico. Se uno dei due teardown non riesce lo script avvisa, indica come rifarlo a mano, e prosegue. Supporta `--dry-run`, `--skip-launchctl` e gli stessi override. I file di backup `settings.json.edge-dashboard.bak` e `hooks.json.edge-dashboard.bak` restano dove sono.

**Esegui sempre `scripts/uninstall.sh` prima di cancellare l'app a mano**: `settings.json` e i `hooks.json` di Codex e di Antigravity puntano al binario dentro l'app. Senza l'app quei comandi non fanno nulla (escono con codice 0, senza output; quelli di Antigravity stampano solo la risposta neutra, `{"decision":"allow"}` a `PreToolUse` e `{}` agli altri eventi): gli agenti continuano a funzionare, ma la status line originale non viene piu' mostrata finche' non disinstalli (o non esegui `edge-dashboard-hook teardown` da un'altra copia del binario). Le versioni precedenti scrivevano comandi senza questa protezione: rilancia `edge-dashboard-hook setup` per aggiornarli (in Codex poi riapprova gli hook con `/hooks`).

La status line originale si ripristina da `original-statusline.json`; se manca o e' illeggibile, da quella salvata in `settings.json.edge-dashboard.bak`. Se non c'e' nessuna delle due, la status line della dashboard viene tolta senza sostituirla e lo script stampa un avviso.

## Configurare gli agenti

```sh
edge-dashboard-hook setup [--only claude|codex|antigravity] [--dry-run] [--yes]
edge-dashboard-hook teardown [--only claude|codex|antigravity] [--dry-run] [--yes]
```

`setup` aggiunge gli hook della dashboard, `teardown` li toglie. Per ogni agente, nell'ordine Claude, Codex e Antigravity, il comando mostra il diff del file che cambierebbe (`~/.claude/settings.json`, `~/.codex/hooks.json`, `~/.gemini/config/hooks.json`) e chiede "Applicare a <percorso>? [s/N]": `s`, `si`, `sì`, `y` o `yes` applicano, qualsiasi altra risposta (o nessuna) salta quell'agente. Se il file e' gia' a posto stampa "<Nome>: già configurato". Il file viene riscritto nel formato della dashboard (chiavi ordinate, rientro di 2 spazi, `"chiave" : valore`): se quello attuale e' scritto in un altro formato, il diff parte dal file gia' riformattato, cosi' mostra solo le modifiche reali, ed e' preceduto da "Nota: il file verrà riformattato".

- `--only claude|codex|antigravity`: un solo agente;
- `--dry-run`: stampa i diff e non scrive nulla;
- `--yes`: applica senza chiedere.

Prima della prima modifica il file viene copiato una sola volta in `<file>.edge-dashboard.bak`; la scrittura e' atomica, segue i symlink e conserva i permessi. Se il file cambia tra il diff e la conferma non viene scritto: rilancia il comando. Un errore su un agente non annulla quelli gia' applicati (codice di uscita 70).

In Codex `setup` aggiunge a `hooks.json` un hook per `SessionStart`, `SessionEnd`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PermissionRequest`, `Stop`, `Interrupt`, `SubagentStart` e `SubagentStop` (comando `edge-dashboard-hook hook codex <Evento>`, asincrono con timeout 5 s; `SessionEnd` sincrono con timeout 3 s). Codex esegue solo gli hook approvati: dopo il setup **apri Codex ed esegui `/hooks`** per approvarli. Se l'app viene rimossa i comandi non fanno nulla (escono con codice 0, senza output). `teardown` toglie solo le voci della dashboard; se in `hooks.json` non resta altro, cancella il file (se e' un symlink non lo cancella: scrive `{}` nel file a cui punta). `~/.codex/config.toml` non viene mai toccato.

In Antigravity `setup` aggiunge a `~/.gemini/config/hooks.json` una sola voce, con chiave `edge-dashboard`, con un hook per `SessionStart`, `PreInvocation`, `PostInvocation`, `Stop`, `PreToolUse` e `PostToolUse` (comando `edge-dashboard-hook hook antigravity <Evento>`, timeout 5 s; `PreToolUse` risponde sempre `{"decision":"allow"}`, non blocca mai uno strumento, gli altri eventi `{}`). Se l'app viene rimossa i comandi escono con codice 0 e danno la stessa risposta, senza registrare nulla. Quel file globale serve l'App, la CLI e l'IDE di Antigravity. Gli hook valgono per le conversazioni nuove, non per quelle gia' aperte. `setup` sostituisce per intero la voce `edge-dashboard` (anche con un percorso vecchio) e non tocca nessun'altra chiave; se la voce non e' un oggetto, o il file non e' un oggetto JSON, rifiuta e non scrive. `teardown` toglie solo la chiave `edge-dashboard`; se non resta altro cancella il file (se e' un symlink non lo cancella: scrive `{}` nel file a cui punta).

Per Claude `setup` / `teardown` fanno le stesse modifiche di `install` / `uninstall` (descritte sotto), ma mostrando prima il diff.

## Cosa modifica in Claude Code

In `~/.claude/settings.json` (backup una sola volta in `settings.json.edge-dashboard.bak`):

- aggiunge un hook per ciascuno di questi 10 eventi: `UserPromptSubmit`, `Stop`, `SessionStart`, `SessionEnd` (sincroni, come prima), `PreToolUse`, `Notification`, `PermissionRequest`, `PostToolUse`, `PostToolUseFailure`, `StopFailure` (asincroni). Comando `edge-dashboard-hook hook <Evento>`, timeout 5 s, esce sempre con codice 0;
- gli hook asincroni (`"async": true`) non rallentano mai Claude Code e non possono decidere nulla: niente permessi, blocchi o riscritture. `PostToolUse` e `PostToolUseFailure` usano il matcher `AskUserQuestion|ExitPlanMode` (solo domande e piani); gli altri non hanno matcher. Poiche' Claude Code non applica il timeout agli hook asincroni, il relay si ferma da solo dopo 2 s;
- chi aveva gia' installato la versione precedente viene aggiornato sul posto: `PreToolUse` e `Notification` diventano asincroni, i 4 eventi nuovi si aggiungono, nessun duplicato e le voci di altri non vengono toccate;
- incapsula la status line: `edge-dashboard-hook statusline` salva i limiti e poi esegue il comando originale, restituendo lo stesso output. Il comando originale e' conservato nella cartella dati (`original-statusline.json`);
- i comandi sono protetti: se l'app viene rimossa senza disinstallare non fanno nulla (escono con codice 0, senza output) e Claude Code continua a funzionare, con la status line vuota;
- non rimuove ne' sostituisce nulla di quello che c'e'; la disinstallazione toglie solo le voci dell'app e ripristina la status line originale.

`~/.codex/config.toml` non viene toccato e `~/.codex/hooks.json` cambia solo con `setup` / `teardown` (anche quello lanciato da `scripts/uninstall.sh`); `~/.claude/projects` e `~/.codex/sessions` sono letti in sola lettura.

## Dove stanno i dati

`~/Library/Application Support/EdgeDashboard/`:

- `dashboard.sqlite` storico dei token
- `hook-events.jsonl` eventi ricevuti dagli hook (ruotato a 5 MB in `.1`)
- `claude-limits.json` ultimi limiti letti dalla status line
- `sessions.json` stato delle sessioni recenti (cosi' una richiesta di permesso resta visibile dopo un riavvio dell'app)
- `original-statusline.json` status line originale (solo mentre l'integrazione e' attiva): **serve alla disinstallazione**
- `requests.sock` socket locale da cui l'app riceve il testo delle richieste di Claude (solo mentre l'app e' aperta, nessun dato su disco)

Log dell'app: `~/Library/Logs/EdgeDashboard.log`.

## Modalita'

Si sceglie dal menu, dalle Impostazioni ("Finestra": Edge / Standard / Flottante) o dal pulsante in alto a destra della dashboard.

- **Edge**: senza bordi a tutto schermo sullo schermo che contiene `XENEON EDGE` nel nome o ha 2560x720 pixel. E' la predefinita se l'Edge e' collegato; se l'Edge si scollega la finestra passa a Standard e ci torna quando lo ricolleghi.
- **Standard**: finestra normale ridimensionabile su qualsiasi schermo, con posizione ricordata. Usata se l'Edge manca all'avvio. Se l'Edge viene collegato dopo non c'e' nessun salto automatico: si cambia dal menu.
- **Flottante**: come Standard, ma resta sopra le altre finestre senza rubare il focus. Non implica "Su tutte le Scrivanie"; a tutto schermo smette di galleggiare e riprende all'uscita.
- **Tutto schermo**: da Standard o Flottante, con il pulsante verde o con "Tutto schermo" (⌃⌘F) nel menu; la stessa voce la riporta in finestra. Il layout si adatta alla nuova misura. Con Semitrasparente, a tutto schermo dietro c'e' il nero della Scrivania dedicata. Se da tutto schermo si passa alla modalita' Edge, la finestra prima esce dal tutto schermo e poi va sull'Edge. La modalita' Edge resta una striscia senza bordi.

Se lo schermo di una finestra sparisce, la finestra viene spostata su uno schermo disponibile.

Il layout segue la misura: **largo** (quote, sessioni e dettaglio affiancati al 20/50/30 sotto la barra in alto), **medio** (quote e sessioni; il dettaglio si apre sopra le sessioni toccando una riga) e **stretto** (una colonna; il dettaglio a tutta altezza con "‹ Sessioni" per tornare). Ogni zona scorre per conto suo. Il pulsante del grafico (STATISTICHE) è un interruttore: un clic mostra le statistiche, un secondo clic nello stesso punto torna alle sessioni. Dopo aver scelto una riga, "Mostra la più urgente" riporta il dettaglio a seguire da solo la richiesta più urgente. Un clic su una scheda quota mostra solo le sessioni di quel provider: la scheda si contorna di bianco e l'intestazione delle sessioni aggiunge "SOLO CLAUDE", con i conteggi della lista filtrata. Un secondo clic sulla stessa scheda, o sull'etichetta, le mostra di nuovo tutte; un clic su un'altra scheda passa a quel provider. Il filtro non viene salvato, e la barra in alto, il ticker e il dettaglio restano su tutte le sessioni, cosi' una richiesta di un altro provider resta in evidenza.

## Menu nella barra

- Modalita' (Edge / Standard / Flottante), con la corrente spuntata; Edge solo se e' collegato
- Mostra finestra
- Tutto schermo (⌃⌘F), solo in Standard e Flottante
- Schermi sempre accesi (attiva/sospende il blocco dello spegnimento schermo)
- Aggiorna ora
- Leggi limiti da Anthropic (attiva/disattiva la lettura dei limiti e il rinnovo del token di Claude Code, vedi Privacy), con sotto lo stato della lettura:
  - `aggiornati alle 09:05` (oppure `ieri alle 23:59`, `il 30/11 alle 14:07` se non e' di oggi);
  - `in attesa…` prima della prima lettura, `disattivati` con la spunta tolta;
  - `token di Claude Code non trovato`, `token scaduto` o `accesso rifiutato`: avvia `claude` per rinnovare il login;
  - `accesso da rinnovare, esegui claude nel Terminale e accedi`: Anthropic ha rifiutato il rinnovo automatico del token (vedi Privacy);
  - `token rinnovato ma non salvato, esegui claude nel Terminale e accedi`: i limiti si aggiornano con un token rinnovato che la dashboard tiene solo in memoria, perche' non e' riuscita a salvarlo nel Portachiavi (vedi Privacy);
  - `impossibile salvare il token rinnovato nel portachiavi`: la voce del Portachiavi non si puo' riscrivere, quindi il token non viene rinnovato (vedi Privacy);
  - `rete non disponibile, riprovo` (rete assente, server occupato o troppe richieste) e `risposta non riconosciuta`.

  Se una lettura fallisce dopo una riuscita compare una seconda riga, `Ultimo aggiornamento alle ...`, cosi' si vede quanto sono vecchi i limiti mostrati. Dopo il risveglio dal riposo l'app aspetta 5 secondi prima di leggere, e se la rete non e' ancora pronta riprova una volta dopo 30 secondi.
- Impostazioni… (⌘,): aspetto, modalita' della finestra, provider mostrati (vedi Aspetto) e limiti Anthropic (la stessa spunta del menu, con il rinnovo del token spiegato)
- Esci

Le scorciatoie ⌃⌘F e ⌘, funzionano anche a menu chiuso, mentre la finestra della dashboard o delle impostazioni e' in primo piano.

## Aspetto

"Impostazioni…" nel menu apre una piccola finestra con l'aspetto della dashboard, la modalita' della finestra e i provider mostrati. Le scelte valgono subito, in ogni modalita', e restano salvate nelle preferenze dell'app.

- **Sfondo**: `Pieno` (predefinito) o `Semitrasparente`. Semitrasparente lascia vedere cio' che c'e' dietro, come il profilo "Pro" del Terminale; griglia, banda di scansione, testi e pannelli restano pieni.
- **Opacita'**: da 30% a 100% (predefinito 80%), quanto e' scuro il fondo semitrasparente; "Opacità piena" la riporta al 100%. Attiva solo con Semitrasparente.
- **Sfocatura**: attiva di default, sfoca cio' che sta dietro la finestra. Spenta, resta solo il fondo traslucido, che per leggibilita' non scende sotto il 60% di opacita' (la finestra lo ricorda con una nota). Attiva solo con Semitrasparente.
- **Animazioni**: `Vive` (predefinito) o `Statiche`. Statiche ferma ogni movimento.
  - Il fondo, la griglia, la banda di scansione, i pannelli e il grafico sono sempre fermi.
  - Con `Vive` si muovono solo tre cose: la rotazione degli anelli delle quote, la pulsazione gialla delle righe che aspettano te e il ticker in basso. Le muove Core Animation, non SwiftUI: l'app non ridisegna nulla a ogni fotogramma. L'app chiede 20 fotogrammi al secondo, ma macOS puo' non rispettarlo.
  - Con `Vive` i cambiamenti (una riga che cambia stato, il valore di un anello, il dettaglio che passa a un'altra sessione, una richiesta appena arrivata che si illumina una volta) hanno una transizione di 0,2 s; l'aggiornamento ogni 5 s non anima nulla se non cambia un valore.
  - `Statiche` e "Riduci movimento" di macOS fermano tutto: le animazioni continue, le transizioni e l'illuminazione delle richieste appena arrivate. Le animazioni continue si fermano anche con la finestra coperta o nascosta e con gli schermi spenti.
  - Consumo misurato (build release, finestra Standard visibile, una richiesta in attesa, `top` ogni 5 s): circa 0,4% di CPU per l'app sia con `Vive` sia con `Statiche` (obiettivo: sotto il 5%). Con `Vive` il lavoro dei fotogrammi passa al WindowServer di macOS, che compone la finestra: nelle stesse prove consumava 15–20 punti in piu' che con `Statiche`. Su un Mac sempre acceso `Statiche` resta la scelta piu' leggera.
  - Costo complessivo con la finestra visibile: app circa 0,4%; letture di `claude agents` ogni 2 s circa il 3,5% di un core, nei processi figli (circa 0,07 s di CPU a lettura, non contati nello 0,4% dell'app); WindowServer 15–20 punti in piu' con `Vive`.
  - Quote di Codex: l'app tiene aperto un proprio processo `codex app-server` (circa 75 MB di memoria residente, CPU quasi zero tra una lettura e l'altra), interrogato ogni 60 s con la finestra visibile e ogni 300 s nascosta. Con gli schermi spenti il processo viene chiuso e riparte al risveglio; se Codex non e' installato non parte nulla.

Accessibilita': "Riduci trasparenza" di macOS rende i pannelli opachi (senza cambiare la preferenza salvata), "Aumenta contrasto" rinforza bordi e testi.

## Privacy

Tutto resta sul Mac, con tre eccezioni.

**Anthropic.** L'app contatta solo due indirizzi di Anthropic, sempre in HTTPS: `api.anthropic.com` per i limiti e `platform.claude.com` per rinnovare il login. Ogni 5 minuti fa una richiesta GET a `api.anthropic.com` per leggere i tuoi limiti (5 ore e settimana), usando il token di Claude Code, letto dal Portachiavi a ogni richiesta. **Rinnovo del token:** quando il token di Claude Code e' scaduto, o scade entro 5 minuti, e serve per leggere i limiti, la dashboard lo rinnova da sola come fa Claude Code: rilegge la voce del Portachiavi (se nel frattempo `claude` l'ha gia' rinnovata usa quella), controlla prima di tutto di poterla riscrivere (account della voce leggibile, dimensione che `security` accetta: se no il menu dice `impossibile salvare il token rinnovato nel portachiavi` e non invia nulla, cosi' il refresh token non viene consumato), invia il refresh token con una richiesta POST a `platform.claude.com`, riscrive nella voce "Claude Code-credentials" solo il nuovo token, il nuovo refresh token e la nuova scadenza (tutto il resto resta com'e') con `security`, e rilegge la voce per controllare che il salvataggio sia riuscito. Se Anthropic ha gia' dato il nuovo token ma il salvataggio non riesce, il vecchio refresh token non vale piu': la dashboard usa allora il nuovo token tenendolo solo in memoria fino alla chiusura (mai su disco), il menu dice `token rinnovato ma non salvato, esegui claude nel Terminale e accedi`, e il rinnovo successivo usa il refresh token in memoria, mai quello vecchio, finche' la voce del Portachiavi non cambia. Un rinnovo alla volta; dopo un errore riprova non prima di 15 minuti (subito dopo il risveglio dal riposo); se Anthropic rifiuta il rinnovo il menu dice `accesso da rinnovare, esegui claude nel Terminale e accedi` e l'app non riprova finche' la voce non cambia. In caso di errore non scrive mai nel Portachiavi. Token e refresh token stanno solo nella voce del Portachiavi (e, nel caso del token non salvato, nella memoria dell'app): mai in file, log o variabili d'ambiente. Per scrivere la voce l'app fa come Claude Code: se la voce sta in una riga di `security -i` (al massimo 4096 byte) la passa sullo standard input; se e' piu' lunga (succede quando la voce contiene anche gli accessi MCP, `mcpOAuth`) la passa, in esadecimale, come argomento di un singolo processo `security add-generic-password` di breve durata, avviato senza shell e con l'ambiente vuoto, scelta approvata da Mauro: per quei pochi istanti il valore e' visibile negli argomenti del processo agli altri programmi dello stesso utente, come quando lo scrive Claude Code. I redirect non vengono seguiti (il token non puo' finire su un altro indirizzo) e viene accettata solo una risposta dall'indirizzo chiamato; la sessione di rete e' effimera, senza cache ne' cookie su disco. Per disattivare lettura e rinnovo togli la spunta a "Leggi limiti da Anthropic" nel menu o nelle Impostazioni: da quel momento l'app non legge il Portachiavi, non rinnova il token e non fa richieste ad Anthropic.

**OpenAI (Codex).** Per leggere le quote di Codex l'app avvia un proprio `codex app-server`, che contatta OpenAI con l'accesso gia' fatto in Codex: ogni 60 s con la finestra visibile, ogni 300 s nascosta, nessuna lettura con gli schermi spenti. L'app non legge ne' salva le credenziali di Codex, non chiede mai di rinnovarle e usa solo la lettura dell'account e dei limiti (mai sessioni o richieste al modello). Se Codex non e' installato non parte nulla.

**Google (Antigravity).** Per leggere le quote l'app esegue `agy usage --json`, che contatta Google con l'accesso gia' fatto in Antigravity per leggere la quota dell'account: ogni 60 s con la finestra visibile, ogni 300 s nascosta, nessuna lettura con gli schermi spenti. Non invia mai un prompt ne' una richiesta al modello. Se `agy` non e' installata non parte nulla.

**Titoli delle sessioni (letture locali).** Il titolo di una riga e' il nome dato dal provider, poi la cartella del progetto, poi "Conversazione" con le ultime sei cifre esadecimali dell'id (trattini esclusi). Per Codex l'app chiede al proprio `codex app-server`, solo mentre e' gia' avviato per le quote, il nome del thread (`thread/read` senza turni): legge solo `name`, mai l'anteprima ne' il primo messaggio. Se il thread non ha ancora un nome lo richiede alle letture successive, al massimo 5 volte e per 10 minuti dalla prima volta che vede la sessione; dopo 2 scambi falliti smette. Per Antigravity legge in sola lettura `~/.gemini/antigravity/conversation_summaries.db` (non documentato): solo `conversation_id`, `title`, `nesting_depth` e `parent_conversation_id` delle conversazioni gia' viste (una conversazione ancora senza titolo viene riletta al massimo ogni 45 secondi, per 10 minuti), mai `preview`, `raw_summary` o l'indice di ricerca. Il database viene letto senza mai scriverci: nessun byte cambia, nemmeno nei file `-wal` e `-shm`, e non viene creato alcun file in quella cartella. Le conversazioni dei subagent di Antigravity non compaiono come righe ne' nei conteggi. I titoli restano in memoria, non su disco.

Nient'altro lascia il Mac. `hook-events.jsonl` conserva solo i campi che servono alla dashboard: `session_id`, `cwd` (cartella del progetto), nome dell'evento, nome dello strumento (`tool_name`), messaggio e tipo delle notifiche, `agent_id` dei subagent, e per Codex `turn_id`, `source` (come e' partita la sessione) e `agent_type`, piu' l'orario. **Mai il testo dei prompt, l'input o l'output degli strumenti** (comandi, file, contenuti), ne' le risposte del modello, il percorso del transcript o il motivo (`reason`) delle richieste di permesso. Per Antigravity una riga conserva solo `conversationId`, nome dell'evento, `cwd`, `workspacePaths`, `modelName`, `stepIdx`, `invocationNum`, `fullyIdle`, `terminationReason`, `continuationActive`, di uno strumento solo `id` e nome, e la superficie derivata (`app`, `cli`, `ide`, oppure `unknown` se il percorso del transcript non e' riconosciuto): **mai** `lastUserInput`, gli argomenti degli strumenti (`toolCall.args`), `transcriptPath`, `artifactDirectoryPath` ne' `error`. Viene ruotato a 5 MB (resta un solo file `.1`).

**Testo delle richieste (Claude).** Le domande e le opzioni, i piani, il comando o il percorso di una richiesta di permesso, i messaggi delle notifiche e i dettagli degli errori dell'API servono solo al dettaglio. Il relay degli hook li manda all'app, un oggetto per connessione, sul socket locale `requests.sock` nella cartella dati: il socket e' accessibile solo al proprietario (permessi `0600`, la cartella dati viene resa `0700` all'avvio) e l'app accetta solo processi dello stesso utente. L'app li tiene solo in memoria, e li dimentica appena la sessione va avanti o l'app si chiude. Non finiscono mai in un file (`hook-events.jsonl`, `sessions.json`, il database o altro) ne' nei log; se l'app non e' aperta il relay li scarta.

Per cancellare gli eventi basta rimuovere `hook-events.jsonl*` nella cartella dati. **Non cancellare l'intera cartella dati mentre l'integrazione e' installata**: contiene `original-statusline.json`, che serve a ripristinare la status line. Per togliere tutto usa `scripts/uninstall.sh`, che alla fine chiede se cancellare anche lo storico.

## Fonti delle quote

Ogni scheda mostra la quota **residua** ("RESIDUO 38%") e in alto a destra l'ora dell'ultima lettura: "14:47" se e' di oggi, "ieri 23:40", oppure "30/11 14:07"; senza nessuna lettura non c'e' l'ora. Accanto, ⇄ porta nella ciambella l'altra finestra (5 ore o 7 giorni). Le letture vengono dalle sessioni (status line di Claude, rollout di Codex), dall'endpoint Anthropic (non documentato, se attivo), dall'app server di Codex o dalla CLI `agy` di Antigravity.

Le letture restano separate per fonte, mai mescolate. Una lettura fresca dal provider (da Anthropic, se attiva, dall'app server Codex o dalla CLI `agy` di Antigravity, entro 30 minuti) vince sempre su quelle ricavate dalle sessioni (status line di Claude, rollout di Codex); altrimenti si mostra la lettura piu' recente, anche una dal provider ormai vecchia. Se le fonti differiscono di oltre 5 punti la scheda dice "fonti divergenti". Una finestra il cui reset e' gia' passato mostra "in attesa di aggiornamento" senza percentuale. Una finestra mai usata (Antigravity indica un reset al 1970) mostra il residuo, 100%, con "non ancora usata".

## Risoluzione problemi

- L'app non parte al login: controlla `~/Library/Logs/EdgeDashboard.log` e `launchctl print gui/$UID/com.maurosala.edge-dashboard`.
- Verificare l'aspetto senza schermo: `dist/EdgeDashboard.app/Contents/MacOS/EdgeDashboard --render-preview <cartella>` salva le anteprime JPEG elencate in Schermate (animazioni ferme su una fase fissa, quindi riproducibili). Non scrive nelle preferenze dell'app.
- Claude Code non aggiorna la dashboard: verifica che `settings.json` contenga le voci `edge-dashboard-hook` e che il percorso esista ancora (dopo aver spostato l'app rilancia `edge-dashboard-hook setup` dalla nuova posizione: aggiorna il percorso in `settings.json`, in `~/.codex/hooks.json` di Codex e in `~/.gemini/config/hooks.json` di Antigravity).

## Limiti noti

- Antigravity: le richieste di permesso non sono rilevate (solo `ask_question` fa attendere una domanda); gli stati di accesso e di chiave API non sono distinti dagli errori temporanei; i bucket con solo un conteggio e le finestre diverse da 5 ore e settimana non compaiono; non e' verificato se CLI e IDE condividano la stessa quota. Gli hook valgono per le conversazioni nuove dopo `edge-dashboard-hook setup --only antigravity`.
- Codex: le quote mostrano solo il bucket `codex` e le finestre di 5 ore e 7 giorni; gli altri bucket e finestre non compaiono.
- Codex: senza gli hook (`edge-dashboard-hook setup --only codex`, poi `/hooks` in Codex) le sessioni vengono solo dai rollout e le richieste di permesso non sono rilevate. Le domande di Codex (`request_user_input`) non passano dagli hook in nessun caso.
- Per le sessioni elencate da `claude agents` lo stato viene da li' e si aggiorna a ogni lettura. Per una sessione nota solo dagli hook, dopo che approvi un permesso la riga resta gialla ("Attende autorizzazione") finche' lo strumento approvato non finisce e Claude passa allo strumento successivo o si ferma: per un comando lento (test, build) puo' durare minuti.
- Il testo delle richieste di Claude (domande, piani, comandi, messaggi, dettagli degli errori) arriva solo mentre l'app e' aperta e resta solo in memoria: con l'app chiusa, o dopo un riavvio, il dettaglio di una richiesta vista prima mostra solo lo strumento ("Strumento: Bash"), o "Il contenuto è disponibile nell'app di origine". Le richieste di accesso di rete della sandbox mostrano solo il messaggio della notifica.
- Se un'altra copia dell'app sta gia' ricevendo il testo delle richieste, o il percorso della cartella dati e' troppo lungo per un socket (oltre 103 byte), questa copia funziona senza testo delle richieste e il dettaglio mostra solo lo strumento.
- Una richiesta di permesso o una domanda nota solo dagli hook, senza risposta, passa a *Inattiva* dopo 12 ore senza eventi di quella sessione.
- L'attivita' dei subagent non chiude un'attesa di permesso della sessione principale.
- I limiti di Claude sono "n/d" se la status line non li fornisce: in quel caso si vedono solo i token effettivi delle ultime 5 ore, mai percentuali stimate.
