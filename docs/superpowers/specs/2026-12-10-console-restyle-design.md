# Console, cambio di stile: design

**Fonte:** due mockup HTML generati con Stitch e mandati da Mauro il 10 dicembre 2026:
- variante dettaglio, `~/Downloads/code copy.html`;
- variante statistiche, `~/Downloads/code.html`.

Le decisioni prese con Mauro, in ordine:
1. Lo stile dei mockup gli piace molto.
2. Dimensione B, cioè le misure del mockup moltiplicate per 1,3.
3. Altezza minima 720, con le card delle quote che riempiono la colonna.
4. Grafico del consumo di quota, non dei token.
5. Approccio 1: cambio di stile sulla struttura attuale.

Base di partenza: branch `feat/console-phase3`, a revisione 2 completata (commit `8309bf5`).

## Perché

Mauro trova i mockup più moderni dell'aspetto attuale, che è un HUD olografico con staffe agli angoli, scanline e tutto in maiuscolo spaziato. I mockup sono belli da vedere senza far perdere di vista le informazioni importanti, e la struttura delle card è fatta molto bene. L'obiettivo è dare quell'aspetto all'app senza perdere niente di quello che fa oggi.

## Stato attuale (verificato nel codice)

- **Stile.** È definito in `Sources/EdgeDashboard/Constants/Theme*.swift` (palette "B · Vivo") e `Views/HUD/`:
  - `GlassPanel` con le `CornerBrackets`;
  - `HUDBackground` (griglia, bagliore e scanline);
  - `HUDRing`, `SegmentedBar`, `TelemetryTicker`;
  - `MotionLayer` e `PhaseEffects` per le animazioni.
- **Font.** I titoli usano DIN Alternate Bold, il testo il monospace di sistema (`Font.hudDisplay` / `hudMono`). Non ci sono font inclusi nell'app.
- **Scala.** Le misure base sono pensate per 2560×720 a scala 1, e `LayoutMetrics.scale` vale `min(w/2560, h/720)`, limitato tra 0,6 e 1,6. Ci sono tre layout:
  - `.wide`, se il rapporto larghezza/altezza è almeno 2,2;
  - `.medium`, da 900 pt di larghezza;
  - `.narrow`.
- **Finestra.** Dimensione minima del contenuto 500×600 (`ShellSettings.windowMinContentSize`), dimensione iniziale 1440×600.
- **Quote.**
  - Claude è letto da api.anthropic.com ogni 300 s e dalla statusline.
  - Codex e Antigravity sono letti ogni 60 s quando sono visibili (`providerQuotaVisibleInterval`) e ogni 300 s quando sono nascosti.
  - Nel database SQLite `limit_readings` tiene solo l'ultima lettura per provider e fonte: oggi non esiste una storia delle quote.
  - Antigravity fornisce `remainingFraction` come numero decimale tra 0 e 1, per ogni gruppo di modelli.
- **Statistiche.** `StatisticsDetail` ha già il grafico di 14 giorni, il totale di oggi e i progetti principali: è lo stesso contenuto del mockup.
- **Revisione 2**, che deve restare tutta:
  - priorità e gruppi (richieste, ERRORS, pronte, al lavoro, inattive);
  - AUTO · SUPERVISING e SHOW MOST URGENT;
  - etichetta NEW;
  - quadro d'insieme con ATTENTION REQUIRED;
  - flusso di attività e ticker con gli eventi;
  - sezioni TECHNICAL e RECENT ACTIVITY;
  - impostazioni di aspetto (sfondo pieno o traslucido, opacità, sfocatura, animazioni Live o Static);
  - "Aumenta contrasto" e "Riduci trasparenza";
  - accessibilità di VoiceOver.

## Obiettivi, non-obiettivi, anti-obiettivi

**Obiettivi**
- L'aspetto dei mockup su tutta l'app:
  - palette;
  - font Space Grotesk, Space Mono e Ubuntu;
  - card arrotondate e semitrasparenti;
  - pillole di stato con puntino;
  - etichette di sezione con trattino;
  - griglia leggera di 28 px sullo sfondo;
  - righe delle sessioni su due righe di testo;
  - campi del dettaglio in riquadri.
- Misure pari a quelle del mockup ×1,3 a 2560×720 e scala 1.
- Altezza minima della finestra di 720 pt e card delle quote che riempiono la colonna (§ "Altezza").
- Un grafico del consumo di quota in ogni card provider (§ "Consumo di quota").
- "● SYNCED" a destra nel ticker, che riflette lo stato reale delle letture.

**Non-obiettivi**
- Cambiare la logica della revisione 2: priorità, selezione, attenzione, attività.
- Riorganizzare le zone. Restano quote, sessioni e dettaglio nel layout largo, e lo stesso vale per medio e stretto. Nel layout largo cambiano solo le proporzioni: da 20/50/30 a **25/50/25** (`Theme.Split.wideQuotas` e `wideDetail`), quelle dei mockup che Mauro ha approvato. Le card delle quote ×1,3, con l'anello, il valore e il riquadro del consumo affiancati, non entrano in 512 pt. *(Mia scelta, basata sul mockup approvato.)*
- Due stili da scegliere (approccio 2, scartato).
- Leggere token o testi da file nuovi.

**Anti-obiettivi:** il lavoro fallisce, anche se il risultato è bello, se:
- sull'Edge il testo diventa troppo piccolo per leggerlo a distanza o toccarlo, cioè sotto la dimensione B;
- sparisce una funzione o un'informazione della revisione 2, per esempio NEW, ERRORS, il pulsante o l'indicatore AUTO, il dettaglio per stato, le sezioni che si aprono, il ticker o il quadro d'insieme;
- la modalità Static anima ancora qualcosa;
- con "Aumenta contrasto" il testo diventa meno leggibile di oggi;
- i dati del mockup che non esistono (TOK/M, conteggi inventati) finiscono nell'app come valori finti.

## Vincoli

- Swift 6.4 con concorrenza stretta, SwiftPM e Swift Testing, senza dipendenze. Le regole di dominio stanno in `DashboardCore` e sono testate; le viste stanno in `EdgeDashboard`.
- Interfaccia in inglese, documenti in italiano.
- Nessuna nuova connessione di rete: i font sono inclusi nell'app, mai scaricati dall'app.
- Privacy, invariata: niente prompt né testi delle richieste su disco o nei log, e i file di trascrizione di Antigravity non vengono letti.
- Da questo progetto non si scrive mai nessun dominio di `defaults`.
- **Font:** le licenze ne permettono l'inclusione:
  - Space Grotesk e Space Mono: SIL Open Font License 1.1;
  - Ubuntu: Ubuntu Font Licence 1.0.

  I file `.ttf` vanno presi dal repository ufficiale `github.com/google/fonts`. **Scaricarli richiede l'ok esplicito di Mauro, da chiedere quando si passa all'esecuzione.** I testi delle licenze vanno inclusi accanto ai font.

## Approcci considerati

1. **Cambio di stile sulla struttura attuale** (scelto da Mauro). Restano le viste, la logica e il modello; si sostituiscono i token e i componenti HUD, una zona alla volta. È il rischio più basso per le funzioni della revisione 2, e ogni passo si può confrontare a schermo con il mockup.
2. **Due stili in parallelo**, Classico e Nuovo, con un interruttore. Scartato: ogni vista andrebbe mantenuta due volte, e Mauro vuole già il nuovo.
3. **Riscrivere le viste da zero** seguendo il mockup. Scartato: il rischio di regressione è alto, perché il mockup non contiene metà delle funzioni attuali.

## Design

### Token

Sostituiscono la palette "B · Vivo" in `Theme.Palette`. I nomi semantici di oggi restano (`working`, `waiting`, `ready`, `error`, `provider(_:)`…); cambiano i valori.

| Ruolo | Valore |
|---|---|
| Sfondo | `#0E1416` (surface); più scuro `#090F11` (top bar e ticker) |
| Superficie card | `#1A2122` al 60%; sessione seguita `#242B2D` al 78% |
| Bordo | outline-variant `#3C494C` al 50% |
| Testo primario / secondario | `#DDE4E5` / `#BBC9CD` |
| Al lavoro | `#22D3EE` |
| Risposta pronta | `#34D399` |
| Ti aspetta | `#FBBF24` |
| Errore | `#FB7185` |
| Claude / Codex / Antigravity | `#FF7A45` / `#A78BFA` / `#38BDF8` |
| Griglia | `#3C494C` al 14%, passo 28 px |

- Gli stati vengono dal mockup.
- Il colore dell'errore è una mia scelta. Il mockup usa `#FFB4AB`, che è troppo vicino all'arancio di Claude; il corallo rosato resta distinto da Claude e dall'ambra.
- Con "Aumenta contrasto" il testo secondario passa a `#DDE4E5`, e i bordi e le superfici guadagnano opacità.
- Con "Riduci trasparenza" le superfici diventano opache.

### Tipografia

| Uso | Font |
|---|---|
| Nome del Mac, titoli delle sessioni, nomi dei provider, valori grandi | Space Grotesk 600/700 |
| Etichette, stati, tag, orari, ticker, campi tecnici | Space Mono 400/700 |
| Testo esteso: motivo della richiesta, domanda, piano | Ubuntu 400/500 |

- Le etichette e gli stati restano in maiuscolo con spaziatura moderata, come nel mockup.
- I titoli delle sessioni restano come li scrive l'utente.
- **Caricamento dei font:**
  - si registrano all'avvio con `CTFontManagerRegisterFontsForURL` da una risorsa SwiftPM del target `EdgeDashboard`, che `build-app.sh` copia nel `.app`;
  - così funzionano anche le anteprime renderizzate da `swift run`;
  - se la registrazione fallisce, si usano i font di sistema e nel log finisce una riga fissa, senza mai bloccare l'avvio.

### Misure

- Le misure base, a 2560×720 e scala 1, sono quelle CSS del mockup ×1,3. Per esempio: titolo della sessione 15 → 19,5, etichette 11 → 14,3, percentuale della quota 24 → 31, titolo del dettaglio 18 → 23,4, raggio delle card 12 → 15,6.
- La formula di `LayoutMetrics.scale` non cambia.
- Le misure finali si regolano a schermo sull'anteprima 2560×720, perché i font nativi non hanno la stessa metrica del browser.

### Componenti

Sostituiscono quelli HUD, che vengono cancellati man mano che restano senza usi.

- **`Card`.** Rettangolo arrotondato con superficie, bordo e una variante di tono:
  - neutra;
  - ambra, rossa, verde o ciano per le righe;
  - "seguita", con bordo pieno del colore di stato e bagliore leggero.

  Sostituisce `GlassPanel` e le `CornerBrackets`.
- **`StatusPill`.** Pillola con puntino ed etichetta: i conteggi della top bar, lo stato nel dettaglio e AUTO · SUPERVISING.
- **`ProviderTag`.** Tag rettangolare `CLAUDE` / `CODEX` / `ANTIGRAVITY` con il colore del provider.
- **`StatusDot`.** Puntino di stato con bagliore. Pulsa solo in modalità Live, e solo per "ti aspetta" e "al lavoro".
- **`SectionLabel`.** Trattino ciano più l'etichetta in Space Mono; il valore a destra è opzionale.
- **`FieldBox`.** Riquadro scuro per Tool, Command e gli altri campi del dettaglio.
- **`Sparkline`.** Linea del consumo nelle card provider.
- **Sfondo.** Superficie con griglia di 28 px. Bagliore radiale e scanline vengono rimossi.

### Zone

- **Top bar.**
  - Il nome del Mac con un puntino.
  - Le pillole WORKING, NEEDS YOU, READY ed ERRORS; quella NEEDS YOU si evidenzia quando è sopra zero.
  - A destra i pulsanti Statistics, impostazioni e modalità finestra, nello stile del mockup, con lo stato premuto di Statistics.
- **Card provider.** Dall'alto in basso:
  1. Nome con puntino, ora dell'ultima lettura con ⟳.
  2. Anello 5H, poi REMAINING, la percentuale grande e la riga del reset, poi il riquadro del consumo (§ "Consumo di quota").
  3. Riga 7D con barra a segmenti, percentuale e reset.
  4. Solo per Antigravity, le righe dei gruppi di modelli che ci sono oggi (per esempio "5H ▮▮▮▮▮▮▮▮▮▮ 100% CLAUDE AND GPT MODELS", come la riga sopra: la barra c'è sempre, piena se la finestra non è ancora iniziata).

  Gli stati senza dati (lettura in corso, errore, provider nascosto) mantengono i testi attuali, impaginati dentro la card. Il tocco sulla card che filtra le sessioni per provider (`ProviderFilterChoice`) resta, con il contorno di selezione nello stile nuovo, e così la scelta del limite mostrato nell'anello.
- **Righe delle sessioni.**
  - Prima riga: puntino di stato e titolo in Space Grotesk.
  - Seconda riga: `ProviderTag`, NEW se serve, STATO e tool.
  - A destra: età e marcatore ◉ di sessione seguita.

  Il bordo prende il colore dello stato; la sessione seguita o fissata ha la card "seguita". I gruppi (ERRORS, RECENT ACTIVITY ▸, INACTIVE AND ENDED (N) ▸) restano etichette tra le card, come oggi.
- **Dettaglio.** Le varianti per stato e il quadro d'insieme della revisione 2 restano. Cambia l'aspetto:
  - titolo e tag provider sulla stessa riga;
  - pillola di stato con l'età;
  - campi in `FieldBox`;
  - sezioni TECHNICAL e RECENT ACTIVITY come card che si aprono;
  - pulsante "OPEN SESSION · <app>" in fondo, a tutta larghezza.
- **Statistiche.** Stesso contenuto di oggi nello stile del mockup:
  - grafico di 14 giorni a barre impilate;
  - TODAY;
  - TOP progetti con barre di avanzamento.
- **Ticker.** Contiene gli eventi della revisione 2, colorati per stato: ogni evento ha il colore del suo stato, gli orari e i separatori sono in grigio. Oggi `ActivityLine.ticker` restituisce una stringa sola; deve restituire elementi strutturati (testo più stato), testati in Core. Il ticker continua a scorrere in Live (`MotionLayer`) ed è fermo, troncato in coda, in Static o con "Riduci movimento", come oggi. *(Mia scelta, perché i colori fanno parte dello stile dei mockup.)*
- **Indicatore di sincronizzazione** a destra nel ticker. Una sola regola, costruita su `StaleDataIndicator` con il suo stesso ambito: ignora i provider nascosti, gli snapshot passivi che invecchiano normalmente e le letture che nessuna card mostra.
  - "● SYNCED", verde, quando `StaleDataIndicator` non segnala nulla.
  - "● STALE · <PROVIDER…>", ambra, con gli stessi nomi che oggi compaiono nella nota della top bar.
  - Niente stato "SYNCING": oggi non esiste il segnale "lettura in corso", e con letture ogni 60 s l'indicatore lampeggerebbe.
  - La nota sui dati vecchi esce dalla top bar e va qui, per non dire la stessa cosa in due posti. *(Mie scelte.)*

### Altezza

- **Finestra.** La dimensione minima del contenuto passa da 500×600 a 500×720, e la dimensione iniziale da 1440×600 a 1440×720. In modalità Edge non cambia nulla, perché lo schermo è già 2560×720.
- **Layout largo e medio.** Le card provider si dividono un'altezza fissa: quella che la colonna delle quote avrebbe se l'area del contenuto della finestra fosse alta **H₀ = max(720 pt, 720·`scale`)**. Il contenuto di ogni card si distribuisce verticalmente. *(Mia scelta, per seguire la richiesta di Mauro: "a 720 le card occupano tutto lo spazio".)*
  - Con una finestra alta 720 pt, per esempio la finestra iniziale 1440×720 (layout medio, `scale` 0,6) o l'Edge, le card arrivano fino in fondo.
  - Se la scala cresce perché la finestra è più grande in entrambe le dimensioni, H₀ cresce con lei: le card si ingrandiscono insieme al testo.
  - Se la finestra è più alta, le card restano di quella misura e in alto, con lo spazio libero sotto. Sessioni e dettaglio usano l'altezza in più.
  - Se i provider visibili sono meno di tre, le card si dividono la stessa altezza.
  - **Altezze delle card.** Ogni card riceve prima l'altezza minima di cui ha bisogno, poi lo spazio che avanza va diviso in parti uguali. La card di Antigravity, che ha in più le righe dei gruppi di modelli, può quindi essere più alta delle altre. *(Mia scelta: card di altezza identica obbligherebbero a ridurre il testo o a far scorrere la colonna.)*
  - Oggi `QuotaZone` mette le card in uno `ZoneScroll`, che scorre se il contenuto è troppo alto. Lo scorrimento resta come salvagente se il contenuto non entra, per esempio con molte righe di gruppi Antigravity a scala minima, ma a 2560×720 le tre card devono entrare senza scorrere.
- **Layout stretto.** Le card mantengono l'altezza naturale, in colonna.

### Consumo di quota

**Cosa mostra.** Il riquadro "BURN" in ogni card provider contiene:
- in alto, il ritmo attuale in percentuale della finestra all'ora (es. `12%/h`);
- sotto, una sparkline del ritmo nelle ultime 3 ore.
- il fondo e il bordo sono una tinta tenue del colore del provider (dal 18/12/2026; prima nero).

La finestra è quella mostrata nell'anello: oggi l'utente sceglie quale limite mostrare (`onSelectLimit`), e quella scelta resta. Per Antigravity vale il gruppo di modelli mostrato nell'anello.

**Dati**
- Nuova tabella SQLite `quota_samples(provider, window, used_percent, observed_at)`. *(Mie scelte)*:
  - Per ogni provider e finestra si registra solo la lettura che la card **mostra**, cioè quella scelta dopo la risoluzione tra fonti diverse (`isDivergent`). Fonti che non concordano non producono quindi falsi reset né picchi.
  - Un campione con `observed_at` non più recente dell'ultimo salvato per quel provider e quella finestra viene scartato. Succede con gli snapshot Codex letti in ritardo dai file rollout.
  - Un campione con lo stesso `used_percent` del precedente, a meno di 60 s di distanza, viene scartato: evita i quasi-duplicati della statusline.
- Si tengono le ultime 24 ore; i campioni più vecchi vengono cancellati alla scrittura.
- Non si salva nient'altro: nessun token e nessun testo.

**Calcolo** (in Core, testato)
- Ritmo tra due campioni consecutivi = (used₂ − used₁) / Δt in ore.
- Un calo di `used` è un reset: quell'intervallo vale 0 e non ha valore negativo.
- Il ritmo attuale è la media pesata nel tempo degli intervalli degli ultimi 30 minuti.
- La sparkline usa intervalli di 10 minuti nelle ultime 3 ore; un intervallo senza campioni resta un vuoto, non uno zero.
- Mostra "—" se ci sono meno di 2 campioni negli ultimi 30 minuti, o se la finestra non è ancora iniziata ("5H NOT YET USED").

**Limiti noti**
- Claude viene letto ogni 5 minuti (più spesso tramite la statusline), quindi la linea ha una risoluzione di qualche minuto.
- Se `agy` restituisce frazioni a scatti, la linea di Antigravity è a gradini. Va verificato dal vivo e annotato nel README.

### Animazioni

- In modalità **Live**:
  - pulsazione dei puntini "ti aspetta" e "al lavoro";
  - bagliore di NEW (identità della richiesta già gestita dalla revisione 2);
  - transizioni degli eventi;
  - scorrimento del ticker.
- In modalità **Static**: niente pulsazioni e niente movimento. Gli stati restano riconoscibili da colore ed etichetta.
- Tutto il movimento continua a passare da `MotionLayer` (Core Animation), che oggi muove già pulsazione, anello e ticker senza far ricalcolare l'albero SwiftUI: è la base delle misure di CPU della fase 5. La pulsazione dei puntini usa `LayerMotion.pulse`. Le scanline, la banda di scansione e il bagliore di fondo vengono rimossi; `PhaseEffects` si adatta ai nuovi componenti o, se non ha più usi, si elimina.

### Accessibilità

- Etichette, valori e tratti di VoiceOver restano quelli di oggi.
- Le nuove pillole e i tag non aggiungono annunci doppi: la riga resta un solo elemento con la sua etichetta composta.
- Le aree da toccare non scendono sotto le misure attuali.

## Lasciato al builder

- Misure esatte dopo la verifica a schermo, purché il testo non scenda sotto la dimensione B.
- La suddivisione in file dei nuovi componenti, seguendo le convenzioni del progetto (Constants, Views/HUD, che può diventare Views/Components).
- Come ottenere l'altezza bloccata in `QuotaZone` (un `Layout` personalizzato come `SessionsColumnLayout`, oppure un frame calcolato).
- Lo schema esatto delle migrazioni SQLite, seguendo lo stile di `UsageStoreSQL`.

## Verifica

- Tutta la suite `swift test` passa, con test nuovi per:
  - il calcolo del consumo (reset, vuoti, "—");
  - la pulizia dei campioni;
  - l'altezza bloccata delle card.
- Zero avvisi in debug e in release.
- Render 2560×720 e 2560×1000 delle varianti esistenti (`PreviewRenderer`), confrontati con i mockup: richiesta, al lavoro, quadro d'insieme, statistiche, avviso manuale.
- Render in modalità Static e con "Aumenta contrasto".
- Reinstallazione e prova dal vivo sull'Edge, poi rigenerazione degli screenshot della documentazione.
