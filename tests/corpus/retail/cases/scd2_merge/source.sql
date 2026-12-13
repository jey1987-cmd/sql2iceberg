-- SCD2 merge: close the current version of every changed customer and insert the new version.
-- Customers that are not in the dimension yet are inserted. Works on a copy so the seed table is not changed.
CREATE OR REPLACE TABLE dim_work AS
SELECT * FROM customer_dim_scd2;

MERGE INTO dim_work t
USING (
    -- rows that close the current version (merge_key = customer_id)
    SELECT s.customer_id AS merge_key,
           s.customer_id,
           s.loyalty_tier,
           s.region,
           s.effective_date
    FROM customer_stage s
    JOIN customer_dim_scd2 c
      ON c.customer_id = s.customer_id
     AND c.is_current
    WHERE s.loyalty_tier <> c.loyalty_tier
       OR s.region <> c.region
    UNION ALL
    -- rows that open a new version (merge_key NULL never matches, so they are inserted)
    SELECT NULL AS merge_key,
           s.customer_id,
           s.loyalty_tier,
           s.region,
           s.effective_date
    FROM customer_stage s
    LEFT JOIN customer_dim_scd2 c
      ON c.customer_id = s.customer_id
     AND c.is_current
    WHERE c.customer_id IS NULL
       OR s.loyalty_tier <> c.loyalty_tier
       OR s.region <> c.region
) u
ON t.customer_id = u.merge_key
AND t.is_current
WHEN MATCHED THEN UPDATE SET
    is_current = FALSE,
    valid_to = DATEADD(day, -1, u.effective_date)
WHEN NOT MATCHED THEN INSERT (customer_id, loyalty_tier, region, valid_from, valid_to, is_current)
    VALUES (u.customer_id, u.loyalty_tier, u.region, u.effective_date, TO_DATE('9999-12-31'), TRUE);

SELECT customer_id,
       loyalty_tier,
       region,
       valid_from,
       valid_to,
       is_current
FROM dim_work
ORDER BY customer_id, valid_from
