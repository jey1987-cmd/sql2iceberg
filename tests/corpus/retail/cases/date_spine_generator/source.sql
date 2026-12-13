-- Build a one-week date spine with GENERATOR (leap day included) and count orders per day.
WITH spine AS (
    SELECT DATEADD(day, ROW_NUMBER() OVER (ORDER BY SEQ4()) - 1, TO_DATE('2024-02-26')) AS d
    FROM TABLE(GENERATOR(ROWCOUNT => 7))
)
SELECT s.d,
       COUNT(o.order_id) AS orders
FROM spine s
LEFT JOIN orders o
       ON CAST(o.order_ts AS DATE) = s.d
      AND NOT o.is_deleted
GROUP BY s.d
ORDER BY s.d
