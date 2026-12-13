-- Incremental load of corrections into a working copy of the posted transactions.
-- void = delete the row, adjust = update the amount (or insert it if it is not in the copy), new = insert.
CREATE OR REPLACE TABLE txn_work AS
WITH latest AS (
    SELECT txn_id, account_id, posting_date, amount, status, is_deleted
    FROM transactions
    QUALIFY ROW_NUMBER() OVER (PARTITION BY txn_id ORDER BY loaded_at DESC, txn_row_id DESC) = 1
)
SELECT txn_id, account_id, posting_date, amount, status
FROM latest
WHERE status = 'posted'
  AND NOT is_deleted;

MERGE INTO txn_work t
USING txn_corrections s
   ON t.txn_id = s.txn_id
WHEN MATCHED AND s.action = 'void' THEN DELETE
WHEN MATCHED AND s.action = 'adjust' THEN UPDATE SET
    amount = s.new_amount,
    status = 'adjusted'
WHEN NOT MATCHED AND s.action IN ('adjust', 'new') THEN INSERT (txn_id, account_id, posting_date, amount, status)
    VALUES (s.txn_id, s.account_id, s.posting_date, s.new_amount, 'inserted');

SELECT status,
       COUNT(*)                     AS txns,
       COUNT(DISTINCT account_id)   AS accounts,
       SUM(amount)                  AS net_amount,
       SUM(IFF(amount < 0, 1, 0))   AS negative_txns,
       MIN(posting_date)            AS first_posting,
       MAX(posting_date)            AS last_posting
FROM txn_work
GROUP BY status
ORDER BY status
