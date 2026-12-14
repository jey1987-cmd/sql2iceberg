-- Monthly net posted amount per currency: month start as a date and as text.
SELECT TRUNC(t.txn_ts, 'MM')                AS month_start,
       TO_CHAR(t.txn_ts, 'YYYY-MM')         AS month_label,
       t.currency,
       COUNT(*)                             AS txns,
       SUM(t.amount)                        AS net_amount
FROM (
    SELECT x.txn_id, x.account_id, x.txn_ts, x.txn_type, x.status, x.channel, x.currency, x.amount, x.fee_amount, x.is_deleted,
           ROW_NUMBER() OVER (PARTITION BY x.txn_id ORDER BY x.loaded_at DESC, x.txn_row_id DESC) AS rn
    FROM transactions x
) t
WHERE t.rn = 1
  AND NOT t.is_deleted
  AND t.status = 'posted'
GROUP BY TRUNC(t.txn_ts, 'MM'), TO_CHAR(t.txn_ts, 'YYYY-MM'), t.currency
ORDER BY 1, 3
