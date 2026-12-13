-- DuckDB oracle: DISTINCT ON picks the latest received row; lag is the epoch difference of the two instants.
WITH latest_event AS (
    SELECT DISTINCT ON (event_id) event_id, shipment_id, event_ts, received_ts, event_type, status_note, is_deleted
    FROM shipment_events
    ORDER BY event_id, received_ts DESC, event_row_id DESC
)
SELECT event_type,
       count(*) AS events_after_dedup,
       count(*) FILTER (WHERE is_deleted) AS retracted,
       count(*) FILTER (WHERE NOT is_deleted) AS live,
       count(*) FILTER (WHERE NOT is_deleted AND epoch(received_ts) - epoch(event_ts) > 86400) AS late_over_one_day,
       coalesce(sum(CAST(epoch(received_ts) - epoch(event_ts) AS BIGINT)) FILTER (WHERE NOT is_deleted), 0) AS total_lag_seconds,
       count(*) FILTER (WHERE NOT is_deleted AND (status_note IS NULL OR trim(status_note) = '')) AS without_note,
       count(*) FILTER (WHERE NOT is_deleted AND status_note = '') AS empty_note,
       count(DISTINCT shipment_id) AS shipments
FROM latest_event
GROUP BY event_type
ORDER BY event_type
