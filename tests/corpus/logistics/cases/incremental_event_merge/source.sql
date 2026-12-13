-- Incremental load: build the event table from the first load batch (rows with event_row_id <= 2400),
-- then MERGE the second batch. A later row for an event already loaded updates it only if it was received later
-- (retransmits and retractions); events not loaded yet are inserted. Works on a copy; the seed table is not changed.
CREATE OR REPLACE TABLE events_work AS
SELECT event_id,
       shipment_id,
       depot_id,
       event_ts,
       received_ts,
       event_type,
       is_deleted
FROM shipment_events
WHERE event_row_id <= 2400
QUALIFY ROW_NUMBER() OVER (PARTITION BY event_id ORDER BY received_ts DESC, event_row_id DESC) = 1;

MERGE INTO events_work t
USING (
    SELECT event_id,
           shipment_id,
           depot_id,
           event_ts,
           received_ts,
           event_type,
           is_deleted
    FROM shipment_events
    WHERE event_row_id > 2400
    QUALIFY ROW_NUMBER() OVER (PARTITION BY event_id ORDER BY received_ts DESC, event_row_id DESC) = 1
) s
ON t.event_id = s.event_id
WHEN MATCHED AND s.received_ts > t.received_ts THEN UPDATE SET
    received_ts = s.received_ts,
    is_deleted = s.is_deleted
WHEN NOT MATCHED THEN INSERT (event_id, shipment_id, depot_id, event_ts, received_ts, event_type, is_deleted)
    VALUES (s.event_id, s.shipment_id, s.depot_id, s.event_ts, s.received_ts, s.event_type, s.is_deleted);

SELECT event_type,
       COUNT(*)                                          AS event_rows,
       COUNT(DISTINCT event_id)                          AS distinct_events,
       COUNT_IF(is_deleted)                              AS retracted,
       COUNT(DISTINCT shipment_id)                       AS shipments,
       SUM(DATEDIFF('second', event_ts, received_ts))    AS total_lag_seconds
FROM events_work
GROUP BY event_type
ORDER BY event_type
