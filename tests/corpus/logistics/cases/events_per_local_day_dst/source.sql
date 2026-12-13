-- Hub scans per LOCAL calendar day around daylight-saving changes (a 23 hour day and a 25 hour day).
-- Instants are converted to the wall clock of the depot's own time zone before the date is taken.
WITH latest_event AS (
    SELECT event_id, depot_id, event_ts, event_type, is_deleted
    FROM shipment_events
    QUALIFY ROW_NUMBER() OVER (PARTITION BY event_id ORDER BY received_ts DESC, event_row_id DESC) = 1
),
local_scan AS (
    SELECT d.code AS depot,
           e.event_id,
           e.event_ts,
           CONVERT_TIMEZONE('UTC', d.tz_name, CAST(e.event_ts AS TIMESTAMP_NTZ)) AS local_ts
    FROM latest_event e
    JOIN depots d ON d.depot_id = e.depot_id
    WHERE NOT e.is_deleted
      AND e.event_type = 'scan'
),
windows AS (
    SELECT 'NYC1' AS depot, CAST('2024-03-09' AS DATE) AS d0, CAST('2024-03-11' AS DATE) AS d1
    UNION ALL SELECT 'NYC1', CAST('2024-11-02' AS DATE), CAST('2024-11-04' AS DATE)
    UNION ALL SELECT 'BER1', CAST('2024-03-30' AS DATE), CAST('2024-04-01' AS DATE)
    UNION ALL SELECT 'BER1', CAST('2024-10-26' AS DATE), CAST('2024-10-28' AS DATE)
    UNION ALL SELECT 'SYD1', CAST('2024-04-06' AS DATE), CAST('2024-04-08' AS DATE)
    UNION ALL SELECT 'SYD1', CAST('2024-10-05' AS DATE), CAST('2024-10-07' AS DATE)
)
SELECT l.depot,
       CAST(l.local_ts AS DATE)                     AS local_date,
       dd.day_of_week,
       COUNT(*)                                     AS scans,
       COUNT(DISTINCT HOUR(l.event_ts))             AS distinct_utc_hours,
       COUNT(DISTINCT HOUR(l.local_ts))             AS distinct_local_hours,
       MIN(l.local_ts)                              AS first_local,
       MAX(l.local_ts)                              AS last_local
FROM local_scan l
JOIN windows w ON w.depot = l.depot
              AND CAST(l.local_ts AS DATE) BETWEEN w.d0 AND w.d1
JOIN dim_date dd ON dd.full_date = CAST(l.local_ts AS DATE)
GROUP BY l.depot, CAST(l.local_ts AS DATE), dd.day_of_week
ORDER BY l.depot, local_date
