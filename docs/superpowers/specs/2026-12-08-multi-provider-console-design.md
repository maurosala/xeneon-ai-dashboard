# Console agenti multi-provider: design

**Fonte dei requisiti:** `~/Downloads/Specifica_Dashboard_Agenti_Mac.md` v1.0 dell'8 dicembre 2026, consegnata da Mauro. Qui la chiamo "la specifica". Va salvata nel repo come `docs/superpowers/specs/2026-12-08-specifica-agenti-mac.md`: il file originale non è più in Downloads, quindi aspetto la copia da Mauro.

**Cosa raccoglie questo documento:**
- le decisioni prese con Mauro;
- lo stato reale del Mac;
- i punti in cui ci si discosta dalla specifica;
- come la specifica si applica a questo repository.

Per i dettagli dei connettori fa fede la specifica, nelle sezioni 5, 6 e 7.

## Perché

La dashboard dell'Edge oggi copre Claude Code e Codex. Le sessioni le ricava da hook e transcript, i limiti da statusline, rollout e API Anthropic, e mostra un grafico a 14 giorni. Mauro vuole tre cose in più:
- una console che copra anche **Antigravity**;
- che tenga distinti quote, sessioni, richieste e dettaglio;
- che dica sempre da dove viene un dato e quanto è fresco, senza inventare nulla.

Al posto del grafico va il **dettaglio della sessione** selezionata, con l'intervento richiesto.

## Obiettivi, non-obiettivi, anti-obiettivi

**Obiettivi:**
- Monitorare tre provider, ognuno nascondibile dalle impostazioni.
- Layout a tre zone sotto una fascia superiore.
- Il dettaglio sostituisce il grafico; le statistiche restano raggiungibili.
- Distinguere gli stati della sessione:
  - stato del lavoro;
  - vitalità del processo;
  - freschezza del dato.
- Mostrare la provenienza e la freschezza delle quote.
- Modalità di finestra:
  - Edge, quella attuale;
  - Standard;
  - Flottante;
  - Tutto schermo.
- Persistenza delle preferenze, più monitor, gestione di sleep, wake e riavvio.

**Non-obiettivi:**
- Rispondere o approvare dalla dashboard: il pulsante resta "Apri nell'app".
- OpenTelemetry per Claude (§5.6 della specifica, facoltativo).
- Rispondere alle richieste dell'app server Codex.
- Aggiornare o installare i programmi di Mauro: `agy` lo installa lui.

**Anti-obiettivi:**
- Un dato mancante mostrato come 0% o 100%.
- Una sessione salvata mostrata come attiva.
- Il silenzio trattato come "richiede input".
- Un collector spento che blocca un agente.
- Un fetch di quota che avvia un turno del modello.
- Un consumo di CPU che pesa su uno schermo sempre acceso.

## Stato reale del Mac (rilevato l'8 dicembre 2026)

| Prodotto | Versione | Cosa c'è | Cosa manca |
|---|---|---|---|
| Claude Code | 2.1.339 (`~/.local/bin/claude`) | `claude agents --json --all` funziona: restituisce pid, cwd, kind, startedAt, sessionId, name e status, e include anche le sessioni dell'app desktop. Hook e statusLine della dashboard sono già installati. | — |
| Codex | codex-cli 0.174.0-alpha.17, dentro `/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex` | `codex app-server` (sperimentale) con `generate-json-schema`. Il binario non è nel PATH. | `~/.codex/hooks.json` non esiste. |
| Antigravity | Antigravity.app 2.39.0 | Dati in `~/.gemini/antigravity`. Esiste `~/.gemini/config/`. | La CLI `agy` (la installa Mauro). `~/.gemini/antigravity-ide`, indicata dalla specifica, non esiste: va verificato se l'app 2.39 è "l'IDE standalone" degli hook documentati. |

## Approcci

| | Come | Pro | Contro |
|---|---|---|---|
| **Scelto: evoluzione** | Si mantengono `DashboardEngine`, SQLite, ingestione, hook CLI, layout adattivi, tema HUD e test. Si aggiunge un contratto `ProviderAdapter` con un adattatore per provider. `edge-dashboard-hook` diventa il relay unico per i tre provider. | Conserva tutto ciò che funziona, che è un requisito della specifica (§2, §8.1). Rischio basso. Incrementi verificabili. | Convivono il modello vecchio e quello nuovo finché la migrazione non è completa. |
| Scartato: riscrittura sull'architettura della specifica | Nuovi `CollectorCoordinator`, `SessionStore` e `QuotaStore` da zero. | Nomi identici alla specifica. | La specifica lo esclude: «una riscrittura completa non è richiesta». Si perderebbero test e preferenze. |

## Decisioni di Mauro

1. **Antigravity:** Mauro installa la CLI `agy`, versione 1.5.22 o successiva. La dashboard integra sia le quote, con `agy usage --json`, sia l'attività dell'IDE, tramite hook.
2. **Animazioni ibride:**
   - Fondo, griglia e pannelli restano fermi.
   - Si muovono in continuo solo elementi piccoli:
     - la rotazione lenta degli anelli;
     - il pulsare delle richieste in attesa;
     - la riga di telemetria.
   - Gli eventi hanno transizioni di 150–250 ms:
     - una nuova richiesta;
     - un cambio di stato;
     - una quota che cambia, con la ciambella che si interpola.
   - Obiettivo: **meno del 5% di CPU** in Vive, misurato sulla build release con richieste in attesa visibili.
   - "Statiche" resta disponibile.
3. Per i file di configurazione esterni vale la regola di sempre: diff mostrato e OK di Mauro prima di applicare. I file sono `~/.claude/settings.json`, `~/.codex/hooks.json` e `~/.gemini/config/hooks.json`. `~/.codex/config.toml` non si tocca mai.

## Scelte mie, da confermare leggendo

- **Palette e stile:** resta la variante B già approvata. I token della specifica sono dichiarati "proposta". Aggiungo solo:
  - corallo `#FF6D7A` per un errore confermato;
  - verde `#6DE3B1` per "conclusa".

  L'ambra della variante B, `#FF9A3C`, resta l'unico colore caldo per l'intervento richiesto.
- **Lettura Anthropic (`/api/oauth/usage`):** resta, perché la specifica dice di non rimuovere integrazioni che funzionano. Ha l'etichetta "letta da Anthropic · endpoint non documentato". La statusline ha invece "rilevata dalle sessioni".
- **Percentuale residua:** la specifica chiede la percentuale **residua** con etichetta esplicita. Le ciambelle passano a mostrare "RESIDUO 38%". Il valore originale "usato" resta nel modello.
- **Reset trascorso:** oggi la telemetria mostra "~0%" e la colonna mostra "reset avvenuto". Diventa "in attesa di aggiornamento", senza alcuna percentuale, come chiede la specifica.
- **Statistiche:**
  - Il grafico a 14 giorni diventa una scheda "Statistiche" dentro la zona Dettaglio.
  - La zona mostra le Statistiche quando non c'è nessuna sessione.
  - Le Statistiche si aprono anche dalla fascia superiore.
- **Selezione:**
  - Senza una scelta dell'utente, il Dettaglio **segue la richiesta più urgente**; l'etichetta dice "In evidenza: segue la richiesta più urgente".
  - Un tocco su una riga fissa la selezione. L'Edge è touch: un tocco è un click.
  - La selezione fissata non cambia da sola.
  - Torna a "segui" quando la sessione sparisce o si tocca "Segui automaticamente".
- **Modalità finestra:**
  - Si conserva la modalità Edge attuale: striscia senza bordi sull'Edge, sopra la barra dei menu.
  - Si aggiunge Flottante, con livello `.floating`, sospesa durante il tutto schermo e ripristinata all'uscita.
  - "Su tutte le Scrivanie" non segue automaticamente la Flottante.
- **Slider:** resta "Opacità sfondo" (30–100%, con il minimo al 60% senza sfocatura), che è già la semantica raccomandata dalla specifica (§8.5). Si aggiunge un comando "Opacità piena". Con "Riduci trasparenza" di macOS le superfici diventano opache, senza perdere la preferenza.

## Design

### Modello (Core)

Tipi nuovi in `Types/`, con nomi interni:
- `ProviderID`: `claude`, `codex`, `antigravity`. Estende l'attuale `Provider`, con una migrazione dei valori salvati.
- `SessionIdentity`:
  - provider;
  - installazione o profilo;
  - ID nativo: `sessionId` per Claude, thread o `session_id` per Codex, `conversationId` per Antigravity;
  - ID del sottoagente, opzionale.
- `WorkState`: `working`, `awaitingAnswer`, `awaitingApproval`, `idle`, `done`, `failed`, `unknown`.
- `Liveness`: `processAlive(pid, startedAt)`, `noProcess`, `unknown`.
- `Freshness`: `fresh(receivedAt)`, `stale(lastReceivedAt)`.

  Stato del lavoro, vitalità e freschezza sono tre dimensioni separate.
- `PendingRequest`:
  - tipo: domanda, permesso, sandbox, piano, dialogo;
  - testo o comando, se forniti;
  - ID nativo, se c'è;
  - ID locale distinto;
  - `observedAt`;
  - `canRespond`, sempre `false` in questa consegna.
- `QuotaReading`:
  - provider;
  - account o profilo;
  - gruppo;
  - finestra, con etichetta e durata;
  - `usedFraction?`, `remainingFraction?` o `remainingCount?`;
  - `resetAt?`;
  - `source`, che indica da dove arriva il dato: statusline, API Anthropic, rollout Codex, app server Codex o CLI agy;
  - `receivedAt`, `fetchedAt?` e `providerAsOf?`.
- `IntegrationStatus`: `ready`, `needsSetup`, `loginRequired`, `unsupportedVersion`, `notInstalled`, `transientError`, `disabled`.
- `Capabilities`: un set di elementi tra `sessions`, `activity`, `questions`, `approvals`, `context`, `tokenUsage`, `quota`, `openSession`, `directControl`.

**Riduttore:**
- `SessionReducer`, puro e testato, sostituisce `SessionStateMachine` mantenendone i casi.
- È idempotente: un evento duplicato non cambia lo stato.
- Tollera eventi fuori ordine.
- `Stop` vuol dire "risposta pronta", non "chiusa".
- Un errore di lettura marca il dato come `stale`; una lettura vuota valida è un caso diverso.
- Quando non si sa da quanto una sessione aspetta, mostra "rilevata in attesa da…".

### Adattatori

Protocollo `ProviderAdapter`. Ogni adattatore espone:
- `status`;
- `capabilities`;
- uno stream di `ProviderUpdate`, cioè snapshot o evento.

`CollectorCoordinator` è un actor che avvia gli adattatori, ne gestisce i tempi e il backoff e li sospende in sleep. `ProcessRunner` sostituisce `ShellCommandRunner` ed esegue i comandi così:
- percorso assoluto e argomenti in array;
- stdout e stderr separati;
- timeout e limite di output;
- un solo fetch in corso per provider.

| Adattatore | Fonti | Frequenza |
|---|---|---|
| Claude | `claude agents --json --all`; hook esistenti, estesi in fase 4; statusline; API Anthropic, già presente e attivabile | agents: 2 s con la finestra visibile, 15 s quando è nascosta, sospeso in sleep, riletto al wake. API: 300 s, invariato. |
| Codex | `codex app-server` su stdio, avviato e posseduto dalla dashboard (`initialize` → `initialized` → `account/read`, `account/rateLimits/read`, più la notifica `account/rateLimits/updated`); `hooks.json` utente; rollout già letti, come ripiego e arricchimento | quote: 60 s con la finestra visibile, 5 min quando è nascosta |
| Antigravity | `agy usage --json`; hook IDE in `~/.gemini/config/hooks.json` | quote: 60 s / 5 min, timeout 15 s |

**Fixture:** in `Tests/DashboardCoreTests/Fixtures/<provider>/`, anonimizzate. Per Codex servono anche lo schema generato dalla versione installata e il file della sua versione. I decoder sono tolleranti: campi nuovi o sconosciuti non rompono la lettura. Un envelope sconosciuto dà `unsupportedVersion`, mai zero.

### Relay degli hook

`edge-dashboard-hook` riceve un sottocomando per provider: `hook claude`, `hook codex` e `hook antigravity`.
- Legge stdin con un limite di dimensione.
- Inoltra i dati alla cartella dati privata, come oggi. In alternativa usa un socket Unix nel contesto utente, se serve; lo deciderà il piano.
- Esce subito con 0.

Le risposte rispettano il contratto neutro di ciascun provider:
- **Claude:** nessun output.
- **Codex:** `{}` dove è richiesto JSON.
- **Antigravity:** `{"decision":"allow"}` in `PreToolUse`, perché rimanda alla policy normale (§7.4 della specifica); `{}` altrove.

Gli installer sono separati per file. Ciascuno:
- fa una copia di ripristino;
- tiene un manifest con le sole voci della dashboard;
- scrive in modo atomico;
- controlla che il file non sia cambiato nel frattempo;
- alla disinstallazione rimuove solo le proprie voci.

### Interfaccia

```
┌─ MAU M4 PRO ── ◆ 3 AL LAVORO ── ◆ 2 ASPETTANO TE ──── ⚠ CODEX DATI DATATI ── [STATISTICHE] [⚙] [▭▢⧉] ─┐
│ DISPONIBILITÀ 20%   │ SESSIONI DI QUESTO MAC 50%              │ DETTAGLIO 30%                       │
│ ◎ CLAUDE  RESIDUO   │ ◆ worker.zero-parser  CLAUDE  attende   │ worker.zero-parser · Claude         │
│   68%  5H · reset…  │   autorizzazione · Bash npm test · 6m   │ ATTENDE AUTORIZZAZIONE da 6m        │
│   7G ▮▮▮▯▯ 66%      │ ◆ proqot.com …                          │ Comando: npm test                   │
│ ◎ CODEX …           │ ◆ … al lavoro                           │ [ Apri nell'app ]                   │
│ ◎ ANTIGRAVITY …     │ ▸ Inattive e concluse (4)               │ fonte: hook · 15:47                 │
└───────────────────────────────── telemetria ───────────────────────────────────────────────────┘
```

- **Zone e misure:**
  - Le zone sono al 20/50/30% della larghezza utile, calcolata in punti logici e non in pixel. Sull'Edge 2560×720 px corrisponde a 2560×720 pt a scala 1, o a metà a scala 2: va misurato.
  - Ogni zona scorre per conto suo.
  - Sotto una larghezza minima, che va provata, il Dettaglio diventa un pannello che si apre toccando una riga.
- **Fascia superiore:**
  - nome del Mac;
  - quante sessioni sono al lavoro e quante aspettano te, contando solo i provider visibili;
  - un indicatore discreto se un connettore è degradato;
  - Statistiche, Impostazioni e scelta della modalità finestra.
- **Schede delle quote:**
  - una per ogni provider visibile;
  - ciambella sul limite scelto, con le altre finestre e gli altri gruppi come barre;
  - il limite scelto viene salvato;
  - provenienza e freschezza in mono: "letta alle 15:47", "ultimo dato: ieri", "in attesa di aggiornamento".
- **Sessioni:**
  - Gli stati hanno sempre testo oltre al colore: `Al lavoro`, `Attende risposta`, `Attende autorizzazione`, `Inattiva`, `Conclusa`, `Errore`, `Stato non aggiornato`.
  - In cima stanno le richieste, poi il lavoro in corso.
  - Inattive e concluse stanno in un gruppo che si può chiudere.
  - L'identità di ogni riga è stabile: una sessione non salta sotto il dito mentre l'elenco si riordina.
- **Dettaglio:**
  - progetto, agente e motivo;
  - testo o comando solo se forniti;
  - tempo di attesa;
  - pulsante "Apri nell'app";
  - per una sessione al lavoro: attività recenti, contesto e consumo, se la fonte li dà.
- **Provider nascosti:**
  - I toggle "Mostra Claude", "Mostra Codex" e "Mostra Antigravity" stanno in Impostazioni.
  - Nascondere un provider filtra soltanto. Non ferma la raccolta, non cancella dati e non tocca gli agenti.
  - Se il Dettaglio mostrava una sessione di un provider nascosto, si libera.
  - Con zero provider visibili compare "Nessun provider selezionato" con il pulsante Apri impostazioni.
- **Accessibilità:** la dashboard reagisce a Riduci movimento, Riduci trasparenza e Aumenta contrasto.

### Finestra

`WindowCoordinator` evolve da `EdgeWindowController` e `FullScreenTracker`.

| Modalità | Comportamento |
|---|---|
| Edge | Striscia senza bordi a livello `.statusBar`, invariata. |
| Standard | Livello `.normal`; il frame si salva e si ripristina. |
| Flottante | Livello `.floating`, senza rubare il focus. |
| Tutto schermo | Nativo, partendo da Standard o Flottante. All'uscita ripristina il livello flottante, se era attivo. |

- Si persistono la modalità desiderata, la preferenza flottante e il monitor preferito.
- Se il monitor viene staccato, la finestra torna su uno schermo disponibile.

### Animazioni (decisione ibrida)

- Niente più orologio alla radice che ridisegna tutta la vista. Ogni elemento animato ha il suo `TimelineView` locale e piccolo, a frequenza bassa:
  - anelli: 20 fps;
  - pulsare: 20 fps;
  - telemetria: 20 fps.
- Le pause restano quelle di oggi: finestra coperta, schermo spento, Riduci movimento, Statiche.
- Griglia e banda di scansione diventano ferme, come trama tenue del fondo.
- Il raggio del grafico va via insieme al grafico.
- Le transizioni sugli eventi usano `withAnimation` da 0,2 s.
- La CPU si misura nella build release, con le richieste in attesa visibili.

## Fasi

Ogni fase ha il proprio piano e passa per revisione e merge.

1. **Modello, Claude e UI:**
   - tipi nuovi e riduttore;
   - adattatore Claude con `claude agents`;
   - etichette di provenienza delle quote;
   - le tre zone, il Dettaglio e le Statistiche come scheda;
   - provider nascondibili;
   - finestra Flottante;
   - animazioni ibride e misura della CPU.

   Codex resta sulle fonti attuali. Antigravity compare con stato "da configurare".
2. **Codex:**
   - adattatore app server per le quote, con fixture e schema 0.174;
   - installer di `~/.codex/hooks.json`, che richiede OK;
   - sessioni da hook più rollout.
3. **Antigravity:**
   - adattatore `agy usage --json`, scritto dopo aver visto una risposta reale;
   - installer degli hook IDE, che richiede OK;
   - verifica di `ask_question`.

   L'attesa di approvazione resta `unavailable`, come chiede la specifica.
4. **Claude, hook aggiuntivi:**
   - hook asincroni `PermissionRequest`, `PreToolUse` e `PostToolUse` per `AskUserQuestion` ed `ExitPlanMode`, `StopFailure` e `Notification`;
   - testo delle richieste nel Dettaglio.

   Cambiano `settings.json`, quindi serve OK.
5. **Consegna:**
   - aggiornare la matrice delle capacità;
   - screenshot delle tre modalità;
   - misure;
   - elenco di cosa resta parziale;
   - reinstallazione, solo con OK.

## Test

- **Decoder:** fixture reali anonimizzate; campi opzionali, valori sconosciuti, valori null.
- **Riduttore:** duplicati, ordine invertito, richieste risolte, dati datati, riuso del PID.
- **Quote:** reset scaduto, conteggio senza denominatore, più bucket, nessuna somma tra fonti.
- **Installer:** configurazioni preesistenti, wrapper della statusline, rimozione selettiva.
- **Preferenze:** migrazione delle chiavi, provider nascosti, modalità finestra.
- **Manuali:** le quattro modalità di finestra, la rimozione di un monitor, sleep e wake, la CPU a riposo e con richieste visibili.

## Lasciato al costruttore

- Nomi di file e tipi, secondo le convenzioni del repo.
- Il trasporto del relay, purché locale e non bloccante: file o socket Unix.
- Le soglie esatte di larghezza per il layout stretto.

## Precisazioni dopo la lettura del costruttore

Sono mie scelte, salvo dove indicato.

- **`claude agents`, mappatura (§5.2 della specifica).** Il campione reale del Mac contiene pid, cwd, kind, startedAt, sessionId, name e status.

  | Campo | Valore | Diventa |
  |---|---|---|
  | `status` | `busy` | `working` |
  | `status` | `waiting` | `awaitingApproval` se `waitingFor` è `permission prompt`, `sandbox request` o `worker request`; `awaitingAnswer` se è `input needed` o `dialog open` |
  | `status` | `idle` | `idle` |
  | `state` (sessioni background) | `working` | `working` |
  | `state` | `blocked` | attesa |
  | `state` | `done` | `done` |
  | `state` | `failed` | `failed` |
  | `state` | `stopped` | `idle` |
  | `pid` presente | — | `processAlive`, controllando anche `startedAt` contro il riuso del PID |

  - Una sessione che manca dall'output con processo morto passa a `noProcess`. Finisce in "Inattive e concluse" con l'etichetta "processo terminato" e sparisce dopo 24 ore.
  - Se il comando va in errore o in timeout, l'ultimo elenco resta marcato `stale` e non diventa "zero sessioni".
  - Le sessioni trovate solo da `claude agents`, cioè senza hook, sono valide: è l'elenco ufficiale.
  - Gli hook arricchiscono le sessioni tramite `session_id` = `sessionId`.
- **Codifica.**
  - Il campione reale diventa una fixture anonimizzata.
  - I valori sconosciuti diventano `unknown` e la lettura non si rompe.
  - Il file con lo stato salvato prende una versione; se non si decodifica, si riparte vuoti, come oggi.
- **`Provider`.** Si aggiunge il caso `antigravity` all'enum esistente, senza un tipo nuovo. I valori salvati `claude` e `codex` restano uguali, quindi non serve una migrazione.
- **Fonti delle quote di Claude.**
  - Ogni lettura salva la propria `source` nel JSON esistente. Il campo è opzionale, quindi le righe vecchie hanno origine sconosciuta.
  - Le fonti non si fondono più per finestra. La scheda mostra come principale la fonte con il fetch dal provider più recente, cioè l'API se è attiva e riuscita, altrimenti la statusline, con la sua etichetta.
  - Se due fonti differiscono di più di 5 punti, compare l'indicatore "fonti divergenti" e il Dettaglio le mostra entrambe.
- **Antigravity in fase 1.** Resta visibile, con la scheda "Da configurare: installa la CLI agy".
- **Layout.**
  - Restano tre adattamenti:
    - **largo:** le tre zone 20/50/30;
    - **medio:** quote e sessioni, con il Dettaglio come pannello sopra le sessioni, aperto toccando una riga;
    - **stretto:** una colonna, con il Dettaglio a tutta altezza e un tasto per tornare.
  - Sull'Edge (720 pt di altezza a scala 1) le tre schede quota sono compatte: una ciambella piccola più una riga per finestra.
- **Dettaglio senza richieste.** Mostra la sessione al lavoro più recente. Se non ce ne sono, mostra le Statistiche.
- **Finestra.** `WindowMode.window` mantiene il valore salvato e nella UI si chiama "Standard". Si aggiunge il caso `floating`.
- **Relay.** Il formato attuale `hook <Evento>` resta l'alias per Claude. I sottocomandi per provider arrivano con la fase 2.
- **Animazioni.** Tutti gli elementi a 20 fps, telemetria compresa. Si alza solo dopo la misura.
- **Motore.** `claude agents` è una fonte interrogata a intervalli dentro `CollectorCoordinator`. I suoi aggiornamenti entrano nel riduttore come snapshot, accanto agli eventi degli hook.
- **"Risposta pronta" (scelta di Mauro).**
  - `Stop` e lo stato `done` diventano "Risposta pronta", in verde `#6DE3B1`.
  - Non si usa l'arancio e la sessione non conta tra "aspettano te".
  - Nell'ordine sta subito sotto le richieste.
  - Dopo `finishedWaitExpiry` (2 ore, come oggi) passa a Inattiva.
  - L'arancio e il pulsare restano solo per domande e autorizzazioni.
