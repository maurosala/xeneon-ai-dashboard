# Limiti Claude letti da Anthropic — design breve

Estende: `2026-12-08-edge-agent-dashboard-design.md` (§7b limiti, §2 vincoli "tutto locale").

## Perché

I limiti Claude (5h, settimana) arrivano oggi solo dalla status line, che gira solo con `claude` nel Terminale. Chi usa l'app Claude (sessioni desktop) vede "n/d" o un dato vecchio. Mauro usa soprattutto l'app: i limiti devono aggiornarsi da soli.

## Obiettivi / non-obiettivi / anti-obiettivi

- **Obiettivo:** limiti Claude 5h e settimanali aggiornati ogni pochi minuti, qualunque client si usi.
- **Non-obiettivo:** crediti extra, limiti per modello (Opus/Sonnet), Codex (resta dai rollout).
- **Anti-obiettivi:**
  - rompere il login di Claude Code (per esempio rinnovando il token al suo posto);
  - salvare o loggare il token;
  - chiamate frequenti che sembrino abuso;
  - bloccare o rallentare la dashboard se la rete manca.

## Verifica fatta (8 dic 2026)

- Token in Portachiavi, voce generica `Claude Code-credentials`. Il contenuto è un JSON con `claudeAiOauth.accessToken`, `expiresAt` (ms) e `subscriptionType`. Leggibile con `/usr/bin/security find-generic-password -s "Claude Code-credentials" -w` senza richieste di permesso, perché Claude Code usa lo stesso strumento.
- `GET https://api.anthropic.com/api/oauth/usage`, con header `Authorization: Bearer <token>` e `anthropic-beta: oauth-2025-04-20`, risponde 200:
  - `five_hour` e `seven_day`, ciascuno con `utilization` (0–100), `utilization_precise` e `resets_at` (ISO 8601 con frazioni e fuso);
  - molti altri campi, ignorati.
- I valori coincidono con quelli della status line nello stesso momento.

## Approcci

| | Come | Pro | Contro |
|---|---|---|---|
| **Scelto** | L'app chiama l'endpoint usage con il token di Claude Code letto dal Portachiavi | preciso, funziona con l'app desktop | endpoint non documentato, chiamata di rete |
| Scartato | Messaggio periodico da `claude` nel Terminale | zero codice | manuale |
| Scartato | Stima dai token consumati | tutto locale | soglie ignote, numeri inaffidabili |

## Design

- **Lettura token:** a ogni interrogazione si esegue `/usr/bin/security … -w` tramite lo `ShellCommandRunner` esistente (timeout). Il token resta in memoria solo per la durata della chiamata. Mai su disco, mai nei log, mai in argomenti di processo: passa solo nell'header di `URLRequest`.
- **Token scaduto** (`expiresAt` passato) o assente: niente chiamata, nessun rinnovo, si tiene l'ultimo dato. Il `refreshToken` non si usa mai: lo rinnova Claude Code quando lo usi.
- **Frequenza:** ogni 5 min (costante). Subito all'avvio e al risveglio del Mac.
  - Su 429 o 5xx: backoff esponenziale fino a 30 min.
  - Su 401: si salta fino a quando il Portachiavi non cambia (`expiresAt` diverso).
- **Parsing:** nuovo `AnthropicUsageParser` (Core) che produce `ProviderLimits(.claude)`, prendendo `utilization` come percentuale e `resets_at` come data. È tollerante: se un campo manca, quella finestra è `nil`.
- **Fusione con la status line:** per ogni finestra vince il dato con `observedAt` più recente. Le due fonti scrivono nello stesso store limiti; il marcatore "~" dopo 30 min resta com'è.
- **Errori:** mai bloccanti. L'ultimo errore è visibile solo nel menu ("Limiti Anthropic: ultimo aggiornamento hh:mm" oppure "non disponibile").
- **Interruttore nel menu:** "Leggi limiti da Anthropic", attivo per default. Spegnendolo non parte nessuna chiamata di rete.
- **Rete:** unico host `api.anthropic.com`, solo GET. User-Agent generico `edge-dashboard`.
- **Spec principale:** il vincolo "tutto locale" diventa "nessun dato lascia il Mac, tranne una lettura GET dei propri limiti da Anthropic, disattivabile".
- **README:** aggiornare la sezione privacy e quella sulle fonti dei limiti.

## Test

- Parser su un fixture ridotto ricavato dalla risposta reale (solo `five_hour`, `seven_day` e un campo ignoto). Casi: finestra mancante, `resets_at` con e senza frazioni.
- Lettore token con `security` finto:
  - JSON valido → token;
  - token scaduto → nessuna chiamata;
  - output non valido → `nil`.
- Scheduler: backoff su 429; su 401 nessuna nuova chiamata finché `expiresAt` non cambia.
- Fusione: vince il dato più recente per finestra.
- Il client HTTP si testa con `URLProtocol` finto, mai con la rete vera.

## Lasciato al costruttore

Nomi dei file e dei tipi, secondo le convenzioni del repo (Constants/, Types/, logica fuori dalle view), e il testo esatto del menu in Copy.swift.
