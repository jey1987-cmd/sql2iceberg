-- DuckDB oracle: first row per event_id with arg_min, JSON read with json_extract_string.
WITH ev AS (
    SELECT event_id,
           arg_min(event_type, (event_ts, event_row_id)) AS event_type,
           arg_min(payload, (event_ts, event_row_id))    AS payload
    FROM events
    GROUP BY event_id
),
views AS (
    SELECT CAST(split_part(json_extract_string(payload, '$.page'), '/', 3) AS INTEGER) AS product_id,
           json_extract_string(payload, '$.referrer') AS referrer
    FROM ev
    WHERE event_type = 'view' AND json_extract_string(payload, '$.page') LIKE '/p/%'
)
SELECT coalesce(pr.category, 'unknown') AS category,
       coalesce(v.referrer, 'direct') AS referrer,
       count(*) AS views,
       count(DISTINCT v.product_id) AS products_viewed,
       max(pr.list_price) AS max_list_price
FROM views v
LEFT JOIN products pr ON pr.product_id = v.product_id
GROUP BY 1, 2
ORDER BY 1, 2
