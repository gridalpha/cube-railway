#!/bin/bash
# Boot-time repairs for Cube on Railway, then hand over to the image's own entrypoint.
set -euo pipefail

log() { echo "[railway] $*"; }

# A ${{service.RAILWAY_PRIVATE_DOMAIN}} reference renders as an empty string until
# that service owns a deployment. On a template deploy every service is deploying
# for the first time at once, so default the Cube Store host on its shape.
case "${CUBEJS_CUBESTORE_HOST:-}" in
  "") CUBEJS_CUBESTORE_HOST="cubestore-router.railway.internal"
      log "CUBEJS_CUBESTORE_HOST was empty, defaulting to ${CUBEJS_CUBESTORE_HOST}" ;;
esac
export CUBEJS_CUBESTORE_HOST

# The bundled sample dataset. Idempotent: the seed takes an advisory lock, creates
# the tables if they are missing and inserts rows only while its marker table is
# empty. Set CUBE_SAMPLE_DATA=false when pointing Cube at your own warehouse.
if [ "${CUBE_SAMPLE_DATA:-true}" = "true" ] \
   && [ -n "${CUBE_SEED_DATABASE_URL:-}" ] \
   && [ "${CUBEJS_REFRESH_WORKER:-false}" != "true" ]; then
  seeded=no
  for attempt in $(seq 1 20); do
    if psql "$CUBE_SEED_DATABASE_URL" -v ON_ERROR_STOP=1 -q -f /cube/railway/seed.sql; then
      seeded=yes
      break
    fi
    log "source database not ready for seeding yet (attempt ${attempt}/20)"
    sleep 5
  done
  if [ "$seeded" = yes ]; then
    log "sample dataset ready"
  else
    # Never fail the boot over the demo data — Cube itself is still serviceable.
    log "WARNING: could not seed the sample dataset; Cube will start without it"
  fi
fi

exec docker-entrypoint.sh "$@"
