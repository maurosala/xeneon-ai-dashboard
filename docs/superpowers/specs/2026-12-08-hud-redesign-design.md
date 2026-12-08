# Interfaccia HUD olografica ("B · Vivo") — design breve

Estende `2026-12-08-edge-agent-dashboard-design.md` §5 (UI). Riferimento visivo: `docs/mockups/hud-style-options.html`, variante **B · Vivo**, scelta da Mauro l'8 dic 2026.

## Perché

L'interfaccia attuale è pulita ma generica. Mauro vuole un aspetto molto più moderno, "tech", da sala controllo olografica, sul Xeneon Edge sempre acceso.

## Obiettivi / non-obiettivi / anti-obiettivi

- **Obiettivo:** ridisegnare le tre colonne (limiti, sessioni, statistiche) nello stile HUD della variante B, con animazioni lente e continue.
- **Non-obiettivi:** cambiare i dati mostrati, la disposizione a 3/2/1 colonne, il menu della barra (resta il menu di sistema) e l'icona dell'app.
- **Anti-obiettivi:**
  - che il movimento renda meno leggibile "chi aspetta te";
  - che le animazioni pesino sul Mac (schermo sempre acceso);
  - effetti che sfarfallano in visione periferica (niente flicker, niente particelle: quelli erano della variante C).

## Approcci

| | Come | Pro | Contro |
|---|---|---|---|
| **Scelto: SwiftUI nativo** | Ridisegnare le view esistenti. Animazioni con un unico `TimelineView` a frequenza limitata; bagliori con `shadow`/`blur` e `drawingGroup` | Mantiene l'architettura, i layout adattivi, l'anteprima PNG e i test; nessuna dipendenza nuova; consumo controllabile | Va riprodotto a mano l'aspetto del mockup |
| Scartato: WebView con l'HTML del mockup | Una `WKWebView` mostra l'HTML; i dati passano via JSON | Identico al mockup subito | Un motore web sempre acceso (memoria, CPU), un ponte dati, la perdita delle view testate e dell'anteprima PNG |

## Design

### Palette (Theme)

| Ruolo | Colore |
|---|---|
| Fondo | `#02070D`, con alone radiale `#06283A` dal basso |
| Griglia | ciano `#2FD8FF` al 10% |
| Claude | ghiaccio `#8FF3FF` |
| Codex | viola `#A98BFF` |
| Lavoro in corso | ciano `#2FD8FF` |
| Ferma | testo attenuato al 50% |
| Aspetta te | **unico colore caldo**: `#FF9A3C`, con bagliore |
| Testo | `#DFF9FF`; testo secondario `rgba(190,235,255,.55)` |

### Tipografia

- Nomi e numeri grandi in **DIN Alternate Bold** (font di sistema).
- Etichette, metadati, tag e orari in **SF Mono**, maiuscolo, con spaziatura larga.
- Le dimensioni restano quelle attuali, scalate con `LayoutMetrics`.

### Elementi

- **Pannelli in vetro:** bordo ciano al 35%, riempimento a gradiente leggerissimo, angoli a staffa luminosi in alto a sinistra e in basso a destra.
- **Etichette di sezione:** trattino luminoso più testo mono spaziato. Nell'intestazione Sessioni il conteggio "aspettano te" è in arancio.
- **Anelli dei limiti:**
  - arco di avanzamento con bagliore;
  - corona esterna di 60 tacche che ruota (24 s per giro);
  - 6 segmenti interni che ruotano al contrario (40 s per giro);
  - la percentuale sta al centro, con "5H" sotto.
  - La settimana è una barra a segmenti.
- **Righe sessione:** pannelli con un indicatore a rombo.
  - "Aspetta te": bordo e fondo arancio, bagliore che pulsa (1,8 s).
  - "Al lavoro": rombo ciano luminoso.
  - "Ferma": tutta la riga al 50%.
- **Grafico 14 giorni:**
  - barre con gradiente luminoso, Claude sotto e Codex sopra; quella di oggi è più chiara, con l'etichetta "OGGI";
  - linee guida orizzontali tenui;
  - un raggio verticale lo spazza avanti e indietro (7 s).
- **Fondo:**
  - griglia che scorre lenta (30 s per una cella);
  - banda di scansione che scende (6 s);
  - righe di scansione fisse e tenui.
- **Riga di telemetria in basso:** scorre (40 s) e mostra dati veri:
  - limiti 5h di Claude e Codex;
  - quanti aspettano e quanti lavorano;
  - token di oggi;
  - stato della fonte Anthropic, per esempio "ANTHROPIC 15:47".

  Nel layout a una colonna è nascosta.

### Animazione e consumo

- **Un solo orologio:** un `TimelineView(.animation(minimumInterval: 1/30))` alla radice fornisce una fase; ogni effetto ne deriva la propria posizione. Niente timer sparsi.
- **Pausa** (nessun ridisegno) quando:
  - la finestra non è visibile, cioè occlusa o minimizzata;
  - lo schermo dorme;
  - è attivo "Riduci movimento" di macOS. In quel caso resta solo l'aspetto statico, come la variante A senza pulsazione.
- **Obiettivo di consumo:** < 5% di CPU e GPU contenuta, misurati con l'app installata sull'Edge a 2560×720. Se non basta, si scende a 20 fps (costante).
- **Anteprima PNG:** `--render-preview` resta e disegna un fotogramma fisso a fase 0, così gli screenshot nei docs restano riproducibili.

### Pannello Impostazioni (richiesta di Mauro, aggiunta durante il design)

Voce di menu **"Impostazioni…"** (⌘,), che apre una piccola finestra SwiftUI. I valori sono salvati in UserDefaults e si applicano subito, sia in modalità Edge sia in modalità Finestra.

- **Sfondo:** `Pieno` | `Semitrasparente`. Default `Pieno`.
  - Semitrasparente ricorda il profilo "Pro" del Terminale macOS: nero traslucido con sfocatura di ciò che c'è dietro.
  - Per farlo, la finestra non è opaca: sotto il contenuto SwiftUI c'è una `NSVisualEffectView` (`.behindWindow`, materiale scuro), con sopra il fondo HUD all'opacità scelta.
- **Opacità:** cursore da 30% a 100%, default 80%. Attivo solo con Semitrasparente.
- **Sfocatura:** interruttore, default attivo. Spenta, resta solo il colore traslucido senza `NSVisualEffectView`.
- **Animazioni:** `Vive` | `Statiche`. Default `Vive`. *Proposta mia:* Statiche spegne il movimento, come "Riduci movimento" di macOS.
- Griglia, scansione e bagliori restano visibili sopra la trasparenza. Il testo resta leggibile perché ha sempre il suo bagliore.
- Le voci rapide già nel menu (modalità, schermi accesi, limiti Anthropic) restano dove sono. Il pannello contiene solo l'aspetto.

### Dashboard a tutto schermo (richiesta di Mauro)

- In modalità Finestra la dashboard può andare a tutto schermo con il pulsante verde, oppure con la voce di menu **"Tutto schermo"** (⌃⌘F) nella barra.
- A tutto schermo il layout si adatta alle nuove misure, come quando si ridimensiona la finestra.
- Con Semitrasparente, a tutto schermo dietro c'è il nero della Scrivania dedicata, perché lì non c'è un desktop da sfocare. Il nero va bene così, non serve trattarlo a parte.
- Se, a tutto schermo, si passa alla modalità Edge, prima si esce dal tutto schermo e poi la finestra va sull'Edge.
- La modalità Edge non cambia: resta una striscia senza bordi.

### Adattività

- Nei layout medio e stretto gli stessi elementi si scalano.
- Gli anelli rotanti restano.
- Nel layout stretto la riga di telemetria e il raggio del grafico sono nascosti.

## Test

- **Logica nuova in Core, testata:**
  - fase delle animazioni: dato un tempo, la posizione di ogni effetto;
  - regola di pausa: finestra visibile × schermo acceso × riduci movimento × animazioni statiche;
  - impostazioni di aspetto: valori di default, limiti dell'opacità (30–100%), lettura e scrittura;
  - testo della telemetria, costruito da `DashboardState`.
- **Visivo:** PNG di anteprima a 2560×720, 1280×360, 1440×900 e 600×900, confrontati con il mockup B.
- **Consumo:** misura di CPU a riposo con l'app installata, prima e dopo.

## Lasciato al costruttore

- Nomi di file e tipi, secondo le convenzioni del repo.
- Come comporre bagliori e angoli in SwiftUI.
- Valori esatti di spessori e trasparenze, purché fedeli al mockup.
