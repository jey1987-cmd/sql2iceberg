-- DuckDB oracle: local dates via timezone(zone, instant); exact lateness via epoch seconds.
WITH latest_event AS (
    SELECT DISTINCT ON (event_id) event_id, shipment_id, event_ts, event_type, is_deleted
    FROM shipment_events
    ORDER BY event_id, received_ts DESC, event_row_id DESC
),
delivery AS (
    SELECT shipment_id, max(event_ts) AS delivered_at
    FROM latest_event
    WHERE is_deleted = false AND event_type = 'delivered'
    GROUP BY shipment_id
),
judged AS (
    SELECT d.code AS dest,
           CAST(date_trunc('month', timezone(d.tz_name, dl.delivered_at)) AS DATE) AS delivered_month,
           CAST(epoch(dl.delivered_at) - epoch(s.promised_ts) AS BIGINT) AS lateness_seconds,
           CAST(timezone(d.tz_name, dl.delivered_at) AS DATE) <= CAST(timezone(d.tz_name, s.promised_ts) AS DATE) AS on_time_local
    FROM shipments s
    JOIN delivery dl ON dl.shipment_id = s.shipment_id
    JOIN depots d ON d.depot_id = s.dest_depot_id
    WHERE s.is_deleted = false
)
SELECT dest, delivered_month,
       count(*) AS delivered,
       count(*) FILTER (WHERE on_time_local) AS on_time_local,
       count(*) FILTER (WHERE lateness_seconds <= 0) AS on_time_exact,
       count(*) FILTER (WHERE on_time_local <> (lateness_seconds <= 0)) AS verdict_differs,
       max(lateness_seconds) AS worst_lateness_seconds,
       round(100.0 * count(*) FILTER (WHERE on_time_local) / count(*), 1) AS on_time_local_pct
FROM judged
GROUP BY dest, delivered_month
ORDER BY dest, delivered_month
