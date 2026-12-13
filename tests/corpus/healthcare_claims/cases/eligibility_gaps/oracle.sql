-- DuckDB oracle: the previous end date comes from a self-join on the row number, and days are plain date subtraction.
WITH n AS (
    SELECT member_id, plan_id, start_date, end_date,
           row_number() OVER (PARTITION BY member_id ORDER BY start_date, span_id) AS k
    FROM eligibility_spans
),
c AS (
    SELECT cur.member_id,
           CASE WHEN prev.end_date IS NULL THEN NULL ELSE (cur.start_date - prev.end_date) - 1 END AS gap_days,
           prev.end_date IS NULL AS is_first
    FROM n cur LEFT JOIN n prev ON prev.member_id = cur.member_id AND prev.k = cur.k - 1
)
SELECT CASE WHEN is_first THEN 'first_span' WHEN gap_days > 0 THEN 'gap' WHEN gap_days = 0 THEN 'contiguous' ELSE 'overlap' END AS span_kind,
       count(*) AS spans,
       count(DISTINCT member_id) AS members,
       sum(gap_days) AS total_gap_days,
       min(gap_days) AS min_gap_days,
       max(gap_days) AS max_gap_days
FROM c
GROUP BY 1
ORDER BY 1
