SELECT p.category,
       count(*) AS lines_sold,
       count(r.return_id) AS lines_returned,
       coalesce(sum(r.refund_amount), 0) AS refunded,
       coalesce(sum(oi.line_total) FILTER (WHERE oi.line_total > 0), 0) AS positive_sales,
       coalesce(sum(oi.line_total) FILTER (WHERE oi.line_total < 0), 0) AS adjustments,
       round(100.0 * count(r.return_id) / count(*), 1) AS return_rate_pct,
       string_agg(DISTINCT r.reason, ',' ORDER BY r.reason) AS reasons
FROM order_items oi
JOIN orders o ON o.order_id = oi.order_id
JOIN products p ON p.product_id = oi.product_id
LEFT JOIN returns r ON r.order_item_id = oi.order_item_id
WHERE o.is_deleted = false
GROUP BY p.category
ORDER BY p.category
