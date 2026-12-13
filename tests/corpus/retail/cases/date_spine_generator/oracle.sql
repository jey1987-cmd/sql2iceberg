SELECT CAST(g AS DATE) AS d, count(o.order_id) AS orders
FROM generate_series(DATE '2024-02-26', DATE '2024-03-03', INTERVAL 1 DAY) t(g)
LEFT JOIN orders o ON CAST(o.order_ts AS DATE) = CAST(g AS DATE) AND o.is_deleted = false
GROUP BY 1
ORDER BY 1
