-- Return rate and refunds per product category (conditional aggregation), with the distinct return reasons listed.
SELECT p.category,
       COUNT(*)                                                          AS lines_sold,
       COUNT_IF(r.return_id IS NOT NULL)                                 AS lines_returned,
       SUM(IFF(r.return_id IS NOT NULL, r.refund_amount, 0))             AS refunded,
       SUM(IFF(oi.line_total > 0, oi.line_total, 0))                     AS positive_sales,
       SUM(IFF(oi.line_total < 0, oi.line_total, 0))                     AS adjustments,
       ROUND(100.0 * COUNT_IF(r.return_id IS NOT NULL) / COUNT(*), 1)    AS return_rate_pct,
       LISTAGG(DISTINCT r.reason, ',') WITHIN GROUP (ORDER BY r.reason)  AS reasons
FROM order_items oi
JOIN orders o   ON o.order_id = oi.order_id AND NOT o.is_deleted
JOIN products p ON p.product_id = oi.product_id
LEFT JOIN returns r ON r.order_item_id = oi.order_item_id
GROUP BY p.category
ORDER BY p.category
