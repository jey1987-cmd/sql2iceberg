-- DuckDB oracle: session numbers come from a running count of "gap" rows; gaps use epoch seconds.
WITH r AS (
    SELECT DISTINCT ON (reading_id) reading_id, device_id, reading_ts, battery_pct, signal_dbm
    FROM device_readings
    ORDER BY reading_id, reading_row_id
),
g AS (
    SELECT *, epoch(reading_ts) - epoch(lag(reading_ts) OVER w) AS gap_s
    FROM r
    WINDOW w AS (PARTITION BY device_id ORDER BY reading_ts, reading_id)
),
s AS (
    SELECT *, count(*) FILTER (WHERE gap_s IS NULL OR gap_s > 7200)
              OVER (PARTITION BY device_id ORDER BY reading_ts, reading_id) AS session_no
    FROM g
),
ps AS (
    SELECT device_id, session_no,
           count(*) AS readings,
           CAST(epoch(max(reading_ts)) - epoch(min(reading_ts)) AS BIGINT) AS span_s,
           min(battery_pct) AS min_battery,
           count(*) FILTER (WHERE battery_pct IS NULL) AS null_battery,
           max(signal_dbm) AS best_signal
    FROM s GROUP BY device_id, session_no
)
SELECT d.model,
       count(*) AS sessions,
       count(DISTINCT ps.device_id) AS devices,
       sum(ps.readings) AS readings,
       max(ps.readings) AS longest_session_readings,
       min(ps.min_battery) AS lowest_battery,
       sum(ps.null_battery) AS null_battery_readings,
       max(ps.span_s) AS longest_span_seconds,
       max(ps.best_signal) AS best_signal_dbm,
       round(sum(ps.span_s)::DOUBLE / count(*) / 3600.0, 3) AS avg_span_hours
FROM ps JOIN devices d ON d.device_id = ps.device_id
GROUP BY d.model
ORDER BY d.model
