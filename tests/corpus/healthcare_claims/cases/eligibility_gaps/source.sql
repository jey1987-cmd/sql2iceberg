-- Classify each coverage span against the member's previous span: first, contiguous, gap or overlap.
-- end_date is inclusive, so a span that starts the day after the previous end is contiguous (gap of 0 days).
WITH ordered AS (
    SELECT span_id,
           member_id,
           plan_id,
           start_date,
           end_date,
           LAG(end_date) OVER (PARTITION BY member_id ORDER BY start_date, span_id) AS prev_end
    FROM eligibility_spans
),
classified AS (
    SELECT member_id,
           plan_id,
           DATEDIFF('day', prev_end, start_date) - 1 AS gap_days,
           CASE WHEN prev_end IS NULL THEN 'first_span'
                WHEN DATEDIFF('day', prev_end, start_date) - 1 > 0 THEN 'gap'
                WHEN DATEDIFF('day', prev_end, start_date) - 1 = 0 THEN 'contiguous'
                ELSE 'overlap' END AS span_kind
    FROM ordered
)
SELECT span_kind,
       COUNT(*)                    AS spans,
       COUNT(DISTINCT member_id)   AS members,
       SUM(gap_days)               AS total_gap_days,
       MIN(gap_days)               AS min_gap_days,
       MAX(gap_days)               AS max_gap_days
FROM classified
GROUP BY span_kind
ORDER BY span_kind
