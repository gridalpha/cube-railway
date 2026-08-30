# Cube on Railway

Deployment sources for [Cube](https://github.com/cube-js/cube), the semantic layer
for BI, embedded analytics and AI agents, in its documented production shape:

```
cube-api ──────┐                        ┌── cubestore-worker-1
               ├── cubestore-router ────┤
cube-refresh-  ┘                        └── cubestore-worker-2
worker
   │                                          │
   └── Postgres (data source)                 └── S3 bucket (shared remote dir)
```

Two images are built from this repository, selected per service with
`RAILWAY_DOCKERFILE_PATH`:

| Path | Used by | What it adds to the upstream image |
|---|---|---|
| `cube/Dockerfile` | `cube-api`, `cube-refresh-worker` | the data model (upstream bind-mounts it), a sample dataset seeded on first boot, and a default for `CUBEJS_CUBESTORE_HOST` |
| `cubestore/Dockerfile` | `cubestore-router`, `cubestore-worker-*` | IPv6 binds for the cluster ports, and node addresses that survive a first-ever deploy |

## Why an image at all

* **The data model has to be on disk.** Cube reads `/cube/conf/model`; a Railway
  variable cannot carry a directory of YAML.
* **Cube Store clusters over the private network,** which routes IPv6 between
  services. The stock image binds `0.0.0.0`, so a peer cannot reach it.
* **`${{service.RAILWAY_PRIVATE_DOMAIN}}` renders empty until that service owns a
  deployment.** Every Cube Store node address would arrive as a bare `:9999` on a
  template deploy, so the entrypoints repair them on that shape.

## Sample data

`cube/seed.sql` creates `users`, `products`, `orders` and `line_items` in the
attached Postgres and fills them with about 8,000 orders spread over two years —
enough for the shipped pre-aggregations to be worth building. It is idempotent and
never touches a database that already carries its marker row.

Set `CUBE_SAMPLE_DATA=false` (or clear `CUBE_SEED_DATABASE_URL`) and repoint the
`CUBEJS_DB_*` variables to use your own warehouse; replace `cube/model` with your
own cubes at the same time.
