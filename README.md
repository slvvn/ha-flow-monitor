# Flow Monitor for Home Assistant

Local app for Home Assistant OS that turns UniFi's NetFlow (IPFIX) export into
per-device, connection-level traffic insight:

- **ntopng (community)** — web UI with hosts, flows, remote IPs/ports/protocols and volumes
- **netflow2ng** — NetFlow v9/IPFIX collector (UDP 2055) feeding ntopng over ZMQ
- **Redis** — ntopng's local cache

## Requirements

- Home Assistant OS on **aarch64** (e.g. Home Assistant Yellow)
- UniFi gateway with **NetFlow (IPFIX)** export: server = HA host IP, port 2055

## Install

1. Home Assistant → **Settings → Apps → App store → ⋮ → Repositories**
2. Add `https://github.com/slvvn/ha-flow-monitor`
3. Install **Flow Monitor (ntopng)** (first build compiles netflow2ng; allow a few minutes)
4. Start it and open the **Flow Monitor** sidebar panel (HA ingress)

## Network design (v1.1.x)

- `host_network: true`: netflow2ng receives UniFi UDP 2055 directly (Docker NAT
  otherwise rewrites the exporter source port and breaks IPFIX template tracking).
- ZMQ 5556, Redis 6379 and netflow2ng metrics 8080 bind to **127.0.0.1 only**.
- ntopng HTTP binds `172.30.32.1:3000` (Supervisor/Docker bridge address), so the
  ingress panel works while **port 3000 is not exposed on the LAN**. Override with
  `NTOP_HTTP_ADDR` if your host uses a different bridge address.
- Startup waits for the ZMQ listener before starting ntopng, and both children
  are supervised (if either exits the container stops so Supervisor restarts it).
- ntopng runs with `-n 3` (no reverse-DNS lookups) and no login because access is
  through the authenticated HA ingress panel only. It reads its ingress entry
  from the Supervisor API (`hassio_api: true`) and passes it as
  `--http-prefix` so the panel loads assets/API calls correctly. The Dockerfile
  patches ntopng's Lua `X-Frame-Options: DENY` to `SAMEORIGIN` so the panel can
  be embedded in the HA UI.
- netflow2ng is built from pinned upstream commit `d600236` (goflow2 v2.2.7);
  ZMQ stays cleartext on loopback (`--zmq-disable-encryption` both sides).

## Configure UniFi

In UniFi Network → **Settings → Control Plane → Traffic Logging**:

- Enable **NetFlow (IPFIX)**
- Server IP: Home Assistant host IP
- Port: `2055`
- Sampling: `64`–`128` recommended for useful per-device visibility (lower is
  more accurate but more load on the gateway); default 512 is very coarse.

Flows appear in ntopng under **Flows** / **Hosts** within a few minutes; the
exporter shows up as the gateway IP.

## App options

| Option | Default | Description |
|---|---|---|
| `local_networks` | `192.168.1.0/24` | Comma-separated local CIDRs (passed to ntopng `-m`) |

## Notes and limits

- Redis persists ntopng preferences to `/data/redis` with AOF (`appendfsync everysec`) and saves on clean shutdown, so UI settings survive restarts/reinstalls.
- netflow2ng v0.2.2 sends cleartext ZMQ; ntopng runs with
  `--zmq-disable-encryption`. ZMQ stays on `127.0.0.1` inside the container.
- NetFlow gives IP/port/protocol/volume metadata — not URLs, DNS names or TLS
  SNI. Same-subnet switched traffic isn't seen by the gateway exporter.
- ntopng Community stores recent flows/RRD under `/data/ntopng`; there is no
  ClickHouse long-term history. Retention is bounded by host disk.
- Built on `ntop/ntopng_arm64.dev:latest` (Debian bookworm arm64).
- UDP 2055 is unauthenticated on the LAN by design; restrict LAN access if needed.
