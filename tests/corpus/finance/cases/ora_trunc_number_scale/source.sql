-- Total posted amount per currency, and the same total after truncating each amount to one decimal place.
SELECT t.currency,
       COUNT(*)                  AS txns,
       SUM(t.amount)             AS amount,
       SUM(TRUNC(t.amount, 1))   AS amount_trunc_1
FROM (
    SELECT x.txn_id, x.account_id, x.txn_ts, x.txn_type, x.status, x.channel, x.currency, x.amount, x.fee_amount, x.is_deleted,
           ROW_NUMBER() OVER (PARTITION BY x.txn_id ORDER BY x.loaded_at DESC, x.txn_row_id DESC) AS rn
    FROM transactions x
) t
WHERE t.rn = 1
  AND NOT t.is_deleted
  AND t.status = 'posted'
GROUP BY t.currency
ORDER BY t.currency
