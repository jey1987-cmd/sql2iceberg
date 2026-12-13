-- SCD2 as-of join: which status did the account have when each posted transaction was booked,
-- which status came before it, and how long the account had been in that status.
WITH latest AS (
    SELECT txn_id, account_id, txn_type, posting_date, amount, status, is_deleted
    FROM transactions
    QUALIFY ROW_NUMBER() OVER (PARTITION BY txn_id ORDER BY loaded_at DESC, txn_row_id DESC) = 1
),
posted AS (
    SELECT txn_id, account_id, txn_type, posting_date, amount
    FROM latest
    WHERE status = 'posted'
      AND NOT is_deleted
),
history AS (
    SELECT account_id,
           status,
           valid_from,
           valid_to,
           LAG(status) OVER (PARTITION BY account_id ORDER BY valid_from) AS prior_status
    FROM account_status_history
),
status_at AS (
    SELECT p.txn_id,
           p.account_id,
           p.txn_type,
           p.posting_date,
           p.amount,
           h.status                            AS account_status,
           COALESCE(h.prior_status, 'none')    AS prior_status,
           DATEDIFF('day', h.valid_from, p.posting_date) AS days_in_status
    FROM posted p
    JOIN history h
      ON h.account_id = p.account_id
     AND p.posting_date BETWEEN h.valid_from AND h.valid_to
),
bucketed AS (
    SELECT txn_id,
           account_id,
           txn_type,
           posting_date,
           amount,
           account_status,
           prior_status,
           CASE
               WHEN days_in_status = 0  THEN '0_same_day'
               WHEN days_in_status <= 7 THEN '1_first_week'
               WHEN days_in_status <= 30 THEN '2_first_month'
               ELSE '3_later'
           END AS bucket
    FROM status_at
)
SELECT account_status,
       prior_status,
       bucket,
       COUNT(*)                          AS txns,
       COUNT(DISTINCT account_id)        AS accounts,
       SUM(amount)                       AS net_amount,
       SUM(IFF(amount < 0, -amount, 0))  AS outflow,
       COUNT_IF(txn_type = 'purchase')   AS purchases,
       MIN(posting_date)                 AS first_posting,
       MAX(posting_date)                 AS last_posting
FROM bucketed
GROUP BY account_status, prior_status, bucket
ORDER BY account_status, prior_status, bucket
