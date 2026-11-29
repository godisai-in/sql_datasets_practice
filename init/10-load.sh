#!/usr/bin/env bash
# Runs once on first start inside the container: loads DVD Rental and the ITSM practice database.
set -eu
psql -v ON_ERROR_STOP=1 -U postgres -c "CREATE DATABASE dvdrental;" -c "CREATE DATABASE itsm;"
pg_restore -U postgres -d dvdrental --no-owner /data/dvdrental.tar
psql -v ON_ERROR_STOP=1 -U postgres -d itsm -q -f /data/itsm_schema.sql
psql -v ON_ERROR_STOP=1 -U postgres -d itsm -q -f /data/itsm_seed.sql
# Fresh statistics so EXPLAIN plans are stable for every learner.
psql -U postgres -d dvdrental -qc "VACUUM ANALYZE"
psql -U postgres -d itsm -qc "VACUUM ANALYZE"
echo "sql-in-depth lab ready"
