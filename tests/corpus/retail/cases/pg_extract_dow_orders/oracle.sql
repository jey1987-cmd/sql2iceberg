SELECT CAST(dayofweek(order_ts) AS INTEGER) AS dow,
       channel,
       count(*) AS orders,
       sum(shipping_fee) AS shipping
FROM orders
WHERE NOT is_deleted
GROUP BY 1, 2
ORDER BY 1, 2
