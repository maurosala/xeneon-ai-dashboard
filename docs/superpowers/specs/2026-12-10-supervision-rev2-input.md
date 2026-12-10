# Xeneon AI Dashboard — Specifiche tecniche e UI/UX, revisione 2

## 1. Obiettivo

Evolvere l'applicazione nativa macOS **Xeneon AI Dashboard**, sviluppata in Swift/SwiftUI, preservando il codice, le funzionalità e le impostazioni già esistenti.

La dashboard monitora tre provider:

- Claude Code
- OpenAI Codex
- Google Antigravity

L'obiettivo è ottenere una console di supervisione intelligente, moderna e futuristica, ispirata alle interfacce di **Minority Report**, particolarmente ottimizzata per il monitor Corsair Xeneon Edge.

L'applicazione deve rispondere immediatamente a tre domande:

1. Quali agenti stanno lavorando?
2. Quali sessioni richiedono il mio intervento?
3. Quanta disponibilità di utilizzo rimane per ciascun provider?

**IMPORTANTE: l'intervento riguarda il miglioramento del progetto esistente, non una riscrittura.**

Prima di modificare il codice, analizzare le implementazioni attuali e preservare le funzionalità già operative.

---

## 2. Layout principale

Mantenere le tre colonne esistenti:

| Area | Larghezza indicativa | Funzione |
|---|---|---|
| Sinistra | 20% | Disponibilità provider |
| Centro | 50% | Sessioni e Activity Stream |
| Destra | 30% | Supervisione intelligente |

Le proporzioni devono essere adattive.

Il layout deve funzionare sia nelle finestre macOS tradizionali sia sul Corsair Xeneon Edge, con risoluzione nativa 2560 × 720.

In modalità Edge privilegiare densità informativa, leggibilità e utilizzo dello spazio orizzontale.

Non introdurre barre o margini verticali eccessivi.

---

## 3. Pannello destro — Supervisione intelligente

### 3.1 Problema attuale

Il pannello destro visualizza la sessione selezionata e rimane statico finché l'utente non ne seleziona un'altra.

È presente un pulsante denominato:

`MOSTRA LA PIÙ URGENTE`

Questo comportamento deve evolvere in un sistema di supervisione automatica.

### 3.2 Modalità AUTO

La modalità AUTO deve monitorare le sessioni e selezionare quella con priorità maggiore.

Quando una sessione richiede un intervento, il pannello deve aggiornarsi automaticamente.

Esempi:

- Claude richiede l'approvazione di un comando.
- Codex richiede una risposta.
- Antigravity segnala un'autorizzazione.
- Una sessione presenta un errore bloccante.

Se non ci sono richieste urgenti, mostrare la sessione più rilevante secondo le priorità oppure una panoramica operativa.

La modalità AUTO deve essere quella predefinita all'avvio.

### 3.3 Modalità MANUALE

Quando l'utente seleziona una sessione:

- Il pannello passa in MANUALE.
- Mostra la sessione selezionata.
- Continua ad aggiornarne i dettagli.
- Non cambia sessione automaticamente.
- Segnala comunque eventuali nuove richieste urgenti.

La selezione rimane manuale finché l'utente non ripristina AUTO.

### 3.4 Pulsante esistente

Conservare il pulsante `MOSTRA LA PIÙ URGENTE`.

In modalità MANUALE:

- Individua la sessione con priorità maggiore.
- La seleziona.
- Riattiva AUTO.

In modalità AUTO sostituire il pulsante, o affiancarlo secondo il layout disponibile, con un indicatore:

`AUTO · SUPERVISIONE ATTIVA`

Non introdurre controlli ridondanti.

### 3.5 Motore delle priorità

Implementare una logica centralizzata e testabile.

| Priorità | Stato | Azione |
|---|---|---|
| P0 | Richiede autorizzazione o risposta | Mostrare immediatamente |
| P1 | Errore bloccante | Evidenziare |
| P2 | Risposta pronta | Disponibile da leggere |
| P3 | Al lavoro | Monitoraggio |
| P4 | Inattiva | Bassa priorità |
| P5 | Conclusa | Cronologia |

Gli stati non identificabili devono restare `UNKNOWN`.

Per le sessioni con identica priorità:

- P0/P1: precedenza alla richiesta più vecchia.
- P2: precedenza alla risposta più recente.
- P3: mantenere preferibilmente la sessione già visualizzata.

Non cambiare la sessione visualizzata per semplici eventi `Read`, `Write` o cambi di tool che non modificano la priorità.

Evitare oscillazioni tra sessioni con la stessa priorità.

### 3.6 Nuove richieste mentre è attiva la modalità MANUALE

Quando arriva una nuova richiesta urgente:

- Non cambiare la sessione selezionata.
- Evidenziare il contatore delle richieste.
- Evidenziare la sessione interessata nell'elenco centrale.
- Rendere disponibile il comando `MOSTRA LA PIÙ URGENTE`.

Non introdurre cambi forzati che interrompano la lettura dell'utente.

---

## 4. Contenuto del pannello destro

### 4.1 Sessione in attesa di intervento

Mostrare:

- Nome del progetto.
- Provider.
- Stato `RICHIEDE INTERVENTO`.
- Tempo trascorso in attesa.
- Tipo di richiesta.
- Domanda o comando da autorizzare, quando disponibile.
- Pulsante `APRI SESSIONE`.

Non simulare dati mancanti.

Non approvare automaticamente autorizzazioni.

### 4.2 Sessione al lavoro

Mostrare:

- Nome progetto.
- Provider.
- Stato `AL LAVORO`.
- Durata dell'attività corrente.
- Ultima operazione.
- Ultimi eventi disponibili.
- Consumo token o contesto, quando disponibili.
- Pulsante `APRI SESSIONE`.

Spostare PID, percorsi completi e altre informazioni diagnostiche in una sezione tecnica espandibile.

### 4.3 Risposta pronta

Mostrare:

- Nome progetto.
- Provider.
- Stato `RISPOSTA PRONTA`.
- Ora del completamento.
- Anteprima della risposta, se disponibile.
- Pulsante `LEGGI RISPOSTA`.

Il pulsante deve aprire la sessione originale.

Una risposta pronta non equivale automaticamente a una richiesta di autorizzazione o input.

### 4.4 Nessuna richiesta urgente

Quando non ci sono sessioni urgenti, non lasciare il pannello vuoto.

Mostrare:

`SISTEMA OPERATIVO`

Con:

- Agenti al lavoro.
- Risposte pronte.
- Sessioni inattive.
- Eventuali errori di collegamento.
- Ultimi eventi realmente rilevati.

Se esistono agenti al lavoro, il pannello può seguirne uno secondo il motore delle priorità.

---

## 5. Elenco centrale delle sessioni

Preservare l'elenco esistente.

Ogni sessione deve mostrare:

- Titolo o progetto.
- Provider.
- Stato.
- Ultima attività.
- Tempo trascorso nello stato.
- Indicatore della sessione seguita dal supervisore.

Ordinare le sessioni:

1. Richiedono intervento.
2. Errori bloccanti.
3. Risposte pronte.
4. Al lavoro.
5. Inattive.
6. Concluse.

Mantenere la sezione `INATTIVE E CONCLUSE` comprimibile.

Evitare riordinamenti continui durante le interazioni dell'utente.

Distinguere chiaramente `RISPOSTA PRONTA` da `RICHIEDE INTERVENTO`.

Non considerare la semplice assenza di attività come prova di una richiesta di input.

---

## 6. Activity Stream

Utilizzare lo spazio verticale inutilizzato nella colonna centrale.

Aggiungere una sezione:

`ATTIVITÀ RECENTE`

Esempio illustrativo:

```text
14:05  CLAUDE        Richiede autorizzazione
14:04  CODEX         Risposta completata
14:03  ANTIGRAVITY   Esecuzione strumento
14:02  CLAUDE        Lettura file
```

Ogni evento deve contenere:

- Timestamp.
- Provider.
- Identificativo sessione.
- Tipo evento.
- Descrizione breve.
- Livello di attenzione.
- Provenienza del dato.

Mostrare esclusivamente eventi realmente acquisiti.

La selezione di un evento deve permettere di raggiungere la sessione associata, quando disponibile.

Usare una cronologia locale limitata.

Non archiviare prompt completi, credenziali o dati sensibili se non strettamente necessario.

Se il layout è troppo basso, rendere lo stream comprimibile o scorrevole.

---

## 7. Pannello sinistro — Disponibilità provider

Mantenere le attuali schede di disponibilità.

Per ogni provider visualizzare:

- Quota residua principale.
- Finestra di utilizzo.
- Tempo al reset.
- Eventuale quota secondaria.
- Gruppo di modelli, quando applicabile.
- Ultimo aggiornamento.
- Eventuale stato di dato non disponibile o obsoleto.

Distinguere esplicitamente:

- Quota complessiva dell'account.
- Utilizzo del Mac locale.
- Token della sessione.
- Occupazione del contesto.

Non confondere percentuale utilizzata e percentuale residua.

Non rappresentare una stima come dato ufficiale.

---

# 8. Impostazioni — Preservare e integrare quelle esistenti

**Questa sezione sostituisce le precedenti indicazioni generiche sulle impostazioni.**

L'applicazione dispone già di una finestra Impostazioni macOS strutturata nelle seguenti sezioni:

1. Aspetto.
2. Finestra.
3. Provider.
4. Limiti Anthropic.

Preservare la struttura esistente e i relativi comportamenti.

Non ricostruire la schermata da zero.

## 8.1 ASPETTO

### Sfondo

L'applicazione dispone di un controllo segmentato:

`PIENO | SEMITRASPARENTE`

Comportamento richiesto:

**Pieno**

- Sfondo opaco.
- Massima leggibilità.
- Nessuna trasparenza delle superfici principali.

**Semitrasparente**

- Mantiene la trasparenza configurata.
- Consente di vedere parzialmente le finestre sottostanti.
- Conserva la leggibilità dei testi.
- Utilizza lo slider di opacità già implementato.

Nello screenshot attuale è selezionato `SEMITRASPARENTE`.

### Opacità

È già presente uno slider:

`OPACITÀ`

Valore mostrato nello screenshot: **95%**.

Non assumere che sia un valore fisso: deve rimanere configurabile.

Requisiti:

- Conservare lo slider esistente.
- Applicare le modifiche in tempo reale.
- Salvare il valore.
- Ripristinarlo al riavvio.
- Conservare la percentuale numerica visualizzata.
- Conservare il comportamento attuale del controllo `Opacità...`, dopo averne verificato la funzione.

La schermata specifica che, senza sfocatura, l'opacità non può scendere sotto il 60% per ragioni di leggibilità.

**Preservare questo vincolo già presente.**

Non alterare silenziosamente la semantica della trasparenza: verificare se oggi viene applicata all'intera finestra o alle superfici di sfondo.

### Sfocatura

È presente un interruttore:

`SFOCATURA`

Preservare:

- Attivazione/disattivazione.
- Compatibilità con sfondo semitrasparente.
- Vincoli di opacità.
- Persistenza.

La sfocatura deve aiutare la leggibilità, non compromettere la resa visiva.

Verificare il funzionamento nelle tre modalità finestra.

Evitare effetti di sfocatura costosi applicati indiscriminatamente a superfici molto grandi.

### Animazioni

È presente un controllo segmentato:

`VIVE | STATICHE`

Preservare entrambe le modalità.

**VIVE**

Consentire:

- Evidenziazione breve delle nuove richieste.
- Transizioni del pannello destro.
- Animazioni delle percentuali.
- Indicatori discreti degli agenti al lavoro.
- Aggiornamenti visivi degli eventi.

**STATICHE**

- Disabilitare animazioni decorative continue.
- Eliminare pulsazioni e movimenti non necessari.
- Mantenere comunque gli aggiornamenti dei dati.
- Conservare segnalazioni e cambi di stato chiaramente visibili.
- Evitare dipendenze funzionali dalle animazioni.

Rispettare anche la preferenza di accessibilità macOS `Reduce Motion`.

La modalità `STATICHE` non deve interrompere il funzionamento della supervisione automatica.

---

## 8.2 FINESTRA

È già presente il controllo segmentato:

`EDGE | STANDARD | FLOTTANTE`

**Non sostituire questo controllo e non introdurre ulteriori modalità finestra.**

Le tre modalità sono già implementate.

### EDGE

Modalità dedicata al monitor Corsair Xeneon Edge.

Preservare:

- Rilevamento del monitor.
- Attivazione automatica secondo la logica già implementata.
- Occupazione dell'intera superficie del display.
- Layout ottimizzato per risoluzione 2560 × 720.
- Gestione del collegamento e scollegamento.
- Comportamento di fallback già presente.
- Utilizzo di tutte le funzionalità della dashboard.

In questa modalità il pannello destro deve funzionare preferibilmente in AUTO, senza impedire la selezione MANUALE.

Non modificare la logica di gestione del monitor senza prima analizzarla.

### STANDARD

Normale finestra macOS.

Preservare:

- Ridimensionamento.
- Spostamento.
- Gestione standard della finestra.
- Dimensioni minime.
- Eventuale ripristino di posizione e dimensioni.

La dashboard deve adattarsi allo spazio disponibile.

### FLOTTANTE

Modalità che mantiene la dashboard sopra le altre finestre.

Preservare:

- Comportamento always-on-top.
- Posizionamento.
- Ridimensionamento.
- Interazioni mouse/tastiera.
- Trasparenza e opacità.
- Eventuale sfocatura.
- Persistenza delle preferenze.

La modalità FLOTTANTE deve supportare AUTO/MANUALE esattamente come le altre modalità.

Non modificare la gestione attuale di `NSWindow.Level` senza necessità.

---

## 8.3 PROVIDER

La schermata esistente presenta tre toggle:

- `Mostra Claude`
- `Mostra Codex`
- `Mostra Antigravity`

Tutti risultano attivi nello screenshot fornito.

Preservare integralmente questi controlli.

Quando un provider viene disattivato:

1. Nascondere la scheda di disponibilità.
2. Nascondere le sue sessioni dall'elenco operativo.
3. Escluderlo dal motore di priorità.
4. Escluderlo dai contatori visibili.
5. Aggiornare il pannello destro.
6. Conservare la preferenza.

**Non confondere necessariamente la disattivazione della visualizzazione con l'arresto della raccolta dati.**

I toggle si chiamano `Mostra`, quindi devono continuare a rappresentare prima di tutto una preferenza di visualizzazione.

Verificare l'attuale comportamento prima di introdurre eventuali ottimizzazioni che sospendono il monitoraggio.

Le sessioni nascoste non devono essere cancellate arbitrariamente.

Quando il provider viene riattivato, i relativi dati devono tornare disponibili.

Se tutti i provider sono disattivati, mostrare uno stato vuoto informativo, senza errori.

---

## 8.4 LIMITI ANTHROPIC

La schermata esistente contiene il toggle:

`Leggi limiti da Anthropic`

La descrizione attuale indica che l'applicazione legge i limiti da `api.anthropic.com` utilizzando il login di Claude Code presente nel Portachiavi macOS.

Avvisa inoltre che, quando il token di Claude Code nel Portachiavi scade, la dashboard lo rinnova da sola contattando il provider come farebbe Claude Code.

La descrizione conclude indicando che disattivare la spunta impedisce la lettura dei limiti e il rinnovo del token.

### Requisito fondamentale

**Preservare esattamente il controllo esistente e non cambiare il suo comportamento senza una valutazione tecnica.**

Quando il toggle è attivo:

- Mantenere l'integrazione Anthropic già implementata, se verificata funzionante.
- Mantenere la logica di autenticazione già utilizzata.
- Gestire errori e scadenza credenziali.
- Mostrare il momento dell'ultimo aggiornamento.
- Non esporre token o credenziali nei log o nell'interfaccia.

Quando il toggle è disattivato:

- Non effettuare richieste dirette ad Anthropic per leggere le quote attraverso questa integrazione.
- Non eseguire rinnovi del token attraverso questo percorso.
- Evitare retry automatici della chiamata disattivata.
- Non cancellare credenziali dal Portachiavi.
- Non disabilitare il monitoraggio locale delle sessioni Claude Code.
- Continuare a usare eventuali dati locali ottenuti attraverso integrazioni indipendenti, se disponibili e chiaramente identificati.

### Verifica dell'implementazione

Prima di qualsiasi modifica, controllare nel codice:

1. Quale endpoint viene effettivamente chiamato.
2. Quali credenziali sono utilizzate.
3. Come viene gestita la scadenza.
4. Se e come vengono rinnovati i token.
5. Quali richieste vengono eseguite quando il toggle è disabilitato.
6. Quali dati locali possono continuare a essere visualizzati.
7. Come vengono gestiti gli errori HTTP e quelli di autenticazione.

Non assumere che l'integrazione sia un'API pubblica e ufficialmente supportata per applicazioni di terze parti.

Non introdurre scraping, letture improprie delle credenziali, richieste aggiuntive o nuove logiche di rinnovo non documentate.

Se l'integrazione attuale si basa su comportamenti non ufficialmente supportati, documentare chiaramente il rischio e proporre un'alternativa senza compromettere Claude Code.

Mantenere separati:

- Monitoraggio locale delle sessioni Claude.
- Quote dell'account Claude.
- Autenticazione verso Anthropic.

---

## 8.5 Nuove impostazioni per la supervisione

Aggiungere una nuova sezione sotto quelle esistenti:

`SUPERVISIONE`

Contenuto consigliato:

**Supervisione automatica**

Toggle:

`Segui automaticamente la sessione più urgente`

Valore iniziale consigliato: attivo.

Quando è attivo, il pannello destro parte in AUTO.

Quando è disattivato, la selezione del pannello rimane manuale, senza impedire l'aggiornamento degli stati e dei contatori.

**Preferenza persistente:** salvare questa impostazione attraverso il sistema già utilizzato dal progetto.

Importante: distinguere la preferenza generale di supervisione automatica dalla sospensione temporanea di AUTO causata dalla selezione manuale di una sessione.

La scelta manuale non deve necessariamente disabilitare il toggle globale.

Non aggiungere ulteriori impostazioni finché non emerge un'esigenza effettiva.

---

## 9. Barra superiore

Mantenere una barra compatta.

Informazioni consigliate:

`NOME MAC · 2 AL LAVORO · 1 RICHIEDE TE · 3 RISPOSTE PRONTE`

Preservare i pulsanti esistenti:

- Statistiche.
- Impostazioni.
- Controlli finestra.

Evitare informazioni ridondanti.

---

## 10. Barra inferiore

L'attuale ticker contiene informazioni ripetute.

Trasformarlo in un registro sintetico degli eventi recenti.

Esempio illustrativo:

```text
14:05 // CLAUDE RICHIEDE INTERVENTO
14:04 // CODEX RISPOSTA PRONTA
14:03 // ANTIGRAVITY IN ESECUZIONE
```

Utilizzare eventi reali.

In modalità animazioni `STATICHE`, il ticker non deve scorrere continuamente.

---

## 11. Design system — Minority Report

Mantenere l'identità grafica attuale.

Direzione visiva:

- Console tecnologica avanzata.
- HUD futuristico.
- Strumentazione digitale.
- Pannelli scuri traslucidi.
- Bordi luminosi sottili.
- Glow moderato.
- Tipografia tecnica.
- Elevata densità informativa.
- Massima leggibilità.

Palette indicativa:

| Elemento | Colore |
|---|---|
| Background | `#07131D` |
| Pannelli | `#102633` |
| Ciano | `#45DFFF` |
| Verde | `#65E0B0` |
| Viola | `#AA8CFF` |
| Ambra | `#FFBD62` |
| Rosso | `#FF6375` |
| Testo principale | `#D9F6FF` |
| Testo secondario | `#83A5B6` |

Riutilizzare prioritariamente gli stili già presenti.

Non sostituire indiscriminatamente componenti o colori.

Migliorare principalmente:

- Contrasto dei testi.
- Gerarchia informativa.
- Evidenza delle sessioni urgenti.
- Coerenza degli stati.
- Densità informativa.
- Stabilità visiva.

**La modalità Semitrasparente non deve compromettere la leggibilità dei contenuti quando dietro sono presenti altre finestre.**

---

## 12. Architettura Swift/SwiftUI

Non riscrivere i connettori esistenti.

Separare logicamente:

1. Raccolta eventi provider.
2. Normalizzazione stati.
3. Calcolo priorità.
4. Gestione AUTO/MANUALE.
5. Presentazione grafica.
6. Preferenze dell'utente.

Architettura indicativa:

```text
Claude / Codex / Antigravity
             |
             v
      Provider Adapters
             |
             v
      Normalized State
             |
        +----+----+
        |         |
        v         v
   Session List  Priority Engine
                      |
                      v
              Supervision Controller
                      |
                      v
                 Detail Panel

      Normalized State
             |
             v
       Activity Stream

        Quota Store
             |
             v
       Provider Cards

       App Preferences
             |
        +----+----------------+
        |                     |
        v                     v
   Window Manager       Supervision UI
        |
   Edge / Standard / Floating
```

Il motore di priorità non deve essere implementato direttamente nelle view SwiftUI.

Riutilizzare lo store e il sistema di preferenze già presenti.

Non avviare processi CLI a ogni ridisegno dell'interfaccia.

Gestire sessioni scomparse, processi terminati, eventi duplicati e dati obsoleti.

---

## 13. Test obbligatori

### Test A — Supervisione automatica

Claude lavora, Codex richiede autorizzazione.

Il pannello passa automaticamente a Codex.

### Test B — Selezione manuale

L'utente seleziona Claude.

Antigravity richiede intervento.

Il pannello resta su Claude e segnala la richiesta.

### Test C — Mostra la più urgente

Premere il pulsante.

Il sistema seleziona la sessione più urgente e riattiva AUTO.

### Test D — Risposta pronta

Un agente completa un turno.

Lo stato cambia in `RISPOSTA PRONTA`, senza aumentare il contatore delle autorizzazioni o risposte obbligatorie.

### Test E — Provider disattivato

Disattivare Antigravity.

Verificare che non compaia nell'interfaccia operativa né nelle priorità.

Riattivarlo e verificarne la ricomparsa.

### Test F — Sfondo Pieno / Semitrasparente

Verificare entrambe le modalità.

Assicurarsi che non cambino il funzionamento della supervisione.

### Test G — Opacità

Modificare lo slider.

Verificare applicazione immediata e persistenza.

Verificare il vincolo minimo del 60% senza sfocatura.

### Test H — Sfocatura

Attivare e disattivare.

Verificare leggibilità, prestazioni e persistenza.

### Test I — Animazioni Vive / Statiche

Verificare che la modalità Statiche disabiliti gli effetti decorativi ma non gli aggiornamenti funzionali.

### Test J — Standard

Verificare ridimensionamento, layout e supervisione.

### Test K — Flottante

Verificare always-on-top, trasparenza e interazioni.

### Test L — Edge

Con Corsair Xeneon Edge collegato:

- Verificare rilevamento.
- Verificare attivazione prevista.
- Verificare occupazione dell'intero display.
- Verificare layout 2560 × 720.
- Verificare AUTO/MANUALE.
- Verificare leggibilità.
- Verificare gestione dello scollegamento.

### Test M — Toggle Anthropic attivo

Verificare richieste, lettura quote, gestione errori e trattamento sicuro delle credenziali.

Non forzare rinnovi di credenziali come test distruttivo.

### Test N — Toggle Anthropic disattivato

Verificare che non partano chiamate dirette o rinnovi attraverso l'integrazione disabilitata.

Il monitoraggio locale delle sessioni Claude deve continuare a funzionare.

### Test O — Dati obsoleti

Interrompere una fonte dati.

Verificare che i valori non vengano presentati indefinitamente come aggiornati.

### Test P — Più richieste urgenti

Simulare più richieste simultanee.

Verificare ordinamento, stabilità e passaggio alla successiva quando la prima viene risolta.

---

## 14. Piano operativo per l'agente

### Fase 1 — Analisi

Analizzare:

- Architettura Swift esistente.
- Componenti delle tre colonne.
- Gestione delle sessioni.
- Motore degli stati.
- Funzionamento di `MOSTRA LA PIÙ URGENTE`.
- Impostazioni Aspetto.
- Gestione opacità e sfocatura.
- Animazioni.
- Modalità Edge, Standard e Flottante.
- Toggle dei provider.
- Toggle e integrazione Anthropic.
- Persistenza delle preferenze.

### Fase 2 — Implementazione

Procedere con:

1. Normalizzazione affidabile degli stati.
2. Motore centralizzato delle priorità.
3. Supervisione AUTO/MANUALE.
4. Arricchimento del pannello destro.
5. Miglioramento elenco sessioni.
6. Activity Stream.
7. Miglioramento delle quote.
8. Aggiornamento del ticker.
9. Integrazione della preferenza di supervisione.
10. Rifinitura grafica.

### Fase 3 — Verifica

Eseguire i test specificati.

Verificare le tre modalità finestra.

Verificare che tutte le impostazioni attuali continuino a funzionare.

Non introdurre regressioni.

Documentare i comportamenti che non possono essere verificati nell'ambiente di sviluppo.

---

## 15. Risultato atteso

La dashboard deve comportarsi come una console di supervisione autonoma.

L'utente deve poterla lasciare aperta sul monitor Corsair Xeneon Edge e capire immediatamente:

- Quali agenti stanno lavorando.
- Quali hanno completato una risposta.
- Quali richiedono un intervento.
- Quale sessione necessita di maggiore attenzione.
- Quanto utilizzo AI rimane disponibile.

Il pannello destro deve selezionare automaticamente la sessione più rilevante, rispettando sempre la possibilità di controllo manuale.

Le impostazioni già esistenti devono rimanere disponibili e funzionanti.

L'interfaccia deve conservare il design Minority Report, con un buon equilibrio tra tecnologia, leggibilità e utilità pratica.

**Principio guida: mostrare le informazioni realmente utili nel momento in cui servono, senza richiedere interazioni continue.**

Al termine del lavoro fornire:

- Componenti modificati.
- Funzioni aggiunte.
- Funzioni preservate.
- Eventuali limitazioni dei provider.
- Risultati dei test.
- Problemi ancora aperti.
