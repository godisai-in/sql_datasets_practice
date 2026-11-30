# sql_datasets_practice

Practice databases for the SQL in Depth course, on PostgreSQL 17.

| Database | What it is |
|---|---|
| `dvdrental` | A DVD rental shop, 15 tables, 16,044 rentals |
| `itsm` | A ServiceNow-style ticketing system, 12 tables, 200,000 incidents |
| `itsm_ts` | The ITSM data with `audit_log` as a TimescaleDB hypertable (optional) |

The schema of every table and the full install steps for Linux, macOS and Windows are on the course setup page:
https://godisai.in/courses/sql-in-depth/docs/setup.html

## Docker

Without `make`, use `docker compose up -d --wait` and `docker compose exec db psql -U postgres -d dvdrental`.

```bash
make up              # PostgreSQL on port 5435 with dvdrental and itsm
make dvd             # psql on dvdrental
make itsm            # psql on itsm
make timescale-up    # second server on port 5436, also with itsm_ts
make itsm-ts         # psql on itsm_ts
```

User `postgres`, password `course-pass-123`. This password is for local practice only.

`make down` and `make timescale-down` stop the servers and keep the data. `make reset` and `make timescale-reset` rebuild them.

## Regular install

With PostgreSQL 17 already installed, set `PGPASSWORD` (and `PGHOST`, `PGPORT`, `PGUSER` if they differ from `localhost`, `5432`, `postgres`), then:

```bash
bash scripts/load.sh              # dvdrental and itsm
bash scripts/load.sh timescale    # itsm_ts, after installing the TimescaleDB extension
```

## Connect with DBeaver

Install DBeaver Community from https://dbeaver.io/download/, start PostgreSQL, then choose Database, New Database Connection, PostgreSQL.

| Field | Docker | Regular install |
|---|---|---|
| Host | `localhost` | `localhost` |
| Port | `5435` (TimescaleDB server: `5436`) | `5432` |
| Database | `dvdrental` | `dvdrental` |
| Username | `postgres` | `postgres` |
| Password | `course-pass-123` | the password you chose |

On the PostgreSQL tab tick Show all databases. Press Test Connection, let DBeaver download the driver, then Finish.

## Files

| Path | What it is |
|---|---|
| `data/` | `dvdrental.tar`, `itsm_schema.sql`, `itsm_seed.sql` |
| `init/` | First-start loading for the Docker lab |
| `scripts/load.sh` | Loader for a regular install |
| `timescale/` | TimescaleDB loading and hypertable setup |
