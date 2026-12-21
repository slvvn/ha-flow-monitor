#!/usr/bin/env bash
set -euo pipefail

mkdir -p /data/ntopng /data/redis

# Persist ntopng settings/preferences: AOF flushed every second + save on clean stop.
redis-server --daemonize yes --bind 127.0.0.1 --port 6379 \
  --dir /data/redis --logfile /data/redis.log --save 900 1 \
  --appendonly yes --appendfsync everysec

LOCAL_NETWORKS="$(jq -r '.local_networks // "192.168.1.0/24"' /data/options.json)"

cleanup() {
  trap - TERM INT EXIT
  kill "${NTOP_PID:-}" "${NF_PID:-}" 2>/dev/null || true
  wait 2>/dev/null || true
  redis-cli -h 127.0.0.1 -p 6379 shutdown save >/dev/null 2>&1 || true
}
trap cleanup TERM INT EXIT

# NetFlow v9 / IPFIX listener on UDP 2055 (UniFi exporter target) publishing
# to ntopng over ZMQ on loopback only. netflow2ng needs host networking so
# Docker NAT does not rewrite the exporter source port (breaks IPFIX templates).
/usr/local/bin/netflow2ng \
  --listen 0.0.0.0:2055 \
  --listen-zmq tcp://127.0.0.1:5556 \
  --metrics 127.0.0.1:8080 \
  --format tlv \
  --zmq-disable-encryption \
  --log-level info &
NF_PID=$!

# Wait until the ZMQ listener is actually accepting connections before ntopng
# subscribes (ZMQ PUB drops messages sent before a subscriber connects).
READY=0
for _ in $(seq 1 30); do
  if ! kill -0 "$NF_PID" 2>/dev/null; then
    echo "netflow2ng exited during startup" >&2
    exit 1
  fi
  if (exec 3<>/dev/tcp/127.0.0.1/5556) 2>/dev/null; then
    exec 3>&- 3<&-
    READY=1
    break
  fi
  sleep 1
done
if [ "$READY" -ne 1 ]; then
  echo "netflow2ng ZMQ listener did not become ready" >&2
  exit 1
fi

# Bind HTTP to the Supervisor bridge address so the ingress panel works
# without exposing ntopng on the LAN in host-network mode.
NTOP_HTTP_ADDR="${NTOP_HTTP_ADDR:-172.30.32.1:3000}"

# ntopng emits absolute URLs; behind HA ingress they must carry the ingress
# entry prefix or every asset/API call resolves against the HA root.
INGRESS_PREFIX=""
if [ -n "${SUPERVISOR_TOKEN:-}" ] && command -v curl >/dev/null 2>&1; then
  INGRESS_PREFIX="$(curl -sS --max-time 5 \
    -H "Authorization: Bearer $SUPERVISOR_TOKEN" \
    http://supervisor/addons/self/info 2>/dev/null | jq -r '.data.ingress_entry // empty' 2>/dev/null || true)"
fi

NTOP_ARGS=(
  --community
  --redis 127.0.0.1:6379
  -i tcp://127.0.0.1:5556
  --zmq-disable-encryption
  -d /data/ntopng
  -m "$LOCAL_NETWORKS"
  -n 3
  --http-port "$NTOP_HTTP_ADDR"
  --disable-login 1
)
if [ -n "$INGRESS_PREFIX" ]; then
  echo "Using ingress prefix: $INGRESS_PREFIX"
  NTOP_ARGS+=(--http-prefix "$INGRESS_PREFIX")
fi

ntopng "${NTOP_ARGS[@]}" &
NTOP_PID=$!

set +e
wait -n "$NF_PID" "$NTOP_PID"
STATUS=$?
set -e
echo "A child process exited (status $STATUS); shutting down" >&2
exit "$STATUS"
