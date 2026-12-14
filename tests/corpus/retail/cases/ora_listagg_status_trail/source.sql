-- Customers with seven to twelve live orders: their order statuses in time order, and first and last order day.
WITH live_orders AS (
    SELECT o.customer_id, o.order_id, o.order_ts, o.status
    FROM orders o
    WHERE NOT o.is_deleted
),
per_customer AS (
    SELECT lo.customer_id,
           COUNT(*)                                                                            AS orders,
           LISTAGG(SUBSTR(lo.status, 1, 3), '>') WITHIN GROUP (ORDER BY lo.order_ts, lo.order_id) AS status_trail,
           MIN(lo.order_ts)                                                                    AS first_order,
           MAX(lo.order_ts)                                                                    AS last_order
    FROM live_orders lo
    GROUP BY lo.customer_id
    HAVING COUNT(*) BETWEEN 7 AND 12
),
latest_customer AS (
    SELECT c.customer_id, c.region
    FROM (
        SELECT x.customer_id, x.region,
               ROW_NUMBER() OVER (PARTITION BY x.customer_id ORDER BY x.loaded_at DESC, x.customer_row_id DESC) AS rn
        FROM customers x
    ) c
    WHERE c.rn = 1
)
SELECT pc.customer_id,
       lc.region,
       pc.orders,
       pc.status_trail,
       CAST(pc.first_order AS DATE) AS first_day,
       CAST(pc.last_order AS DATE)  AS last_day_ordered
FROM per_customer pc
JOIN latest_customer lc ON lc.customer_id = pc.customer_id
ORDER BY pc.orders DESC, pc.customer_id
FETCH FIRST 10 ROWS ONLY
