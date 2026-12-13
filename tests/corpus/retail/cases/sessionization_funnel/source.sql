-- Sessionization and funnel: a new session starts after 30 minutes of inactivity.
-- Retransmitted events (same event_id) are removed first; anonymous visitors are ignored.
WITH ev AS (
    SELECT event_id, customer_id, event_ts, event_type
    FROM events
    WHERE customer_id IS NOT NULL
    QUALIFY ROW_NUMBER() OVER (PARTITION BY event_id ORDER BY event_ts, event_row_id) = 1
),
gaps AS (
    SELECT event_id,
           customer_id,
           event_ts,
           event_type,
           LAG(event_ts) OVER (PARTITION BY customer_id ORDER BY event_ts, event_id) AS prev_ts
    FROM ev
),
flagged AS (
    SELECT event_id,
           customer_id,
           event_ts,
           event_type,
           IFF(prev_ts IS NULL OR DATEDIFF('second', prev_ts, event_ts) > 1800, 1, 0) AS is_new_session
    FROM gaps
),
numbered AS (
    SELECT event_id,
           customer_id,
           event_ts,
           event_type,
           SUM(is_new_session) OVER (
               PARTITION BY customer_id ORDER BY event_ts, event_id
               ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
           ) AS session_no
    FROM flagged
),
session_summary AS (
    SELECT customer_id,
           session_no,
           MIN(event_ts)                                      AS started_at,
           MAX(event_ts)                                      AS ended_at,
           DATEDIFF('second', MIN(event_ts), MAX(event_ts))   AS duration_s,
           COUNT(*)                                           AS events,
           MAX(IFF(event_type = 'view', 1, 0))                AS viewed,
           MAX(IFF(event_type = 'add_to_cart', 1, 0))         AS added,
           MAX(IFF(event_type = 'checkout', 1, 0))            AS checked_out,
           MAX(IFF(event_type = 'purchase', 1, 0))            AS purchased
    FROM numbered
    GROUP BY customer_id, session_no
)
SELECT CAST(DATE_TRUNC('month', started_at) AS DATE)          AS month_start,
       COUNT(*)                                               AS sessions,
       SUM(viewed)                                            AS viewed,
       SUM(added)                                             AS added,
       SUM(checked_out)                                       AS checked_out,
       SUM(purchased)                                         AS purchased,
       ROUND(100.0 * SUM(purchased) / NULLIF(SUM(added), 0), 1) AS cart_to_purchase_pct,
       ROUND(AVG(CAST(duration_s AS DOUBLE)), 1)              AS avg_duration_s,
       MAX(events)                                            AS longest_session_events
FROM session_summary
GROUP BY CAST(DATE_TRUNC('month', started_at) AS DATE)
ORDER BY month_start
