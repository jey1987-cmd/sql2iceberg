-- The fifteen largest posted transactions after keeping the latest row per txn_id.
SELECT t.txn_id,
       t.account_id,
       NVL(t.channel, 'n/a') || ':' || t.currency                           AS channel_ccy,
       DECODE(t.txn_type, 'purchase', 'P', 'refund', 'R', 'fee', 'F', 'O')  AS type_code,
       NVL2(t.fee_amount, 'fee', 'nofee')                                   AS fee_flag,
       NVL(t.fee_amount, 0)                                                 AS fee,
       t.amount
FROM (
    SELECT x.txn_id, x.account_id, x.txn_ts, x.txn_type, x.status, x.channel, x.currency, x.amount, x.fee_amount, x.is_deleted,
           ROW_NUMBER() OVER (PARTITION BY x.txn_id ORDER BY x.loaded_at DESC, x.txn_row_id DESC) AS rn
    FROM transactions x
) t
WHERE t.rn = 1
  AND NOT t.is_deleted
  AND t.status = 'posted'
ORDER BY t.amount DESC NULLS LAST, t.txn_id
FETCH FIRST 15 ROWS ONLY
