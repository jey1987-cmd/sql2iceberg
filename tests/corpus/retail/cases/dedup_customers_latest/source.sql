-- Deduplicate the customer landing table with QUALIFY, then profile NULL versus empty-string values per tier.
WITH latest AS (
    SELECT *
    FROM customers
    QUALIFY ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY loaded_at DESC, customer_row_id DESC) = 1
)
SELECT loyalty_tier,
       COUNT(*)                                                         AS customers,
       COUNT_IF(is_deleted)                                             AS soft_deleted,
       COUNT_IF(NOT is_deleted AND NULLIF(TRIM(phone), '') IS NULL)     AS no_phone,
       COUNT_IF(address_line2 IS NULL)                                  AS addr2_null,
       COUNT_IF(address_line2 = '')                                     AS addr2_empty,
       COUNT(DISTINCT LOWER(TRIM(email)))                               AS distinct_emails,
       MIN(LENGTH(TRIM(first_name)))                                    AS shortest_first_name
FROM latest
GROUP BY loyalty_tier
ORDER BY loyalty_tier
