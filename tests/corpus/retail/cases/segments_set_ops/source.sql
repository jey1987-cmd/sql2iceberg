-- Customer segments from set operations, plus correlated and EXISTS subqueries.
-- retained = ordered in 2024 and 2025, lapsed = 2024 only, new_2025 = 2025 only, never_ordered = no valid order.
WITH base AS (
    SELECT o.order_id,
           o.customer_id,
           o.order_ts,
           SUM(oi.line_total) AS order_total
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE NOT o.is_deleted
      AND o.status <> 'cancelled'
    GROUP BY o.order_id, o.customer_id, o.order_ts
),
bought_2024 AS (
    SELECT DISTINCT customer_id FROM base WHERE YEAR(order_ts) = 2024
),
bought_2025 AS (
    SELECT DISTINCT customer_id FROM base WHERE YEAR(order_ts) = 2025
),
returners AS (
    SELECT DISTINCT o.customer_id
    FROM returns r
    JOIN order_items oi ON oi.order_item_id = r.order_item_id
    JOIN orders o ON o.order_id = oi.order_id
),
latest_customer AS (
    SELECT customer_id, is_deleted
    FROM customers
    QUALIFY ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY loaded_at DESC, customer_row_id DESC) = 1
),
segments AS (
    SELECT customer_id, 'retained' AS segment
    FROM (SELECT customer_id FROM bought_2024 INTERSECT SELECT customer_id FROM bought_2025)
    UNION ALL
    SELECT customer_id, 'lapsed' AS segment
    FROM (SELECT customer_id FROM bought_2024 EXCEPT SELECT customer_id FROM bought_2025)
    UNION ALL
    SELECT customer_id, 'new_2025' AS segment
    FROM (SELECT customer_id FROM bought_2025 EXCEPT SELECT customer_id FROM bought_2024)
    UNION ALL
    SELECT c.customer_id, 'never_ordered' AS segment
    FROM latest_customer c
    WHERE NOT c.is_deleted
      AND NOT EXISTS (SELECT 1 FROM base b WHERE b.customer_id = c.customer_id)
),
segment_size AS (
    SELECT segment, COUNT(*) AS customers
    FROM segments
    GROUP BY segment
),
segment_returners AS (
    SELECT sg.segment, COUNT(*) AS returners
    FROM segments sg
    WHERE EXISTS (SELECT 1 FROM returners r WHERE r.customer_id = sg.customer_id)
    GROUP BY sg.segment
),
segment_big_orders AS (
    SELECT sg.segment, COUNT(*) AS above_own_average_orders
    FROM segments sg
    JOIN base b ON b.customer_id = sg.customer_id
    WHERE CAST(b.order_total AS DOUBLE) >
          (SELECT AVG(CAST(b2.order_total AS DOUBLE)) FROM base b2 WHERE b2.customer_id = b.customer_id)
    GROUP BY sg.segment
)
SELECT z.segment,
       z.customers,
       COALESCE(r.returners, 0)                 AS returners,
       COALESCE(g.above_own_average_orders, 0)  AS above_own_average_orders
FROM segment_size z
LEFT JOIN segment_returners r ON r.segment = z.segment
LEFT JOIN segment_big_orders g ON g.segment = z.segment
ORDER BY z.segment
