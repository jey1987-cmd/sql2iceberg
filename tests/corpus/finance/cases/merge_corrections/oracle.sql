-- DuckDB oracle: the MERGE outcome written as DELETE + UPDATE + INSERT against a snapshot of the starting table.
CREATE TABLE txn_work AS
SELECT txn_id,
       arg_max(account_id, (loaded_at, txn_row_id)) AS account_id,
       arg_max(posting_date, (loaded_at, txn_row_id)) AS posting_date,
       arg_max(amount, (loaded_at, txn_row_id)) AS amount,
       arg_max(status, (loaded_at, txn_row_id)) AS status,
       arg_max(is_deleted, (loaded_at, txn_row_id)) AS is_deleted
FROM transactions GROUP BY txn_id;
DELETE FROM txn_work WHERE status <> 'posted' OR is_deleted;
ALTER TABLE txn_work DROP COLUMN is_deleted;

CREATE TEMP TABLE start_ids AS SELECT txn_id FROM txn_work;

DELETE FROM txn_work WHERE txn_id IN (SELECT txn_id FROM txn_corrections WHERE action = 'void');

UPDATE txn_work
SET amount = c.new_amount, status = 'adjusted'
FROM txn_corrections c
WHERE c.txn_id = txn_work.txn_id AND c.action = 'adjust';

INSERT INTO txn_work
SELECT txn_id, account_id, posting_date, new_amount, 'inserted'
FROM txn_corrections
WHERE action IN ('adjust', 'new') AND txn_id NOT IN (SELECT txn_id FROM start_ids);

SELECT status,
       count(*) AS txns,
       count(DISTINCT account_id) AS accounts,
       sum(amount) AS net_amount,
       count(*) FILTER (WHERE amount < 0) AS negative_txns,
       min(posting_date) AS first_posting,
       max(posting_date) AS last_posting
FROM txn_work
GROUP BY status
ORDER BY status
