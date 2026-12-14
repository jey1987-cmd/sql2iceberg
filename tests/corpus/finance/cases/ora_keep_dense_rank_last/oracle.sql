-- DuckDB oracle: arg_min / arg_max over (txn_ts, txn_id).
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
SELECT account_id,
       count(*) AS txns,
       arg_min(amount, (txn_ts, txn_id)) AS first_amount,
       arg_max(amount, (txn_ts, txn_id)) AS last_amount,
       arg_max(txn_type, (txn_ts, txn_id)) AS last_type
FROM latest
WHERE NOT is_deleted AND status = 'posted'
GROUP BY account_id
ORDER BY account_id
