# Cube Store router / worker for Railway.
#
# The stock image is fine; what it cannot do on its own is bind IPv6 (Railway's
# private network routes IPv6 between services) and survive the first deploy,
# where a ${{service.RAILWAY_PRIVATE_DOMAIN}} reference is still empty.
FROM cubejs/cubestore:latest

COPY cubestore/entrypoint.sh /cube/railway-entrypoint.sh

RUN chmod 0755 /cube/railway-entrypoint.sh && bash -n /cube/railway-entrypoint.sh

# The base image's CMD is reset when an ENTRYPOINT is declared, so restate it.
ENTRYPOINT ["/cube/railway-entrypoint.sh"]
CMD ["./cubestored"]
