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

## Files

| Path | What it is |
|---|---|
| `data/` | `dvdrental.tar`, `itsm_schema.sql`, `itsm_seed.sql` |
| `init/` | First-start loading for the Docker lab |
| `scripts/load.sh` | Loader for a regular install |
| `timescale/` | TimescaleDB loading and hypertable setup |
