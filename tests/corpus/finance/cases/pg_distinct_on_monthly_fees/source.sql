-- Monthly posted activity per currency. DISTINCT ON keeps the latest row per txn_id; FILTER splits inflow and outflow.
WITH latest AS (
    SELECT DISTINCT ON (txn_id)
           txn_id, account_id, txn_ts, status, currency, amount, fee_amount, is_deleted
    FROM transactions
    ORDER BY txn_id, loaded_at DESC, txn_row_id DESC
),
posted AS (
    SELECT *
    FROM latest
    WHERE NOT is_deleted
      AND status = 'posted'
)
SELECT date_trunc('month', txn_ts)::date                AS month_start,
       currency,
       COUNT(*)                                         AS txns,
       COUNT(DISTINCT account_id)                       AS accounts,
       COUNT(*) FILTER (WHERE fee_amount IS NOT NULL)   AS with_fee,
       SUM(amount) FILTER (WHERE amount > 0)            AS inflow,
       SUM(amount) FILTER (WHERE amount < 0)            AS outflow,
       SUM(COALESCE(fee_amount, 0))                     AS fees
FROM posted
GROUP BY 1, 2
ORDER BY 1, 2
