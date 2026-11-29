-- Deterministic fake data. Roughly:
--   3 tenants (tenant 1 is much bigger, for the hot-shard problem)
--   2,000 users with an org chart, some duplicate emails, some soft-deleted,
--     and 50 users per tenant who never opened an incident
--   30 assignment groups, 600 CIs with relationships (including a few cycles)
--   200,000 incidents over ~18 months, ~420k comments, ~950k audit rows,
--   one SLA per incident, 1,000 queued jobs
-- Takes well under a minute on a laptop.

SELECT setseed(0.42);

-- Tenants ---------------------------------------------------------------
INSERT INTO tenants (id, name) VALUES
    (1, 'Acme Corp'), (2, 'Globex'), (3, 'Initech');

-- Users -----------------------------------------------------------------
-- Tenant 1: ids 1..1200, tenant 2: 1201..1600, tenant 3: 1601..2000.
-- The first user of each tenant is the root of its org chart; everyone else
-- reports to someone with a smaller id in the same tenant (5 reports each).
INSERT INTO users (id, tenant_id, name, email, manager_id, created_at, deleted_at)
SELECT u.id,
       u.t,
       'User ' || u.id,
       'user' || u.id || '@tenant' || u.t || '.example.com',
       CASE WHEN u.id = u.s THEN NULL ELSE u.s + (u.id - u.s - 1) / 5 END,
       TIMESTAMPTZ '2026-11-24 09:00:00+00' - random() * interval '900 days',
       CASE WHEN u.id % 50 = 0 THEN TIMESTAMPTZ '2026-11-24 09:00:00+00' - random() * interval '200 days' END
FROM (
    SELECT g AS id,
           CASE WHEN g <= 1200 THEN 1 WHEN g <= 1600 THEN 2 ELSE 3 END AS t,
           CASE WHEN g <= 1200 THEN 1 WHEN g <= 1600 THEN 1201 ELSE 1601 END AS s
    FROM generate_series(1, 2000) g
) u;

-- Duplicate emails (different case) for problems 8 and 27.
UPDATE users u
SET email = upper(p.email)
FROM users p
WHERE u.id % 97 = 0 AND p.id = u.id - 1 AND p.tenant_id = u.tenant_id;

-- Groups ----------------------------------------------------------------
INSERT INTO groups (id, tenant_id, name, manager_id)
SELECT g,
       1 + (g - 1) / 10,
       (ARRAY['Service Desk','Network','Database','Linux Ops','Windows Ops',
              'Application Support','Security','Hardware','Cloud Platform',
              'Identity & Access'])[1 + (g - 1) % 10],
       CASE 1 + (g - 1) / 10 WHEN 1 THEN 2 + (g - 1) % 10
                             WHEN 2 THEN 1202 + (g - 1) % 10
                             ELSE 1602 + (g - 1) % 10 END
FROM generate_series(1, 30) g;

-- Every user is in one group of their tenant; ~30% are in a second one.
INSERT INTO group_members (group_id, user_id)
SELECT (u.tenant_id - 1) * 10 + 1 + (u.id % 10), u.id FROM users u
UNION
SELECT (u.tenant_id - 1) * 10 + 1 + ((u.id + 3) % 10), u.id FROM users u WHERE u.id % 10 < 3;

-- Two on-call agents per group (problem 41).
UPDATE group_members gm SET on_call = true
FROM (SELECT group_id, user_id,
             row_number() OVER (PARTITION BY group_id ORDER BY user_id) AS rn
      FROM group_members) r
WHERE gm.group_id = r.group_id AND gm.user_id = r.user_id AND r.rn <= 2;

-- CMDB ------------------------------------------------------------------
-- Per tenant block of 200 ids: 10 business services, 40 applications, 150 servers.
INSERT INTO cmdb_ci (id, tenant_id, name, class)
SELECT g,
       1 + (g - 1) / 200,
       CASE WHEN (g - 1) % 200 < 10 THEN 'svc-'
            WHEN (g - 1) % 200 < 50 THEN 'app-'
            ELSE 'srv-' END || g,
       CASE WHEN (g - 1) % 200 < 10 THEN 'business_service'
            WHEN (g - 1) % 200 < 50 THEN 'application'
            ELSE 'server' END
FROM generate_series(1, 600) g;

-- Each business service depends on 4 applications.
INSERT INTO cmdb_rel_ci (parent_id, child_id, type)
SELECT DISTINCT s.id, b.base + 11 + ((s.id * 7 + k * 11) % 40), 'depends_on'
FROM cmdb_ci s
CROSS JOIN LATERAL (SELECT (s.tenant_id - 1) * 200 AS base) b
CROSS JOIN generate_series(1, 4) k
WHERE s.class = 'business_service';

-- Each application runs on 3 servers.
INSERT INTO cmdb_rel_ci (parent_id, child_id, type)
SELECT DISTINCT a.id, b.base + 51 + ((a.id * 13 + k * 17) % 150), 'runs_on'
FROM cmdb_ci a
CROSS JOIN LATERAL (SELECT (a.tenant_id - 1) * 200 AS base) b
CROSS JOIN generate_series(1, 3) k
WHERE a.class = 'application';

-- A few cycles: some servers "depend on" an application that runs on them.
INSERT INTO cmdb_rel_ci (parent_id, child_id, type)
SELECT r.child_id, r.parent_id, 'depends_on'
FROM cmdb_rel_ci r
WHERE r.type = 'runs_on' AND r.parent_id % 13 = 0
ON CONFLICT DO NOTHING;

-- Incidents -------------------------------------------------------------
INSERT INTO incidents (id, tenant_id, number, short_description, state, priority,
                       caller_id, assigned_to, assignment_group_id, ci_id,
                       opened_at, resolved_at, closed_at)
SELECT x.id, x.t,
       'INC' || lpad(x.id::text, 7, '0'),
       x.descr, x.state, x.pri,
       x.ustart + floor(x.r_caller * (x.usize - 50))::int,
       CASE WHEN x.state = 'New' OR x.r_asg < 0.05 THEN NULL
            ELSE x.ustart + floor(x.r_asg2 * x.usize)::int END,
       CASE WHEN x.r_grp < 0.05 THEN NULL
            ELSE (x.t - 1) * 10 + 1 + floor(x.r_grp2 * 10)::int END,
       CASE WHEN x.r_ci < 0.2 THEN NULL
            ELSE (x.t - 1) * 200 + 11 + floor(x.r_ci2 * 190)::int END,
       x.opened,
       x.resolved,
       CASE WHEN x.state = 'Closed' THEN LEAST(x.resolved + interval '3 days', TIMESTAMPTZ '2026-11-24 09:00:00+00') END
FROM (
    SELECT y.*,
           CASE WHEN y.state IN ('Resolved', 'Closed')
                THEN LEAST(y.opened + interval '1 hour' *
                           (1 + y.r_dur * CASE y.pri WHEN 1 THEN 8 WHEN 2 THEN 24
                                                     WHEN 3 THEN 96 ELSE 240 END),
                           TIMESTAMPTZ '2026-11-24 09:00:00+00' - interval '1 minute')
           END AS resolved
    FROM (
        SELECT z.*,
               CASE WHEN z.opened < TIMESTAMPTZ '2026-11-24 09:00:00+00' - interval '14 days' THEN
                        CASE WHEN z.r_state < 0.85 THEN 'Closed'
                             WHEN z.r_state < 0.93 THEN 'Resolved'
                             WHEN z.r_state < 0.97 THEN 'Canceled'
                             ELSE 'On Hold' END
                    ELSE
                        CASE WHEN z.r_state < 0.20 THEN 'New'
                             WHEN z.r_state < 0.55 THEN 'In Progress'
                             WHEN z.r_state < 0.65 THEN 'On Hold'
                             ELSE 'Resolved' END
               END AS state
        FROM (
            SELECT w.*,
                   CASE w.t WHEN 1 THEN 1 WHEN 2 THEN 1201 ELSE 1601 END AS ustart,
                   CASE w.t WHEN 1 THEN 1200 ELSE 400 END AS usize,
                   CASE WHEN w.r_pri < 0.05 THEN 1 WHEN w.r_pri < 0.20 THEN 2
                        WHEN w.r_pri < 0.70 THEN 3 ELSE 4 END AS pri,
                   TIMESTAMPTZ '2026-11-24 09:00:00+00' - interval '1 hour' - (w.r_open ^ 1.5) * interval '540 days' AS opened,
                   (ARRAY['Printer not working on floor 3',
                          'Cannot connect to VPN',
                          'Email not syncing on mobile',
                          'Laptop running very slow',
                          'Password reset request',
                          'Application crashes on login',
                          'Network printer offline',
                          'Disk space alert on server',
                          'Database connection timeout',
                          'Wi-Fi drops every few minutes',
                          'Access request for shared drive',
                          'Outlook keeps asking for password',
                          'Payroll application error 500',
                          'Monitor flickering',
                          'Cannot print to colour printer'])[1 + floor(w.r_desc * 15)::int] AS descr
            FROM (
                SELECT g AS id,
                       CASE WHEN r_t < 0.6 THEN 1 WHEN r_t < 0.8 THEN 2 ELSE 3 END AS t,
                       r_desc, r_state, r_pri, r_caller, r_asg, r_asg2,
                       r_grp, r_grp2, r_ci, r_ci2, r_open, r_dur
                FROM (
                    SELECT g, random() AS r_t, random() AS r_desc, random() AS r_state,
                           random() AS r_pri, random() AS r_caller, random() AS r_asg,
                           random() AS r_asg2, random() AS r_grp, random() AS r_grp2,
                           random() AS r_ci, random() AS r_ci2, random() AS r_open,
                           random() AS r_dur
                    FROM generate_series(1, 200000) g
                ) r
            ) w
        ) z
    ) y
) x;

-- Comments: ~15% of incidents have none (problem 10).
INSERT INTO comments (incident_id, author_id, body, is_internal, created_at)
SELECT i.id,
       CASE WHEN n % 2 = 1 OR i.assigned_to IS NULL THEN i.caller_id ELSE i.assigned_to END,
       CASE WHEN n % 2 = 1 THEN 'Any update on this?' ELSE 'Investigating, will update shortly.' END,
       n % 3 = 0,
       LEAST(i.opened_at + n * interval '2 hours', TIMESTAMPTZ '2026-11-24 09:00:00+00')
FROM incidents i
CROSS JOIN LATERAL generate_series(1, 1 + (i.id % 4)::int) n
WHERE (i.id * 7919) % 100 >= 15;

-- Audit log -------------------------------------------------------------
-- State transitions.
INSERT INTO audit_log (table_name, record_id, field, old_value, new_value, changed_by, changed_at)
SELECT 'incident', i.id, 'state', 'New', 'In Progress',
       coalesce(i.assigned_to, i.caller_id), i.opened_at + interval '30 minutes'
FROM incidents i
WHERE i.state <> 'New' AND i.opened_at + interval '30 minutes' < TIMESTAMPTZ '2026-11-24 09:00:00+00'
UNION ALL
SELECT 'incident', i.id, 'state', 'In Progress', 'Resolved', i.assigned_to, i.resolved_at
FROM incidents i WHERE i.resolved_at IS NOT NULL
UNION ALL
SELECT 'incident', i.id, 'state', 'Resolved', 'Closed', i.assigned_to, i.closed_at
FROM incidents i WHERE i.closed_at IS NOT NULL
UNION ALL
SELECT 'incident', i.id, 'state', 'In Progress', i.state, i.assigned_to,
       i.opened_at + interval '1 hour'
FROM incidents i WHERE i.state IN ('On Hold', 'Canceled') AND i.opened_at + interval '1 hour' < TIMESTAMPTZ '2026-11-24 09:00:00+00';

-- Assignment history: 1..4 assignment changes per assigned incident; ~10% have 4 (problem 23).
INSERT INTO audit_log (table_name, record_id, field, old_value, new_value, changed_by, changed_at)
SELECT 'incident', a.id, 'assigned_to',
       lag(a.new_value) OVER (PARTITION BY a.id ORDER BY a.n),
       a.new_value, a.caller_id, a.changed_at
FROM (
    SELECT i.id, n, i.caller_id,
           CASE WHEN n = k.k THEN i.assigned_to
                ELSE k.ustart + ((i.id * 31 + n * 97) % k.usize) END::text AS new_value,
           i.opened_at + (coalesce(i.resolved_at, TIMESTAMPTZ '2026-11-24 09:00:00+00') - i.opened_at) * n / (k.k + 1) AS changed_at
    FROM incidents i
    CROSS JOIN LATERAL (
        SELECT 1 + ((i.id % 10) / 3)::int AS k,
               CASE i.tenant_id WHEN 1 THEN 1 WHEN 2 THEN 1201 ELSE 1601 END AS ustart,
               CASE i.tenant_id WHEN 1 THEN 1200 ELSE 400 END AS usize
    ) k
    CROSS JOIN LATERAL generate_series(1, k.k) n
    WHERE i.assigned_to IS NOT NULL
) a;

-- SLAs ------------------------------------------------------------------
INSERT INTO sla_definitions (tenant_id, name, priority, duration_minutes)
SELECT t, 'P' || p || ' resolution', p,
       CASE p WHEN 1 THEN 240 WHEN 2 THEN 480 WHEN 3 THEN 1440 ELSE 4320 END
FROM generate_series(1, 3) t CROSS JOIN generate_series(1, 4) p;

INSERT INTO task_sla (incident_id, sla_def_id, start_time, breach_time, stage, has_breached)
SELECT i.id, d.id, i.opened_at,
       i.opened_at + d.duration_minutes * interval '1 minute',
       CASE WHEN i.state IN ('Resolved', 'Closed') THEN 'completed'
            WHEN i.state = 'Canceled' THEN 'cancelled'
            WHEN i.state = 'On Hold' THEN 'paused'
            ELSE 'in_progress' END,
       coalesce(i.resolved_at, TIMESTAMPTZ '2026-11-24 09:00:00+00') > i.opened_at + d.duration_minutes * interval '1 minute'
FROM incidents i
JOIN sla_definitions d ON d.tenant_id = i.tenant_id AND d.priority = i.priority;

-- Jobs ------------------------------------------------------------------
INSERT INTO jobs (type, payload, run_at)
SELECT (ARRAY['send_email', 'escalate_sla', 'sync_cmdb'])[1 + g % 3],
       jsonb_build_object('incident_id', 1 + (g * 191) % 200000),
       TIMESTAMPTZ '2026-11-24 09:00:00+00' - interval '1 hour' + (g % 120) * interval '1 minute'
FROM generate_series(1, 1000) g;

-- Keep identity sequences in step with the explicit ids used above.
SELECT setval(pg_get_serial_sequence('tenants', 'id'), (SELECT max(id) FROM tenants));
SELECT setval(pg_get_serial_sequence('users', 'id'), (SELECT max(id) FROM users));
SELECT setval(pg_get_serial_sequence('groups', 'id'), (SELECT max(id) FROM groups));
SELECT setval(pg_get_serial_sequence('cmdb_ci', 'id'), (SELECT max(id) FROM cmdb_ci));
SELECT setval(pg_get_serial_sequence('incidents', 'id'), (SELECT max(id) FROM incidents));

ANALYZE;
