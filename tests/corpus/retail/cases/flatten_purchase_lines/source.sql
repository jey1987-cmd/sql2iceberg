-- Explode the line items of purchase events (JSON text) and total them per product category.
-- Events with no items key, or an empty items array, produce no lines and are counted separately.
WITH purchases AS (
    SELECT event_id,
           PARSE_JSON(payload) AS doc
    FROM events
    WHERE event_type = 'purchase'
    QUALIFY ROW_NUMBER() OVER (PARTITION BY event_id ORDER BY event_row_id) = 1
),
lines AS (
    SELECT p.event_id,
           f.value:sku::STRING AS sku,
           f.value:qty::NUMBER AS qty
    FROM purchases p,
         LATERAL FLATTEN(input => p.doc:items) f
),
by_category AS (
    SELECT pr.category,
           COUNT(DISTINCT l.event_id) AS purchase_events,
           SUM(l.qty)                 AS units,
           COUNT(*)                   AS line_count
    FROM lines l
    JOIN products pr ON pr.sku = l.sku
    GROUP BY pr.category
),
no_lines AS (
    SELECT '(no lines)'  AS category,
           COUNT(*)      AS purchase_events,
           0             AS units,
           0             AS line_count
    FROM purchases
    WHERE ARRAY_SIZE(doc:items) IS NULL
       OR ARRAY_SIZE(doc:items) = 0
)
SELECT category, purchase_events, units, line_count
FROM by_category
UNION ALL
SELECT category, purchase_events, units, line_count
FROM no_lines
ORDER BY category
