-- Top 3 customers per region by net spend.
-- Customers is a landing table: keep the latest row per customer, then drop customers whose latest row is soft-deleted.
WITH latest_customer AS (
    SELECT customer_id,
           COALESCE(region, 'unknown') AS region,
           LOWER(TRIM(email))          AS email,
           is_deleted
    FROM customers
    QUALIFY ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY loaded_at DESC, customer_row_id DESC) = 1
),
spend AS (
    SELECT o.customer_id,
           SUM(oi.line_total)           AS net_spend,
           COUNT(DISTINCT o.order_id)   AS orders
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE NOT o.is_deleted
      AND o.status IN ('delivered', 'shipped')
    GROUP BY o.customer_id
)
SELECT c.region,
       c.email,
       s.net_spend,
       s.orders,
       RANK() OVER (PARTITION BY c.region ORDER BY s.net_spend DESC) AS spend_rank
FROM latest_customer c
JOIN spend s ON s.customer_id = c.customer_id
WHERE NOT c.is_deleted
QUALIFY RANK() OVER (PARTITION BY c.region ORDER BY s.net_spend DESC) <= 3
ORDER BY c.region, spend_rank, c.email
