-- DuckDB oracle: concat() skips NULL arguments, which is what Oracle's || does.
WITH x AS (
    SELECT customer_id,
           arg_max(region, (loaded_at, customer_row_id)) AS region,
           arg_max(city, (loaded_at, customer_row_id)) AS city,
           arg_max(address_line2, (loaded_at, customer_row_id)) AS address_line2,
           arg_max(is_deleted, (loaded_at, customer_row_id)) AS is_deleted
    FROM customers
    GROUP BY customer_id
)
SELECT region,
       count(*) AS customers,
       count(DISTINCT concat(city, ', ', address_line2)) AS address_labels,
       sum(length(concat(city, ', ', address_line2))) AS label_chars
FROM x
WHERE NOT is_deleted
GROUP BY region
ORDER BY region NULLS LAST
