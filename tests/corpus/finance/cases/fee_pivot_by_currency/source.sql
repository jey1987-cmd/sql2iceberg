-- Card fees per month, pivoted by currency with conditional aggregation.
-- Fees are recomputed as ROUND(|amount| * fee_rate, 2) and compared with the fee that was billed.
WITH latest AS (
    SELECT *
    FROM transactions
    QUALIFY ROW_NUMBER() OVER (PARTITION BY txn_id ORDER BY loaded_at DESC, txn_row_id DESC) = 1
),
purchases AS (
    SELECT posting_date,
           currency,
           amount,
           fee_rate,
           fee_amount,
           ROUND(ABS(amount) * fee_rate, 2) AS fee_calc
    FROM latest
    WHERE status = 'posted'
      AND NOT is_deleted
      AND txn_type = 'purchase'
)
SELECT CAST(DATE_TRUNC('month', posting_date) AS DATE)  AS month_start,
       COUNT(*)                                          AS purchases,
       SUM(IFF(currency = 'USD', fee_calc, 0))           AS usd_fees,
       SUM(IFF(currency = 'EUR', fee_calc, 0))           AS eur_fees,
       SUM(IFF(currency = 'GBP', fee_calc, 0))           AS gbp_fees,
       SUM(IFF(currency = 'JPY', fee_calc, 0))           AS jpy_fees,
       SUM(IFF(currency = 'CAD', fee_calc, 0))           AS cad_fees,
       SUM(IFF(currency = 'AUD', fee_calc, 0))           AS aud_fees,
       SUM(IFF(currency = 'CHF', fee_calc, 0))           AS chf_fees,
       SUM(fee_calc)                                     AS all_fees,
       COUNT_IF(fee_calc <> fee_amount)                  AS billed_mismatch,
       COUNT_IF(fee_rate = 0)                            AS zero_rate_purchases,
       COUNT_IF(fee_rate = 0.00125)                      AS rate_0125_purchases
FROM purchases
GROUP BY CAST(DATE_TRUNC('month', posting_date) AS DATE)
ORDER BY month_start
