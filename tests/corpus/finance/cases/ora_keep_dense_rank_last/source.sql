-- First and last posted transaction per account: Oracle's KEEP (DENSE_RANK ...) picks a value from the first or last row of a group.
SELECT t.account_id,
       COUNT(*)                                                              AS txns,
       MAX(t.amount)   KEEP (DENSE_RANK FIRST ORDER BY t.txn_ts, t.txn_id)   AS first_amount,
       MAX(t.amount)   KEEP (DENSE_RANK LAST  ORDER BY t.txn_ts, t.txn_id)   AS last_amount,
       MAX(t.txn_type) KEEP (DENSE_RANK LAST  ORDER BY t.txn_ts, t.txn_id)   AS last_type
FROM (
    SELECT x.txn_id, x.account_id, x.txn_ts, x.txn_type, x.status, x.channel, x.currency, x.amount, x.fee_amount, x.is_deleted,
           ROW_NUMBER() OVER (PARTITION BY x.txn_id ORDER BY x.loaded_at DESC, x.txn_row_id DESC) AS rn
    FROM transactions x
) t
WHERE t.rn = 1
  AND NOT t.is_deleted
  AND t.status = 'posted'
GROUP BY t.account_id
ORDER BY t.account_id
