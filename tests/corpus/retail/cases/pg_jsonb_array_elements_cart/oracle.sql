-- DuckDB oracle: the items array is cast to JSON[] and unnested.
WITH ev AS (
    SELECT event_id,
           arg_min(event_type, (event_ts, event_row_id)) AS event_type,
           arg_min(payload, (event_ts, event_row_id))    AS payload
    FROM events
    GROUP BY event_id
),
cart_items AS (
    SELECT e.event_id,
           json_extract_string(u.item, '$.sku') AS sku,
           CAST(json_extract_string(u.item, '$.qty') AS INTEGER) AS qty
    FROM ev e, unnest(CAST(json_extract(e.payload, '$.items') AS JSON[])) AS u(item)
    WHERE e.event_type = 'add_to_cart'
)
SELECT pr.category,
       count(DISTINCT ci.event_id) AS carts_with_items,
       count(*) AS cart_lines,
       sum(ci.qty) AS units
FROM cart_items ci
JOIN products pr ON pr.sku = ci.sku
GROUP BY pr.category
ORDER BY pr.category
