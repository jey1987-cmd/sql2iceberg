-- DuckDB oracle: latest row per txn_id via arg_max, JSON read with json_extract_string.
SELECT txn_type,
       status,
       count(*) AS txns,
       count(*) FILTER (WHERE is_deleted) AS soft_deleted,
       count(*) FILTER (WHERE reference_code IS NULL) AS ref_null,
       count(*) FILTER (WHERE reference_code = '') AS ref_empty,
       count(*) FILTER (WHERE json_extract_string(metadata_json, '$.batch_ref') IS NOT NULL) AS with_batch_ref,
       count(*) FILTER (WHERE json_extract_string(metadata_json, '$.device.os') = 'ios') AS ios_txns,
       count(*) FILTER (WHERE amount = 0) AS zero_amounts,
       count(*) FILTER (WHERE amount < 0) AS negative_amounts,
       coalesce(sum(amount) FILTER (WHERE NOT is_deleted), 0) AS live_amount,
       min(posting_date) AS first_posting,
       max(posting_date) AS last_posting
FROM (
    SELECT txn_id,
           arg_max(txn_type, (loaded_at, txn_row_id)) AS txn_type,
           arg_max(status, (loaded_at, txn_row_id)) AS status,
           arg_max(is_deleted, (loaded_at, txn_row_id)) AS is_deleted,
           arg_max(reference_code, (loaded_at, txn_row_id)) AS reference_code,
           arg_max(metadata_json, (loaded_at, txn_row_id)) AS metadata_json,
           arg_max(amount, (loaded_at, txn_row_id)) AS amount,
           arg_max(posting_date, (loaded_at, txn_row_id)) AS posting_date
    FROM transactions
    GROUP BY txn_id
) latest
GROUP BY txn_type, status
ORDER BY txn_type, status
