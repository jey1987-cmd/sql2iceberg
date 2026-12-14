-- DuckDB oracle: trunc(x * 10) * 0.1 truncates toward zero to one decimal, in exact DECIMAL arithmetic.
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
SELECT currency,
       count(*) AS txns,
       sum(amount) AS amount,
       sum(trunc(amount * 10)) * 0.1 AS amount_trunc_1
FROM latest
WHERE NOT is_deleted AND status = 'posted'
GROUP BY currency
ORDER BY currency
