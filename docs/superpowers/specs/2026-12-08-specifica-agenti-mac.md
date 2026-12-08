# Specifica di sviluppo — Dashboard agenti AI per macOS

**Documento da consegnare all’agente di sviluppo del progetto esistente.**  
**Versione:** 1.0 — 8 dicembre 2026  
**Lingua dell’interfaccia:** italiano.  
**Stack richiesto:** Swift nativo macOS; conservare AppKit, SwiftUI o la combinazione già utilizzata.

## 1. Incarico

Analizza il repository esistente e modifica l’applicazione fino a ottenere la dashboard descritta qui. Conserva le funzionalità già operative e le preferenze dell’utente. Il lavoro consiste nell’evoluzione dell’app, nel collegamento a sorgenti verificabili e nel miglioramento della UI.

### Requisiti vincolanti

1. Monitorare **Claude Code, Codex e Antigravity IDE standalone** sul Mac.
2. Mostrare separatamente **quote degli account**, **sessioni locali**, **richieste d’intervento** e, quando disponibili, **contesto e consumo della singola sessione**.
3. Adottare uno stile **Minority Report**, futuristico, tecnologico e moderno, secondo i token e i comportamenti della sezione UI.
4. Ottimizzare il layout per **Corsair Xeneon Edge, 2560 × 720 pixel, 32:9**, senza confondere pixel fisici e punti logici macOS.
5. Consentire di mostrare o nascondere ciascun provider dalle impostazioni, per esempio Antigravity.
6. Conservare modalità finestra standard, full-screen nativo, finestra flottante e slider di trasparenza.
7. Sostituire il grafico giornaliero principale con il dettaglio della sessione selezionata e dell’eventuale intervento richiesto.
8. Persistenza delle impostazioni e comportamento corretto con più monitor, sleep/wake e riavvio.
9. Nessun dato inventato: campi mancanti, dati datati e capacità non disponibili devono rimanere riconoscibili.

**Fonte del display:** [specifiche ufficiali Corsair](https://www.corsair.com/uk/en/p/pc-cases/cc-9011306-ww/xeneon-edge-14-5).

### Come utilizzare questa specifica

Le sezioni distinguono fatti documentati, scelte progettuali e verifiche da svolgere sul Mac dell’utente. La verifica svolta per questo documento riguarda documentazione pubblica e, per Codex, lo schema generato da un binario nell’ambiente di preparazione. **Non è stata eseguita una prova sugli account o sul progetto dell’utente.**

Le parti che richiedono fixture o verifica di versione sono attività di implementazione, non funzionalità già garantite. Non presentare una capacità incompleta come terminata. Se la versione installata non espone un dato, implementare lo stato degradato e documentare il limite preciso.

## 2. Analisi iniziale del repository

Prima di cambiare l’architettura:

- Identificare framework UI, target macOS, gestione finestra, storage delle preferenze e infrastruttura di raccolta già presente.
- Inventariare ogni dato visualizzato e la sua fonte: quale comando, hook, file o richiesta lo produce; account coinvolto; frequenza; significato; timestamp.
- Identificare in particolare le richieste già dirette ad Anthropic. Stabilire se recuperano quote, sessioni o altro, quali credenziali impiegano e quale contratto documentato utilizzano. Non rimuovere un’integrazione funzionante solo perché esiste una lettura locale parziale.
- Verificare installazioni e versioni dei tre prodotti attraverso i rispettivi comandi di versione/help e metadati dell’app. Non aggiornare automaticamente i programmi dell’utente.
- Conservare la semantica dei toggle provider e dello slider esistenti, con una migrazione esplicita se serve cambiare le chiavi.
- Individuare i test già presenti. Aggiungere verifiche per parser, riduttore di stato e finestre; evitare una riscrittura o dipendenze nuove prive di necessità.
- Registrare una matrice delle capacità per la configurazione reale: disponibile, parziale, non disponibile, da configurare.

## 3. Distinzioni che il modello deve rappresentare

| Informazione | Ambito | Regola |
|---|---|---|
| Sessioni e attività | Questa macchina e il runtime osservato | Una conversazione salvata non dimostra che sia attiva |
| Domanda o autorizzazione | Singola sessione/richiesta | Richiede un evento o stato esplicito |
| Contesto | Singola conversazione | Non è il consumo cumulativo né la quota dell’abbonamento |
| Token consumati | Richiesta/sessione, secondo la sorgente | Aggregazione solo con semantica e deduplicazione verificate |
| Quota residua e reset | Account e specifico gruppo/finestra | Può riflettere il lavoro su altri dispositivi |
| Collegamento del collector | Integrazione locale | Un errore del collector non equivale a errore dell’agente |

La disponibilità dell’account può essere acquisita attraverso un client locale che comunica con i server del provider. Non descrivere questa modalità come funzionamento offline.

Per Claude, elenco sessioni e attese possono essere locali. La quota ricevuta dalla statusline è uno snapshot: questo documento **non prescrive un endpoint Anthropic non documentato** per ottenere quote sempre aggiornate. Per Codex il canale quota è l’app server. Per Antigravity il comando quota della CLI e il monitoraggio dell’IDE sono integrazioni distinte.

### Matrice iniziale delle capacità

| Provider/superficie | Quote | Sessioni e attività | Richieste di intervento |
|---|---|---|---|
| Claude Code | Snapshot statusline; ulteriori fonti esistenti da verificare | Export CLI e hook | Stato CLI e hook, con limiti documentati |
| Codex | App server autenticato, lettura quote | Hook; app server nel suo ambito; riconciliazione verificata | Hook di permesso e richieste app server; copertura delle superfici da collaudare |
| Antigravity IDE | CLI quota, con associazione IDE/account da verificare | Hook ufficiali dell’IDE | Domande da verificare con fixture; attese di approvazione non garantite |

La matrice deve essere aggiornata dall’agente di sviluppo dopo le prove. La dashboard deve rendere utilizzabili anche i dati già supportati quando un’altra capacità manca.

## 4. Architettura comune

### Componenti proposti

| Componente | Responsabilità |
|---|---|
| `ProviderAdapter` | Contratto comune per stato integrazione, sessioni, eventi, quote e capacità |
| `CollectorCoordinator` | Avvio/arresto degli acquisitori, polling, backoff, riconciliazione |
| `HookRelay` | Piccolo eseguibile locale che riceve gli hook e inoltra dati |
| `SessionStore` | Identità, stato, richieste pendenti, ordine degli eventi |
| `QuotaStore` | Quote per account/gruppo/finestra e provenienza |
| `DashboardViewModel` o equivalente esistente | Proiezioni per provider visibili e selezione stabile |
| `WindowCoordinator` | Finestra specifica, full-screen, livello flottante, opacità, monitor |
| `SettingsStore` | Preferenze persistenti e migrazioni |

Riutilizzare i moduli esistenti se svolgono già queste responsabilità. I nomi sono proposte interne, non API dei provider.

Il collector gira nel contesto dell’utente. Può essere un insieme di actor/task nell’app; un helper separato è utile se la raccolta deve continuare quando la UI non è aperta. Non introdurre un demone privilegiato di sistema per questo scopo. Il ciclo di vita della raccolta deve essere esplicito e coerente con quello già previsto dal prodotto.

### Contratti dati minimi

| Entità | Campi essenziali proposti |
|---|---|
| Identità sessione | provider, installazione/profilo, macchina, ID nativo, eventuale ID sottoagente |
| Sessione | identità, nome, progetto/cwd, modello opzionale, stato lavoro, vitalità, ultimo evento, inizio stato, provenienza |
| Richiesta pendente | sessione, tipo, testo/comando se fornito, ID nativo se disponibile, ID locale distinto, capacità d’azione, istante osservazione |
| Quota | provider, account/profilo, gruppo, finestra, percentuale usata o residua, conteggio opzionale, reset, sorgente |
| Provenienza | versione adapter/provider, modo di acquisizione, ricevuto alle, lettura completata alle, istante del dato provider se noto |
| Capacità | enumerazione sessioni, attività, domande, approvazioni, contesto, consumo, quota, apertura sessione, controllo diretto |
| Stato integrazione | pronto, configurazione necessaria, login richiesto, versione/schema non supportato, errore temporaneo, disabilitato |

Usare identificativi stabili e valori opzionali reali. Un ID creato dal collector non deve essere inviato come se fosse un request ID del provider.

Stato del lavoro, vitalità e qualità del dato sono dimensioni separate. Per esempio, una sessione può avere ultimo stato “al lavoro” ma connessione del monitor degradata. Il silenzio non prova che sia ferma.

### Regole del riduttore di stato

- Idempotenza: un evento duplicato non duplica sessioni, token o richieste.
- Correlazione con gli ID effettivamente disponibili; rispettare eventi fuori ordine.
- `Stop` o fine turno non equivalgono sempre a chiusura della sessione.
- “Quota esaurita” diventa stato della sessione solo con evidenza riferita alla sessione.
- Mostrare “rilevata in attesa da…” quando non si conosce l’inizio reale dell’attesa.
- Risolvere le richieste quando arriva una chiusura attendibile; non conservarle per sempre dopo una ripresa.
- Riconciliare gli eventi con snapshot e processi quando la sorgente lo consente. Verificare anche istante d’avvio del processo per evitare confusione da riuso del PID.
- Un errore di lettura mantiene lo stato precedente come non aggiornato; una lettura valida vuota è un caso distinto.
- Sottoagenti annidati sotto il progetto/sessione principale, con conteggi definiti in modo da evitare doppioni.

### Quote e freschezza

Conservare separatamente `receivedAt`, `fetchedAt` e `providerAsOf` quando disponibili. Un timer di rendering, una lettura della cache o una callback ripetuta non dimostrano un nuovo fetch del provider.

Normalizzazione: convertire `usedPercent` in residuo solo quando il campo ha davvero quel significato; mantenere il valore originale e la finestra. Valori incoerenti producono un errore di parsing, non una quota inventata. Non sommare percentuali fra sessioni, dispositivi, gruppi o finestre.

Alla scadenza del reset richiedere un nuovo dato; in sua assenza mostrare “in attesa di aggiornamento”. Non ricostruire automaticamente una disponibilità del 100%. Un conteggio senza denominatore va mostrato come conteggio.

Per snapshot passivi, per esempio Claude statusline, usare un’etichetta come “quota rilevata dalle sessioni”. Un timestamp di ricezione locale non deve essere etichettato come certificazione della freschezza sul server.

### Esecuzione e trasporto

- Usare `Process` con percorso dell’eseguibile e array di argomenti, stdout/stderr separati, timeout, cancellazione e limite di output. La GUI non deve dipendere dal PATH di una shell interattiva.
- Non costruire comandi di shell concatenando nomi di progetto, testo dei prompt o payload ricevuti.
- Un solo fetch in corso per account/provider; accorpare richieste simultanee.
- Per le quote interrogabili, partire da circa 60 secondi in foreground e rallentare in background; adattare a limiti/errori reali, rispettare Retry-After quando disponibile e introdurre backoff e jitter. Questi sono default proposti, non limiti ufficiali.
- Non avviare turni AI per leggere metriche. L’osservazione deve essere indipendente dalla generazione.
- Gli hook devono inoltrare rapidamente; un collector spento non deve bloccare il lavoro. Il formato di risposta neutra è specifico per provider: vedi le sezioni dedicate.
- Preferire IPC locale nel contesto utente o una coda privata; se si usa HTTP, limitarlo al loopback e autenticare l’ingestione. Non esporre un pannello di controllo sulla rete senza una funzione esplicita.
- Conservare metadati e dettagli necessari, evitando dump integrali di credenziali, ambiente e conversazioni nei log. I contenuti degli agenti sono dati da visualizzare, non istruzioni da eseguire.
- Se si leggono transcript come ripiego, usare decoder versionati, lettura incrementale, gestione di rotazione/troncamento e fixture; non bloccare il main thread con scansioni complete.
- Alla chiusura del collector arrestare solo processi ausiliari di cui la dashboard è proprietaria; mai terminare gli agenti osservati.


## 5. Connettore Claude Code

Verifica documentale: 8 dicembre 2026. Questa sezione distingue **interfacce documentate** e **scelte implementative proposte**. Non sono stati eseguiti comandi nell’installazione dell’utente. L’adattatore alimenta l’app Swift esistente; non richiede una nuova applicazione o una nuova sessione del modello.

### 1. Contratto e responsabilità

**Proposta:** separare quattro acquisitori: elenco sessioni, eventi degli hook, snapshot della statusline, telemetria facoltativa. Il coordinatore normalizza i dati; la UI nativa riceve modelli già pronti. Lo stato locale appartiene a macchina e sessione; la quota appartiene all’account. Non sommare percentuali provenienti da sessioni o computer diversi dello stesso account.

Ambito della quota: [limiti condivisi dell’account Claude](https://support.claude.com/en/articles/11647753-how-do-usage-and-length-limits-work).

L’integrazione iniziale osserva solamente. Non invia prompt, non aggiorna Claude Code automaticamente e non risponde a richieste di autorizzazione. L’interfaccia può portare l’utente alla sessione usando un collegamento verificato dall’app; un pulsante di approvazione richiede un successivo contratto di controllo, distinto dall’osservazione.

### 2. Elenco ufficiale delle sessioni

**Documentato:** usare questi comandi tramite il binario Claude configurato:

```sh
claude --version
claude agents --json --all
```

Il JSON include sessioni vive e sessioni background; `--all` conserva anche quelle concluse. La tabella interattiva di `claude agents` ha un ambito diverso dal suo export JSON. Non leggere `~/.claude/jobs/` come un’API stabile.

| Campo documentato | Presenza e significato |
| --- | --- |
| `cwd`, `kind`, `startedAt` | Sempre; directory, `interactive`/`background`, timestamp Unix in millisecondi |
| `id`, `state` | Sessioni background; ID breve e `working`, `blocked`, `done`, `failed`, `stopped` |
| `pid`, `status` | Processo vivo; PID e `busy`, `waiting`, `idle` |
| `waitingFor` | Con `waiting`: `permission prompt`, `input needed`, `sandbox request`, `worker request`, `dialog open` |
| `sessionId`, `name` | Quando disponibili; UUID completo e nome |

Agent View nasce in v2.1.139, ma questo non certifica la disponibilità di tutti i campi nelle prime versioni. È ancora research preview: verificare le capacità effettive del binario.

Fonti: [CLI reference](https://code.claude.com/docs/en/cli-reference#cli-commands), [schema JSON](https://code.claude.com/docs/en/agent-view#list-sessions-as-json), [semantica degli stati](https://code.claude.com/docs/en/agent-view#read-session-state-from-a-script), [versioni](https://code.claude.com/docs/en/agent-view#version-history).

**Proposta di implementazione:** usare `Process` con percorso eseguibile e argomenti separati, catturando stdout/stderr separatamente. Nessuna shell costruita con nomi di progetto. Una sola lettura in corso; intervallo iniziale di 2 secondi quando la dashboard è visibile, da validare sul Mac. Rallentare quando nascosta, sospendere durante lo sleep, rileggere al risveglio. Timeout ed errori conservano l’ultimo elenco come non aggiornato: non diventano “zero sessioni”.

Decodifica tollerante a campi nuovi e valori sconosciuti. Identità proposta: macchina + profilo/configurazione + `sessionId`; ripiego su `id` background, quindi PID e avvio. Collegare `session_id` degli hook al `sessionId` del CLI.

Regole UI proposte: `waiting` o `blocked` richiedono attenzione; `busy` indica elaborazione; `done` indica risposta pronta; `failed` errore; `stopped` fermata. Non trasformare ogni `idle` in una richiesta d’intervento. Conservare separatamente stato del lavoro e vitalità del processo: una sessione background può essere riprendibile senza processo vivo. Se osservata già in attesa, mostrare “rilevata in attesa da…”: non inventare l’ora originaria del blocco.

### 3. Hook osservativi per dettagli e notifiche

**Documentato:** gli hook command ricevono JSON su stdin. Campi comuni utili: `session_id`, `cwd`, `transcript_path`, `hook_event_name`. `PermissionRequest` aggiunge `tool_name` e `tool_input`, ma **non** `tool_use_id`; non copre le richieste di rete del sandbox. `PreToolUse` può intercettare `AskUserQuestion` e `ExitPlanMode`. `Stop` segnala fine risposta, non chiusura sessione, e non copre gli interrupt dell’utente.

Fonti: [input comune](https://code.claude.com/docs/en/hooks#common-input-fields), [PermissionRequest](https://code.claude.com/docs/en/hooks#permissionrequest), [interazione utente](https://code.claude.com/docs/en/hooks#tools-that-require-user-interaction), [Stop](https://code.claude.com/docs/en/hooks#stop).

**Proposta di sottoscrizioni:**

| Eventi | Utilizzo nella dashboard |
| --- | --- |
| `SessionStart`, `SessionEnd` | Arricchire registro e riconciliazione |
| `UserPromptSubmit`, `Stop`, `StopFailure` | Attività, risposta pronta, errore |
| `PermissionRequest` | Descrizione della richiesta di permesso |
| `PreToolUse` per `AskUserQuestion` e `ExitPlanMode` | Domanda o piano proposto |
| `PostToolUse`, `PostToolUseFailure` per gli stessi tool | Chiudere il dettaglio quando risolto |
| `Notification` | Copertura supplementare, inclusi prompt del sandbox |

Un evento preliminare non prova che l’utente stia ancora aspettando: riconciliare il dettaglio con il prossimo stato CLI. Non costruire un ID di richiesta “ufficiale” da un campo assente; assegnare un identificatore interno e conservarne la correlazione per sessione.

Configurazione proposta: hook `type: command`, `async: true`, piccolo helper che inoltra il payload al servizio locale e termina. Gli hook asincroni sono documentati come non bloccanti; devono avere un proprio limite temporale perché il timeout ordinario non viene applicato dopo l’avvio asincrono. L’helper non produce output su stdout, termina con 0 e non restituisce `decision`, `permissionDecision`, `updatedInput`, `updatedPermissions` o contesto aggiuntivo. Se il collector non risponde, abbandona la consegna; la sessione continua. Non usare hook di tipo prompt/agent per monitorare.

Fonte: [hook in background](https://code.claude.com/docs/en/hooks#run-hooks-in-the-background).

I transcript sono una sorgente di storico, non un indicatore di vitalità: percorso ordinario `~/.claude/projects/<project>/<session>.jsonl`, sottoagenti nella sottocartella della sessione. Preferire `transcript_path` ricevuto, rispettando `CLAUDE_CONFIG_DIR`; non avviare scansioni complete a ogni aggiornamento.

Fonte: [dati applicativi locali](https://code.claude.com/docs/en/claude-directory#application-data).

### 4. Quote e contesto dalla statusline

**Documentato:** la statusline riceve JSON della sessione. `rate_limits.five_hour` e `rate_limits.seven_day` possono contenere `used_percentage` e `resets_at`, espresso in secondi Unix. Disponibilità dipendente da piano/provider; per gli abbonamenti la pagina cita Pro, Max e Ultra. I dati compaiono dopo la prima risposta API; finestre assenti sono ammesse e vengono eliminate quando scadono. `spend_limit` riguarda un gateway e non va scambiato per quota dell’abbonamento.

Lo script gira localmente senza consumare token. Eventi e `refreshInterval` possono rieseguirlo, ma la documentazione **non garantisce che una riesecuzione ricarichi la quota dal provider**. `context_window` rappresenta il contesto dell’ultima risposta, non consumo cumulativo. Da v2.1.336 `used_percentage` locale può riferirsi alla soglia di compattazione automatica; usare un’etichetta coerente oppure calcolare esplicitamente la percentuale sulla capacità completa.

Fonti: [dati disponibili](https://code.claude.com/docs/en/statusline#available-data), [aggiornamenti](https://code.claude.com/docs/en/statusline#when-the-status-line-updates), [contesto](https://code.claude.com/docs/en/statusline#context-window-fields).

**Proposta di modello:** conservare valore, finestra, reset, sessione/profilo sorgente, `receivedAt`, `valueChangedAt` e `providerFetchedAt` facoltativo. Quest’ultimo rimane nullo se non fornito da una fonte verificabile. Il timer può aggiornare `receivedAt`, mai inventare una nuova lettura del provider. Non usare `valueChangedAt` come prova di freschezza: una quota può restare invariata anche dopo una lettura valida.

Nella UI distinguere “ultimo dato locale” da “quota aggiornata dal provider”. A reset trascorso, indicare attesa di un nuovo dato; non impostare automaticamente 100% disponibile. A campo assente mostrare indisponibile, mantenendo eventualmente lo storico separato. Percentuali e timestamp non validi non diventano zero. Con più sorgenti dello stesso account, preservare la provenienza e rilevare divergenze, senza sommare quote né lasciare che una semplice callback periodica decida quale sia più recente.

Non implementare un comando inventato `claude usage --json`, né usare `claude -p` con un prompt per ottenere metriche. `/usage` è documentato come comando interno alla sessione; può mostrare una copia locale precedente quando il recupero dei limiti fallisce. Non è stato verificato un equivalente standalone JSON per quota su richiesta.

Fonti: [comandi](https://code.claude.com/docs/en/commands#all-commands), [errori di recupero quota](https://code.claude.com/docs/en/costs#when-the-usage-request-fails).

### 5. Preservare configurazioni esistenti

**Proposta:** rileggere il JSON prima della modifica, conservare copia e manifest delle sole integrazioni dell’app, applicare una modifica atomica e verificare che il file non sia cambiato nel frattempo. Aggiungere i propri handler agli array degli hook, evitando duplicati; non rimpiazzare `hooks` o altre chiavi.

`statusLine` è una configurazione singola: se già presente, inserire un wrapper che duplica stdin verso il collector e inoltra lo stesso input al comando originale, mantenendone stdout, contesto d’esecuzione e opzioni. Conservare `padding`, `refreshInterval` e altri campi; non modificare l’aspetto del terminale. Registrare l’originale fuori dallo schema delle impostazioni. Alla rimozione ripristinarlo solo se il wrapper installato è ancora quello attivo; preservare modifiche successive dell’utente.

Le impostazioni hanno precedenze e molti cambiamenti agli hook si ricaricano durante la sessione. Rispettare policy gestite e hook disabilitati: segnalare integrazione limitata, senza aggirare la configurazione.

Fonti: [precedenze](https://code.claude.com/docs/en/settings#settings-precedence), [ricaricamento](https://code.claude.com/docs/en/settings#when-edits-take-effect), [configurazione statusline](https://code.claude.com/docs/en/statusline#manually-configure-a-status-line).

### 6. Consumo cumulativo: estensione facoltativa

**Documentato:** OpenTelemetry espone `claude_code.token.usage` per richiesta, distinto in `input`, `output`, `cacheRead`, `cacheCreation`, con `session.id`. Input esclude le due categorie cache. Con v2.1.326+, `OTEL_RESOURCE_INCLUDE_HOST=1` aggiunge `host.name`/`host.id`. È possibile un collector locale. Il totale sull’evento di completamento del sottoagente copre solo la richiesta finale: non sommarlo ai contatori del run.

**Proposta:** attivare questa estensione solo se serve davvero consumo per sessione/macchina. Aggregare rispettando temporality delta/cumulative, cache e provenienza dei sottoagenti. Non tradurre token in percentuale residua dell’abbonamento con un denominatore inventato. Il pannello operativo può essere completo senza il grafico giornaliero.

Fonti: [identità macchina](https://code.claude.com/docs/en/monitoring-usage#identify-the-machine-a-session-ran-on), [contatore token](https://code.claude.com/docs/en/monitoring-usage#token-counter), [sottoagenti](https://code.claude.com/docs/en/monitoring-usage#subagent-completed-event).

### 7. Verifiche di accettazione

Verificare: campi opzionali e nuovi valori non rompono il parser; attesa, risposta pronta e processo assente rimangono distinti; collector spento non ostacola Claude; callback ripetute non ringiovaniscono la quota; reset scaduto non produce disponibilità inventata; installazione e rimozione preservano hook/statusline preesistenti. Infine controllare che il monitoraggio a riposo non invii alcun prompt al modello e che un errore CLI produca dati non aggiornati, non la scomparsa artificiale delle sessioni.


## 6. Connettore Codex

### 6.1 Quote tramite app server

Usare il protocollo ufficiale dell’app server con il profilo autenticato corretto. Per un processo di proprietà della dashboard, il trasporto iniziale più semplice è stdio, con un messaggio JSON per riga.

```sh
codex --version
codex app-server
```

Dopo l’avvio inviare `initialize` e attendere la risposta; quindi `initialized`. Solo dopo eseguire le letture.

Esempio sintetico di messaggi client, da validare sullo schema della versione installata:

```json
{"id":1,"method":"initialize","params":{"clientInfo":{"name":"mac_agent_dashboard","title":"Mac Agent Dashboard","version":"1.0.0"}}}
{"method":"initialized","params":{}}
{"id":2,"method":"account/read","params":{"refreshToken":false}}
{"id":3,"method":"account/rateLimits/read"}
```

Il primo e il secondo messaggio non vanno inviati insieme senza attendere l’inizializzazione. Non chiamare `thread/start` o `turn/start` per recuperare quote.

Leggere `rateLimitsByLimitId` quando presente; `rateLimits` è la rappresentazione compatibile a bucket singolo. Ogni finestra può esporre `usedPercent`, `windowDurationMins` e `resetsAt`. Conservare bucket e finestra invece di presumere sempre cinque ore e una settimana. Gestire `account/rateLimits/updated` e gli errori separatamente. La quota qui è quella dell’account supportato dal servizio; l’autenticazione API key e la fatturazione API non devono essere interpretate come abbonamento ChatGPT.

Questa parte usa fatti del [protocollo ufficiale App Server](https://developers.openai.com/codex/app-server/). Nel corso della preparazione è stato anche generato e ispezionato lo schema di **codex-cli 0.172.0-alpha.2** in un ambiente separato. Non è la versione verificata sul Mac dell’utente.

### 6.2 Contratto effettivo della versione installata

Generare il protocollo con lo stesso binario utilizzato dalla dashboard:

```sh
codex app-server generate-json-schema --out ./artifacts/codex-schema
```

Conservare versione e fixture anonimizzate nel progetto di sviluppo. Questo comando genera descrizioni del protocollo; non richiede una conversazione AI. Decodificare campi opzionali e nuovi valori in modo tollerante. Accendere capacità sperimentali soltanto se necessarie e collaudate.

Nel decoder distinguere:

- risposte con `id`, `result` oppure `error`;
- notifiche senza ID;
- richieste server con ID, che possono richiedere una risposta del client;
- messaggi parziali nello stream, righe spezzate e riconnessioni.

Gli ID del protocollo possono essere numerici o stringa: mantenerne il tipo. Non scrivere log diagnostici sullo stream JSON del processo. Se l’app server termina, mantenere la UI viva e applicare backoff al riavvio del solo processo di proprietà della dashboard.

### 6.3 Sessioni: ambito del server e hook locali

Un app server avviato soltanto per leggere le quote **non va considerato automaticamente collegato a ogni sessione già aperta nel Mac**. `thread/list` comprende lo storico; `thread/loaded/list` elenca thread caricati nel runtime interrogato. La copertura delle superfici CLI, desktop ed editor va verificata.

Strategia proposta:

1. Riutilizzare l’enumerazione funzionante già presente nel progetto, documentandone le evidenze.
2. Usare `thread/list`/`thread/read` per metadati e arricchimento, senza classificare tutte le conversazioni salvate come attive.
3. Ricevere hook dalle installazioni configurate per osservare anche sessioni avviate fuori dalla dashboard.
4. Usare gli eventi app server quando la connessione osserva effettivamente quel thread.
5. Presentare copertura parziale durante bootstrap o per una superficie non collegata. Non avviare/riprendere in massa conversazioni solo per popolare l’elenco.

Per una connessione con copertura effettiva, mappare i dati verificati dello schema:

| Evidenza | Uso nella dashboard |
|---|---|
| `thread/status/changed`, stato `active` | Al lavoro, salvo flag di attesa |
| `waitingOnApproval` | Attende autorizzazione |
| `waitingOnUserInput` | Attende risposta |
| `idle` | Inattiva/pronta; non equivale a sessione chiusa |
| `systemError` | Errore |
| `notLoaded` | Non caricata in quel runtime, non prova dell’assenza su tutto il Mac |
| `turn/started`, `turn/completed` | Ciclo del turno |
| `item/started`, `item/completed` | Ultima attività |
| `thread/tokenUsage/updated` | Consumo riportato dal runtime |
| `serverRequest/resolved` | Chiusura della richiesta pendente corrispondente |

Per collegarsi a un server esistente, usare esclusivamente trasporti e modalità ufficialmente supportati dalla versione; non indovinare socket o appropriarsi della gestione di altri client.

### 6.4 Hook per l’osservazione locale

La [documentazione ufficiale degli hook Codex](https://learn.chatgpt.com/docs/hooks) descrive `hooks.json` nell’ambito utente (`$CODEX_HOME/hooks.json`, normalmente `~/.codex/hooks.json`) e nel progetto fidato. I payload usano, fra gli altri, `session_id`, `cwd`, `hook_event_name` e `transcript_path` opzionale.

Installare handler osservativi, preservando gli hook esistenti e rispettando il flusso di revisione/fiducia del prodotto. Non modificare direttamente registri di trust e non usare flag che saltano tale revisione.

Proposta di eventi da collegare e collaudare:

- `SessionStart`, `SessionEnd`: registro delle sessioni.
- `UserPromptSubmit`, `Stop`, `Interrupt`: stato del turno.
- `PreToolUse`, `PostToolUse`: attività e dettagli.
- `PermissionRequest`: richiesta di autorizzazione.
- `PreModelRequest`, `PostModelRequest`: eventuale consumo per richiesta.
- `SubagentStart`, `SubagentStop`: relazioni fra sessione e sottoagenti.

Usare handler asincroni dove supportati e un relay rapido. `SessionEnd` rimane sincrono secondo il contratto. Nessun handler deve introdurre decisioni, contesto o continuazioni del modello. Per gli eventi che richiedono JSON in output, come `Stop`, usare una risposta vuota valida `{}`; negli altri casi rispettare il contratto neutro documentato.

`PermissionRequest` descrive il permesso ma non promette un request ID app server riutilizzabile. Conservare una richiesta osservata separata da un’eventuale richiesta controllabile. Verificare il rilevamento delle domande per ogni superficie: gli hook non coprono uniformemente tutti gli strumenti.

### 6.5 Dettaglio delle richieste e controllo

Lo schema locale verificato comprende:

- `item/commandExecution/requestApproval`;
- `item/fileChange/requestApproval`;
- `item/permissions/requestApproval`;
- `item/tool/requestUserInput`.

Conservare `threadId`, `turnId`, `itemId` e l’ID della richiesta server, se disponibili. Il nome esatto presente nello schema prevale sulle abbreviazioni nei titoli della documentazione.

La prima versione deve almeno mostrare la richiesta e consentire di raggiungere l’app. Il controllo diretto è una capacità aggiuntiva: abilitarlo soltanto per richieste ricevute da una connessione capace di rispondere, ancora aperte e identificate senza ambiguità. Un evento da hook o una riga di log, da soli, non autorizzano a inviare risposte al protocollo.

### 6.6 Token e contesto

`thread/tokenUsage/updated` distingue `total` e `last`, oltre a `modelContextWindow` quando disponibile. Non sommare ripetutamente il totale cumulativo a ogni notifica. Il consumo cumulativo non è l’occupazione corrente del contesto.

Se si usano metriche `PostModelRequest`, gestire tentativi, errori, annullamenti e dati assenti; non sommare contemporaneamente contatori app server e contatori hook relativi alle stesse richieste. Scegliere una fonte canonica e registrare la copertura temporale. Non ricavare una percentuale di contesto da un totale cumulativo senza una formula documentata e validata per quella versione.

### 6.7 Prove specifiche

Verificare handshake, account non autenticato, cambi account, parsing di più bucket, risposta con campi null, interruzione dello stream e riconnessione. Provare due sessioni avviate al di fuori della dashboard. Verificare che thread salvati ma non attivi non compaiano come “al lavoro”; che una richiesta risolta scompaia; che un sottoagente non crei doppioni; che nessun fetch quota generi turni del modello.


## 7. Connettore Antigravity

Verifica documentale: **8 dicembre 2026**. Ambito: dashboard nativa macOS scritta in Swift. I nomi di componenti, stati e proprietà proposti sotto appartengono alla dashboard; non sono API Google. Le chiamate non sono state eseguite su un account dell’utente.

### 1. Decisione tecnica e capacità separate

Implementare due componenti indipendenti: `AntigravityQuotaAdapter`, che interroga la CLI ufficiale, e `AntigravityIDEHookAdapter`, che riceve gli eventi dell’IDE standalone. Una quota disponibile non dimostra che il monitor delle sessioni funzioni; una sessione osservata non identifica automaticamente l’account delle quote.

| Capacità della dashboard | Condizione per abilitarla |
| --- | --- |
| Quote dell’account CLI | CLI compatibile, autenticazione valida, risposta decodificata |
| Attività delle conversazioni IDE | Hook dell’IDE installati e almeno un evento valido osservato |
| Domande all’utente | Coppia di eventi dello strumento domanda verificata sulla versione installata |
| Attesa di approvazione dei comandi | **Non verificata:** non abilitarla deducendola dall’inattività |
| Quote condivise CLI ↔ IDE standalone | **Non documentate esplicitamente:** confronto obbligatorio con l’account e la UI IDE |
| Risposta/approvazione dalla dashboard | Esclusa da questa prima integrazione di monitoraggio |

### 2. Quote: contratto documentato e limite dello schema

Il comando ufficiale, disponibile da **Antigravity CLI 1.5.22**, è:

```sh
agy usage --json
```

Restituisce quote per gruppo di modelli e limite, quantità residua espressa come percentuale o conteggio, e reset. La documentazione descrive il controllo del backend e l’equivalenza con la modalità `/usage` non interattiva; il comando non è disponibile con autenticazione tramite Gemini API key. Non enumera le conversazioni dell’IDE. [AG1]

**Schema ancora da acquisire:** la pagina ufficiale non pubblica un JSON completo specifico delle quote. Una guida di migrazione open source, archiviata, indica per la precedente risposta nativa `command.data.groups`, `remaining_fraction` e `reset_time`. Sono indizi storici utili, non un contratto verificato della versione installata. Non costruire il decoder di produzione copiando lo schema normalizzato del vecchio pacchetto. [AG2]

Prima attività implementativa: eseguire il comando sul Mac di sviluppo, registrare versione CLI, exit status e una fixture anonimizzata, quindi definire il decoder sulla risposta effettiva. Se l’envelope o un valore essenziale sono sconosciuti, restituire `unsupportedSchema`; non trasformare un errore in quota zero. Il formato JSON generale delle risposte a prompt non basta a dimostrare la struttura del comando quote. [AG3]

Come requisito di progetto, usare il sottocomando supportato con versione minima 1.5.22. Non introdurre automaticamente una chiamata a modello come fallback. Le note ufficiali della versione 1.1.11 documentano che le query `/usage` gestite direttamente in print mode non avviano turni e non consumano quota; versioni precedenti richiedono un’analisi distinta. [AG4]

#### Modello interno e aggiornamento

Normalizzare in un modello della dashboard composto da `provider`, `accountKey?`, `groupKey`, `groupLabel`, `windowLabel`, `remainingFraction?`, `remainingCount?`, `resetAt?`, `fetchedAt`, `providerAsOf?`, `sourceVersion` e `freshness`. Questi sono campi proposti, non nomi del JSON Google.

Conservare separati percentuale e conteggio; assenza significa sconosciuto. Non derivare un numero di token da una percentuale. Non sommare limiti sovrapposti né mostrare una quota Antigravity come disponibilità dell’abbonamento Claude Code o Codex: anche un gruppo denominato Claude/GPT appartiene qui al provider Antigravity.

Le finestre dipendono dal piano: i piani Pro pagati e Ultra prevedono limiti di cinque ore e settimanali; Free/Plus hanno quota settimanale. I consumi dipendono dal lavoro e i limiti possono cambiare. Mostrare dunque i gruppi e le finestre effettivamente restituiti, senza creare sempre quattro barre fisse. [AG5]

Politica proposta: un fetch alla volta; aggiornamento ogni 60 secondi mentre la dashboard è attiva, ogni cinque minuti in background, e su richiesta. Timeout iniziale 15 secondi, attese crescenti dopo errori, nessuna raffica al risveglio. Sono parametri della nostra app, non limiti Google. Conservare l’ultima risposta valida marcandola datata dopo un errore; visualizzare “letta alle…” usando `fetchedAt`. Il momento della lettura non certifica l’istante di aggiornamento del backend. Alla scadenza del countdown richiedere un nuovo dato senza portare autonomamente la barra al 100%.

### 3. Autenticazione e corrispondenza con l’IDE

La CLI può riutilizzare un profilo valido nel portachiavi macOS; in assenza di sessione serve il normale accesso interattivo. La documentazione descrive credenziali condivise tra App, CLI ed estensioni IDE, ma questo non prova da solo l’identità del bacino di quota dell’IDE standalone. La modalità Gemini API key non crea una sessione account. [AG6]

Eseguire il collector nel contesto dell’utente connesso, lasciando autenticazione e rinnovo alla CLI. La dashboard conserva soltanto i risultati necessari. Prevedere `notInstalled`, `upgradeRequired`, `loginRequired`, `unsupportedAuthMode`, `unavailable` e `ready`; nessun accesso interattivo nascosto avviato dal timer.

Per il primo collegamento, verificare account mostrato dalla CLI e account dell’IDE, quindi confrontare gruppi, residui e reset in tempi ravvicinati. Salvare la corrispondenza verificata per quella configurazione; invalidarla a cambio account. Se manca un’identità attendibile nella risposta, mantenerla sconosciuta invece di ricavarla da percorsi o nomi dei progetti. Fino alla verifica, usare l’etichetta “Quota account Antigravity tramite CLI”.

### 4. Sessioni: interfaccia ufficiale dell’IDE standalone

Esiste una strada ufficiale: gli hook dell’IDE standalone si configurano in `.agents/hooks.json` oppure `~/.gemini/config/hooks.json`. La documentazione espone sei eventi: `SessionStart`, `PreInvocation`, `PostInvocation`, `PreToolUse`, `PostToolUse`, `Stop`. Il payload JSON su stdin comprende `conversationId`, `hookEventName`, `workspacePaths`, `transcriptPath` e `modelName`; per l’IDE la radice dati è `~/.gemini/antigravity-ide`. Le chiamate strumento hanno `toolCall.id/name/args`; `Stop` include `fullyIdle` e `terminationReason`. Non è elencato un evento dedicato alle approvazioni in attesa. [AG7]

#### Installazione e trasporto proposti

Distribuire un piccolo eseguibile Swift della dashboard, denominato qui `DashboardHookRelay`. L’installer fonde una voce identificabile nel JSON esistente, conserva una copia di ripristino e rimuove soltanto quella voce alla disconnessione. Usare percorsi assoluti quotati correttamente per il comando; non richiedere che il processo erediti il PATH del terminale.

Il relay legge il payload, lo limita e valida, assegna un identificatore di ricezione e lo inoltra tramite IPC locale al collector. Se il collector non risponde entro un breve limite, deposita un record nella coda privata della dashboard e termina. La posizione della coda è scelta dalla nostra app, non è un percorso Antigravity. L’inoltro deve completarsi rapidamente e non dipendere da rete o refresh delle quote.

Per preservare le decisioni del runtime, il contratto documentato permette `{"decision":"allow"}` in `PreToolUse`, che demanda alla policy normale; usare `{}` negli eventi senza campi obbligatori e, in `Stop`, una decisione diversa da `continue`. Non usare `auto_approve`, né iniettare messaggi. [AG7]

Il file globale può interessare più superfici Antigravity. Classificare la provenienza usando i metadati e il percorso effettivamente ricevuti, conservando `unknownSurface` quando non sono riconoscibili. Non etichettare ogni evento globale come IDE. Creare o aggiornare una conversazione anche al primo evento diverso da avvio: l’app potrebbe essere partita più tardi.

#### Riduttore di stato proposto

| Evidenza osservata | Stato interno prudente |
| --- | --- |
| Avvio conversazione | Presente, attività iniziale |
| Inizio invocazione modello | Elaborazione |
| Fine invocazione | Risposta del modello ricevuta; non basta per chiudere il turno |
| Inizio/fine strumento | Attività pendente/risolta, correlata per identificatore |
| Arresto con attività residue | Turno terminato, attività in background |
| Arresto completamente inattivo | Turno concluso, con motivo conservato |
| Nessuna evidenza recente | Stato non aggiornato; non “richiede input” |

La tabella è una scelta applicativa. Conservare ordine di ricezione, provenienza e campi di correlazione; rendere l’ingestione idempotente. Il silenzio può essere generazione lunga, rete, sospensione del Mac o perdita di eventi. Dopo riavvio del collector ripristinare lo storico come storico, finché arrivano nuove evidenze.

### 5. Domande, approvazioni e ricostruzione

La documentazione include lo strumento `ask_question`. Proposta: il relativo evento precedente alla chiamata crea `questionRequested`; il successivo con lo stesso identificatore la risolve. Verificare su una sessione reale quando la domanda diventa visibile e come vengono riportati risposta, annullamento ed errore prima di attivare la notifica “richiede risposta”. Una chiamata generica iniziata e non ancora conclusa non dimostra un dialogo di autorizzazione. [AG7]

Per l’approvazione dei comandi lasciare `permissionWaitDetection = unavailable` finché non esiste evidenza specifica riproducibile. Herdbell dichiara di mostrare le richieste Antigravity usando hook e registrazioni locali, lasciando l’approvazione all’IDE; la sua pagina non documenta però un protocollo sufficiente a riprodurre questo rilevamento. Trattarla come prova di una possibile integrazione, non come schema pubblico. [AG8]

Usare il `transcriptPath` osservato soltanto per ricostruzione opzionale: aggiornamenti del file non equivalgono a eventi live garantiti. Il decoder dei transcript richiede fixture proprie e versione riconosciuta. Non presumere di scoprire retroattivamente tutte le conversazioni già aperte prima dell’installazione degli hook; la schermata di collegamento deve verificare l’arrivo di eventi da una nuova conversazione IDE.

### 6. Criteri di completamento dell’adattatore

La consegna è accettabile quando: due conversazioni IDE restano distinte; una domanda risolta scompare correttamente; un comando lungo non produce falsi avvisi; un turno con lavoro in background non risulta concluso; riavvio e duplicazione eventi non corrompono lo stato; quote sconosciute restano sconosciute; cambio account invalida la corrispondenza; chiusura del collector lascia gli agenti operativi. Conservare fixture anonimizzate per tali casi. L’assenza di supporto alle approvazioni deve essere visibile nelle capacità dell’adattatore, senza bloccare quote e attività già verificate.

### Fonti

- [AG1] [Google: Model quotas](https://antigravity.google/docs/cli/commands/usage/).
- [AG2] [agy-cli-usage: Migration to native Agy usage](https://github.com/abruption/agy-cli-usage#migration-to-native-agy-usage), progetto archiviato, usato solo per gli indizi di schema.
- [AG3] [Google: Headless mode](https://antigravity.google/docs/cli/headless/).
- [AG4] [Google: release CLI 1.1.11](https://github.com/google-antigravity/antigravity-cli/releases/tag/1.1.11).
- [AG5] [Google: Plans](https://antigravity.google/docs/plans/).
- [AG6] [Google: Authenticate](https://antigravity.google/docs/install/).
- [AG7] [Google: Hooks](https://antigravity.google/docs/hooks/), sezioni IDE standalone, contratto I/O, strumenti ed eventi.
- [AG8] [Herdbell: confronto delle integrazioni](https://herdbell.com/blog/claude-code-vs-codex-vs-cursor).


## 8. Interfaccia, stile e finestra macOS

### 1. Obiettivo e vincoli del progetto esistente

Evolvere l’applicazione Swift nativa già presente nel repository. Prima di modificare la UI, identificare se usa AppKit, SwiftUI o un’integrazione fra i due, le preferenze esistenti e la gestione attuale delle finestre. Riutilizzare componenti, chiavi persistenti e infrastruttura funzionanti; una riscrittura completa non è richiesta.

Requisiti vincolanti dell’utente:

- Stile **Minority Report**, futuristico, tecnologico e moderno.
- Display di riferimento Corsair Xeneon Edge, 2560 × 720 pixel, 32:9.
- Provider configurabili: Claude Code, Codex e Antigravity; un provider può essere tolto dalla visualizzazione.
- Modalità finestra standard e full-screen.
- Modalità finestra flottante e trasparenza regolabile tramite slider.
- Lista delle sessioni locali; disponibilità degli account; dettaglio dell’intervento richiesto.

Il layout usa dimensioni logiche e spazio effettivo della finestra: **2560 × 720 sono pixel del display, non una misura da imporre come punti AppKit**. Tenere conto delle conversioni fra coordinate della finestra e backing store e del cambio di monitor. [M1]

### 2. Struttura dell’interfaccia

Una fascia superiore compatta e tre zone sottostanti. Le proporzioni sono un punto di partenza sul formato panoramico, non vincoli assoluti su qualsiasi finestra.

| Zona | Larghezza iniziale | Componenti |
|---|---:|---|
| Disponibilità | 20% | Schede dei provider visibili, ciambella principale, limiti secondari, reset e affidabilità del dato |
| Sessioni di questo Mac | 50% | Elenco delle sessioni, filtri compatti, stato, progetto, ultima attività, tempo nello stato |
| Dettaglio | 30% | Richiesta, errore o attività della sessione selezionata; azione per raggiungerla |

Calcolare le percentuali sulla larghezza disponibile dopo margini e separatori. Ogni zona gestisce il proprio scorrimento se necessario; evitare lo scorrimento orizzontale dell’intera dashboard. Sotto una larghezza utile sufficiente, rendere il dettaglio un pannello apribile o una vista di secondo livello: preservare testi leggibili anziché comprimere tutte le colonne. La soglia va provata sull’app e sullo scaling reale del Mac.

#### Fascia superiore

Mostrare nome del Mac, conteggio delle sessioni al lavoro, conteggio delle richieste che attendono l’utente, accesso alle impostazioni e controllo della presentazione della finestra. I conteggi seguono i provider visibili. Un indicatore discreto segnala connettori degradati o dati non aggiornati; i dettagli tecnici restano nella diagnostica.

#### Schede delle quote

Una scheda compatta per ogni provider visibile, con nome, account/profilo abbreviato, percentuale **residua** esplicitamente etichettata, finestra o gruppo di quota, prossimo reset e stato di aggiornamento. Il numero centrale deve essere più evidente della decorazione circolare.

Più limiti dello stesso account rimangono distinti: una ciambella per il limite selezionato e barre o righe secondarie per gli altri. Non calcolare una media fra finestre, gruppi di modelli o provider. Non scegliere automaticamente la percentuale minima fra gruppi che l’utente potrebbe non utilizzare. La selezione del limite mostrato deve avere un’etichetta e persistere se applicabile.

Se il dato è mancante, mostrare `—` o `Non disponibile`; se è vecchio, conservare l’ultimo valore con etichetta `Ultimo dato: …`. Un errore di raccolta non deve trasformarsi in `0%` residuo. Se il backend fornisce un conteggio e non una percentuale, mostrare quel conteggio e non inventare un denominatore per completare la ciambella.

#### Elenco delle sessioni

Riga: icona/provider, progetto o nome sessione, stato leggibile, ultima attività rilevata e tempo trascorso nello stato. Il numero di righe visibili dipende dall’altezza effettiva; puntare a 6–8 righe sul layout di riferimento quando lo scaling lo consente. Nome completo e percorsi possono apparire nel dettaglio.

Distinguere almeno: `Al lavoro`, `Attende risposta`, `Attende autorizzazione`, `Inattiva`, `Conclusa`, `Errore`, `Stato non aggiornato`. Un limite account raggiunto deve diventare stato della sessione solo quando la fonte lo conferma per quella sessione. Silenzio dei log o assenza di eventi non dimostrano completamento, blocco o errore.

All’apertura dare priorità alle richieste d’intervento, poi al lavoro in corso. Inattive e concluse possono avere un gruppo comprimibile. Mantenere identità e selezione stabili durante gli aggiornamenti; un click non deve finire sulla riga successiva perché l’elenco si è riordinato. Non cambiare automaticamente la sessione selezionata mentre l’utente legge o interagisce.

#### Dettaglio della sessione

Sostituire il grafico giornaliero con questo pannello; lo storico può essere raggiungibile in `Statistiche`.

Per una richiesta mostrare progetto, agente, motivo dell’attesa, testo della domanda o comando quando effettivamente disponibile, tempo di attesa e azione primaria per aprire la sessione o l’app. Se si conosce soltanto lo stato, indicare che il contenuto è disponibile nell’app di origine. Non ricostruire una domanda inventata dai soli segnali di stato.

Risposta o approvazione dentro la dashboard sono controlli subordinati alle capacità reali del connettore. In assenza di un canale verificato, l’azione resta `Apri nell’app`. Per una sessione al lavoro mostrare poche attività recenti, contesto e consumo locale quando disponibili. Contesto, consumo cumulativo e quota account hanno etichette diverse. Una percentuale di completamento del lavoro appare soltanto se esiste un dato attendibile fornito dalla fonte.

### 3. Stile Minority Report: requisito di accettazione

L’interfaccia deve trasmettere tecnologia attraverso gerarchia, precisione dei dati, livelli visivi e movimento controllato. Realizzare un linguaggio HUD originale ispirato all’immaginario Minority Report. Il requisito va verificato su gerarchia, materiali, accenti, tipografia e stati della UI, usando anche dati reali.

Token iniziali proposti, centralizzati in un tema e adattabili al codice esistente:

| Token | Valore iniziale / uso |
|---|---|
| Fondo profondo | `#050B14` |
| Superficie pannelli | `#0B1726`, traslucida quando richiesto |
| Superficie selezionata | `#102B3B` |
| Accento principale | Ciano `#46D9FF` |
| Accento secondario | Blu `#4D8DFF` |
| Testo principale | `#EAF6FF` |
| Testo secondario | `#A3B8C9` |
| Intervento richiesto | Ambra `#FFBE55` |
| Errore confermato | Corallo `#FF6D7A` |
| Completamento | Verde `#6DE3B1` |

Questi colori sono una proposta progettuale, non un’identità ufficiale dei provider. Verificare contrasto sulle superfici effettive e al livello di trasparenza selezionato.

Pannelli con bordi sottili, separazioni luminose leggere, piccoli dettagli geometrici agli angoli, ombre morbide e luminosità concentrata su selezione e interventi. Una trama tecnica molto discreta può dare profondità al fondo; non deve attraversare il testo con contrasto elevato. I loghi identificano il provider; i colori semantici identificano lo stato.

Tipografia: font di sistema per etichette e frasi; cifre monospaziate per quote e timer; monospace per comandi e identificatori. Come base progettuale usare testo operativo 14–16 pt, etichette secondarie 11–13 pt e percentuali 28–36 pt, con densità adattata alla finestra. Evitare di ottenere più righe riducendo indiscriminatamente il testo.

Animazioni brevi e funzionali, circa 150–250 ms per selezione e transizioni; interpolazione delle ciambelle quando cambia un valore; un segnale discreto all’arrivo di una richiesta. Le superfici ferme non richiedono animazioni continue. Nessun movimento deve simulare dati inesistenti. Rispettare `accessibilityDisplayShouldReduceMotion`, `accessibilityDisplayShouldReduceTransparency`, contrasto aumentato e differenziazione senza solo colore; reagire alle notifiche di cambiamento. [M2][M3]

### 4. Impostazioni dei provider

Il requisito esplicito è poter nascondere un provider. Modellare quindi la **visibilità** separatamente dall’eventuale abilitazione della raccolta: per esempio `visibleProviders` distinto da un eventuale `monitoringEnabled` già presente.

Il toggle `Mostra Antigravity` deve aggiornare immediatamente schede, righe, contatori, dettaglio e notifiche della dashboard relative a quel provider. Non termina processi degli agenti, non cancella sessioni, non rimuove credenziali e non elimina dati conservati. La raccolta mantiene la semantica già definita dal progetto; non trasformare silenziosamente un filtro visivo in un comando che spegne il monitoraggio. Non è obbligatorio aggiungere due controlli all’utente: la separazione può rimanere nel modello interno.

Ricalcolare gli spazi delle schede fra i provider visibili. Se la sessione selezionata appartiene a un provider nascosto, liberare il dettaglio in modo esplicito. Se tutti sono nascosti, mostrare `Nessun provider selezionato` e un pulsante `Apri impostazioni`, senza presentare lo stato come assenza di sessioni. Persistenza e riattivazione devono mantenere le preferenze precedenti del provider.

### 5. Modalità finestra e trasparenza

Gestire presentazione e preferenze mediante un coordinatore della **specifica finestra dashboard**, sul Main Actor; non usare un generico primo elemento di `NSApp.windows`, che potrebbe essere la finestra impostazioni. AppKit espone `NSWindow` come classe Main Actor. Se il progetto usa SwiftUI, mantenere la UI SwiftUI e collegare il coordinatore alla NSWindow effettiva; non riscrivere l’app in AppKit solo per questi controlli. [M1]

#### Standard, full-screen e flottante

| Modalità | Comportamento richiesto |
|---|---|
| Standard | Finestra spostabile/ridimensionabile, livello `.normal`, dimensione e posizione ripristinabili |
| Full-screen | Full-screen nativo del display scelto, con controllo e menu per uscirne |
| Flottante | Finestra sopra le normali finestre nello Space corrente, livello `.floating`, senza sottrarre continuamente il focus |

Per il full-screen usare `toggleFullScreen(_:)` e il comportamento `.fullScreenPrimary` dove appropriato. Sincronizzare le impostazioni con le notifiche/eventi reali di ingresso e uscita, compresi pulsante verde e scorciatoie di sistema. Bloccare richieste di transizione sovrapposte. Un semplice allargamento del frame non equivale al full-screen nativo. [M4][M5]

La preferenza flottante resta memorizzata quando si entra in full-screen; il livello flottante viene temporaneamente sospeso per tale presentazione e ripristinato dopo l’uscita se prima era attivo. Questa è la semantica progettuale richiesta, non un’affermazione che le due API siano universalmente incompatibili. Gli attuali toggle possono essere conservati; la UI deve rendere chiaro quale impostazione è temporaneamente sospesa.

`NSWindow.Level.floating` porta la finestra sopra quelle di livello normale; non promette sovrapposizione a ogni dialogo di sistema o a ogni Space full-screen. Non usare livelli riservati come `screenSaver` per ottenere un “sempre sopra” forzato. `collectionBehavior` distingue supporto full-screen e comportamento negli Spaces: “visibile in tutti gli Spaces” deve restare un’opzione separata se già esistente, non una conseguenza automatica del toggle flottante. [M5][M6]

#### Slider di trasparenza: preservare la semantica esistente

Ispezionare prima l’implementazione attuale. Se lo slider modifica l’alpha dell’intera finestra, **preservare tale comportamento e le preferenze salvate**: `NSWindow.alphaValue` rappresenta l’alpha della finestra. Non sostituirlo silenziosamente con un effetto cosmetico applicato al solo fondo. [M7]

Se il progetto non ha ancora una semantica definita, si raccomanda uno slider `Opacità sfondo` che renda trasparenti le superfici lasciando il testo opaco: `window.alphaValue = 1`, `window.isOpaque = false`, sfondo finestra trasparente e alpha applicato ai layer del fondo. La proprietà `isOpaque` descrive l’opacità della finestra; non è lo slider. [M8] La raccomandazione non autorizza a rimuovere la trasparenza effettiva già richiesta e implementata.

Etichettare correttamente la scala: con `Opacità`, 100% significa opaco; con `Trasparenza`, 0% significa opaco. Evitare inversioni fra label e valore persistente. Mostrare il numero corrente, aggiornare in tempo reale durante il trascinamento e salvare senza riavvio. Non impostare `ignoresMouseEvents = true` come effetto collaterale della trasparenza: l’interfaccia deve rimanere utilizzabile.

Per una nuova implementazione, proporre un minimo leggibile e un comando immediato per tornare all’opacità piena; non restringere arbitrariamente il range di uno slider già funzionante. La finestra impostazioni deve rimanere raggiungibile anche al minimo. In full-screen usare per default il fondo pieno, conservando il valore scelto per la finestra flottante e ripristinandolo all’uscita; se il progetto possiede già una scelta diversa, mantenerla o migrare esplicitamente. Quando macOS richiede “Riduci trasparenza”, usare superfici opache senza cancellare la preferenza utente. [M3]

#### Persistenza e più monitor

Persistono provider visibili, modalità desiderata, preferenza flottante, valore e semantica dell’opacità, frame normale e monitor preferito. Riutilizzare il sistema di preferenze già presente. AppKit offre salvataggio/ripristino del frame con `setFrameAutosaveName`; gestire comunque il caso del monitor disconnesso riportando la finestra su un display disponibile. [M9] Non modificare la risoluzione di sistema per adattare l’app.

### 6. Criteri di accettazione

1. La dashboard sul display panoramico presenta le tre zone e rende riconoscibile lo stile Minority Report anche con dati reali, dati mancanti e provider nascosti.
2. Lo stato locale e la quota account restano riconoscibili e separati; assenza del dato non è rappresentata come zero.
3. Nascondere Antigravity rimuove solo la sua presenza nell’esperienza visibile; nessuna sessione agente viene terminata. Riattivazione e riavvio ripristinano le preferenze.
4. Con zero provider visibili appare lo stato vuoto corretto; con uno o due il layout si ridistribuisce senza schede vuote.
5. Selezione, focus della tastiera e contenuto del dettaglio rimangono stabili all’arrivo di aggiornamenti.
6. Non vengono mostrati controlli di approvazione/risposta per connettori che non li supportano realmente.
7. Standard → flottante → full-screen → uscita ripristina livello, frame e opacità previsti, anche usando i controlli macOS.
8. Lo slider conserva la semantica e i valori esistenti; il minimo non rende irraggiungibili le impostazioni.
9. Cambio di scaling, ridimensionamento e disconnessione dello schermo non producono testi tagliati o finestre irrecuperabili.
10. Riduci movimento, riduci trasparenza e contrasto aumentato ricevono una risposta coerente; gli stati hanno etichette oltre ai colori.
11. Nessun aggiornamento dati genera oscillazioni di selezione, riaperture della finestra o sottrazione continua del focus.

### Fonti Apple

- **[M1]** [NSWindow: contenuto, coordinate, Main Actor e ciclo della finestra](https://developer.apple.com/documentation/appkit/nswindow)
- **[M2]** [accessibilityDisplayShouldReduceMotion](https://developer.apple.com/documentation/appkit/nsworkspace/accessibilitydisplayshouldreducemotion)
- **[M3]** [accessibilityDisplayShouldReduceTransparency](https://developer.apple.com/documentation/appkit/nsworkspace/accessibilitydisplayshouldreducetransparency)
- **[M4]** [toggleFullScreen(_:)](https://developer.apple.com/documentation/appkit/nswindow/togglefullscreen(_:))
- **[M5]** [NSWindow.CollectionBehavior](https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct)
- **[M6]** [NSWindow.Level](https://developer.apple.com/documentation/appkit/nswindow/level-swift.struct)
- **[M7]** [NSWindow.alphaValue](https://developer.apple.com/documentation/appkit/nswindow/alphavalue)
- **[M8]** [NSWindow.isOpaque](https://developer.apple.com/documentation/appkit/nswindow/isopaque)
- **[M9]** [setFrameAutosaveName(_:)](https://developer.apple.com/documentation/appkit/nswindow/setframeautosavename(_:))


## 9. Piano di implementazione e consegna dell’agente

Procedere per incrementi verificabili nel repository esistente.

1. **Audit e compatibilità:** inventario delle fonti esistenti, versioni, account/profili, capacità e preferenze. Salvare fixture anonimizzate per i payload realmente disponibili.
2. **Modello e collector:** separare identità, stato, richieste, quote e freschezza. Implementare riduttori idempotenti e acquisizione fuori dal main thread.
3. **Provider:** integrare e verificare Claude, Codex e Antigravity indipendentemente. Per Antigravity distinguere subito quote CLI e attività IDE.
4. **UI:** realizzare fascia superiore e layout 20/50/30, dettaglio selezionato e tema Minority Report. Applicare gli stessi stati anche con dati parziali.
5. **Preferenze e finestra:** migrare conservativamente provider visibili, full-screen, floating, slider, frame e display preferito.
6. **Integrazione reale:** confrontare quote con le UI originali e riprodurre attese, risoluzioni, errori, sleep/wake e riavvii.
7. **Consegna:** indicare file modificati, modalità di avvio, prove eseguite, screenshot nei tre modi finestra e capacità ancora parziali.

Non dichiarare raggiunto il monitoraggio completo delle attese Antigravity finché il riconoscimento delle approvazioni non è stato effettivamente dimostrato. Analogamente, non dichiarare sempre aggiornata una quota Claude ottenuta soltanto da callback locali.

## 10. Criteri di accettazione complessivi

| Caso | Risultato atteso |
|---|---|
| Provider visibile con quota valida | Scheda con valore, ambito, gruppo/finestra e reset coerenti |
| Dato quota assente | “Non disponibile”, mai 0% implicito |
| Cache o snapshot passivo | Provenienza e aggiornamento etichettati correttamente |
| Reset trascorso senza nuova risposta | Attesa aggiornamento, nessun 100% automatico |
| Stesso account da più sessioni | Un unico valore per bucket/finestra, niente somme |
| Sessione al lavoro ma silenziosa | Nessuna falsa richiesta d’intervento |
| Richiesta esplicita | Evidenza nella riga e dettaglio corretto |
| Richiesta risolta | Indicatore e dettaglio pendente aggiornati |
| Processo terminato o collector disconnesso | Stati distinti e nessuna sessione fantasma presentata come verificata |
| Dashboard avviata dopo gli agenti | Riconciliazione delle sorgenti disponibili e copertura dichiarata |
| Provider nascosto | Scheda, righe e contatori visibili coerenti; nessun agente terminato |
| Tutti i provider nascosti | Stato vuoto con accesso alle impostazioni |
| Aggiornamenti durante un click | Selezione, focus e destinazione dell’azione stabili |
| Full-screen da pulsante verde/menu | Preferenze sincronizzate con lo stato reale |
| Floating → full-screen → uscita | Ripristino del comportamento finestra concordato |
| Slider trasparenza | Effetto immediato, scala corretta, persistenza e controlli raggiungibili |
| Cambio display/scaling | Layout leggibile e finestra recuperabile |
| Collector spento durante un hook | L’agente continua normalmente |
| Integrazione rimossa | Ripristino selettivo dei soli cambiamenti della dashboard |
| Monitoraggio a riposo | Nessun prompt automatico, nessun aggiornamento pesante continuo della UI |

### Verifiche tecniche da privilegiare

- Test dei decoder con campi opzionali, valori sconosciuti e fixture delle versioni supportate.
- Test del riduttore con duplicati, ordine invertito, richieste risolte e dati datati.
- Test di migrazione delle preferenze e installazione/rimozione degli hook con configurazioni preesistenti.
- Verifiche manuali dei modi finestra sul display effettivo e su una finestra ridotta.
- Misurazione di CPU/memoria a riposo e con più sessioni. Evitare scansioni complete periodiche, refresh dell’intera vista a ogni token e animazioni perpetue.
- Registrare esattamente ciò che non è stato provato. Un fallback visivo onesto non equivale a supporto tecnico completo.

## 11. Risultato finale richiesto

Una console nativa macOS tecnologica e moderna, pronta da tenere sul display panoramico: le quote dicono quale disponibilità resta, la lista mostra le sessioni osservate su questo Mac e il dettaglio permette di capire dove intervenire. Tutte le impostazioni già richieste rimangono utilizzabili e persistenti.

La qualità della consegna dipende anche dalla correttezza degli indicatori: stati e numeri devono provenire da evidenze reali, con limiti e freschezza rappresentati in modo comprensibile.

