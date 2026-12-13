SELECT strftime(order_ts, '%Y-%m') AS order_month, channel, count(*) AS orders, sum(shipping_fee) AS shipping_fees
FROM orders
WHERE is_deleted = false
GROUP BY 1, 2
ORDER BY 1, 2
