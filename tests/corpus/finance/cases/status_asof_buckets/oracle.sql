-- DuckDB oracle: the previous status is found by joining the period that ends the day before, not with LAG.
CREATE TEMP TABLE posted AS
SELECT txn_id,
       arg_max(account_id, (loaded_at, txn_row_id)) AS account_id,
       arg_max(txn_type, (loaded_at, txn_row_id)) AS txn_type,
       arg_max(posting_date, (loaded_at, txn_row_id)) AS posting_date,
       arg_max(amount, (loaded_at, txn_row_id)) AS amount,
       arg_max(status, (loaded_at, txn_row_id)) AS status,
       arg_max(is_deleted, (loaded_at, txn_row_id)) AS is_deleted
FROM transactions GROUP BY txn_id;

CREATE TEMP TABLE joined AS
SELECT p.account_id, p.txn_type, p.posting_date, p.amount,
       h.status AS account_status,
       coalesce(prev.status, 'none') AS prior_status,
       p.posting_date - h.valid_from AS days_in_status
FROM posted p
JOIN account_status_history h
  ON h.account_id = p.account_id AND h.valid_from <= p.posting_date AND p.posting_date <= h.valid_to
LEFT JOIN account_status_history prev
  ON prev.account_id = h.account_id AND prev.valid_to = h.valid_from - INTERVAL 1 DAY
WHERE p.status = 'posted' AND p.is_deleted = false;

SELECT account_status, prior_status,
       CASE WHEN days_in_status = 0 THEN '0_same_day'
            WHEN days_in_status <= 7 THEN '1_first_week'
            WHEN days_in_status <= 30 THEN '2_first_month'
            ELSE '3_later' END AS bucket,
       count(*) AS txns,
       count(DISTINCT account_id) AS accounts,
       sum(amount) AS net_amount,
       coalesce(sum(-amount) FILTER (WHERE amount < 0), 0) AS outflow,
       count(*) FILTER (WHERE txn_type = 'purchase') AS purchases,
       min(posting_date) AS first_posting,
       max(posting_date) AS last_posting
FROM joined
GROUP BY account_status, prior_status, bucket
ORDER BY account_status, prior_status, bucket
