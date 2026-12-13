-- Monthly revenue with a running total and month-over-month change.
WITH monthly AS (
    SELECT CAST(DATE_TRUNC('month', o.order_ts) AS DATE) AS month_start,
           SUM(oi.line_total)                            AS revenue,
           COUNT(DISTINCT o.order_id)                    AS orders
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE NOT o.is_deleted
      AND o.status <> 'cancelled'
    GROUP BY CAST(DATE_TRUNC('month', o.order_ts) AS DATE)
)
SELECT month_start,
       revenue,
       orders,
       SUM(revenue) OVER (ORDER BY month_start ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_revenue,
       LAG(revenue) OVER (ORDER BY month_start)                                                  AS prev_revenue,
       ROUND(CAST(revenue - LAG(revenue) OVER (ORDER BY month_start) AS DOUBLE)
             / NULLIF(CAST(LAG(revenue) OVER (ORDER BY month_start) AS DOUBLE), 0) * 100, 2)    AS mom_pct
FROM monthly
ORDER BY month_start
