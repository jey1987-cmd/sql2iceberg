-- Sessionize device telemetry: a new session starts after a silence of more than 2 hours.
-- Retransmitted readings (same reading_id) are removed first. Battery can be NULL.
WITH latest_reading AS (
    SELECT reading_id, device_id, reading_ts, battery_pct, signal_dbm
    FROM device_readings
    QUALIFY ROW_NUMBER() OVER (PARTITION BY reading_id ORDER BY reading_row_id) = 1
),
gaps AS (
    SELECT reading_id,
           device_id,
           reading_ts,
           battery_pct,
           signal_dbm,
           LAG(reading_ts) OVER (PARTITION BY device_id ORDER BY reading_ts, reading_id) AS prev_ts
    FROM latest_reading
),
flagged AS (
    SELECT reading_id,
           device_id,
           reading_ts,
           battery_pct,
           signal_dbm,
           IFF(prev_ts IS NULL OR DATEDIFF('second', prev_ts, reading_ts) > 7200, 1, 0) AS is_new_session
    FROM gaps
),
numbered AS (
    SELECT reading_id,
           device_id,
           reading_ts,
           battery_pct,
           signal_dbm,
           SUM(is_new_session) OVER (
               PARTITION BY device_id ORDER BY reading_ts, reading_id
               ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
           ) AS session_no
    FROM flagged
),
per_session AS (
    SELECT device_id,
           session_no,
           COUNT(*)                                              AS readings,
           DATEDIFF('second', MIN(reading_ts), MAX(reading_ts))  AS span_seconds,
           MIN(battery_pct)                                      AS min_battery,
           COUNT_IF(battery_pct IS NULL)                         AS null_battery,
           MAX(signal_dbm)                                       AS best_signal
    FROM numbered
    GROUP BY device_id, session_no
)
SELECT d.model,
       COUNT(*)                                                       AS sessions,
       COUNT(DISTINCT p.device_id)                                    AS devices,
       SUM(p.readings)                                                AS readings,
       MAX(p.readings)                                                AS longest_session_readings,
       MIN(p.min_battery)                                             AS lowest_battery,
       SUM(p.null_battery)                                            AS null_battery_readings,
       MAX(p.span_seconds)                                            AS longest_span_seconds,
       MAX(p.best_signal)                                             AS best_signal_dbm,
       ROUND(CAST(SUM(p.span_seconds) AS DOUBLE) / COUNT(*) / 3600.0, 3) AS avg_span_hours
FROM per_session p
JOIN devices d ON d.device_id = p.device_id
GROUP BY d.model
ORDER BY d.model
