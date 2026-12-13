-- Daily revenue on a calendar spine (dim_date) so days without sales appear as zero,
-- then 7-day rolling sums and averages, summarised by month.
WITH daily AS (
    SELECT CAST(o.order_ts AS DATE)     AS order_date,
           SUM(oi.line_total)           AS revenue,
           COUNT(DISTINCT o.order_id)   AS orders
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE NOT o.is_deleted
      AND o.status <> 'cancelled'
    GROUP BY CAST(o.order_ts AS DATE)
),
spine AS (
    SELECT full_date, is_weekend, is_month_end
    FROM dim_date
    WHERE full_date BETWEEN '2024-01-01' AND '2025-06-30'
),
filled AS (
    SELECT s.full_date,
           s.is_weekend,
           s.is_month_end,
           COALESCE(d.revenue, 0)                AS revenue,
           COALESCE(d.orders, 0)                 AS orders,
           IFF(d.order_date IS NULL, 1, 0)       AS no_sales_day
    FROM spine s
    LEFT JOIN daily d ON d.order_date = s.full_date
),
rolling AS (
    SELECT full_date,
           is_weekend,
           is_month_end,
           revenue,
           no_sales_day,
           SUM(revenue) OVER (ORDER BY full_date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)                 AS rev_7d,
           AVG(CAST(revenue AS DOUBLE)) OVER (ORDER BY full_date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS avg_7d,
           COUNT(*) OVER (ORDER BY full_date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)                     AS window_days
    FROM filled
)
SELECT CAST(DATE_TRUNC('month', full_date) AS DATE)  AS month_start,
       COUNT(*)                                      AS days,
       SUM(no_sales_day)                             AS days_without_sales,
       SUM(revenue)                                  AS revenue,
       MAX(rev_7d)                                   AS best_7d_revenue,
       ROUND(MAX(avg_7d), 2)                         AS best_7d_avg,
       SUM(IFF(is_weekend, revenue, 0))              AS weekend_revenue,
       MIN(IFF(is_month_end, rev_7d, NULL))          AS month_end_rev_7d,
       MIN(window_days)                              AS min_window_days
FROM rolling
GROUP BY CAST(DATE_TRUNC('month', full_date) AS DATE)
ORDER BY month_start
