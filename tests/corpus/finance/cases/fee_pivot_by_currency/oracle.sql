-- DuckDB oracle: pivot with FILTER clauses; fee computed with round() on DECIMAL (half away from zero).
WITH latest AS (
    SELECT txn_id,
           arg_max(posting_date, (loaded_at, txn_row_id)) AS posting_date,
           arg_max(currency, (loaded_at, txn_row_id)) AS currency,
           arg_max(amount, (loaded_at, txn_row_id)) AS amount,
           arg_max(fee_rate, (loaded_at, txn_row_id)) AS fee_rate,
           arg_max(fee_amount, (loaded_at, txn_row_id)) AS fee_amount,
           arg_max(txn_type, (loaded_at, txn_row_id)) AS txn_type,
           arg_max(status, (loaded_at, txn_row_id)) AS status,
           arg_max(is_deleted, (loaded_at, txn_row_id)) AS is_deleted
    FROM transactions GROUP BY txn_id
),
p AS (
    SELECT *, round(abs(amount) * fee_rate, 2) AS fee_calc
    FROM latest
    WHERE status = 'posted' AND is_deleted = false AND txn_type = 'purchase'
)
SELECT CAST(date_trunc('month', posting_date) AS DATE) AS month_start,
       count(*) AS purchases,
       coalesce(sum(fee_calc) FILTER (WHERE currency = 'USD'), 0) AS usd_fees,
       coalesce(sum(fee_calc) FILTER (WHERE currency = 'EUR'), 0) AS eur_fees,
       coalesce(sum(fee_calc) FILTER (WHERE currency = 'GBP'), 0) AS gbp_fees,
       coalesce(sum(fee_calc) FILTER (WHERE currency = 'JPY'), 0) AS jpy_fees,
       coalesce(sum(fee_calc) FILTER (WHERE currency = 'CAD'), 0) AS cad_fees,
       coalesce(sum(fee_calc) FILTER (WHERE currency = 'AUD'), 0) AS aud_fees,
       coalesce(sum(fee_calc) FILTER (WHERE currency = 'CHF'), 0) AS chf_fees,
       sum(fee_calc) AS all_fees,
       count(*) FILTER (WHERE fee_calc <> fee_amount) AS billed_mismatch,
       count(*) FILTER (WHERE fee_rate = 0) AS zero_rate_purchases,
       count(*) FILTER (WHERE fee_rate = 0.00125) AS rate_0125_purchases
FROM p
GROUP BY 1
ORDER BY 1
