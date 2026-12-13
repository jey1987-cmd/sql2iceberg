-- DuckDB oracle: peer average from group totals (sum - self) / (n - 1), compared in exact DECIMAL arithmetic.
CREATE TEMP TABLE eff AS
SELECT txn_id,
       arg_max(account_id, (loaded_at, txn_row_id)) AS account_id,
       arg_max(amount, (loaded_at, txn_row_id)) AS amount,
       arg_max(is_flagged, (loaded_at, txn_row_id)) AS is_flagged,
       arg_max(status, (loaded_at, txn_row_id)) AS status,
       arg_max(is_deleted, (loaded_at, txn_row_id)) AS is_deleted
FROM transactions GROUP BY txn_id;
DELETE FROM eff WHERE status <> 'posted' OR is_deleted;

CREATE TEMP TABLE flow AS
SELECT a.account_id, a.account_type, a.currency,
       coalesce(sum(-e.amount) FILTER (WHERE e.amount < 0), 0) AS outflow,
       coalesce(sum(e.amount) FILTER (WHERE e.amount > 0), 0) AS inflow,
       bool_or(e.is_flagged) AS has_flag
FROM accounts a JOIN eff e ON e.account_id = a.account_id
GROUP BY a.account_id, a.account_type, a.currency;

CREATE TEMP TABLE peers AS
SELECT *,
       sum(outflow) OVER (PARTITION BY account_type, currency) AS grp_sum,
       count(*) OVER (PARTITION BY account_type, currency) AS grp_n
FROM flow;

CREATE TEMP TABLE marked AS
SELECT p.*,
       (grp_n > 1 AND p.outflow * (grp_n - 1) > 2 * (grp_sum - p.outflow)) AS is_outlier,
       NOT EXISTS (SELECT 1 FROM account_status_history h
                   WHERE h.account_id = p.account_id AND h.is_current AND h.status = 'closed') AS is_open
FROM peers p;

SELECT account_type, currency,
       count(*) AS accounts,
       count(*) FILTER (WHERE is_outlier) AS outliers,
       count(*) FILTER (WHERE is_outlier AND has_flag) AS flagged_outliers,
       count(*) FILTER (WHERE is_outlier AND is_open) AS open_outliers,
       count(*) FILTER (WHERE inflow > outflow) AS net_positive_accounts,
       coalesce(sum(outflow::DOUBLE) FILTER (WHERE is_outlier), 0) AS outlier_outflow,
       sum(outflow::DOUBLE) AS total_outflow
FROM marked
GROUP BY account_type, currency
ORDER BY account_type, currency
