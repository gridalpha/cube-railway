# Cube on Railway

Deployment sources for [Cube](https://github.com/cube-js/cube), the semantic layer
for BI, embedded analytics and AI agents.

```
cube-api ────────────┐
                     ├── cubestore  (cache, queue, pre-aggregation store)
cube-refresh-worker ─┘
        │
        └── Postgres (data source)
```

Two images are built from this repository, selected per service with
`RAILWAY_DOCKERFILE_PATH`:

| Path | Used by | What it adds to the upstream image |
|---|---|---|
| `cube/Dockerfile` | `cube-api`, `cube-refresh-worker` | the data model (upstream bind-mounts it), a sample dataset seeded on first boot, and a default for `CUBEJS_CUBESTORE_HOST` |
| `cubestore/Dockerfile` | `cubestore` | IPv6 binds for the cluster ports, node addresses that survive a first-ever deploy, and the data directories created below the volume mount root |

## Why an image at all

* **The data model has to be on disk.** Cube reads `/cube/conf/model`; a Railway
  variable cannot carry a directory of YAML.
* **Cube Store binds `0.0.0.0`,** which no peer can reach over Railway's private
  network — it routes IPv6 between services.
* **`${{service.RAILWAY_PRIVATE_DOMAIN}}` renders empty until that service owns a
  deployment,** so on a template deploy every node address would arrive as a bare
  `:9999`. The entrypoints repair them on that shape.

## Why one Cube Store node

Upstream's production compose runs a Cube Store router plus two workers, all four
containers sharing one `/cube/data` mount. Railway volumes are strictly 1:1, and
the usual substitute — S3 for `CUBESTORE_REMOTE_DIR` — does not work against
Railway's managed bucket: Cube Store verifies every upload by listing the key it
just wrote, and that bucket answers a `prefix=` whose dots are percent-encoded
(`%2E`, which Cube Store's S3 client sends) with **zero** keys, so every upload
fails with *"can't be listed after upload"*. A single node keeps its remote
directory on its own volume and works.

To run the cluster shape, point `CUBESTORE_S3_*` (or `CUBESTORE_MINIO_*`) at
storage of your own, then add worker services with `CUBESTORE_WORKER_PORT`,
`CUBESTORE_META_ADDR` and a matching `CUBESTORE_WORKERS` list — the entrypoint
already handles the addressing.

## Sample data

`cube/seed.sql` creates `users`, `products`, `orders` and `line_items` in the
attached Postgres and fills them with about 8,000 orders spread over two years —
enough for the shipped pre-aggregations to be worth building. It is idempotent and
never touches a database that already carries its marker row.

Set `CUBE_SAMPLE_DATA=false` (or clear `CUBE_SEED_DATABASE_URL`) and repoint the
`CUBEJS_DB_*` variables to use your own warehouse; replace `cube/model` with your
own cubes at the same time.
