# SQL Server on Docker with Full-Text Search and tools

Docker image of Microsoft SQL Server on Ubuntu 22.04 that includes components the official image does not ship:

- **Full-Text Search** (`mssql-server-fts`)
- **Command-line tools** `sqlcmd` and `bcp` (`mssql-tools18`), available on the `PATH`

SQL Server **2022** and **2025** are both supported. The container runs as the non-root `mssql` user.

Image: [`cvalerio77/mssql-server-fts-and-tools`](https://hub.docker.com/r/cvalerio77/mssql-server-fts-and-tools)

| Tag | SQL Server |
|---|---|
| `2025`, `latest` | 2025 |
| `2022` | 2022 |

## Quick start

### With `docker run`

```bash
docker run -d --name sqlserver \
  -e ACCEPT_EULA=Y \
  -e MSSQL_SA_PASSWORD='YourStrong!Passw0rd' \
  -e MSSQL_PID=Developer \
  -p 1433:1433 \
  -v mssql-data:/var/opt/mssql \
  cvalerio77/mssql-server-fts-and-tools:2025
```

### With Docker Compose

```bash
cp .env.example .env      # then set MSSQL_SA_PASSWORD (and MSSQL_VERSION if needed)
docker compose up -d
docker compose ps         # wait until the container is "healthy"
```

The compose file names the container, the project and the data volume after the version (`sqlserver-fts-2025`, `mssql-data-2025`, …). Each version therefore has its own data, and both can run side by side if you give them different `MSSQL_PORT` values.

## Configuration

Settings are read from `.env` (see [.env.example](.env.example)):

| Variable | Default | Description |
|---|---|---|
| `MSSQL_VERSION` | `2022` | SQL Server version to build and run: `2022` or `2025` |
| `MSSQL_SA_PASSWORD` | *(required)* | `sa` password. It must meet the [SQL Server password policy](https://learn.microsoft.com/sql/relational-databases/security/password-policy) |
| `MSSQL_PID` | `Developer` | Edition or product key (`Developer`, `Express`, `Standard`, `Enterprise`, …) |
| `MSSQL_PORT` | `1433` | Port published on the host |
| `MSSQL_COLLATION` | `SQL_Latin1_General_CP1_CI_AS` | Server collation. It only takes effect when the instance is first created |
| `MSSQL_AGENT_ENABLED` | `false` | Enables SQL Server Agent |
| `TZ` | `Europe/Rome` | Container time zone |

Any other [SQL Server environment variable](https://learn.microsoft.com/sql/linux/sql-server-linux-configure-environment-variables) can be added under `environment:` in [docker-compose.yml](docker-compose.yml).

## Connecting

From the host, use any client (SSMS, Azure Data Studio, DBeaver, …) at `localhost,1433` with the `sa` user.

Inside the container:

```bash
docker exec -it sqlserver-fts-2025 sqlcmd -S localhost -U sa -C
```

`-C` trusts the server's self-signed certificate. ODBC Driver 18 encrypts connections by default.

To check that Full-Text Search is installed:

```sql
SELECT FULLTEXTSERVICEPROPERTY('IsFullTextInstalled');  -- returns 1
```

## Building the images

### All versions, with [Docker Bake](https://docs.docker.com/build/bake/)

[docker-bake.hcl](docker-bake.hcl) builds every version and tags each image `:<version>`. The version named in `LATEST_VERSION` (2025 by default) is also tagged `:latest`.

```bash
docker buildx bake -f docker-bake.hcl                # build 2022 and 2025
docker buildx bake -f docker-bake.hcl mssql-2025     # build a single version
docker buildx bake -f docker-bake.hcl --push         # build and push (requires docker login)
docker buildx bake -f docker-bake.hcl --print        # show the resolved build config
```

The `-f docker-bake.hcl` option is required. Without it, bake also reads `docker-compose.yml` and fails because `MSSQL_SA_PASSWORD` is not set.

### A single version, with Compose

```bash
MSSQL_VERSION=2025 docker compose build
```

This tags the image `:<version>` only, never `:latest`.

### Plain `docker build`

```bash
docker build --build-arg MSSQL_VERSION=2025 -t mssql-fts:2025 ./Ubuntu
```

## Upgrading from 2022 to 2025

When SQL Server 2025 starts on 2022 data files, it upgrades them automatically. **The upgrade is one-way:** once 2025 has opened the files, SQL Server 2022 can no longer read them. Always keep a copy of the data first.

### Data in a Docker volume (compose setup)

Copy the 2022 volume into a new 2025 volume. The original volume stays untouched and serves as your rollback.

```bash
# 1. Stop 2022 cleanly so the data files are consistent
MSSQL_VERSION=2022 docker compose down

# 2. Copy the data into the 2025 volume
docker volume create mssql-data-2025
docker run --rm -v mssql-data-2022:/from -v mssql-data-2025:/to ubuntu:22.04 cp -a /from/. /to/

# 3. Start 2025 and follow the upgrade in the log
MSSQL_VERSION=2025 docker compose up -d
docker logs -f sqlserver-fts-2025
```

`cp -a` keeps the numeric owner of each file. If `id mssql` returns a different UID in the two images, run `chown -R` on the new volume after copying.

### Data in host directories (bind mounts)

If `/var/opt/mssql/data`, `/var/opt/mssql/log` and `/var/opt/mssql/secrets` are mapped to host folders, back up those folders, then recreate the container with the 2025 image and the same mounts and settings:

```bash
docker stop sqlserver
# back up the host folders here
docker rm sqlserver
docker run -d --name sqlserver ...same options... cvalerio77/mssql-server-fts-and-tools:2025
```

Map `secrets` along with `data`: it holds `machine.key`, which protects the service master key. Changes made with `mssql-conf` (`/var/opt/mssql/mssql.conf`) are lost unless that file is mapped too. Settings passed as environment variables only need to be passed again.

### After the upgrade

- Databases keep compatibility level 160. Once you have tested your application, raise it to use the 2025 features:
  `ALTER DATABASE MyDb SET COMPATIBILITY_LEVEL = 170;`
- If full-text queries return unexpected results, rebuild the catalogs:
  `ALTER FULLTEXT CATALOG MyCatalog REBUILD;`
- To roll back, restore the data copy and start the 2022 image again.

Alternatively, use `BACKUP DATABASE` on 2022 and `RESTORE DATABASE` on 2025. This lets you move only some databases, but logins and SQL Agent jobs are not carried over.

## Project layout

```
Ubuntu/Dockerfile     image definition (build arg MSSQL_VERSION)
docker-compose.yml    run the server locally
docker-bake.hcl       build and tag all versions
.env.example          configuration template for compose
```

## License

The files in this repository are provided as-is. SQL Server is licensed by Microsoft: setting `ACCEPT_EULA=Y` means you accept the [SQL Server license terms](https://go.microsoft.com/fwlink/?LinkId=746388). The `Developer` edition is free for development and testing only. Production use requires an appropriate license.
