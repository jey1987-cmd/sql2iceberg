-- DuckDB oracle: CASE instead of DECODE/NVL2, arg_max for the latest row, LIMIT for FETCH FIRST.
WITH latest AS (
    SELECT txn_id,
           arg_max(account_id, (loaded_at, txn_row_id)) AS account_id,
           arg_max(txn_ts, (loaded_at, txn_row_id))     AS txn_ts,
           arg_max(txn_type, (loaded_at, txn_row_id))   AS txn_type,
           arg_max(status, (loaded_at, txn_row_id))     AS status,
           arg_max(channel, (loaded_at, txn_row_id))    AS channel,
           arg_max(currency, (loaded_at, txn_row_id))   AS currency,
           arg_max(amount, (loaded_at, txn_row_id))     AS amount,
           arg_max(fee_amount, (loaded_at, txn_row_id)) AS fee_amount,
           arg_max(is_deleted, (loaded_at, txn_row_id)) AS is_deleted
    FROM transactions
    GROUP BY txn_id
)
SELECT txn_id,
       account_id,
       coalesce(channel, 'n/a') || ':' || currency AS channel_ccy,
       CASE txn_type WHEN 'purchase' THEN 'P' WHEN 'refund' THEN 'R' WHEN 'fee' THEN 'F' ELSE 'O' END AS type_code,
       CASE WHEN fee_amount IS NOT NULL THEN 'fee' ELSE 'nofee' END AS fee_flag,
       coalesce(fee_amount, 0) AS fee,
       amount
FROM latest
WHERE NOT is_deleted AND status = 'posted'
ORDER BY amount DESC NULLS LAST, txn_id
LIMIT 15
