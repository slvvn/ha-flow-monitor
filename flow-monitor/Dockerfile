FROM golang:1.24-bookworm AS builder
RUN apt-get update && apt-get install -y --no-install-recommends \
      git build-essential pkg-config libzmq3-dev libsodium-dev ca-certificates \
    && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch v0.2.2 https://github.com/synfinatic/netflow2ng.git /src
WORKDIR /src
RUN go build -o /out/netflow2ng ./cmd/...

FROM ntop/ntopng_arm64.dev:latest
RUN apt-get update && apt-get install -y --no-install-recommends \
      jq libzmq5 libsodium23 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=builder /out/netflow2ng /usr/local/bin/netflow2ng
COPY run.sh /run-flow-monitor.sh
RUN chmod +x /run-flow-monitor.sh
EXPOSE 2055/udp 3000/tcp
ENTRYPOINT ["/run-flow-monitor.sh"]
