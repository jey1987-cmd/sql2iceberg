-- DuckDB oracle: percentiles with quantile_cont (linear interpolation), outliers by FILTER.
CREATE TEMP TABLE cn AS
SELECT c.claim_id, c.claim_class, sum(l.paid_amount) AS paid
FROM (
    SELECT claim_id, arg_max(claim_class, (loaded_at, claim_row_id)) AS claim_class,
           arg_max(claim_type, (loaded_at, claim_row_id)) AS claim_type,
           arg_max(is_deleted, (loaded_at, claim_row_id)) AS is_deleted
    FROM claims GROUP BY claim_id
) c
JOIN claim_lines l ON l.claim_id = c.claim_id
WHERE c.is_deleted = false AND l.is_deleted = false AND c.claim_type = 'original'
GROUP BY c.claim_id, c.claim_class
HAVING sum(l.paid_amount) > 0;

CREATE TEMP TABLE pc AS
SELECT claim_class, count(*) AS claims,
       quantile_cont(paid::DOUBLE, 0.5) AS p50,
       quantile_cont(paid::DOUBLE, 0.95) AS p95,
       max(paid) AS max_paid, sum(paid) AS total_paid
FROM cn GROUP BY claim_class;

SELECT pc.claim_class, pc.claims, pc.p50, pc.p95, pc.max_paid, pc.total_paid,
       count(*) FILTER (WHERE cn.paid::DOUBLE > pc.p95 + 0.000001) AS claims_above_p95,
       coalesce(sum(cn.paid) FILTER (WHERE cn.paid::DOUBLE > pc.p95 + 0.000001), 0) AS paid_above_p95,
       count(*) FILTER (WHERE cn.paid::DOUBLE <= pc.p50 + 0.000001) AS claims_at_or_below_median,
       round(100.0 * coalesce(sum(cn.paid) FILTER (WHERE cn.paid::DOUBLE > pc.p95 + 0.000001), 0)::DOUBLE / nullif(pc.total_paid::DOUBLE, 0), 1) AS share_above_p95_pct
FROM pc JOIN cn USING (claim_class)
GROUP BY pc.claim_class, pc.claims, pc.p50, pc.p95, pc.max_paid, pc.total_paid
ORDER BY pc.claim_class
