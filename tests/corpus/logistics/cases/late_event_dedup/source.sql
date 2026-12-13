-- Scan events arrive more than once (retransmits), some arrive days late, and a later row can retract an event.
-- Keep the most recently received row per event_id, then profile what is live, retracted and late.
WITH latest_event AS (
    SELECT event_id,
           shipment_id,
           event_ts,
           received_ts,
           event_type,
           status_note,
           is_deleted
    FROM shipment_events
    QUALIFY ROW_NUMBER() OVER (PARTITION BY event_id ORDER BY received_ts DESC, event_row_id DESC) = 1
)
SELECT event_type,
       COUNT(*)                                                                    AS events_after_dedup,
       COUNT_IF(is_deleted)                                                        AS retracted,
       COUNT_IF(NOT is_deleted)                                                    AS live,
       COUNT_IF(NOT is_deleted AND DATEDIFF('second', event_ts, received_ts) > 86400) AS late_over_one_day,
       SUM(IFF(NOT is_deleted, DATEDIFF('second', event_ts, received_ts), 0))      AS total_lag_seconds,
       COUNT_IF(NOT is_deleted AND NULLIF(TRIM(status_note), '') IS NULL)          AS without_note,
       COUNT_IF(NOT is_deleted AND status_note = '')                               AS empty_note,
       COUNT(DISTINCT shipment_id)                                                 AS shipments
FROM latest_event
GROUP BY event_type
ORDER BY event_type
