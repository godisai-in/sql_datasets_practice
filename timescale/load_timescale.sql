-- Run inside a database that already holds the ITSM schema and data.
-- Turns audit_log, the one large append-only table, into a TimescaleDB hypertable split by month.
CREATE EXTENSION IF NOT EXISTS timescaledb;

-- A unique key on a hypertable has to contain the time column.
ALTER TABLE audit_log DROP CONSTRAINT audit_log_pkey;
ALTER TABLE audit_log ADD PRIMARY KEY (id, changed_at);

SELECT create_hypertable('audit_log', by_range('changed_at', INTERVAL '1 month'), migrate_data => true);

ANALYZE audit_log;
