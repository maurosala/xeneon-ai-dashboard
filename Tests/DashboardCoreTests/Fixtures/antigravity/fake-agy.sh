#!/bin/sh
# Stands in for `agy` in tests; never talks to a real service. FAKE_AGY_MODE: ok, twoGroups, errorStatus, garbage,
# exit2, hang, flood, old (prints version 1.5.21). FAKE_AGY_LOG: every invocation's arguments are appended to it.
here=$(dirname "$0")
[ -n "$FAKE_AGY_LOG" ] && echo "$*" >> "$FAKE_AGY_LOG"
mode=${FAKE_AGY_MODE:-ok}

if [ "$1" = "--version" ]; then
    if [ "$mode" = "old" ]; then echo "agy 1.5.21"; else echo "agy 1.5.26"; fi
    exit 0
fi

case "$mode" in
    ok|old) cat "$here/usage-1.5.26.json" ;;
    twoGroups) cat "$here/usage-two-groups.json" ;;
    errorStatus) cat "$here/usage-error-status.json" ;;
    garbage) echo "this is not json" ;;
    exit2) echo "boom" >&2; exit 2 ;;
    hang) sleep 30 ;;
    flood) head -c 600000 /dev/zero | tr '\0' 'x' ;;
esac
