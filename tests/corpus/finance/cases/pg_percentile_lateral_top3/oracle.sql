-- DuckDB oracle: no LATERAL; the top three come from a ranked CTE joined back.
WITH latest AS (
    SELECT txn_id,
           arg_max(account_id, (loaded_at, txn_row_id)) AS account_id,
           arg_max(status, (loaded_at, txn_row_id))     AS status,
           arg_max(amount, (loaded_at, txn_row_id))     AS amount,
           arg_max(is_deleted, (loaded_at, txn_row_id)) AS is_deleted
    FROM transactions
    GROUP BY txn_id
),
live AS (SELECT txn_id, account_id, amount FROM latest WHERE NOT is_deleted AND status = 'posted'),
medians AS (
    SELECT account_id, count(*) AS n, quantile_cont(CAST(amount AS DOUBLE), 0.5) AS median_amount
    FROM live GROUP BY account_id HAVING count(*) >= 15
),
ranked AS (
    SELECT account_id, txn_id, amount, row_number() OVER (PARTITION BY account_id ORDER BY amount DESC, txn_id) AS rank_no
    FROM live
)
SELECT a.account_id, a.account_type, m.n, m.median_amount, r.rank_no, r.txn_id, r.amount
FROM medians m
JOIN accounts a ON a.account_id = m.account_id
JOIN ranked r ON r.account_id = m.account_id AND r.rank_no <= 3
ORDER BY a.account_id, r.rank_no
