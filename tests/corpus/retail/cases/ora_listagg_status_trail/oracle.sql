-- DuckDB oracle: string_agg with ORDER BY, arg_max for the latest customer row, LIMIT for FETCH FIRST.
WITH per_customer AS (
    SELECT customer_id,
           count(*) AS orders,
           string_agg(substr(status, 1, 3), '>' ORDER BY order_ts, order_id) AS status_trail,
           min(order_ts) AS first_order,
           max(order_ts) AS last_order
    FROM orders
    WHERE NOT is_deleted
    GROUP BY customer_id
    HAVING count(*) BETWEEN 7 AND 12
),
latest_customer AS (
    SELECT customer_id, arg_max(region, (loaded_at, customer_row_id)) AS region
    FROM customers
    GROUP BY customer_id
)
SELECT pc.customer_id, lc.region, pc.orders, pc.status_trail,
       CAST(pc.first_order AS DATE) AS first_day,
       CAST(pc.last_order AS DATE) AS last_day_ordered
FROM per_customer pc
JOIN latest_customer lc ON lc.customer_id = pc.customer_id
ORDER BY pc.orders DESC, pc.customer_id
LIMIT 10
