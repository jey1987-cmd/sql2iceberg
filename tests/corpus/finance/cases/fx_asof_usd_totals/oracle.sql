-- DuckDB oracle: DuckDB's ASOF JOIN finds the latest rate on or before the posting date.
CREATE TEMP TABLE eff AS
SELECT txn_id,
       arg_max(currency, (loaded_at, txn_row_id)) AS currency,
       arg_max(posting_date, (loaded_at, txn_row_id)) AS posting_date,
       arg_max(amount, (loaded_at, txn_row_id)) AS amount,
       arg_max(status, (loaded_at, txn_row_id)) AS status,
       arg_max(is_deleted, (loaded_at, txn_row_id)) AS is_deleted
FROM transactions GROUP BY txn_id;

CREATE TEMP TABLE usd_rates AS SELECT from_ccy, rate_date, rate FROM fx_rates WHERE to_ccy = 'USD';

CREATE TEMP TABLE conv AS
SELECT e.txn_id, e.currency, e.posting_date, e.amount,
       CASE WHEN e.currency = 'USD' THEN 1.000000::DECIMAL(18, 6) ELSE r.rate END AS usd_rate,
       CASE WHEN e.currency = 'USD' THEN 0 ELSE e.posting_date - r.rate_date END AS age
FROM (SELECT * FROM eff WHERE status = 'posted' AND is_deleted = false) e
ASOF LEFT JOIN usd_rates r ON e.currency = r.from_ccy AND e.posting_date >= r.rate_date;

SELECT CAST(date_trunc('month', posting_date) AS DATE) AS month_start,
       currency,
       count(*) AS txns,
       sum(amount) AS local_total,
       sum(round(amount * usd_rate, 2)) AS usd_total,
       max(age) AS max_rate_age_days,
       count(*) FILTER (WHERE age >= 3) AS stale_rate_txns,
       count(*) FILTER (WHERE usd_rate IS NULL) AS missing_rate_txns,
       avg(usd_rate::DOUBLE) AS avg_rate
FROM conv
GROUP BY 1, 2
ORDER BY 1, 2
