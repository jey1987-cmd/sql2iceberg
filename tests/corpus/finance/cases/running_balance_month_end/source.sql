-- Running balance per account (opening balance plus signed posted transactions),
-- reported at the last transaction of each month with the month's high and low.
WITH latest AS (
    SELECT account_id, txn_id, posting_date, status, is_deleted, amount
    FROM transactions
    QUALIFY ROW_NUMBER() OVER (PARTITION BY txn_id ORDER BY loaded_at DESC, txn_row_id DESC) = 1
),
posted AS (
    SELECT account_id, txn_id, posting_date, amount
    FROM latest
    WHERE status = 'posted'
      AND NOT is_deleted
),
running AS (
    SELECT p.account_id,
           p.txn_id,
           p.posting_date,
           CAST(DATE_TRUNC('month', p.posting_date) AS DATE) AS month_start,
           a.opening_balance
             + SUM(p.amount) OVER (
                   PARTITION BY p.account_id
                   ORDER BY p.posting_date, p.txn_id
                   ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
               ) AS balance
    FROM posted p
    JOIN accounts a ON a.account_id = p.account_id
    WHERE p.account_id <= 10
)
SELECT account_id,
       month_start,
       balance                                                    AS month_end_balance,
       MAX(balance) OVER (PARTITION BY account_id, month_start)   AS month_high,
       MIN(balance) OVER (PARTITION BY account_id, month_start)   AS month_low,
       COUNT(*) OVER (PARTITION BY account_id, month_start)       AS txns_in_month
FROM running
QUALIFY ROW_NUMBER() OVER (PARTITION BY account_id, month_start ORDER BY posting_date DESC, txn_id DESC) = 1
ORDER BY account_id, month_start
