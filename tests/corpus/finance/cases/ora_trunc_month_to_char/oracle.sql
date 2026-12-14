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
SELECT CAST(date_trunc('month', txn_ts) AS DATE) AS month_start,
       strftime(txn_ts, '%Y-%m') AS month_label,
       currency,
       count(*) AS txns,
       sum(amount) AS net_amount
FROM latest
WHERE NOT is_deleted AND status = 'posted'
GROUP BY 1, 2, 3
ORDER BY 1, 3
