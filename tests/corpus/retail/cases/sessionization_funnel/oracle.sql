-- DuckDB oracle. Seconds are computed with epoch() instead of date_diff, session numbers with a running count.
WITH ranked AS (
    SELECT event_id, customer_id, event_ts, event_type,
           row_number() OVER (PARTITION BY event_id ORDER BY event_ts, event_row_id) AS dup_rn
    FROM events
    WHERE customer_id IS NOT NULL
),
ev AS (SELECT * FROM ranked WHERE dup_rn = 1),
step AS (
    SELECT *,
           epoch(event_ts) - epoch(lag(event_ts) OVER (PARTITION BY customer_id ORDER BY event_ts, event_id)) AS gap_s
    FROM ev
),
sess AS (
    SELECT *,
           count(*) FILTER (WHERE gap_s IS NULL OR gap_s > 1800)
               OVER (PARTITION BY customer_id ORDER BY event_ts, event_id) AS session_no
    FROM step
),
per_session AS (
    SELECT customer_id, session_no,
           min(event_ts) AS started_at,
           epoch(max(event_ts)) - epoch(min(event_ts)) AS duration_s,
           count(*) AS events,
           bool_or(event_type = 'view') AS viewed,
           bool_or(event_type = 'add_to_cart') AS added,
           bool_or(event_type = 'checkout') AS checked_out,
           bool_or(event_type = 'purchase') AS purchased
    FROM sess
    GROUP BY customer_id, session_no
)
SELECT CAST(date_trunc('month', started_at) AS DATE) AS month_start,
       count(*) AS sessions,
       count(*) FILTER (WHERE viewed) AS viewed,
       count(*) FILTER (WHERE added) AS added,
       count(*) FILTER (WHERE checked_out) AS checked_out,
       count(*) FILTER (WHERE purchased) AS purchased,
       round(100.0 * count(*) FILTER (WHERE purchased) / nullif(count(*) FILTER (WHERE added), 0), 1) AS cart_to_purchase_pct,
       round(avg(duration_s), 1) AS avg_duration_s,
       max(events) AS longest_session_events
FROM per_session
GROUP BY 1
ORDER BY 1
