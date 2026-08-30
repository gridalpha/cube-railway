# Cube API / refresh worker for Railway.
#
# Upstream bind-mounts the data model into /cube/conf; Railway has no bind mounts,
# so the model, the sample-dataset seed and the boot-time repairs are baked in here.
FROM cubejs/cube:latest

USER root

# psql seeds the bundled sample dataset on first boot. The image is Debian-based
# and ships no PostgreSQL client.
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends postgresql-client; \
    rm -rf /var/lib/apt/lists/*

COPY cube/model /cube/conf/model
COPY cube/seed.sql /cube/railway/seed.sql
COPY cube/entrypoint.sh /cube/railway/entrypoint.sh

RUN chmod 0755 /cube/railway/entrypoint.sh && bash -n /cube/railway/entrypoint.sh

# The base image's CMD is reset when an ENTRYPOINT is declared, so restate it.
ENTRYPOINT ["/cube/railway/entrypoint.sh"]
CMD ["cubejs", "server"]
