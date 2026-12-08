# Distribuzione via Homebrew — design

**Data:** 8 dicembre 2026 · **Stato:** bozza per approvazione di Mauro

## Intento

Mauro vuole installare e aggiornare la dashboard con `brew` invece che compilando dal sorgente con `scripts/install.sh`. Per ora la installa solo lui sui suoi Mac; in seguito la useranno anche altre persone, che non devono avere Xcode né accesso al sorgente.

**Successo:**
- su un Mac pulito bastano `brew install --cask maurosala/tap/edge-dashboard` e un comando di configurazione esplicito;
- `brew upgrade` porta la nuova versione;
- `brew uninstall` la toglie senza lasciare hook rotti;
- un tag `vX.Y.Z` sul repo privato produce il rilascio senza passi manuali.

## Obiettivi

- **Pipeline CI:** sul repo privato, build e test a ogni push su `main` e su ogni PR.
- **Pipeline di rilascio:** al push di un tag `v*`:
  - build release dell'app (`scripts/build-app.sh`);
  - zip e checksum;
  - rilascio pubblicato nel repo pubblico `maurosala/homebrew-tap`;
  - cask aggiornato in automatico.
- **Cask `edge-dashboard`** nel tap:
  - installa `EdgeDashboard.app`;
  - collega `edge-dashboard-hook` nel `PATH`;
  - definisce `uninstall` e `zap`.
- **Configurazione post-installazione esplicita:** il sottocomando `edge-dashboard-hook setup`:
  - mostra le differenze di `~/.claude/settings.json` e le applica solo dopo conferma;
  - configura l'avvio al login.

  `edge-dashboard-hook teardown` fa l'inverso.
- **README:**
  - installazione con brew, sblocco al primo avvio (finché non c'è il Developer ID), configurazione, aggiornamento, disinstallazione;
  - migrazione da un'installazione fatta con `scripts/install.sh`;
  - procedura di rilascio per chi mantiene il progetto.

## Non-obiettivi

- Repo principale pubblico: il sorgente resta privato.
- Notarizzazione adesso: manca il certificato Developer ID. La pipeline prevede il passo, che si attiva solo se i secret sono presenti.
- Pubblicazione nel tap ufficiale `homebrew/cask`: richiede app firmate e notarizzate.
- Mac Intel: l'immagine `xcode-27` è solo arm64 e l'app richiede macOS 27.

## Anti-obiettivi

Cose che renderebbero il lavoro un fallimento anche se "funziona":
- `brew install` che modifica da solo `~/.claude/settings.json`, `~/.codex/*` o `~/.gemini/*`. Le configurazioni degli agenti cambiano solo con `setup` e la conferma dell'utente.
- `brew uninstall` senza `teardown` che rompe gli agenti o lascia processi orfani.
  - **Comportamento richiesto** (scelta di Claude):
    - dopo `brew uninstall`, Claude Code e Codex continuano a funzionare come se la dashboard non ci fosse mai stata:
      - gli hook diventano no-op silenziosi;
      - la status line torna a quella originale dell'utente, o a nessuna;
    - nessun job di avvio al login resta a puntare a un'app che non esiste.
  - **Come ottenerlo:** i comandi scritti in `settings.json` / `hooks.json` sono "protetti", cioè non fanno nulla se il binario manca. Il cask scarica e cancella il LaunchAgent in `uninstall`.
  - **`brew upgrade` deve invece preservare hook e avvio al login.**
    - Chi costruisce verifica come Homebrew esegue le direttive `uninstall` durante un upgrade.
    - Se le esegue, le ripristina in `postflight`, solo se `setup` era stato fatto. Il segnale è un marcatore nel data dir.
    - Va provato su un ciclo reale install → upgrade → uninstall.
- Token, credenziali o percorsi personali dentro il cask, i log della CI o gli artifact pubblici.
- Un rilascio pubblicato con test rossi.

## Vincoli

- **Repo:**
  - `maurosala/xeneon-ai-dashboard` è privato e ancora senza rami su GitHub. Il primo push lo decide Mauro.
  - Nei repo privati i minuti dei runner macOS valgono 10 volte quelli Linux nella quota gratuita. La CI deve essere parsimoniosa: concurrency che annulla le esecuzioni superate, niente matrici, cache di `.build`.
- **Runner:** `runs-on: xcode-27`, immagine GA dal 16 ottobre 2026 (macOS 27, Xcode 27, solo arm64). Il pacchetto richiede `swift-tools-version:6.0` e `.macOS("27.0")`.
- **Firma:**
  - c'è solo "Apple Development". L'app viene firmata ad-hoc, come fa già `build-app.sh`.
  - Al primo avvio Gatekeeper la blocca: il README e i `caveats` spiegano lo sblocco ("Apri comunque" in Impostazioni › Privacy e sicurezza, oppure `xattr -dr com.apple.quarantine`).
- **Credenziali CI:**
  - per scrivere nel tap serve un token fine-grained con `contents: write` solo su `maurosala/homebrew-tap`, salvato come secret `TAP_TOKEN` nel repo privato.
  - Lo crea Mauro. Claude non crea né maneggia token.
- **Versione:** il tag `vX.Y.Z` deve coincidere con il file `VERSION`. Se non coincide, il rilascio si ferma.
- **Standard:**
  - copy in italiano;
  - nessun valore magico negli script: nomi e percorsi in `scripts/common.sh` o in un file di configurazione del workflow;
  - `setup` e `teardown` sono logica testata in Core dove è pura (calcolo del diff, scelta delle azioni).

## Approcci considerati

1. **Pacchetto pronto in un tap pubblico, sorgente privato.** Scelto da Mauro.
   - La CI del repo privato compila, testa, firma ad-hoc, crea lo zip e pubblica rilascio e cask nel repo pubblico `homebrew-tap`.
   - Pro: installazione in pochi secondi senza Xcode, sorgente privato, pronto per altri utenti. Il Developer ID si aggiunge dopo senza rifare nulla.
   - Contro: sblocco Gatekeeper manuale finché manca la notarizzazione; due repo; un token da gestire.
2. **Formula che compila sul Mac di chi installa.**
   - Pro: niente Gatekeeper.
   - Contro: serve Xcode 27 ovunque, l'installazione dura minuti, e il sorgente privato richiede le credenziali di chi installa. Scartato perché inadatto ad altri utenti.
3. **Repo principale pubblico, cask dai suoi rilasci.**
   - Pro: la soluzione più semplice.
   - Contro: espone il sorgente adesso. Scartato.

## Design

### Repo e file

- **Repo privato `xeneon-ai-dashboard`:**
  - `.github/workflows/ci.yml`: push su `main` e PR → `swift build` e `swift test`.
  - `.github/workflows/release.yml`: push di un tag `v*` →
    1. verifica che tag e `VERSION` coincidano;
    2. `swift test`;
    3. `scripts/build-app.sh`;
    4. `ditto -c -k --keepParent dist/EdgeDashboard.app EdgeDashboard-X.Y.Z.zip`;
    5. `shasum -a 256`;
    6. `gh release create vX.Y.Z --repo maurosala/homebrew-tap`, con lo zip come allegato;
    7. checkout del tap, aggiornamento di `version` e `sha256` in `Casks/edge-dashboard.rb`, commit e push. Si usa sempre `TAP_TOKEN`.

    Passo opzionale di notarizzazione: viene eseguito solo se esistono i secret `DEVELOPER_ID_*`. Oggi viene saltato.
  - `scripts/release-cask.sh`: genera il cask da un template dati versione e sha. È usabile in locale per provarlo, e la CI lo usa.
  - `packaging/edge-dashboard.rb.template`: il cask.
- **Repo pubblico `maurosala/homebrew-tap`:** `Casks/edge-dashboard.rb`, `README.md` breve e i rilasci con gli zip. Nessun sorgente.

### Cask

- `url` dello zip nei rilasci del tap; `sha256`; `name`/`desc`/`homepage`.
- `depends_on macos:` con la soglia di macOS 27, oppure `depends_on arch: :arm64` se il simbolo di macOS 27 non è disponibile.
- `app "EdgeDashboard.app"`.
- `binary "#{appdir}/EdgeDashboard.app/Contents/Resources/bin/edge-dashboard-hook"`.
- `uninstall quit: "com.maurosala.edge-dashboard"` (bundle id da verificare in `Info.plist`) e `launchctl: "com.maurosala.edge-dashboard"`.
- `zap trash:` dati, log e preferenze, cioè `~/Library/Application Support/EdgeDashboard`, il log e il plist del dominio defaults. Si usa solo con `--zap`, una scelta esplicita dell'utente.
- `caveats`: sblocco Gatekeeper, `edge-dashboard-hook setup`, e `edge-dashboard-hook teardown` prima della disinstallazione.

### `edge-dashboard-hook setup` / `teardown`

- **`setup`:**
  - calcola il nuovo `settings.json` con l'installer esistente (`ClaudeSettingsInstaller`) su una copia temporanea;
  - mostra il diff;
  - chiede `Applicare? [s/N]`; `--yes` serve solo per l'automazione esplicita;
  - applica con backup, come fa oggi `install`.
  - Poi configura l'avvio al login: LaunchAgent `com.maurosala.edge-dashboard`, che punta all'app nella posizione reale (non a `~/Applications` fissato), con `launchctl bootstrap`. Il plist è generato dalla stessa logica di `install.sh`.
  - Opzioni `--dry-run` e `--no-login`.
- **`teardown`:** l'inverso. Rimuove gli hook (`uninstall` esistente) e scarica e rimuove il LaunchAgent. Non tocca i dati.
- `install` e `uninstall` restano come oggi per compatibilità con gli script.

### Migrazione dall'installazione via script

Il README spiega i passi. Il Mac di Mauro oggi ha a08f98a in `~/Applications` con il LaunchAgent.
1. `scripts/uninstall.sh` dal repo. È l'unico modo previsto per rimuovere l'installazione attuale.
2. `brew install --cask maurosala/tap/edge-dashboard`.
3. `edge-dashboard-hook setup`.

I dati in `~/Library/Application Support/EdgeDashboard` restano e vengono riusati.

## Ordine rispetto alle altre fasi

- Fase 1 (in corso), poi 2 (Codex), 3 (Antigravity, ora che `agy` è installato e autenticato), 4 (hook Claude).
- Poi la **distribuzione Homebrew**, prima della consegna.
- La fase 5 di consegna reinstalla tramite brew, con il consenso di Mauro e con la misura CPU sull'app installata.

## Passi che richiedono Mauro

1. Decidere il primo push del repo privato su GitHub.
2. Creare il repo pubblico `maurosala/homebrew-tap`. Claude può farlo con `gh` solo dopo un OK esplicito, perché è un'azione pubblica.
3. Creare il token fine-grained e salvarlo come secret `TAP_TOKEN`.
4. Approvare il primo tag di rilascio.
5. Sul suo Mac: eseguire la migrazione (uninstall dello script, brew install, setup con conferma del diff).

## Scelte di Claude dopo la verifica del revisore

Mauro può correggerle.

- **`setup` / `teardown` coprono tutte le integrazioni presenti al momento del rilascio.** Oggi è solo Claude. Codex (fase 2), Antigravity (fase 3) e gli hook extra di Claude (fase 4) arrivano prima di Homebrew.
  - Per ogni destinazione, `setup` mostra un diff separato, chiede conferma separata e fa il proprio backup.
  - `--only claude|codex|antigravity` limita le destinazioni.
  - Un errore su una destinazione non annulla quelle già confermate e viene riportato chiaramente.
  - In Core c'è un'astrazione `AgentIntegrationInstaller` comune, così la fase 2/3 aggiunge solo un'implementazione.
- **Percorso negli hook:** il binario dentro l'app, nel percorso reale risolto, come fa oggi `hookBinaryPath()`.
  - Regge `brew upgrade`, perché l'app viene sostituita nello stesso posto, e regge `--appdir`.
  - Se l'utente sposta l'app, i comandi protetti diventano no-op e `setup` rieseguito li aggiorna.
- **CI economica:**
  - `ci.yml` parte su PR verso `main` e a mano (`workflow_dispatch`), non a ogni push. Esegue `swift build --build-tests` e `swift test` con la cache di `.build`.
  - Il rilascio parte solo sui tag.
  - Se l'etichetta `xcode-27` non fosse disponibile per il repo o i minuti finissero, il ripiego documentato è un runner self-hosted sul Mac di Mauro. Le etichette dei runner vanno in una variabile del workflow.
- **Prova del rilascio prima del primo tag vero:** `release.yml` ha un `workflow_dispatch` con `dry_run: true`.
  - Esegue tutto fino allo zip e al cask generato e li carica come artifact della run, nel repo privato.
  - Non tocca il tap.
  - Il controllo tag = `VERSION` vale solo sui tag.
- **Prima versione:** `v2.0.0`. La console multi-provider cambia interfaccia e stato rispetto alla 1.0.0 installata oggi. `VERSION` passa a `2.0.0` nel lavoro di rilascio.

## Precisazioni lasciate a chi costruisce

- Nome del simbolo macOS 27 per `depends_on` nel Homebrew corrente.
- Cache di `.build` nella CI: chiave su `Package.resolved` e sulla versione di Swift.
- Se il LaunchAgent di `setup` debba essere sostituito da `SMAppService` ("Avvia al login" nelle impostazioni). Per ora resta il LaunchAgent, per coerenza con `install.sh`.
