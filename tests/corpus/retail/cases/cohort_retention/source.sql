-- Monthly cohort retention: customers grouped by the month of their first valid order,
-- and how many of them ordered again 0, 1, 2 and 3 months later.
WITH valid_orders AS (
    SELECT o.order_id,
           o.customer_id,
           CAST(DATE_TRUNC('month', o.order_ts) AS DATE) AS order_month
    FROM orders o
    WHERE NOT o.is_deleted
      AND o.status <> 'cancelled'
),
first_order AS (
    SELECT customer_id,
           MIN(order_month) AS cohort_month
    FROM valid_orders
    GROUP BY customer_id
),
cohort_size AS (
    SELECT cohort_month,
           COUNT(*) AS customers
    FROM first_order
    GROUP BY cohort_month
),
activity AS (
    SELECT DISTINCT
           f.cohort_month,
           f.customer_id,
           DATEDIFF('month', f.cohort_month, v.order_month) AS month_offset
    FROM first_order f
    JOIN valid_orders v ON v.customer_id = f.customer_id
),
retention AS (
    SELECT cohort_month,
           COUNT(IFF(month_offset = 0, customer_id, NULL)) AS m0,
           COUNT(IFF(month_offset = 1, customer_id, NULL)) AS m1,
           COUNT(IFF(month_offset = 2, customer_id, NULL)) AS m2,
           COUNT(IFF(month_offset = 3, customer_id, NULL)) AS m3
    FROM activity
    GROUP BY cohort_month
)
SELECT s.cohort_month,
       s.customers,
       r.m0,
       r.m1,
       r.m2,
       r.m3,
       ROUND(100.0 * r.m1 / s.customers, 1) AS m1_pct,
       ROUND(100.0 * r.m3 / s.customers, 1) AS m3_pct
FROM cohort_size s
JOIN retention r ON r.cohort_month = s.cohort_month
ORDER BY s.cohort_month
