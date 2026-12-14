-- Paid versus allowed amounts per claim class, after keeping the latest row per claim_id.
WITH latest AS (
    SELECT DISTINCT ON (claim_id)
           claim_id, claim_class, status, is_deleted, allowed_amount, paid_amount
    FROM claims
    ORDER BY claim_id, loaded_at DESC, claim_row_id DESC
)
SELECT claim_class,
       COUNT(*)                                                                                   AS claims,
       SUM(paid_amount)::numeric                                                                  AS paid,
       ROUND(100 * SUM(paid_amount)::numeric / NULLIF(SUM(allowed_amount)::numeric, 0), 2)        AS paid_pct_of_allowed
FROM latest
WHERE NOT is_deleted
  AND status = 'paid'
GROUP BY claim_class
ORDER BY claim_class
