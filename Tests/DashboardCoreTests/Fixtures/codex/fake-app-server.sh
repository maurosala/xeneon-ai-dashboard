#!/bin/sh
# Fake `codex app-server` for the tests: never a real Codex.
#
# Reads one JSON-RPC message per stdin line (the client sends sorted keys, so a request starts with `{"id":N,`),
# appends "IN <line>" to $FAKE_LOG for each, and "OUT <line>" for each line it writes back.
# $FAKE_MODE picks the behaviour; to add a mode, add a branch to `on_initialized` (what the server pushes after the
# handshake) and/or `on_request` (how it answers a request). Unknown modes behave like `echo`.
#
#   echo           answer every request with {"method":<its method>}
#   slowInit       answer `initialize` 0.3 s late, from a background job: stdin keeps being read (and logged)
#                  meanwhile, so the log shows when the client really sent its next line
#   reverse        hold the first request, then answer the second before the first
#   serverRequest  after the handshake send server requests (ids "srv-1", "42" and 7), then a `fake/after` notification
#   notify         after the handshake send an `account/rateLimits/updated` notification
#   exitMidRequest exit with status 3 on the first request
#   exitOnInit     exit with status 3 on `initialize`, before answering it (a server that fails on start)
#   silent         never answer requests
#   spawnChild     after the handshake start `sleep 30 &` and send `fake/pid` with this shell's pid (the group id);
#                  answers the quota requests like ok, so the read succeeds and the server stays up
#
# The quota modes answer `account/read` and `account/rateLimits/read` with the committed fixtures next to this
# script (their `result`, under the request's id); other requests get the `echo` answer.
#   ok             a ChatGPT account and its rate limits
#   signedOut      no account (`account: null`)
#   apiKey         an API-key account
#   exitAfterInit  like ok for the first rate-limits read, then exit with status 3 at the next request
#   exitWhenIdle   like ok, then exit with status 3 right after each rate-limits reply (an idle server's exit)
#   sparseUpdate   like ok, and right after the rate-limits reply an `account/rateLimits/updated` with only `primary`
#   foreignUpdate  like sparseUpdate, but first an `account/rateLimits/updated` of another bucket (`limitId` not codex)
#   foreignRead    a ChatGPT account whose rate-limits result has only `rateLimits`, of another bucket
#   badEnvelope    a ChatGPT account, but a rate-limits result of an unknown shape (no `rateLimits` member)
#   garbage        a ChatGPT account, then a line that is not JSON instead of the rate-limits reply
#   rpcError       a ChatGPT account, then a JSON-RPC error instead of the rate-limits result (what a server whose
#                  sign-in token was invalidated by a later login answers, for as long as it runs)
#   signIn         signed out at the first `account/read`, then `account/updated`; signed in (ChatGPT) afterwards
#   nullWindows    a ChatGPT account whose `codex` bucket has both windows null
#   otherWindows   like ok for the first rate-limits read; afterwards a 300 min window without `resetsAt` and a
#                  1440 min one (decodable, nothing the dashboard shows)
#   threads        like ok, then after the first rate-limits reply `thread/name/updated` for "other" (a name) and
#                  "cleared" (null); `thread/read` answers threadId "named" with a name (and a `preview` that must
#                  never be read), "unnamed" with a null name, "renamed" with "Proquot" the first time and "Proqot"
#                  after (renamed in Codex), any other id with a JSON-RPC error
#   threadsExit    like ok, and exit with status 3 on any `thread/read` (a broken exchange, not an RPC error)
#
# At stdin's end the script logs "END" and exits.

log() {
    if [ -n "$FAKE_LOG" ]; then printf '%s\n' "$1" >> "$FAKE_LOG"; fi
}

send() {
    log "OUT $1"
    printf '%s\n' "$1"
}

request_id() {
    printf '%s' "$1" | sed -n 's/^{"id":\([0-9][0-9]*\),.*/\1/p'
}

request_thread_id() {
    printf '%s' "$1" | sed -n 's/.*"threadId":"\([^"]*\)".*/\1/p'
}

request_method() {
    printf '%s' "$1" | sed -n 's/.*"method":"\([^"]*\)".*/\1/p'
}

reply() {
    send "{\"id\":$1,\"result\":{\"method\":\"$2\"}}"
}

fixtures=$(dirname "$0")

# A committed fixture on one line (runs of spaces collapsed; the fixtures keep none inside strings that matter).
fixture_line() {
    tr -d '\n' < "$fixtures/$1" | sed 's/  */ /g'
}

# The fixture's response, re-addressed to request id $1.
fixture_reply() {
    send "$(fixture_line "$2" | sed 's/^{ "id": [0-9]*,/{"id":'"$1"',/')"
}

limits_reads=0
account_reads=0
# A bucket of another limit: its figures must never show as Codex's.
foreign_bucket='{"limitId":"codex_other","primary":{"usedPercent":77,"windowDurationMins":300,"resetsAt":1796785065},"secondary":{"usedPercent":88,"windowDurationMins":10080,"resetsAt":1796981097}}'

account_fixture() {
    case "$FAKE_MODE" in
        signedOut) echo account-read-signed-out.json ;;
        apiKey) echo account-read-api-key.json ;;
        signIn) if [ "$account_reads" -eq 1 ]; then echo account-read-signed-out.json; else echo account-read-chatgpt-0.174.0-alpha.17.json; fi ;;
        *) echo account-read-chatgpt-0.174.0-alpha.17.json ;;
    esac
}

on_account_read() {
    account_reads=$((account_reads + 1))
    fixture_reply "$1" "$(account_fixture)"
    if [ "$FAKE_MODE" = signIn ] && [ "$account_reads" -eq 1 ]; then
        send '{"method":"account/updated","params":{"authMode":"chatgpt","planType":"team"}}'
    fi
}

on_limits_read() {
    limits_reads=$((limits_reads + 1))
    case "$FAKE_MODE" in
        badEnvelope) send "{\"id\":$1,\"result\":{\"rateLimitsV3\":{}}}" ;;
        garbage) send 'not json' ;;
        rpcError) send "{\"id\":$1,\"error\":{\"code\":-32603,\"message\":\"failed to fetch codex rate limits: 401 Unauthorized\"}}" ;;
        foreignRead) send "{\"id\":$1,\"result\":{\"rateLimits\":$foreign_bucket,\"rateLimitsByLimitId\":null}}" ;;
        nullWindows) send "{\"id\":$1,\"result\":{\"rateLimitsByLimitId\":{\"codex\":{\"limitId\":\"codex\",\"primary\":null,\"secondary\":null}}}}" ;;
        otherWindows)
            if [ "$limits_reads" -eq 1 ]; then
                fixture_reply "$1" rate-limits-read-0.174.0-alpha.17.json
            else
                send "{\"id\":$1,\"result\":{\"rateLimitsByLimitId\":{\"codex\":{\"limitId\":\"codex\",\"primary\":{\"usedPercent\":5,\"windowDurationMins\":300},\"secondary\":{\"usedPercent\":30,\"windowDurationMins\":1440,\"resetsAt\":1796981097}}}}}"
            fi
            ;;
        *)
            fixture_reply "$1" rate-limits-read-0.174.0-alpha.17.json
            if [ "$FAKE_MODE" = foreignUpdate ]; then
                send "{\"method\":\"account/rateLimits/updated\",\"params\":{\"rateLimits\":$foreign_bucket}}"
            fi
            case "$FAKE_MODE" in sparseUpdate|foreignUpdate) send "$(fixture_line rate-limits-updated-sparse.json)" ;; esac
            if [ "$FAKE_MODE" = threads ] && [ "$limits_reads" -eq 1 ]; then
                send '{"method":"thread/name/updated","params":{"threadId":"other","threadName":"Rinominata"}}'
                send '{"method":"thread/name/updated","params":{"threadId":"cleared","threadName":null}}'
            fi
            if [ "$FAKE_MODE" = exitWhenIdle ]; then exit 3; fi
            ;;
    esac
}

is_quota_mode() {
    case "$FAKE_MODE" in
        ok|signedOut|apiKey|exitAfterInit|exitWhenIdle|sparseUpdate|foreignUpdate|foreignRead|badEnvelope|garbage|rpcError|signIn|nullWindows|otherWindows|threads|threadsExit|spawnChild) return 0 ;;
        *) return 1 ;;
    esac
}

on_initialize() {
    if [ "$FAKE_MODE" = exitOnInit ]; then exit 3; fi
    response="{\"id\":$1,\"result\":{\"userAgent\":\"fake/0.0.0\",\"platformFamily\":\"unix\",\"platformOs\":\"macos\"}}"
    if [ "$FAKE_MODE" = slowInit ]; then
        (sleep 0.3; send "$response") &
    else
        send "$response"
    fi
}

on_initialized() {
    case "$FAKE_MODE" in
        serverRequest)
            send '{"id":"srv-1","method":"x","params":{}}'
            send '{"id":"42","method":"y","params":{}}'
            send '{"id":7,"method":"z","params":{}}'
            send '{"method":"fake/after","params":{}}'
            ;;
        notify)
            send '{"method":"account/rateLimits/updated","params":{"rateLimits":{"primary":{"usedPercent":12,"windowDurationMins":300,"resetsAt":1765000000}}}}'
            ;;
        spawnChild)
            /bin/sleep 30 &
            send "{\"method\":\"fake/pid\",\"params\":{\"pid\":$$}}"
            ;;
    esac
}

held_id=""
held_method=""
renamed_reads=0

on_thread_read() {
    case "$2" in
        named) send "{\"id\":$1,\"result\":{\"thread\":{\"id\":\"named\",\"name\":\"Elenca i file in Downloads\",\"preview\":\"SECRET prompt\"}}}" ;;
        unnamed) send "{\"id\":$1,\"result\":{\"thread\":{\"id\":\"unnamed\",\"name\":null,\"preview\":\"SECRET prompt\"}}}" ;;
        renamed)
            renamed_reads=$((renamed_reads + 1))
            if [ "$renamed_reads" -eq 1 ]; then name=Proquot; else name=Proqot; fi
            send "{\"id\":$1,\"result\":{\"thread\":{\"id\":\"renamed\",\"name\":\"$name\"}}}"
            ;;
        *) send "{\"id\":$1,\"error\":{\"code\":-32600,\"message\":\"thread not found\"}}" ;;
    esac
}

on_request() {
    if [ "$FAKE_MODE" = exitAfterInit ] && [ "$limits_reads" -ge 1 ]; then exit 3; fi
    if [ "$FAKE_MODE" = threads ] && [ "$2" = thread/read ]; then on_thread_read "$1" "$3"; return; fi
    if [ "$FAKE_MODE" = threadsExit ] && [ "$2" = thread/read ]; then exit 3; fi
    if is_quota_mode; then
        case "$2" in
            account/read) on_account_read "$1"; return ;;
            account/rateLimits/read) on_limits_read "$1"; return ;;
        esac
    fi
    case "$FAKE_MODE" in
        exitMidRequest) exit 3 ;;
        silent) ;;
        reverse)
            if [ -z "$held_id" ]; then
                held_id=$1
                held_method=$2
            else
                reply "$1" "$2"
                reply "$held_id" "$held_method"
                held_id=""
            fi
            ;;
        *) reply "$1" "$2" ;;
    esac
}

while IFS= read -r line; do
    log "IN $line"
    method=$(request_method "$line")
    id=$(request_id "$line")
    case "$method" in
        initialize) on_initialize "$id" ;;
        initialized) on_initialized ;;
        *) if [ -n "$id" ]; then on_request "$id" "$method" "$(request_thread_id "$line")"; fi ;;
    esac
done
log "END"
