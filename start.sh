#!/bin/bash
# Starts Tor (SOCKS5 :9050) and Privoxy (HTTP :8118) in the foreground.
# TOR_LISTEN: address to bind both listeners on (default 127.0.0.1).
#   Set TOR_LISTEN=0.0.0.0 to make the proxies reachable from outside the container
#   (needed for `docker run -p` and Kubernetes Services). Anyone who can reach the
#   port can then use it as an open proxy, so restrict access (see readme).
set -euo pipefail

LISTEN="${TOR_LISTEN:-127.0.0.1}"

sed "s/^listen-address.*/listen-address  ${LISTEN}:8118/" /etc/privoxy/config > /tmp/privoxy.conf

tor --SocksPort "${LISTEN}:9050" --DataDirectory /var/lib/tor --ClientOnly 1 --Log "notice stdout" &
TOR_PID=$!
privoxy --no-daemon /tmp/privoxy.conf &
PRIVOXY_PID=$!

trap 'kill "$TOR_PID" "$PRIVOXY_PID" 2>/dev/null || true' TERM INT
# Exit (so the orchestrator restarts us) as soon as either process dies.
wait -n
kill "$TOR_PID" "$PRIVOXY_PID" 2>/dev/null || true
exit 1
