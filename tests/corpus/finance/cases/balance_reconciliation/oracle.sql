-- DuckDB oracle: the expected balance of each account-day is a direct sum of posted transactions up to that day
-- (no window frame, no set operators); the comparison uses joins and anti-joins.
CREATE TEMP TABLE eff AS
SELECT txn_id,
       arg_max(account_id, (loaded_at, txn_row_id)) AS account_id,
       arg_max(posting_date, (loaded_at, txn_row_id)) AS posting_date,
       arg_max(amount, (loaded_at, txn_row_id)) AS amount,
       arg_max(status, (loaded_at, txn_row_id)) AS status,
       arg_max(is_deleted, (loaded_at, txn_row_id)) AS is_deleted
FROM transactions GROUP BY txn_id;
DELETE FROM eff WHERE status <> 'posted' OR is_deleted;

CREATE TEMP TABLE calc AS
SELECT s.account_id, CAST(g AS DATE) AS balance_date,
       a.opening_balance + coalesce((SELECT sum(e.amount) FROM eff e
                                     WHERE e.account_id = s.account_id AND e.posting_date <= CAST(g AS DATE)), 0) AS closing_balance
FROM (SELECT DISTINCT account_id FROM balances) s
JOIN accounts a ON a.account_id = s.account_id
CROSS JOIN generate_series(DATE '2025-05-01', DATE '2025-06-30', INTERVAL 1 DAY) t(g);

CREATE TEMP TABLE snap AS
SELECT account_id, balance_date, arg_max(closing_balance, (loaded_at, balance_row_id)) AS closing_balance
FROM balances GROUP BY account_id, balance_date;

SELECT 'differs' AS category,
       count(*) AS row_count,
       count(DISTINCT s.account_id) AS accounts,
       coalesce(sum(abs(s.closing_balance - c.closing_balance)), 0) AS total_abs_diff,
       coalesce(max(abs(s.closing_balance - c.closing_balance)), 0) AS max_abs_diff
FROM snap s JOIN calc c USING (account_id, balance_date)
WHERE s.closing_balance <> c.closing_balance
UNION ALL
SELECT 'matched', count(*), count(DISTINCT s.account_id), 0::DECIMAL(18, 2), 0::DECIMAL(18, 2)
FROM snap s JOIN calc c USING (account_id, balance_date)
WHERE s.closing_balance = c.closing_balance
UNION ALL
SELECT 'missing_snapshot', count(*), count(DISTINCT c.account_id), 0::DECIMAL(18, 2), 0::DECIMAL(18, 2)
FROM calc c
WHERE NOT EXISTS (SELECT 1 FROM snap s WHERE s.account_id = c.account_id AND s.balance_date = c.balance_date)
ORDER BY category
