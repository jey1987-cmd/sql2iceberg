-- For accounts with at least 15 posted transactions: the median amount and the three largest transactions.
WITH latest AS (
    SELECT DISTINCT ON (txn_id)
           txn_id, account_id, status, amount, is_deleted
    FROM transactions
    ORDER BY txn_id, loaded_at DESC, txn_row_id DESC
),
live AS (
    SELECT txn_id, account_id, amount
    FROM latest
    WHERE NOT is_deleted
      AND status = 'posted'
),
medians AS (
    SELECT account_id,
           COUNT(*)                                          AS n,
           percentile_cont(0.5) WITHIN GROUP (ORDER BY amount) AS median_amount
    FROM live
    GROUP BY account_id
    HAVING COUNT(*) >= 15
)
SELECT a.account_id,
       a.account_type,
       m.n,
       m.median_amount,
       t.rank_no,
       t.txn_id,
       t.amount
FROM medians m
JOIN accounts a ON a.account_id = m.account_id
CROSS JOIN LATERAL (
    SELECT l.txn_id,
           l.amount,
           ROW_NUMBER() OVER (ORDER BY l.amount DESC, l.txn_id) AS rank_no
    FROM live l
    WHERE l.account_id = m.account_id
    ORDER BY l.amount DESC, l.txn_id
    LIMIT 3
) t
ORDER BY a.account_id, t.rank_no
