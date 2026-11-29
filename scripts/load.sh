#!/usr/bin/env bash
# Loads the practice databases into a PostgreSQL server you installed yourself (no Docker).
#   bash scripts/load.sh              creates dvdrental and itsm
#   bash scripts/load.sh timescale    creates itsm_ts (needs the TimescaleDB extension on the server)
# The server and login come from the usual PGHOST, PGPORT, PGUSER and PGPASSWORD variables.
set -eu
cd "$(dirname "$0")/.."
export PGHOST="${PGHOST:-localhost}" PGPORT="${PGPORT:-5432}" PGUSER="${PGUSER:-postgres}"

run() { psql -X -q -o /dev/null -v ON_ERROR_STOP=1 "$@"; }

load_itsm() {
    run -d postgres -c "CREATE DATABASE $1;"
    run -d "$1" -f data/itsm_schema.sql
    run -d "$1" -f data/itsm_seed.sql
}

case "${1:-base}" in
    base)
        run -d postgres -c "CREATE DATABASE dvdrental;"
        pg_restore -d dvdrental --no-owner data/dvdrental.tar
        load_itsm itsm
        run -d dvdrental -c "VACUUM ANALYZE;"
        run -d itsm -c "VACUUM ANALYZE;"
        echo "Loaded dvdrental and itsm"
        ;;
    timescale)
        load_itsm itsm_ts
        run -d itsm_ts -f timescale/load_timescale.sql
        run -d itsm_ts -c "VACUUM ANALYZE;"
        echo "Loaded itsm_ts"
        ;;
    *)
        echo "usage: bash scripts/load.sh [timescale]" >&2
        exit 2
        ;;
esac
