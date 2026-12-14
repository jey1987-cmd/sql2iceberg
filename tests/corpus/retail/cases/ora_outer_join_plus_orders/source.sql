-- Customers per region, how many delivered orders they have, and how many customers have none.
-- Old-style Oracle outer join: the (+) marks the side that may have no matching row.
SELECT c.region,
       COUNT(DISTINCT c.customer_id)                                         AS customers,
       COUNT(o.order_id)                                                     AS delivered_orders,
       COUNT(DISTINCT CASE WHEN o.order_id IS NULL THEN c.customer_id END)   AS customers_without_delivered
FROM (
    SELECT x.customer_id, x.region,
           ROW_NUMBER() OVER (PARTITION BY x.customer_id ORDER BY x.loaded_at DESC, x.customer_row_id DESC) AS rn
    FROM customers x
) c,
orders o
WHERE c.rn = 1
  AND c.customer_id = o.customer_id(+)
  AND o.status(+) = 'delivered'
GROUP BY c.region
ORDER BY c.region NULLS LAST
