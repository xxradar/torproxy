FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get install -y --no-install-recommends tor privoxy curl ca-certificates tzdata \
 && rm -rf /var/lib/apt/lists/*

# Privoxy -> Tor over IPv4 loopback; start.sh rewrites the listen address at runtime.
COPY config /etc/privoxy/config
RUN sed -i 's#^forward-socks5 / localhost:9050 \.#forward-socks5 / 127.0.0.1:9050 .#' /etc/privoxy/config \
 && mkdir -p /var/log/privoxy /var/lib/tor \
 && chown -R debian-tor:debian-tor /var/log/privoxy /var/lib/tor

COPY --chmod=0755 start.sh /usr/local/bin/start.sh

# Run unprivileged (ports are > 1024).
USER debian-tor

# SOCKS5 (Tor) and HTTP (Privoxy). Both listen on 127.0.0.1 unless TOR_LISTEN is set.
EXPOSE 9050 8118

HEALTHCHECK --interval=30s --timeout=20s --start-period=120s --retries=3 \
  CMD curl -sf --max-time 15 --socks5-hostname 127.0.0.1:9050 https://check.torproject.org/api/ip | grep -q '"IsTor":true'

ENTRYPOINT ["/usr/local/bin/start.sh"]
