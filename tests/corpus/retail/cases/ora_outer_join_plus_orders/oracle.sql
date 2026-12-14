-- DuckDB oracle: the same join written as LEFT JOIN with the status test in the ON clause.
WITH c AS (
    SELECT customer_id, arg_max(region, (loaded_at, customer_row_id)) AS region
    FROM customers
    GROUP BY customer_id
)
SELECT c.region,
       count(DISTINCT c.customer_id) AS customers,
       count(o.order_id) AS delivered_orders,
       count(DISTINCT c.customer_id) FILTER (WHERE o.order_id IS NULL) AS customers_without_delivered
FROM c
LEFT JOIN orders o ON c.customer_id = o.customer_id AND o.status = 'delivered'
GROUP BY c.region
ORDER BY c.region NULLS LAST
