# Edge Agent Dashboard — documento di progetto

Data: 2026-12-08 · Stato: bozza da approvare

## 1. Intento e perché

Mauro lavora con più agenti AI in parallelo (Claude Code, nell'app desktop Claude e da terminale; Codex, nell'app desktop Codex). Ha uno schermo secondario **Corsair Xeneon Edge** (14,5", 2560×720, touch) e vuole usarlo come cruscotto sempre acceso per:

- vedere a colpo d'occhio **quali sessioni aspettano una sua risposta** e da quanto (il motivo principale: oggi una sessione ferma su un permesso resta lì finché non se ne accorge);
- tenere sotto controllo il **consumo degli abbonamenti** (Claude Max/Pro, ChatGPT con Codex) rispetto ai limiti a finestra;
- avere **statistiche** su come e quanto usa gli agenti.

Successo = alzando lo sguardo capisce in un secondo se qualcuno lo sta aspettando e quanto margine ha sui limiti.

## 2. Obiettivi, non-obiettivi, anti-obiettivi

**Obiettivi (v1)**
- App nativa macOS **ottimizzata per lo Xeneon Edge** (a tutto schermo, layout a tre colonne, vedi §5), ma usabile anche come **finestra normale ridimensionabile su qualsiasi schermo**, con layout che si adatta alla forma della finestra.
- Limiti abbonamento Claude e Codex: finestra 5h e settimanale, % usata e tempo al reset.
- Elenco sessioni recenti con stato: *aspetta te* / *al lavoro* / *ferma*.
- Statistiche: token/giorno ultimi 14 giorni (Claude vs Codex), totale di oggi, progetti top.
- Storico conservato oltre la pulizia automatica dei log (Claude Code tiene ~30 giorni).
- Parte al login; se c'è l'Edge ci si posiziona da sola, altrimenti apre una finestra normale.
- Schermi sempre accesi mentre l'app gira (vedi §6).

**Non-obiettivi (v1)**
- Interazione: niente tap per saltare dentro una sessione. Solo lettura.
- Gemini: escluso finché Mauro non usa Gemini CLI (l'app/web Gemini non lascia dati locali). L'architettura deve permettere di aggiungere una fonte senza toccare la UI.
- Costi in € / API a consumo: Mauro usa abbonamenti.
- Sessioni di claude.ai chat web/app (non Claude Code): nessun dato locale.

**Anti-obiettivi** (fallimento anche se "funziona")
- Rompere o alterare la status line o il comportamento attuale di Claude Code / Codex.
- Mostrare dati sbagliati con aria sicura: se un valore è stimato o mancante va detto (es. "~" o "n/d"), non inventato.
- Pesare sul Mac (CPU/batteria) per un display passivo.
- Inviare dati fuori dalla macchina: nessun dato lascia il Mac, tranne una lettura GET dei propri limiti da Anthropic, disattivabile (vedi 2026-12-08-anthropic-usage-limits-design.md).

## 3. Vincoli e fatti accertati

- macOS 27.2.1, Swift 6.4.2, Xcode presente. Nessun account sviluppatore richiesto: uso personale, build locale.
- Xeneon Edge su macOS = monitor esterno normale (iCUE widget solo Windows). Al momento dell'analisi non era collegato; ci sono anche il display interno e un Samsung G9 5120×1440.
- **Claude Code**: trascrizioni JSONL in `~/.claude/projects/<progetto>/*.jsonl`, con `usage` per messaggio (input, output, cache read/creation, thinking). 82 progetti presenti. Log più vecchio: 9 nov 2026 → pulizia ~30 giorni.
- **Claude Code hooks** (`~/.claude/settings.json`): eventi `Notification` (richiesta permesso / inattività), `Stop` (fine turno), `UserPromptSubmit`, `SessionStart`, `SessionEnd`. Ricevono JSON su stdin con `session_id`, `cwd`, `transcript_path`, ecc. Le sessioni dell'app desktop (tab Code) usano Claude Code e quindi le stesse trascrizioni e impostazioni.
- **Status line di Claude Code**: oggi è lo script del plugin caveman. Riceve JSON su stdin; nelle versioni recenti include i dati dei limiti (`rate_limits`, finestre 5h/7gg) — **da verificare in build**.
- **Codex**: usato tramite app desktop Codex. Log in `~/.codex/sessions/AAAA/MM/GG/rollout-*.jsonl`. Gli eventi `token_count` contengono `rate_limits.primary` (300 min) e `secondary` (10080 min) con `used_percent` e `resets_at` → **dato ufficiale**. Contengono anche il consumo token. `~/.codex/config.toml` ha già `notify` occupato dal client Computer Use (una sola voce ammessa): non va toccato.
- Standard di sviluppo di Mauro (skill `dev-standards`): componenti piccoli, costanti in cartella dedicata, tipi in cartelle dedicate, niente magic values, logica separata da UI, test prima di chiudere.

## 4. Approcci considerati

| | Approccio | Pro | Contro |
|---|---|---|---|
| A | Servizio Node locale + pagina web in browser kiosk sull'Edge | iterazione UI veloce, poco codice | finestra browser da gestire; due processi |
| **B** | **App nativa SwiftUI, finestra senza bordi sull'Edge** | **un solo processo, si posiziona da sola, leggerissima, "vera app"** | **più lavoro, ritocchi grafici più lenti** |
| — | ccusage e simili | esistono già | solo Claude, terminale, niente sessioni in attesa |
| — | Widget iCUE | integrati con Corsair | solo Windows |

**Scelto: B** (scelta di Mauro). Raccomandazione iniziale era A per velocità di iterazione; Mauro preferisce l'app nativa.

## 5. Interfaccia (decisa)

Layout **A "tre colonne"** scelto sui mockup, progettato per la striscia 2560×720. Tema scuro, nessuna interazione con i dati.

**Adattamento a finestre e schermi diversi** (richiesta di Mauro; soglie scelte da Claude, in costanti):
- **Larga** (rapporto larghezza/altezza ≥ 2,2, es. Edge): tre colonne come sotto.
- **Media** (rapporto < 2,2 e larghezza ≥ 900 pt): due colonne — sinistra limiti sopra statistiche, destra sessioni.
- **Stretta** (larghezza < 900 pt): una colonna — sessioni in attesa, limiti, sessioni al lavoro, statistiche.
- Testi e anelli scalano con la dimensione della finestra (fattore limitato tra 0,6× e 1,6× rispetto al disegno 2560×720) per restare leggibili senza tagli.

```
┌──────────────┬────────────────────────────────────────┬──────────────────┐
│ LIMITI       │ SESSIONI · 2 aspettano te · 3 al lavoro│ TOKEN 14 GIORNI  │
│ (◔62%) Claude│ ● zero-parser  Claude  permesso: Bash  6m│ ▁▃▅▂▃▁ ▆▇▅▅▆▂▄ │
│  5h reset 1h48│ ● proqot.com   Claude  ha finito      2m│ (Claude/Codex)  │
│  sett. ▬▬ 34%│ ● libro-…      Claude  Edit cap-04   14m│                  │
│ (◔12%) Codex │ ● pdf-order…   Codex   running tests  3m│ Oggi 4,1M · top: │
│  5h reset 3h10│ ● tacticalwasp Claude  WebSearch      1m│ zero-parser 38%  │
│  sett. ▬ 9%  │                                          │                  │
└──────────────┴────────────────────────────────────────┴──────────────────┘
```
Mockup di riferimento: `docs/mockups/layout-options.html` (opzione A).

- **Colonna limiti (~24%)**: per provider un anello con % finestra 5h + tempo al reset; barra settimanale con %. Colore per provider (Claude arancio, Codex blu). Valore stimato marcato "~"; mancante "n/d".
- **Colonna sessioni (centro)**: intestazione con conteggi. Righe ordinate: prima *aspetta te* (più vecchia in alto, evidenziata arancio con durata attesa), poi *al lavoro* (più recente in alto), poi *ferme* se c'è spazio. Ogni riga: nome progetto (ultimo segmento di `cwd`), provider, ultima azione/motivo, durata.
- **Colonna statistiche (~30%)**: barre impilate token/giorno 14 giorni (Claude/Codex), totale oggi, 2–3 progetti top di oggi in %.

## 6. Architettura (decisa a grandi linee)

Un'unica app SwiftUI (`EdgeDashboard.app`), senza icona nel Dock, con icona nella barra dei menu (Modalità, Schermi sempre accesi, Aggiorna, Esci).

Livelli separati (logica ≠ UI):

1. **Fonti (`Sources`)** — un protocollo comune; implementazioni:
   - `ClaudeTranscriptSource`: legge/segue incrementalmente i JSONL in `~/.claude/projects` (token, timestamp, cwd, ultima azione).
   - `ClaudeHookSource`: eventi di stato sessione scritti dagli hook (vedi §7).
   - `ClaudeStatusLineSource`: ultimo snapshot dei limiti Claude scritto dallo script ponte (vedi §7).
   - `CodexRolloutSource`: legge/segue `~/.codex/sessions/**/rollout-*.jsonl` (token, `rate_limits`, stato sessione).
   - Aggiungere Gemini = nuova fonte, nessuna modifica UI.
2. **Archivio** — SQLite locale in `~/Library/Application Support/EdgeDashboard/`. Conserva token aggregati e eventi oltre la pulizia dei log. Ingestione idempotente (stesso messaggio letto due volte = un record).
3. **Modello di stato** — calcola limiti, lista sessioni, statistiche dall'archivio + stato live.
4. **UI SwiftUI** — tre viste-colonna, solo presentazione.

Aggiornamento: osservazione file (FSEvents) con debounce, più tick ogni pochi secondi per i timer ("da 6m", "reset tra 1h48"). Nessun polling pesante.

**Schermi sempre accesi** (decisione di Mauro): finché l'app gira tiene un'asserzione di power management che impedisce lo spegnimento per inattività dei display (`kIOPMAssertPreventUserIdleDisplaySleep`). macOS non permette di limitarla allo Edge: restano accesi anche G9 e display interno — accettato. Voce nella barra dei menu per sospenderla temporaneamente. Blocco schermo e salvaschermo imposti dal sistema restano come sono.

Finestra, due modalità scelte dal menu:
- **Edge** (predefinita se l'Edge è collegato): senza bordi, a tutto schermo sul display che si chiama "XENEON EDGE" o ha 2560×720 pixel; si riposiziona da sola se lo schermo viene scollegato e ricollegato.
- **Finestra**: finestra normale con barra del titolo, ridimensionabile e spostabile su qualunque schermo; posizione e dimensione ricordate tra un avvio e l'altro. Usata automaticamente se l'Edge non c'è; se l'Edge viene collegato dopo, l'app non salta da sola (lo decide Mauro dal menu).

Avvio al login.

## 7. Integrazione con Claude Code (modifica alla configurazione globale)

Va mostrata a Mauro prima di applicarla; deve essere reversibile (script di installazione/disinstallazione).

- **Hook di stato**: in `~/.claude/settings.json` aggiungere per `Notification`, `Stop`, `UserPromptSubmit`, `PreToolUse`, `SessionStart`, `SessionEnd` un comando leggero che appende l'evento (JSON stdin + timestamp) a un file eventi locale dell'app. Deve: non bloccare mai Claude Code (timeout breve, uscita 0 sempre), non sostituire hook esistenti ma aggiungersi.
- **Status line ponte**: nuovo script che salva lo stdin JSON (solo i campi dei limiti + timestamp) per la dashboard e poi lo inoltra al comando di status line attuale (oggi caveman), restituendone l'output invariato.

Regola di stato sessione Claude:
- `Notification` → **aspetta te** (motivo: permesso o inattività, dal messaggio)
- `Stop` → **aspetta te** (motivo: ha finito)
- `UserPromptSubmit` / `PreToolUse` → **al lavoro**
- `SessionEnd` → rimossa dalla lista (resta nello storico)

Scadenza degli stati *(scelta di Claude, correggibile)*:
- *aspetta te* per **permesso/domanda** passa a *ferma* dopo **12 h** senza alcun evento di quella sessione (in costanti; **Ruling R10**): una sessione bloccata resta in evidenza per tutta la giornata, ma una richiesta abbandonata non resta arancio per sempre. Prima di allora cambia solo con un nuovo evento o `SessionEnd`.
- *aspetta te* per **ha finito** scade dopo una soglia lunga (default 2 h, in costanti) e passa a *ferma*: evita che la colonna si riempia di lavori conclusi ore prima.
- *al lavoro* senza eventi da > soglia (default 10 min) → *ferma* (crash, terminale chiuso).

## 7b. Definizioni dei numeri *(scelte di Claude, correggibili)*

- **Token mostrati** = token "effettivi": input non in cache + output (+ thinking/reasoning). **Le letture da cache sono escluse** dai grafici, dal totale di oggi e dalla classifica progetti, perché sono 10–50× il resto e falserebbero tutto. Per Codex, l'input in cache va sottratto dall'input (Codex lo include). Stessa definizione per i due provider, così le barre sono confrontabili.
- L'archivio salva **le categorie grezze** separate, così la definizione si può cambiare in futuro senza perdere dati.
- **Limiti Claude senza dato ufficiale**: nessuna stima inventata. Si mostra "n/d" al posto della % e, sotto, i token effettivi delle ultime 5 h come indicatore. Motivo: Anthropic non pubblica i tetti esatti, una % stimata sarebbe un numero inventato. Da verificare in build se la status line scatta anche per le sessioni dell'app desktop (tab Code); se no, il dato ufficiale arriva solo dalle sessioni da terminale.

## 8. Lasciato al builder

- Struttura progetto Xcode/SwiftPM, nomi, librerie SQLite (GRDB o SQLite3 diretto).
- Formato esatto del file eventi e dello snapshot limiti.
- Come ricavare lo stato *aspetta te* di Codex dai rollout (es. eventi di richiesta approvazione / fine turno). Se non affidabile, mostrare Codex solo come *al lavoro*/*ferma* e dirlo.
- Soglie (minuti per "ferma", finestra "sessioni recenti"), intervalli di aggiornamento: in un file di costanti.
- Rifiniture grafiche entro il layout scelto.
