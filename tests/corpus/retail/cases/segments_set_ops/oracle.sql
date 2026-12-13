-- DuckDB oracle. Segments are computed with per-customer year flags instead of set operators.
CREATE TEMP TABLE base AS
SELECT o.order_id, o.customer_id, year(o.order_ts) AS yr, sum(oi.line_total)::DOUBLE AS order_total
FROM orders o JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.is_deleted = false AND o.status <> 'cancelled'
GROUP BY o.order_id, o.customer_id, year(o.order_ts);

CREATE TEMP TABLE flags AS
SELECT customer_id,
       bool_or(yr = 2024) AS in24,
       bool_or(yr = 2025) AS in25
FROM base GROUP BY customer_id;

CREATE TEMP TABLE seg AS
SELECT customer_id,
       CASE WHEN in24 AND in25 THEN 'retained'
            WHEN in24 AND NOT in25 THEN 'lapsed'
            WHEN in25 AND NOT in24 THEN 'new_2025' END AS segment
FROM flags
WHERE in24 OR in25;

INSERT INTO seg
SELECT customer_id, 'never_ordered'
FROM (
    SELECT customer_id, arg_max(is_deleted, (loaded_at, customer_row_id)) AS del
    FROM customers GROUP BY customer_id
)
WHERE del = false AND customer_id NOT IN (SELECT customer_id FROM base);

CREATE TEMP TABLE returner_ids AS
SELECT DISTINCT o.customer_id
FROM returns r, order_items oi, orders o
WHERE oi.order_item_id = r.order_item_id AND o.order_id = oi.order_id;

CREATE TEMP TABLE cust_avg AS
SELECT customer_id, avg(order_total) AS avg_total FROM base GROUP BY customer_id;

SELECT s.segment,
       count(DISTINCT s.customer_id) AS customers,
       count(DISTINCT s.customer_id) FILTER (WHERE s.customer_id IN (SELECT customer_id FROM returner_ids)) AS returners,
       coalesce((SELECT count(*) FROM base b JOIN cust_avg a USING (customer_id)
                 WHERE b.customer_id IN (SELECT customer_id FROM seg s2 WHERE s2.segment = s.segment)
                   AND b.order_total > a.avg_total), 0) AS above_own_average_orders
FROM seg s
GROUP BY s.segment
ORDER BY s.segment
