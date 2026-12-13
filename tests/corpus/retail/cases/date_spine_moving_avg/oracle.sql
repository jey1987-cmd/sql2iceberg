-- DuckDB oracle. The spine is generated with generate_series, not read from dim_date.
WITH daily AS (
    SELECT CAST(o.order_ts AS DATE) AS d, sum(oi.line_total) AS revenue
    FROM orders o JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.is_deleted = false AND o.status <> 'cancelled'
    GROUP BY 1
),
spine AS (
    SELECT CAST(g AS DATE) AS d FROM generate_series(DATE '2024-01-01', DATE '2025-06-30', INTERVAL 1 DAY) t(g)
),
filled AS (
    SELECT spine.d,
           dayofweek(spine.d) IN (0, 6) AS is_weekend,
           (spine.d + INTERVAL 1 DAY) = CAST(date_trunc('month', spine.d + INTERVAL 1 DAY) AS DATE) AS is_month_end,
           coalesce(daily.revenue, 0) AS revenue,
           daily.d IS NULL AS no_sales
    FROM spine LEFT JOIN daily ON daily.d = spine.d
),
rolling AS (
    SELECT *,
           sum(revenue) OVER w AS rev_7d,
           avg(revenue::DOUBLE) OVER w AS avg_7d,
           count(*) OVER w AS window_days
    FROM filled
    WINDOW w AS (ORDER BY d ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)
)
SELECT CAST(date_trunc('month', d) AS DATE) AS month_start,
       count(*) AS days,
       count(*) FILTER (WHERE no_sales) AS days_without_sales,
       sum(revenue) AS revenue,
       max(rev_7d) AS best_7d_revenue,
       round(max(avg_7d), 2) AS best_7d_avg,
       sum(revenue) FILTER (WHERE is_weekend) AS weekend_revenue,
       min(rev_7d) FILTER (WHERE is_month_end) AS month_end_rev_7d,
       min(window_days) AS min_window_days
FROM rolling
GROUP BY 1
ORDER BY 1
