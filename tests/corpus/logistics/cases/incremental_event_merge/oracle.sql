-- DuckDB oracle: the same outcome written as UPDATE ... FROM + INSERT, so it does not depend on MERGE support.
CREATE TABLE events_work AS
SELECT DISTINCT ON (event_id) event_id, shipment_id, depot_id, event_ts, received_ts, event_type, is_deleted
FROM shipment_events
WHERE event_row_id <= 2400
ORDER BY event_id, received_ts DESC, event_row_id DESC;

CREATE TEMP TABLE batch2 AS
SELECT DISTINCT ON (event_id) event_id, shipment_id, depot_id, event_ts, received_ts, event_type, is_deleted
FROM shipment_events
WHERE event_row_id > 2400
ORDER BY event_id, received_ts DESC, event_row_id DESC;

UPDATE events_work
SET received_ts = b.received_ts, is_deleted = b.is_deleted
FROM batch2 b
WHERE events_work.event_id = b.event_id AND b.received_ts > events_work.received_ts;

INSERT INTO events_work
SELECT * FROM batch2 WHERE event_id NOT IN (SELECT event_id FROM events_work);

SELECT event_type,
       count(*) AS event_rows,
       count(DISTINCT event_id) AS distinct_events,
       count(*) FILTER (WHERE is_deleted) AS retracted,
       count(DISTINCT shipment_id) AS shipments,
       CAST(sum(epoch(received_ts) - epoch(event_ts)) AS BIGINT) AS total_lag_seconds
FROM events_work
GROUP BY event_type
ORDER BY event_type
