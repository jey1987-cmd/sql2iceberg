WITH monthly AS (
    SELECT CAST(date_trunc('month', o.order_ts) AS DATE) AS month_start,
           sum(oi.line_total) AS revenue,
           count(DISTINCT o.order_id) AS orders
    FROM order_items oi
    JOIN orders o USING (order_id)
    WHERE o.is_deleted = false AND o.status != 'cancelled'
    GROUP BY 1
),
w AS (
    SELECT *,
           lag(revenue) OVER (ORDER BY month_start) AS prev_revenue,
           sum(revenue) OVER (ORDER BY month_start ROWS UNBOUNDED PRECEDING) AS running_revenue
    FROM monthly
)
SELECT month_start, revenue, orders, running_revenue, prev_revenue,
       round((revenue - prev_revenue)::DOUBLE / nullif(prev_revenue::DOUBLE, 0) * 100, 2) AS mom_pct
FROM w
ORDER BY month_start
