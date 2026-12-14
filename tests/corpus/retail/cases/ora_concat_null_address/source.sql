-- Address labels ("city, second line") per region. address_line2 is often missing.
SELECT x.region,
       COUNT(*)                                          AS customers,
       COUNT(DISTINCT x.city || ', ' || x.address_line2) AS address_labels,
       SUM(LENGTH(x.city || ', ' || x.address_line2))    AS label_chars
FROM (
    SELECT c.region, c.city, c.address_line2, c.is_deleted,
           ROW_NUMBER() OVER (PARTITION BY c.customer_id ORDER BY c.loaded_at DESC, c.customer_row_id DESC) AS rn
    FROM customers c
) x
WHERE x.rn = 1
  AND NOT x.is_deleted
GROUP BY x.region
ORDER BY x.region NULLS LAST
