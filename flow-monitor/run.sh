#!/usr/bin/env bash
set -euo pipefail

mkdir -p /data/ntopng /data/redis

redis-server --daemonize yes --bind 127.0.0.1 --port 6379 \
  --dir /data/redis --logfile /data/redis.log --save 900 1 --appendonly no

LOCAL_NETWORKS="$(jq -r '.local_networks // "192.168.1.0/24"' /data/options.json)"

# NetFlow v9 / IPFIX listener on UDP 2055 -> ZMQ on TCP 5556 (cleartext;
# matches --zmq-disable-encryption below, both processes stay inside the container).
/usr/local/bin/netflow2ng \
  --listen 0.0.0.0:2055 \
  --listen-zmq tcp://*:5556 \
  --metrics 127.0.0.1:8080 \
  --format tlv \
  --log-level info &

sleep 2

exec ntopng \
  --community \
  --redis 127.0.0.1:6379 \
  -i tcp://127.0.0.1:5556 \
  --zmq-disable-encryption \
  -d /data/ntopng \
  -m "$LOCAL_NETWORKS" \
  -n 1 \
  --http-port 3000 \
  --disable-login 1
