FROM golang:1.25-bookworm AS builder
RUN apt-get update && apt-get install -y --no-install-recommends \
      git build-essential pkg-config libzmq3-dev libsodium-dev ca-certificates \
    && rm -rf /var/lib/apt/lists/*
# Pinned upstream netflow2ng commit (goflow2 v2.2.7; fixes NetFlow decode EOFs).
ARG NETFLOW2NG_COMMIT=d60023690adee34baeaa830c45c633d5c7d5b9db
RUN git init /src && cd /src \
    && git remote add origin https://github.com/synfinatic/netflow2ng.git \
    && git fetch --depth 1 origin "$NETFLOW2NG_COMMIT" \
    && git checkout --detach FETCH_HEAD
WORKDIR /src
RUN go build -o /out/netflow2ng ./cmd/...

FROM ntop/ntopng_arm64.dev:latest
RUN apt-get update && apt-get install -y --no-install-recommends \
      jq curl libzmq5 libsodium23 \
    && rm -rf /var/lib/apt/lists/*
# Allow the HA ingress panel to embed the UI (same origin): ntopng hardcodes
# X-Frame-Options: DENY in its Lua HTTP header helper.
RUN set -e; \
    files="$(grep -rl 'X-Frame-Options: DENY' /usr/share/ntopng/scripts 2>/dev/null || true)"; \
    if [ -n "$files" ]; then echo "$files" | xargs sed -i 's/X-Frame-Options: DENY/X-Frame-Options: SAMEORIGIN/g'; fi; \
    grep -rn 'X-Frame-Options' /usr/share/ntopng/scripts 2>/dev/null | head -5
COPY --from=builder /out/netflow2ng /usr/local/bin/netflow2ng
COPY run.sh /run-flow-monitor.sh
RUN chmod +x /run-flow-monitor.sh
EXPOSE 2055/udp 3000/tcp
ENTRYPOINT ["/run-flow-monitor.sh"]
