-- DuckDB oracle: ranking with row_number in a subquery, month totals from a separate aggregate.
CREATE TEMP TABLE eff AS
SELECT txn_id,
       arg_max(account_id, (loaded_at, txn_row_id)) AS account_id,
       arg_max(merchant_id, (loaded_at, txn_row_id)) AS merchant_id,
       arg_max(posting_date, (loaded_at, txn_row_id)) AS posting_date,
       arg_max(txn_type, (loaded_at, txn_row_id)) AS txn_type,
       arg_max(status, (loaded_at, txn_row_id)) AS status,
       arg_max(is_deleted, (loaded_at, txn_row_id)) AS is_deleted,
       arg_max(amount, (loaded_at, txn_row_id)) AS amount
FROM transactions GROUP BY txn_id;

CREATE TEMP TABLE mm AS
SELECT CAST(date_trunc('month', e.posting_date) AS DATE) AS month_start, e.merchant_id,
       -sum(e.amount) AS net_spend, count(*) AS txns, count(DISTINCT e.account_id) AS accounts
FROM eff e, accounts a
WHERE a.account_id = e.account_id AND e.status = 'posted' AND NOT e.is_deleted
  AND e.merchant_id IS NOT NULL AND a.currency = 'USD' AND e.txn_type IN ('purchase', 'refund', 'reversal')
GROUP BY 1, 2;

SELECT r.month_start, r.merchant_id, trim(m.name) AS merchant, m.category, r.net_spend, r.txns, r.accounts,
       round(100.0 * r.net_spend::DOUBLE / t.total::DOUBLE, 2) AS share_pct
FROM (
    SELECT *, row_number() OVER (PARTITION BY month_start ORDER BY net_spend DESC, merchant_id) AS rn FROM mm
) r
JOIN (SELECT month_start, sum(net_spend) AS total FROM mm GROUP BY month_start) t ON t.month_start = r.month_start
JOIN merchants m ON m.merchant_id = r.merchant_id
WHERE r.rn <= 3
ORDER BY r.month_start, r.net_spend DESC, r.merchant_id
