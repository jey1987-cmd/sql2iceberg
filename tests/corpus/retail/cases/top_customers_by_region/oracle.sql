-- DuckDB oracle, written by hand (window functions in subqueries instead of QUALIFY).
SELECT region, email, net_spend, orders, spend_rank
FROM (
    SELECT c.region, c.email, s.net_spend, s.orders,
           rank() OVER (PARTITION BY c.region ORDER BY s.net_spend DESC) AS spend_rank
    FROM (
        SELECT customer_id, coalesce(region, 'unknown') AS region, lower(trim(email)) AS email, is_deleted
        FROM (
            SELECT *, row_number() OVER (PARTITION BY customer_id ORDER BY loaded_at DESC, customer_row_id DESC) AS rn
            FROM customers
        ) WHERE rn = 1
    ) c
    JOIN (
        SELECT o.customer_id, sum(oi.line_total) AS net_spend, count(DISTINCT o.order_id) AS orders
        FROM orders o, order_items oi
        WHERE oi.order_id = o.order_id AND o.is_deleted = false AND o.status IN ('delivered', 'shipped')
        GROUP BY o.customer_id
    ) s ON s.customer_id = c.customer_id
    WHERE c.is_deleted = false
) ranked
WHERE spend_rank <= 3
ORDER BY region, spend_rank, email
