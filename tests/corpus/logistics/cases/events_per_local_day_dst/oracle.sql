-- DuckDB oracle: local time via timezone(zone, timestamptz); UTC hour via epoch arithmetic.
WITH latest_event AS (
    SELECT DISTINCT ON (event_id) event_id, depot_id, event_ts, event_type, is_deleted
    FROM shipment_events
    ORDER BY event_id, received_ts DESC, event_row_id DESC
),
local_scan AS (
    SELECT d.code AS depot, e.event_ts, timezone(d.tz_name, e.event_ts) AS local_ts
    FROM latest_event e, depots d
    WHERE d.depot_id = e.depot_id AND e.is_deleted = false AND e.event_type = 'scan'
),
windows(depot, d0, d1) AS (
    VALUES ('NYC1', DATE '2024-03-09', DATE '2024-03-11'), ('NYC1', DATE '2024-11-02', DATE '2024-11-04'),
           ('BER1', DATE '2024-03-30', DATE '2024-04-01'), ('BER1', DATE '2024-10-26', DATE '2024-10-28'),
           ('SYD1', DATE '2024-04-06', DATE '2024-04-08'), ('SYD1', DATE '2024-10-05', DATE '2024-10-07')
)
SELECT l.depot,
       CAST(l.local_ts AS DATE) AS local_date,
       (CASE WHEN dayofweek(CAST(l.local_ts AS DATE)) = 0 THEN 7 ELSE dayofweek(CAST(l.local_ts AS DATE)) END) AS day_of_week,
       count(*) AS scans,
       count(DISTINCT CAST(floor(epoch(l.event_ts) / 3600) % 24 AS INTEGER)) AS distinct_utc_hours,
       count(DISTINCT hour(l.local_ts)) AS distinct_local_hours,
       min(l.local_ts) AS first_local,
       max(l.local_ts) AS last_local
FROM local_scan l
JOIN windows w ON w.depot = l.depot AND CAST(l.local_ts AS DATE) BETWEEN w.d0 AND w.d1
GROUP BY l.depot, CAST(l.local_ts AS DATE)
ORDER BY l.depot, local_date
