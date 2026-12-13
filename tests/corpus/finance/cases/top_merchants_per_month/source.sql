-- Top 3 merchants per month by net card spend on USD accounts, with each merchant's share of the month.
WITH latest AS (
    SELECT txn_id, account_id, merchant_id, posting_date, txn_type, status, is_deleted, amount
    FROM transactions
    QUALIFY ROW_NUMBER() OVER (PARTITION BY txn_id ORDER BY loaded_at DESC, txn_row_id DESC) = 1
),
eff AS (
    SELECT *
    FROM latest
    WHERE status = 'posted'
      AND NOT is_deleted
),
merchant_month AS (
    SELECT CAST(DATE_TRUNC('month', e.posting_date) AS DATE) AS month_start,
           e.merchant_id,
           SUM(-e.amount)                 AS net_spend,
           COUNT(*)                       AS txns,
           COUNT(DISTINCT e.account_id)   AS accounts
    FROM eff e
    JOIN accounts a ON a.account_id = e.account_id
    WHERE e.merchant_id IS NOT NULL
      AND a.currency = 'USD'
      AND e.txn_type IN ('purchase', 'refund', 'reversal')
    GROUP BY CAST(DATE_TRUNC('month', e.posting_date) AS DATE), e.merchant_id
),
with_total AS (
    SELECT month_start,
           merchant_id,
           net_spend,
           txns,
           accounts,
           SUM(net_spend) OVER (PARTITION BY month_start) AS month_total
    FROM merchant_month
)
SELECT w.month_start,
       w.merchant_id,
       TRIM(m.name)  AS merchant,
       m.category,
       w.net_spend,
       w.txns,
       w.accounts,
       ROUND(100.0 * CAST(w.net_spend AS DOUBLE) / CAST(w.month_total AS DOUBLE), 2) AS share_pct
FROM with_total w
JOIN merchants m ON m.merchant_id = w.merchant_id
QUALIFY ROW_NUMBER() OVER (PARTITION BY w.month_start ORDER BY w.net_spend DESC, w.merchant_id) <= 3
ORDER BY w.month_start, w.net_spend DESC, w.merchant_id
