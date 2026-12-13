-- On-time delivery judged in the DESTINATION depot's local calendar: delivered local date <= promised local date.
-- Also reported: the exact-instant verdict, and how often the two verdicts disagree (local-date edge cases).
WITH latest_event AS (
    SELECT event_id, shipment_id, event_ts, event_type, is_deleted
    FROM shipment_events
    QUALIFY ROW_NUMBER() OVER (PARTITION BY event_id ORDER BY received_ts DESC, event_row_id DESC) = 1
),
delivery AS (
    SELECT shipment_id,
           event_ts AS delivered_at
    FROM latest_event
    WHERE NOT is_deleted
      AND event_type = 'delivered'
    QUALIFY ROW_NUMBER() OVER (PARTITION BY shipment_id ORDER BY event_ts DESC, event_id DESC) = 1
),
local_times AS (
    SELECT s.shipment_id,
           d.code AS dest,
           s.freight_cost,
           CONVERT_TIMEZONE('UTC', d.tz_name, CAST(dl.delivered_at AS TIMESTAMP_NTZ)) AS delivered_local,
           CONVERT_TIMEZONE('UTC', d.tz_name, CAST(s.promised_ts   AS TIMESTAMP_NTZ)) AS promised_local,
           DATEDIFF('second', s.promised_ts, dl.delivered_at)                         AS lateness_seconds
    FROM shipments s
    JOIN delivery dl ON dl.shipment_id = s.shipment_id
    JOIN depots d    ON d.depot_id = s.dest_depot_id
    WHERE NOT s.is_deleted
),
judged AS (
    SELECT dest,
           CAST(DATE_TRUNC('month', delivered_local) AS DATE)                 AS delivered_month,
           lateness_seconds,
           IFF(CAST(delivered_local AS DATE) <= CAST(promised_local AS DATE), 1, 0) AS on_time_local,
           IFF(lateness_seconds <= 0, 1, 0)                                         AS on_time_exact
    FROM local_times
)
SELECT dest,
       delivered_month,
       COUNT(*)                                                       AS delivered,
       SUM(on_time_local)                                             AS on_time_local,
       SUM(on_time_exact)                                             AS on_time_exact,
       SUM(IFF(on_time_local <> on_time_exact, 1, 0))                 AS verdict_differs,
       MAX(lateness_seconds)                                          AS worst_lateness_seconds,
       ROUND(100.0 * SUM(on_time_local) / COUNT(*), 1)                AS on_time_local_pct
FROM judged
GROUP BY dest, delivered_month
ORDER BY dest, delivered_month
