-- DuckDB oracle: latest row per txn_id with arg_max over (loaded_at, txn_row_id) instead of DISTINCT ON.
WITH latest AS (
    SELECT txn_id,
           arg_max(account_id, (loaded_at, txn_row_id)) AS account_id,
           arg_max(txn_ts, (loaded_at, txn_row_id))     AS txn_ts,
           arg_max(status, (loaded_at, txn_row_id))     AS status,
           arg_max(currency, (loaded_at, txn_row_id))   AS currency,
           arg_max(amount, (loaded_at, txn_row_id))     AS amount,
           arg_max(fee_amount, (loaded_at, txn_row_id)) AS fee_amount,
           arg_max(is_deleted, (loaded_at, txn_row_id)) AS is_deleted
    FROM transactions
    GROUP BY txn_id
)
SELECT CAST(date_trunc('month', txn_ts) AS DATE) AS month_start,
       currency,
       count(*) AS txns,
       count(DISTINCT account_id) AS accounts,
       count(fee_amount) AS with_fee,
       sum(amount) FILTER (WHERE amount > 0) AS inflow,
       sum(amount) FILTER (WHERE amount < 0) AS outflow,
       sum(coalesce(fee_amount, 0)) AS fees
FROM latest
WHERE NOT is_deleted AND status = 'posted'
GROUP BY 1, 2
ORDER BY 1, 2
