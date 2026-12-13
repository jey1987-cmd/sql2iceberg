-- Net paid by service month after reversals and adjustments.
-- claims is a landing table: keep the latest row per claim_id, then drop soft-deleted claims.
WITH latest_claim AS (
    SELECT claim_id,
           claim_type,
           service_from,
           paid_amount,
           is_deleted
    FROM claims
    QUALIFY ROW_NUMBER() OVER (PARTITION BY claim_id ORDER BY loaded_at DESC, claim_row_id DESC) = 1
)
SELECT CAST(DATE_TRUNC('month', service_from) AS DATE)           AS service_month,
       COUNT_IF(claim_type = 'original')                         AS originals,
       COUNT_IF(claim_type = 'reversal')                         AS reversals,
       COUNT_IF(claim_type = 'adjustment')                       AS adjustments,
       SUM(IFF(claim_type = 'original', paid_amount, 0))         AS gross_paid,
       SUM(IFF(claim_type = 'reversal', paid_amount, 0))         AS reversed_paid,
       SUM(IFF(claim_type = 'adjustment', paid_amount, 0))       AS adjusted_paid,
       SUM(paid_amount)                                          AS net_paid,
       ROUND(100.0 * COUNT_IF(claim_type = 'reversal')
             / NULLIF(COUNT_IF(claim_type = 'original'), 0), 1)  AS reversal_rate_pct
FROM latest_claim
WHERE NOT is_deleted
GROUP BY CAST(DATE_TRUNC('month', service_from) AS DATE)
ORDER BY service_month
