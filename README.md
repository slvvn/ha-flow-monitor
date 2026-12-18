# Flow Monitor for Home Assistant

Local app for Home Assistant OS that turns UniFi's NetFlow (IPFIX) export into
per-device, connection-level traffic insight:

- **ntopng (community)** — web UI with hosts, flows, remote IPs/ports/protocols and volumes
- **netflow2ng** — NetFlow v9/IPFIX collector (UDP 2055) feeding ntopng over ZMQ
- **Redis** — ntopng's local cache

## Requirements

- Home Assistant OS on **aarch64** (e.g. Home Assistant Yellow)
- UniFi gateway with **NetFlow (IPFIX)** export

## Install

1. Home Assistant → **Settings → Apps → App store → ⋮ → Repositories**
2. Add `https://github.com/slvvn/ha-flow-monitor`
3. Install **Flow Monitor (ntopng)** (first build compiles netflow2ng; allow a few minutes)
4. Start it and open the **Flow Monitor** sidebar panel (fallback: `http://<ha-ip>:3000`)

## Configure UniFi

In UniFi Network → **Settings → Control Plane → Traffic Logging**:

- Enable **NetFlow (IPFIX)**
- Server IP: Home Assistant host IP
- Port: `2055`

Flows appear in ntopng under **Flows** / **Hosts** within a few minutes; the
exporter shows up as the gateway IP.

## App options

| Option | Default | Description |
|---|---|---|
| `local_networks` | `192.168.1.0/24` | Comma-separated local CIDRs (passed to ntopng `-m`) |

## Notes

- netflow2ng v0.2.2 sends cleartext ZMQ, so ntopng is started with
  `--zmq-disable-encryption`. ZMQ traffic stays on `127.0.0.1` inside the container.
- `--disable-login 1` is used because Home Assistant ingress provides
  authentication. Port 3000/tcp is also published on the LAN as a fallback; remove
  it from `config.yaml` if you only want ingress access.
- Flow/host history lives in `/data/ntopng` (app data volume). Retention is
  bounded by the host disk; purge from the ntopng UI if needed.
- Built on `ntop/ntopng_arm64.dev:latest` (Debian bookworm arm64) for arm64
  support.
