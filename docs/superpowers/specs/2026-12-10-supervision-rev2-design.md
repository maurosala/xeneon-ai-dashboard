# Console di supervisione, revisione 2: design

**Fonte dei requisiti:** "Xeneon AI Dashboard — Specifiche tecniche e UI/UX, revisione 2", consegnata da Mauro il 10 dicembre 2026. Copia: [`2026-12-10-supervision-rev2-input.md`](2026-12-10-supervision-rev2-input.md), qui "la specifica". Questo documento registra:
- le decisioni prese con Mauro;
- lo stato reale del codice;
- dove ci si discosta dalla specifica.

## Perché

La dashboard deve rispondere a colpo d'occhio, sull'Edge e senza interazioni continue, a cinque domande:
- chi lavora;
- chi ha finito;
- chi mi aspetta;
- quale sessione merita attenzione ora;
- quanta quota resta.

Oggi il dettaglio segue già la richiesta più urgente, ma in modo basilare:
- non ha regole di priorità complete;
- non segnala le nuove richieste mentre si legge un'altra sessione;
- il ticker ripete sempre gli stessi numeri;
- quando non c'è nulla di urgente il pannello destro mostra le statistiche invece di un quadro operativo.

## Stato attuale (verificato nel codice, branch `feat/console-phase3`)

- **`DetailSelection`** (Core) ha tre modi, `.follow`, `.pinned(sessionID)` e `.statistics`. In follow sceglie, nell'ordine:
  1. la sessione in attesa con `since` più vecchio;
  2. altrimenti la sessione al lavoro più recente;
  3. altrimenti `.statistics`.
  - **Uscire dal pin:** un secondo tocco sulla riga fissata (layout wide), la chiusura del dettaglio (medium e narrow), oppure la sessione che scompare o viene nascosta.
- **Pulsante "Show most urgent":** rimosso oggi. Mauro ha scelto di reintrodurlo come vuole la specifica (§3.4).
- **Righe:** `SessionGroups` le raggruppa in richieste (dalla più vecchia), pronte, al lavoro e "Inactive and ended", chiudibile. Ogni gruppo è ordinato con `SessionSnapshot.isOrderedBefore`. Gli errori (`.failed`) finiscono negli inattivi.
- **Ticker (`TelemetryLine`):** mostra limiti 5h, conteggi, token di oggi e ora della lettura Anthropic. Scorre sempre.
- **Impostazioni:** Appearance (sfondo, opacità con minimo 60% senza sfocatura, sfocatura, animazioni Live/Static), Window (Edge, Standard, Floating), Providers ("Show …"), Anthropic Limits. Le preferenze stanno in UserDefaults (`ConsolePreferencesKeys`, `AppearanceStore`).
- **Token per sessione:** esistono già nella tabella SQLite `usage` (`session_id`). L'occupazione del contesto invece non è raccolta da nessuna parte.
- **Testo delle richieste:** domanda, piano, comando e tipo di errore, tenuti solo in memoria (fase 4).
- **Lingua:** tutta l'interfaccia è in inglese (decisione di Mauro di oggi). Le etichette italiane della specifica vengono tradotte. README e documenti restano in italiano.

## Obiettivi, non-obiettivi, anti-obiettivi

**Obiettivi**
- Regole di priorità centralizzate e testabili in Core: P0–P5 con gli spareggi e senza oscillazioni.
- Supervisione AUTO/MANUAL con indicatore e pulsante, e segnalazione delle nuove richieste in MANUAL.
- Preferenza "Supervision".
- Activity Stream nella colonna centrale e ticker trasformato in registro degli eventi.
- Pannello destro più ricco per richiesta, lavoro, risposta pronta e riepilogo "SYSTEM OPERATIONAL".
- Etichette che distinguono quota account, uso del Mac, token della sessione e contesto.

**Non-obiettivi**
- Nessuna nuova modalità finestra.
- Nessun cambio a gestione del monitor, `NSWindow.Level`, opacità o sfocatura: si preservano e si verificano.
- Nessun nuovo connettore e nessuna riscrittura di quelli esistenti.
- Nessuna occupazione del contesto: non c'è una fonte. Lo si dichiara come capacità parziale.

**Anti-obiettivi**
- Leggere il contenuto delle conversazioni. L'anteprima della risposta (§4.3) non si fa.
- Scrivere su disco testi di richieste o eventi nuovi.
- Pannello destro che salta tra sessioni di pari priorità o a ogni cambio di strumento.
- Approvare qualcosa automaticamente.

## Approcci considerati

**Activity Stream: da dove vengono gli eventi**
- **A. Eventi hook grezzi.** Rumorosi: un turno di Claude produce decine di Read/Bash. Lasciano anche buchi per Codex via app-server e per `claude agents`, che non passano dagli hook.
- **B. Solo cambi di stato delle sessioni.** Uniformi tra i provider e leggibili, ma perdono "lettura file".
- **C. Ibrido** (scelto da Mauro):
  - le righe principali sono i cambi di stato;
  - gli strumenti diventano righe secondarie attenuate, solo quando lo strumento cambia, senza ripetizioni consecutive;
  - ogni riga indica la fonte;
  - la cronologia sta in memoria (circa 200 eventi) e si ricostruisce all'avvio dal registro recente.

**Risposta pronta contro sessione al lavoro in AUTO**
La specifica (P2 > P3) lascerebbe AUTO fermo per ore su risposte vecchie. Mauro ha scelto: una risposta pronta vince solo per **10 minuti** dal completamento, poi vince la sessione al lavoro.

## Design

### 1. Regole di priorità (Core, nuovo `SupervisionPriority`)

Funzione pura che classifica ogni sessione visibile:

| Livello | Condizione | Spareggio |
|---|---|---|
| P0 | `waiting(...)`: permesso, domanda, piano, sandbox, dialog | la richiesta più vecchia (`since` crescente) |
| P1 | `failed(since:)` con `since` negli ultimi 10 minuti (`readyPriorityWindow`, stesso valore). Nessun requisito sul processo: Codex e Antigravity non sempre lo conoscono. *Scelta mia.* | il più vecchio |
| P2 | `ready` da meno di `AppConstants.readyPriorityWindow` = 10 min | la più recente |
| P3 | `working` | quella già mostrata; altrimenti la più recente |
| P4 | `idle`, `ready` oltre 10 min, `failed` vecchio, `unknown` | — |
| P5 | processo terminato (`noProcess`), sessione conclusa | — |

- Uno stato che non si riesce a classificare resta `unknown`, che è P4, e non viene mai promosso.
- **Scelta AUTO:** la prima sessione di P0, poi P1, P2, P3. Se non ce n'è nessuna, mostra il riepilogo (§4). P4 e P5 non vengono mai scelte da AUTO.
- **Stabilità:** si cambia sessione solo quando cambia il livello della candidata migliore, oppure quando la sessione mostrata esce dal suo livello. A pari livello si resta sulla sessione mostrata, se c'è ancora, per P1, P2 e P3. Per P0 vince sempre la richiesta più vecchia, ma la si ricalcola solo quando una richiesta entra o esce. Un cambio di `lastAction`, cioè dello strumento, non provoca mai un cambio.
- **Ingressi e uscita:** la funzione prende in ingresso la sessione mostrata in quel momento, lo stato proiettato (`VisibleProjection`) e `now`. Restituisce la candidata e il livello.
- **Fonte unica:** la stessa classificazione ordina i gruppi dell'elenco. P1 diventa un gruppo "Errors" tra le richieste e le pronte. Una risposta pronta oltre i 10 minuti resta nel gruppo "ready": l'elenco non cambia, cambia solo la scelta di AUTO.

### 2. Supervisione AUTO / MANUAL (Core `DetailSelection`, esteso)

- **Modi:** `.follow` diventa AUTO, `.pinned` diventa MANUAL, `.statistics` resta.
- **Preferenza `supervisionEnabled`** (UserDefaults, chiave nuova in `ConsolePreferencesKeys`, predefinita `true`):
  - attiva: si parte in AUTO;
  - spenta: si parte in MANUAL senza sessione e il pannello mostra il riepilogo. AUTO non si riattiva da solo.
- **Header del dettaglio:**
  - in AUTO mostra l'indicatore `AUTO · SUPERVISING`, senza pulsante;
  - in MANUAL mostra il pulsante `SHOW MOST URGENT`: seleziona la candidata P0/P1 (altrimenti la migliore) e riattiva AUTO.
  - Con la preferenza spenta, il pulsante seleziona e fissa la sessione e AUTO resta spento. È la distinzione richiesta dalla specifica (§8.5) tra preferenza generale e sospensione temporanea.
- **Resta invariato:**
  - secondo tocco sulla riga e chiusura del dettaglio in medium e narrow riportano ad AUTO;
  - doppio STATISTICS;
  - la sessione fissata che sparisce torna ad AUTO; con la preferenza spenta torna al riepilogo.
- **Nuove richieste in MANUAL (§3.6).** Core espone `unseenRequests`: le sessioni P0 comparse dopo l'ingresso in MANUAL e non ancora mostrate. Quando ce n'è almeno una:
  - il contatore delle attese nella barra in alto si evidenzia, con bordo e glow in ambra;
  - le righe di quelle sessioni ricevono un marcatore "new";
  - il pulsante `SHOW MOST URGENT` si evidenzia.

  La sessione mostrata non cambia mai da sola. Il marcatore si toglie quando la sessione viene mostrata o quando esce da P0.

  *Scelta mia:*
  - a ogni scelta di cosa vedere (tocco su una riga, pulsante, ritorno ad AUTO) si registra l'insieme delle richieste P0 visibili in quel momento (sessione e inizio dell'attesa). È "nuova" una richiesta P0, non mostrata, che non è in quell'insieme: l'utente aveva davanti solo quelle. Decide l'insieme, non l'ora: una richiesta iniziata appena prima della scelta ma comparsa sullo schermo dopo resta nuova. Una nuova attesa della stessa sessione è una richiesta nuova;
  - all'avvio dell'app lo stato non è ancora caricato, quindi le richieste iniziate prima dell'avvio contano come viste; con la preferenza spenta vale la stessa regola. Una richiesta resta evidenziata finché non viene vista o risolta: è voluto, perché richiede attenzione;
  - il pulsante mostra la più vecchia tra le richieste, nuove e non nuove, e azzera le evidenze.
- **`SHOW MOST URGENT` senza P0 né P1** (*scelta mia*): sceglie come AUTO (P2, poi P3), altrimenti il riepilogo. È sempre attivo.
- **Medium e narrow** (*scelta mia*): l'indicatore AUTO e il pulsante stanno nell'header del dettaglio, che lì è un overlay. Chiudere l'overlay riporta ad AUTO, come oggi. Il contatore della barra in alto con l'evidenza ambra è l'unico segnale che resta visibile a dettaglio chiuso.
- **Riga seguita (§5):** la riga della sessione mostrata dal supervisore ha un marcatore. In AUTO ha l'outline già esistente più un'icona "◉".

### 3. Activity Stream (Core `ActivityLog`, nuovo; App `ActivityZone`)

- **Modello**, `ActivityEvent`:
  - `at`;
  - `provider`;
  - `sessionID` (tenuto in `session`) e titolo della sessione;
  - `kind`: needsApproval, needsAnswer, plan, answerReady, startedWorking, toolChanged(nome), error(StopFailureKind?), ended, idle;
  - `attention`: high, medium o low;
  - `source`: hook, appServer, claudeAgents o cli.
- **Come nasce.** Dal confronto tra lo stato precedente e quello nuovo, a ogni ricostruzione dell'engine:
  - un cambio di stato produce una riga principale;
  - un cambio di `lastAction` mentre la sessione è al lavoro produce una riga secondaria, con attention low. Lo stesso strumento ripetuto non ne produce.
- **Fonte.** Nel codice, gli stati delle sessioni nascono solo da due vie. Gli eventi ingeriti, cioè gli hook dei tre provider e i log di sessione, danno la fonte `HOOKS`. Il merge di `claude agents` dà la fonte `CLAUDE AGENTS`. App-server Codex e CLI Antigravity danno solo titoli e quote, non stati, quindi non producono eventi.
- **Limiti e memoria:**
  - si tengono al massimo 200 eventi, i più vecchi escono per primi;
  - tutto in memoria, nessun file nuovo.
- **All'avvio (deciso con Mauro):** l'ingestione riprende dall'offset salvato in SQLite. Per questo non rilegge il registro: le sessioni si ripristinano da `sessions.json`. Lo stream si ricostruisce con un'unica lettura, all'avvio, delle ultime righe di `hook-events.jsonl`:
  - al massimo `AppConstants.activityReplayBytes` = 512 KB;
  - anche il file ruotato, se la coda è corta;
  - limitata alla finestra di 24 h;
  - con il parser degli hook esistente;
  - passata a una macchina a stati temporanea, i cui cambi di stato evento per evento diventano gli eventi dello stream con i timestamp reali.

  È lo stesso file che l'app già legge. Non nasce nessun file nuovo, e il registro contiene solo i campi già tenuti oggi. Le sessioni che vengono solo da `claude agents` non hanno storia: per loro lo stream parte dal primo cambio osservato dopo l'avvio.
- **Privacy.** Solo stato, nome dello strumento, tipo di errore e titolo della sessione. Mai testi di richieste, prompt o risposte.
- **Interfaccia:**
  - sezione `RECENT ACTIVITY` sotto l'elenco nella colonna centrale, con lo spazio verticale che avanza;
  - riga tipo `14:05  CLAUDE  xeneon-dashboard  Needs approval · Bash`;
  - le secondarie sono attenuate;
  - un tocco porta alla sessione, cioè la fissa, quando la sessione esiste ancora;
  - scorrevole, e chiudibile come "Inactive and ended", con preferenza persistente;
  - in 1280×360 parte chiusa se lo spazio non basta;
  - nei layout medium e narrow sta sotto l'elenco e parte chiusa (*scelta mia*).
- **Provider nascosti.** Gli eventi di un provider nascosto non si mostrano (proiezione) ma restano in memoria.

### 4. Pannello destro

- **Richiesta (P0).** Quello che c'è oggi più:
  - lo stato `NEEDS YOU`, che resta testo come oggi ma sopra il tipo specifico (`Waiting for approval` / `Waiting for answer`);
  - il tempo in attesa;
  - il pulsante `OPEN SESSION`, che rinomina l'attuale "Open in app".
- **Al lavoro (P3):**
  - durata dello stato;
  - ultima operazione;
  - gli ultimi 5 eventi della sessione presi dall'Activity Stream;
  - token della sessione di oggi, dalla tabella `usage`, solo se presenti;
  - `OPEN SESSION`.
  - PID, percorso completo e liveness vanno in una sezione `TECHNICAL` chiusa per impostazione predefinita, con stato persistente.
- **Risposta pronta (P2):**
  - ora del completamento;
  - pulsante `READ ANSWER`, che apre la sessione originale come `OPEN SESSION`;
  - nessuna anteprima.
- **Errore (P1):** tipo di errore (`StopFailureKind`), ora, `OPEN SESSION`.
- **Nessuna candidata: riepilogo `SYSTEM OPERATIONAL`.** Sostituisce il ripiego attuale su `.statistics` in AUTO e mostra:
  - conteggi al lavoro, pronte, inattive (lo stesso numero di "Inactive and ended (N)" nell'elenco, sessioni terminate comprese);
  - errori di collegamento delle integrazioni (`IntegrationStatus`), oppure "All sources connected";
  - gli ultimi 5 cambi di stato (senza i cambi di strumento, che restano nel `RECENT ACTIVITY` della sessione).

  Se ci sono richieste o errori recenti (MANUAL, oppure supervisione spenta), il titolo diventa `ATTENTION REQUIRED` in ambra e i conteggi iniziano con `N NEEDS YOU` (ambra) e `N ERRORS` (corallo).

  Le statistiche restano raggiungibili dal pulsante STATISTICS.

### 5. Elenco centrale

- **Ordine dei gruppi:** richieste, errori (nuovo gruppo P1), pronte, al lavoro, "Inactive and ended", chiudibile.
- **Stabilità:** l'ordine dentro un gruppo resta quello di `since`, che non cambia quando cambia lo strumento. L'elenco non si riordina per eventi `Read` o `Write`.
- **Riga:** marcatore della sessione seguita e marcatore "new" (§2).

### 6. Barra superiore e ticker

- **Barra superiore:** `MAU M4 PRO · 2 WORKING · 1 NEEDS YOU · 3 READY`. Il conteggio READY è nuovo. Il blocco "needs you" si evidenzia in caso di `unseenRequests`. Pulsanti invariati.
- **Ticker:**
  - diventa il registro: `14:05 // CLAUDE NEEDS YOU // 14:04 // CODEX ANSWER READY …`, con le sole righe principali e gli ultimi 10 eventi;
  - con Static o Reduce Motion non scorre: mostra gli ultimi eventi che entrano nella larghezza, aggiornati sul posto;
  - senza eventi mostra un'unica riga di stato: i conteggi.
- **Dove finiscono le informazioni che il ticker perde:**
  - i limiti 5h e l'ora della lettura Anthropic sono già sulle card;
  - i token di oggi sono nelle statistiche.

### 7. Card delle quote

Restano come sono. Si aggiungono solo etichette che distinguono:
- quota dell'account, cioè le card;
- uso del Mac, cioè "Tokens today", nelle statistiche e nel riepilogo;
- token della sessione, nel dettaglio.

L'uso del contesto non c'è e viene dichiarato. "~" resta il marchio delle stime.

### 8. Impostazioni

Le quattro sezioni esistenti restano intatte. Se ne aggiunge una quinta, `Supervision`, con un solo toggle: `Follow the most urgent session automatically` (predefinito: attivo).

Va verificato senza modificarlo: opacità, sfocatura, Live/Static, Reduce Motion e le tre modalità finestra con AUTO/MANUAL. La specifica chiede questa verifica nei test F–L.

### 9. Animazioni

- **Live:**
  - breve evidenza di una nuova richiesta (riga e contatore);
  - transizione del pannello destro (`DetailContentKind` esistente);
  - comparsa delle righe dello stream.
- **Static o Reduce Motion:**
  - nessuna pulsazione e ticker fermo;
  - le evidenze restano statiche, come bordo e colore.

  Nessuna funzione dipende dalle animazioni.

## Test (in Core, Swift Testing)

Ogni scenario della specifica che non riguarda l'interfaccia diventa un test sulle regole pure: A, B, C, D, E, O e P. F–L e M–N sono verifiche manuali dal vivo, elencate nel README come checklist, perché il target app non ha test per scelta del progetto. In più:
- P0 sceglie la richiesta più vecchia;
- P2 vince solo entro 10 minuti;
- P3 resta sulla sessione mostrata;
- un cambio di strumento non cambia la scelta;
- `unseenRequests` compare e si azzera;
- l'Activity Stream non duplica gli strumenti ripetuti e rispetta il limite di 200;
- privacy: nessun testo di richiesta negli eventi;
- preferenza spenta: il pulsante seleziona senza riattivare AUTO.

## Lasciato a chi costruisce

Restano decisioni di chi implementa, purché coerenti con lo stile HUD:
- nomi dei tipi;
- layout preciso dello stream;
- testi inglesi esatti (seguendo le etichette sopra);
- icone;
- altezze minime per mostrare lo stream.

## Capacità parziali dichiarate

- Occupazione del contesto: nessuna fonte.
- Anteprima della risposta: esclusa per privacy.
- Fonte degli eventi Codex da app-server e di `claude agents`: la granularità dipende dal polling, quindi un evento può arrivare in ritardo fino all'intervallo di lettura.
- La ricostruzione all'avvio parte da una macchina a stati vuota. Per questo, per una sessione iniziata prima della finestra letta può aggiungere una prima riga, per esempio "Working", che dal vivo non sarebbe comparsa. È un'approssimazione accettata e riguarda solo eventi a bassa o media attenzione.
- Per le sessioni note agli hook, da `claude agents` si registra solo la fine del processo. Interruzioni e ripartenze viste soltanto da `claude agents` non compaiono nello stream, per evitare righe doppie o con lo stato sbagliato.
- Dopo un riavvio, lo stream ha cronologia solo per gli eventi hook: le sessioni che arrivano solo da app-server o da `claude agents` ripartono dal primo cambio osservato.
