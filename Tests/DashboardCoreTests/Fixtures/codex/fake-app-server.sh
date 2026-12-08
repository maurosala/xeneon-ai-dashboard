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
#   silent         never answer requests
#   spawnChild     after the handshake start `sleep 30 &` and send `fake/pid` with this shell's pid (the group id)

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

request_method() {
    printf '%s' "$1" | sed -n 's/.*"method":"\([^"]*\)".*/\1/p'
}

reply() {
    send "{\"id\":$1,\"result\":{\"method\":\"$2\"}}"
}

on_initialize() {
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

on_request() {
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
        *) if [ -n "$id" ]; then on_request "$id" "$method"; fi ;;
    esac
done
