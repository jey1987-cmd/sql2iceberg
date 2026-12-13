-- DuckDB oracle: the same outcome written as UPDATE + INSERT, so it does not depend on MERGE support.
CREATE TABLE dim_work AS SELECT * FROM customer_dim_scd2;

CREATE TEMP TABLE changes AS
SELECT s.customer_id, s.loyalty_tier, s.region, s.effective_date,
       (c.customer_id IS NOT NULL) AS had_current
FROM customer_stage s
LEFT JOIN (SELECT * FROM customer_dim_scd2 WHERE is_current) c USING (customer_id)
WHERE c.customer_id IS NULL
   OR s.loyalty_tier IS DISTINCT FROM c.loyalty_tier
   OR s.region IS DISTINCT FROM c.region;

UPDATE dim_work
SET is_current = false,
    valid_to = (SELECT effective_date FROM changes ch WHERE ch.customer_id = dim_work.customer_id) - INTERVAL 1 DAY
WHERE is_current AND customer_id IN (SELECT customer_id FROM changes WHERE had_current);

INSERT INTO dim_work
SELECT customer_id, loyalty_tier, region, effective_date, DATE '9999-12-31', true FROM changes;

SELECT customer_id, loyalty_tier, region, valid_from, valid_to, is_current
FROM dim_work
ORDER BY customer_id, valid_from
