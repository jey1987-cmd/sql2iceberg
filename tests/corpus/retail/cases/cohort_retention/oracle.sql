-- DuckDB oracle. Month offsets are computed with plain year/month arithmetic, not date_diff.
WITH v AS (
    SELECT customer_id, year(order_ts) * 12 + month(order_ts) AS ym
    FROM orders
    WHERE is_deleted = false AND status <> 'cancelled'
),
f AS (SELECT customer_id, min(ym) AS first_ym FROM v GROUP BY customer_id),
cohorts AS (
    SELECT first_ym, count(*) AS customers FROM f GROUP BY first_ym
),
act AS (
    SELECT DISTINCT f.first_ym, f.customer_id, v.ym - f.first_ym AS off
    FROM f JOIN v ON v.customer_id = f.customer_id
),
ret AS (
    SELECT first_ym,
           count(DISTINCT customer_id) FILTER (WHERE off = 0) AS m0,
           count(DISTINCT customer_id) FILTER (WHERE off = 1) AS m1,
           count(DISTINCT customer_id) FILTER (WHERE off = 2) AS m2,
           count(DISTINCT customer_id) FILTER (WHERE off = 3) AS m3
    FROM act GROUP BY first_ym
)
SELECT make_date((c.first_ym - 1) // 12, (c.first_ym - 1) % 12 + 1, 1) AS cohort_month,
       c.customers, r.m0, r.m1, r.m2, r.m3,
       round(100.0 * r.m1 / c.customers, 1) AS m1_pct,
       round(100.0 * r.m3 / c.customers, 1) AS m3_pct
FROM cohorts c JOIN ret r USING (first_ym)
ORDER BY cohort_month
