-- Rolling 30-day outflow per account on a gap-free calendar spine, summarised by month.
-- A day counts as "high" when the 30-day outflow exceeds 10% of the account's opening balance.
WITH latest AS (
    SELECT txn_id, account_id, posting_date, amount, status, is_deleted
    FROM transactions
    QUALIFY ROW_NUMBER() OVER (PARTITION BY txn_id ORDER BY loaded_at DESC, txn_row_id DESC) = 1
),
eff AS (
    SELECT account_id, posting_date, amount
    FROM latest
    WHERE status = 'posted'
      AND NOT is_deleted
),
daily AS (
    SELECT account_id,
           posting_date,
           SUM(IFF(amount < 0, -amount, 0)) AS outflow,
           COUNT(*)                         AS txns
    FROM eff
    WHERE account_id <= 8
    GROUP BY account_id, posting_date
),
spine AS (
    SELECT a.account_id,
           a.opening_balance,
           d.full_date,
           d.is_month_end
    FROM accounts a
    CROSS JOIN dim_date d
    WHERE a.account_id <= 8
      AND d.full_date BETWEEN '2024-01-01' AND '2025-06-30'
),
filled AS (
    SELECT s.account_id,
           s.opening_balance,
           s.full_date,
           s.is_month_end,
           COALESCE(dd.outflow, 0) AS outflow,
           COALESCE(dd.txns, 0)    AS txns
    FROM spine s
    LEFT JOIN daily dd
           ON dd.account_id = s.account_id
          AND dd.posting_date = s.full_date
),
rolling AS (
    SELECT account_id,
           opening_balance,
           full_date,
           is_month_end,
           outflow,
           txns,
           SUM(outflow) OVER (PARTITION BY account_id ORDER BY full_date ROWS BETWEEN 29 PRECEDING AND CURRENT ROW) AS out_30d,
           COUNT(*)     OVER (PARTITION BY account_id ORDER BY full_date ROWS BETWEEN 29 PRECEDING AND CURRENT ROW) AS window_days
    FROM filled
)
SELECT account_id,
       CAST(DATE_TRUNC('month', full_date) AS DATE)            AS month_start,
       SUM(outflow)                                            AS month_outflow,
       MAX(out_30d)                                            AS peak_30d,
       MIN(IFF(is_month_end, out_30d, NULL))                   AS month_end_30d,
       COUNT_IF(out_30d > opening_balance * 0.1)               AS high_days,
       COUNT_IF(txns = 0)                                      AS idle_days,
       MIN(window_days)                                        AS min_window_days
FROM rolling
GROUP BY account_id, CAST(DATE_TRUNC('month', full_date) AS DATE)
ORDER BY account_id, month_start
