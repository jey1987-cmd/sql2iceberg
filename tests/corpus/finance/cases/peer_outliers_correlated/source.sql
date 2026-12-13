-- Accounts whose outflow is more than twice the average of their peers (same type and currency),
-- using a correlated scalar subquery, then EXISTS / NOT EXISTS filters and pivot-style counts.
WITH latest AS (
    SELECT txn_id, account_id, amount, is_flagged, status, is_deleted
    FROM transactions
    QUALIFY ROW_NUMBER() OVER (PARTITION BY txn_id ORDER BY loaded_at DESC, txn_row_id DESC) = 1
),
eff AS (
    SELECT account_id, amount, is_flagged
    FROM latest
    WHERE status = 'posted'
      AND NOT is_deleted
),
acct_flow AS (
    SELECT a.account_id,
           a.account_type,
           a.currency,
           CAST(SUM(IFF(e.amount < 0, -e.amount, 0)) AS DOUBLE) AS outflow,
           CAST(SUM(IFF(e.amount > 0, e.amount, 0)) AS DOUBLE)  AS inflow,
           COUNT(*)                                             AS txns
    FROM accounts a
    JOIN eff e ON e.account_id = a.account_id
    GROUP BY a.account_id, a.account_type, a.currency
),
outliers AS (
    SELECT f.account_id, f.account_type, f.currency, f.outflow
    FROM acct_flow f
    WHERE f.outflow > 2 * (
        SELECT AVG(g.outflow)
        FROM acct_flow g
        WHERE g.account_type = f.account_type
          AND g.currency = f.currency
          AND g.account_id <> f.account_id
    )
),
flagged AS (
    SELECT DISTINCT account_id FROM eff WHERE is_flagged
),
status_now AS (
    SELECT account_id, status FROM account_status_history WHERE is_current
),
flagged_outliers AS (
    SELECT o.account_id
    FROM outliers o
    WHERE EXISTS (SELECT 1 FROM flagged fl WHERE fl.account_id = o.account_id)
),
open_outliers AS (
    SELECT o.account_id
    FROM outliers o
    WHERE NOT EXISTS (SELECT 1 FROM status_now s WHERE s.account_id = o.account_id AND s.status = 'closed')
)
SELECT f.account_type,
       f.currency,
       COUNT(*)                                                      AS accounts,
       SUM(IFF(o.account_id IS NOT NULL, 1, 0))                      AS outliers,
       SUM(IFF(fo.account_id IS NOT NULL, 1, 0))                     AS flagged_outliers,
       SUM(IFF(oo.account_id IS NOT NULL, 1, 0))                     AS open_outliers,
       SUM(IFF(f.inflow > f.outflow, 1, 0))                          AS net_positive_accounts,
       SUM(IFF(o.account_id IS NOT NULL, f.outflow, 0))              AS outlier_outflow,
       SUM(f.outflow)                                                AS total_outflow
FROM acct_flow f
LEFT JOIN outliers o          ON o.account_id = f.account_id
LEFT JOIN flagged_outliers fo ON fo.account_id = f.account_id
LEFT JOIN open_outliers oo    ON oo.account_id = f.account_id
GROUP BY f.account_type, f.currency
ORDER BY f.account_type, f.currency
