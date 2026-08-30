#!/bin/bash
# Boot-time repairs for a Cube Store node on Railway, then hand over to cubestored.
set -euo pipefail

log() { echo "[railway] $*"; }

self_host="$(printf '%s' "${RAILWAY_SERVICE_NAME:-cubestore}" | tr '[:upper:]' '[:lower:]')"

# Only used to repair an empty reference on a first-ever deploy; override it if
# the router service is renamed.
router_host="${CUBESTORE_RAILWAY_ROUTER_HOST:-cubestore.railway.internal}"

# Railway routes IPv6 between services. A tokio listener on [::] does not set
# IPV6_V6ONLY, so one socket serves both an IPv6 peer and the IPv4 health-check
# prober; the status server on 3031 stays on its 0.0.0.0 default for the prober.
# The MySQL and HTTP listeners belong to the router — a worker warns about them.
if [ -z "${CUBESTORE_WORKER_PORT:-}" ]; then
  : "${CUBESTORE_BIND_ADDR:=[::]:3306}"
  : "${CUBESTORE_HTTP_BIND_ADDR:=[::]:3030}"
  export CUBESTORE_BIND_ADDR CUBESTORE_HTTP_BIND_ADDR
fi

if [ -n "${CUBESTORE_META_PORT:-}" ]; then
  : "${CUBESTORE_META_BIND_ADDR:=[::]:${CUBESTORE_META_PORT}}"
  export CUBESTORE_META_BIND_ADDR
fi

if [ -n "${CUBESTORE_WORKER_PORT:-}" ]; then
  : "${CUBESTORE_WORKER_BIND_ADDR:=[::]:${CUBESTORE_WORKER_PORT}}"
  export CUBESTORE_WORKER_BIND_ADDR
fi

node_port="${CUBESTORE_WORKER_PORT:-${CUBESTORE_META_PORT:-9999}}"

# Every node address below is a ${{service.RAILWAY_PRIVATE_DOMAIN}} reference, which
# renders as an empty string until that service owns a deployment — so on a template
# deploy, where every service deploys for the first time at once, they arrive as a
# bare ":9999". Private hostnames are deterministic, so repair them on that shape.
# CUBESTORE_SERVER_NAME must byte-match this node's entry in CUBESTORE_WORKERS, and
# RAILWAY_SERVICE_NAME *is* injected on a first deployment.
case "${CUBESTORE_SERVER_NAME:-}" in
  "") CUBESTORE_SERVER_NAME="${self_host}.railway.internal:${node_port}" ;;
  :*) CUBESTORE_SERVER_NAME="${self_host}.railway.internal${CUBESTORE_SERVER_NAME}" ;;
esac
export CUBESTORE_SERVER_NAME

case "${CUBESTORE_META_ADDR:-}" in
  :*) CUBESTORE_META_ADDR="${router_host}${CUBESTORE_META_ADDR}"
      export CUBESTORE_META_ADDR ;;
esac

if [ -n "${CUBESTORE_WORKERS:-}" ]; then
  repaired=""
  index=1
  IFS=',' read -r -a worker_entries <<<"${CUBESTORE_WORKERS}"
  for entry in "${worker_entries[@]}"; do
    case "$entry" in
      :*) entry="cubestore-worker-${index}.railway.internal${entry}" ;;
    esac
    repaired="${repaired:+${repaired},}${entry}"
    index=$((index + 1))
  done
  CUBESTORE_WORKERS="$repaired"
  export CUBESTORE_WORKERS
fi

# The mount root always holds a lost+found, so both directories live below it.
for d in "${CUBESTORE_DATA_DIR:-}" "${CUBESTORE_REMOTE_DIR:-}"; do
  if [ -n "$d" ]; then
    mkdir -p "$d"
  fi
done

log "node=${CUBESTORE_SERVER_NAME} role=$([ -n "${CUBESTORE_WORKER_PORT:-}" ] && echo worker || echo router)"
log "meta=${CUBESTORE_META_ADDR:-<self>} workers=${CUBESTORE_WORKERS:-<none>}"

exec "$@"
