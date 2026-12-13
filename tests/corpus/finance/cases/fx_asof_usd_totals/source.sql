-- Convert posted transactions to USD with the latest FX rate on or before the posting date (as-of join),
-- then total per month and currency. Weekends and missing days fall back to the previous available rate.
WITH latest AS (
    SELECT txn_id, account_id, posting_date, currency, amount, status, is_deleted
    FROM transactions
    QUALIFY ROW_NUMBER() OVER (PARTITION BY txn_id ORDER BY loaded_at DESC, txn_row_id DESC) = 1
),
eff AS (
    SELECT txn_id, account_id, posting_date, currency, amount
    FROM latest
    WHERE status = 'posted'
      AND NOT is_deleted
),
rated AS (
    SELECT e.txn_id,
           e.currency,
           e.posting_date,
           e.amount,
           r.rate,
           r.rate_date
    FROM eff e
    LEFT JOIN fx_rates r
           ON r.from_ccy = e.currency
          AND r.to_ccy = 'USD'
          AND r.rate_date <= e.posting_date
    QUALIFY ROW_NUMBER() OVER (PARTITION BY e.txn_id ORDER BY r.rate_date DESC NULLS LAST) = 1
),
converted AS (
    SELECT txn_id,
           currency,
           posting_date,
           amount,
           IFF(currency = 'USD', CAST(1 AS DECIMAL(18, 6)), rate)             AS usd_rate,
           IFF(currency = 'USD', 0, DATEDIFF('day', rate_date, posting_date)) AS rate_age_days
    FROM rated
),
usd AS (
    SELECT txn_id,
           currency,
           posting_date,
           amount,
           usd_rate,
           rate_age_days,
           ROUND(amount * usd_rate, 2) AS amount_usd
    FROM converted
)
SELECT CAST(DATE_TRUNC('month', posting_date) AS DATE)  AS month_start,
       currency,
       COUNT(*)                                          AS txns,
       SUM(amount)                                       AS local_total,
       SUM(amount_usd)                                   AS usd_total,
       MAX(rate_age_days)                                AS max_rate_age_days,
       COUNT_IF(rate_age_days >= 3)                      AS stale_rate_txns,
       COUNT_IF(usd_rate IS NULL)                        AS missing_rate_txns,
       AVG(CAST(usd_rate AS DOUBLE))                     AS avg_rate
FROM usd
GROUP BY CAST(DATE_TRUNC('month', posting_date) AS DATE), currency
ORDER BY month_start, currency
