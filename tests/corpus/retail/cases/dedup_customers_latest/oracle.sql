WITH ranked AS (
    SELECT *, row_number() OVER (PARTITION BY customer_id ORDER BY loaded_at DESC, customer_row_id DESC) AS rn
    FROM customers
),
latest AS (SELECT * FROM ranked WHERE rn = 1)
SELECT loyalty_tier,
       count(*) AS customers,
       count(*) FILTER (WHERE is_deleted) AS soft_deleted,
       count(*) FILTER (WHERE NOT is_deleted AND (phone IS NULL OR trim(phone) = '')) AS no_phone,
       count(*) FILTER (WHERE address_line2 IS NULL) AS addr2_null,
       count(*) FILTER (WHERE address_line2 = '') AS addr2_empty,
       count(DISTINCT lower(trim(email))) AS distinct_emails,
       min(length(trim(first_name))) AS shortest_first_name
FROM latest
GROUP BY loyalty_tier
ORDER BY loyalty_tier
