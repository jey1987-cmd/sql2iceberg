-- Product-page views by category and referrer. payload is a jsonb column in PostgreSQL; it reaches Spark as JSON text.
WITH ev AS (
    SELECT DISTINCT ON (event_id)
           event_id, event_type, payload
    FROM events
    ORDER BY event_id, event_ts, event_row_id
),
views AS (
    SELECT split_part(payload ->> 'page', '/', 3)::int AS product_id,
           payload ->> 'referrer'                      AS referrer
    FROM ev
    WHERE event_type = 'view'
      AND payload ->> 'page' LIKE '/p/%'
)
SELECT COALESCE(pr.category, 'unknown')   AS category,
       COALESCE(v.referrer, 'direct')     AS referrer,
       COUNT(*)                           AS views,
       COUNT(DISTINCT v.product_id)       AS products_viewed,
       MAX(pr.list_price)                 AS max_list_price
FROM views v
LEFT JOIN products pr ON pr.product_id = v.product_id
GROUP BY 1, 2
ORDER BY 1, 2
