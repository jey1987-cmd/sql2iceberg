-- DuckDB oracle: the 30-day window is a self-join on a date range (day-30+1 .. day), not a ROWS frame.
CREATE TEMP TABLE eff AS
SELECT txn_id,
       arg_max(account_id, (loaded_at, txn_row_id)) AS account_id,
       arg_max(posting_date, (loaded_at, txn_row_id)) AS posting_date,
       arg_max(amount, (loaded_at, txn_row_id)) AS amount,
       arg_max(status, (loaded_at, txn_row_id)) AS status,
       arg_max(is_deleted, (loaded_at, txn_row_id)) AS is_deleted
FROM transactions GROUP BY txn_id;
DELETE FROM eff WHERE status <> 'posted' OR is_deleted;

CREATE TEMP TABLE daily AS
SELECT account_id, posting_date, sum(CASE WHEN amount < 0 THEN -amount ELSE 0 END) AS outflow, count(*) AS txns
FROM eff WHERE account_id <= 8 GROUP BY account_id, posting_date;

CREATE TEMP TABLE days AS
SELECT a.account_id, a.opening_balance, CAST(g AS DATE) AS d,
       coalesce(dd.outflow, 0) AS outflow, coalesce(dd.txns, 0) AS txns
FROM accounts a
CROSS JOIN generate_series(DATE '2024-01-01', DATE '2025-06-30', INTERVAL 1 DAY) t(g)
LEFT JOIN daily dd ON dd.account_id = a.account_id AND dd.posting_date = CAST(g AS DATE)
WHERE a.account_id <= 8;

CREATE TEMP TABLE roll AS
SELECT x.account_id, x.opening_balance, x.d, x.outflow, x.txns,
       (SELECT sum(y.outflow) FROM days y WHERE y.account_id = x.account_id AND y.d BETWEEN x.d - 29 AND x.d) AS out_30d,
       (SELECT count(*) FROM days y WHERE y.account_id = x.account_id AND y.d BETWEEN x.d - 29 AND x.d) AS window_days,
       (x.d + 1) = CAST(date_trunc('month', x.d + 1) AS DATE) AS is_month_end
FROM days x;

SELECT account_id,
       CAST(date_trunc('month', d) AS DATE) AS month_start,
       sum(outflow) AS month_outflow,
       max(out_30d) AS peak_30d,
       max(out_30d) FILTER (WHERE is_month_end) AS month_end_30d,
       count(*) FILTER (WHERE out_30d > opening_balance * 0.1) AS high_days,
       count(*) FILTER (WHERE txns = 0) AS idle_days,
       min(window_days) AS min_window_days
FROM roll
GROUP BY 1, 2
ORDER BY 1, 2
