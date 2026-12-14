-- Orders per day of week (0 = Sunday in PostgreSQL) and channel.
SELECT EXTRACT(DOW FROM o.order_ts)::int  AS dow,
       o.channel,
       COUNT(*)                           AS orders,
       SUM(o.shipping_fee)                AS shipping
FROM orders o
WHERE NOT o.is_deleted
GROUP BY 1, 2
ORDER BY 1, 2
