-- Orders and shipping fees per month and channel; the month label is built with TO_CHAR and a format string.
SELECT TO_CHAR(order_ts, 'YYYY-MM') AS order_month,
       channel,
       COUNT(*)                     AS orders,
       SUM(shipping_fee)            AS shipping_fees
FROM orders
WHERE NOT is_deleted
GROUP BY TO_CHAR(order_ts, 'YYYY-MM'), channel
ORDER BY order_month, channel
