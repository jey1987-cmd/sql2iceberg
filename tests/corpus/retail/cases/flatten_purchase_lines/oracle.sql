-- DuckDB oracle: JSON text is read with json_extract / from_json and unnested.
WITH purchases AS (
    SELECT event_id, payload,
           row_number() OVER (PARTITION BY event_id ORDER BY event_row_id) AS rn
    FROM events WHERE event_type = 'purchase'
),
p AS (SELECT event_id, payload FROM purchases WHERE rn = 1),
lines AS (
    SELECT event_id, u.sku AS sku, u.qty AS qty
    FROM (
        SELECT event_id,
               unnest(from_json(json_extract(payload, '$.items'), '[{"sku":"VARCHAR","qty":"BIGINT"}]')) AS u
        FROM p
    )
),
by_cat AS (
    SELECT pr.category, count(DISTINCT l.event_id) AS purchase_events, sum(l.qty) AS units, count(*) AS line_count
    FROM lines l JOIN products pr ON pr.sku = l.sku
    GROUP BY pr.category
),
none AS (
    SELECT '(no lines)' AS category, count(*) AS purchase_events, 0 AS units, 0 AS line_count
    FROM p
    WHERE json_extract(payload, '$.items') IS NULL OR json_array_length(json_extract(payload, '$.items')) = 0
)
SELECT * FROM by_cat
UNION ALL
SELECT * FROM none
ORDER BY category
