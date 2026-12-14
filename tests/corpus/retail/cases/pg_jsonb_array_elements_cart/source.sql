-- Units added to carts per product category, from the items array in the add_to_cart payload.
WITH ev AS (
    SELECT DISTINCT ON (event_id)
           event_id, event_type, payload
    FROM events
    ORDER BY event_id, event_ts, event_row_id
),
cart_items AS (
    SELECT e.event_id,
           item ->> 'sku'         AS sku,
           (item ->> 'qty')::int  AS qty
    FROM ev e,
         jsonb_array_elements(e.payload -> 'items') AS item
    WHERE e.event_type = 'add_to_cart'
)
SELECT pr.category,
       COUNT(DISTINCT ci.event_id)  AS carts_with_items,
       COUNT(*)                     AS cart_lines,
       SUM(ci.qty)                  AS units
FROM cart_items ci
JOIN products pr ON pr.sku = ci.sku
GROUP BY pr.category
ORDER BY pr.category
