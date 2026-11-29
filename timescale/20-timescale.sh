#!/usr/bin/env bash
# Runs once on first start of the TimescaleDB container, after init/10-load.sh: adds the itsm_ts database.
set -eu
psql -v ON_ERROR_STOP=1 -U postgres -c "CREATE DATABASE itsm_ts;"
for f in /data/itsm_schema.sql /data/itsm_seed.sql /timescale/load_timescale.sql; do
    psql -v ON_ERROR_STOP=1 -U postgres -d itsm_ts -q -f "$f"
done
psql -U postgres -d itsm_ts -qc "VACUUM ANALYZE"
echo "timescale lab ready"
