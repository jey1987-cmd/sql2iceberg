-- Reconcile the end-of-day balance snapshots (latest row per account and day) against balances rebuilt
-- from the opening balance and posted transactions. INTERSECT / EXCEPT classify every account-day.
WITH latest_txn AS (
    SELECT txn_id, account_id, posting_date, amount, status, is_deleted
    FROM transactions
    QUALIFY ROW_NUMBER() OVER (PARTITION BY txn_id ORDER BY loaded_at DESC, txn_row_id DESC) = 1
),
eff AS (
    SELECT account_id, posting_date, amount
    FROM latest_txn
    WHERE status = 'posted'
      AND NOT is_deleted
),
snap_accounts AS (
    SELECT DISTINCT account_id FROM balances
),
before_window AS (
    SELECT a.account_id,
           a.opening_balance + COALESCE(SUM(e.amount), 0) AS base_balance
    FROM accounts a
    JOIN snap_accounts s ON s.account_id = a.account_id
    LEFT JOIN eff e
           ON e.account_id = a.account_id
          AND e.posting_date < '2025-05-01'
    GROUP BY a.account_id, a.opening_balance
),
daily_net AS (
    SELECT account_id, posting_date, SUM(amount) AS net
    FROM eff
    WHERE posting_date BETWEEN '2025-05-01' AND '2025-06-30'
    GROUP BY account_id, posting_date
),
spine AS (
    SELECT b.account_id, b.base_balance, d.full_date AS balance_date
    FROM before_window b
    CROSS JOIN dim_date d
    WHERE d.full_date BETWEEN '2025-05-01' AND '2025-06-30'
),
expected_bal AS (
    SELECT s.account_id,
           s.balance_date,
           s.base_balance + SUM(COALESCE(n.net, 0)) OVER (
               PARTITION BY s.account_id ORDER BY s.balance_date
               ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
           ) AS closing_balance
    FROM spine s
    LEFT JOIN daily_net n
           ON n.account_id = s.account_id
          AND n.posting_date = s.balance_date
),
latest_snap AS (
    SELECT account_id, balance_date, closing_balance
    FROM balances
    QUALIFY ROW_NUMBER() OVER (PARTITION BY account_id, balance_date ORDER BY loaded_at DESC, balance_row_id DESC) = 1
),
matched AS (
    SELECT account_id, balance_date, closing_balance FROM latest_snap
    INTERSECT
    SELECT account_id, balance_date, closing_balance FROM expected_bal
),
differs AS (
    SELECT account_id, balance_date, closing_balance FROM latest_snap
    EXCEPT
    SELECT account_id, balance_date, closing_balance FROM expected_bal
),
missing AS (
    SELECT account_id, balance_date FROM expected_bal
    EXCEPT
    SELECT account_id, balance_date FROM latest_snap
)
SELECT 'differs'                                          AS category,
       COUNT(*)                                           AS row_count,
       COUNT(DISTINCT d.account_id)                       AS accounts,
       COALESCE(SUM(ABS(d.closing_balance - x.closing_balance)), 0) AS total_abs_diff,
       COALESCE(MAX(ABS(d.closing_balance - x.closing_balance)), 0) AS max_abs_diff
FROM differs d
JOIN expected_bal x ON x.account_id = d.account_id AND x.balance_date = d.balance_date
UNION ALL
SELECT 'matched', COUNT(*), COUNT(DISTINCT account_id), CAST(0 AS DECIMAL(18, 2)), CAST(0 AS DECIMAL(18, 2))
FROM matched
UNION ALL
SELECT 'missing_snapshot', COUNT(*), COUNT(DISTINCT account_id), CAST(0 AS DECIMAL(18, 2)), CAST(0 AS DECIMAL(18, 2))
FROM missing
ORDER BY category
