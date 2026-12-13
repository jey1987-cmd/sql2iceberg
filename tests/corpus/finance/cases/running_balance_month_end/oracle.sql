-- DuckDB oracle: running balance with a correlated sum over a (date, id) tuple comparison, not a window frame.
CREATE TEMP TABLE posted AS
SELECT txn_id,
       arg_max(account_id, (loaded_at, txn_row_id)) AS account_id,
       arg_max(posting_date, (loaded_at, txn_row_id)) AS posting_date,
       arg_max(amount, (loaded_at, txn_row_id)) AS amount,
       arg_max(status, (loaded_at, txn_row_id)) AS status,
       arg_max(is_deleted, (loaded_at, txn_row_id)) AS is_deleted
FROM transactions
GROUP BY txn_id;

DELETE FROM posted WHERE status <> 'posted' OR is_deleted;

CREATE TEMP TABLE bal AS
SELECT p.account_id, p.txn_id, p.posting_date,
       CAST(date_trunc('month', p.posting_date) AS DATE) AS month_start,
       a.opening_balance + (SELECT sum(q.amount) FROM posted q
                            WHERE q.account_id = p.account_id
                              AND (q.posting_date, q.txn_id) <= (p.posting_date, p.txn_id)) AS balance
FROM posted p JOIN accounts a ON a.account_id = p.account_id
WHERE p.account_id <= 10;

SELECT account_id, month_start,
       arg_max(balance, (posting_date, txn_id)) AS month_end_balance,
       max(balance) AS month_high,
       min(balance) AS month_low,
       count(*) AS txns_in_month
FROM bal
GROUP BY account_id, month_start
ORDER BY account_id, month_start
