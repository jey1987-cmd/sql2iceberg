-- Profile the transaction landing table after keeping the latest row per txn_id.
-- Counts NULL versus empty-string references and reads nested JSON keys from the metadata text.
WITH latest AS (
    SELECT *
    FROM transactions
    QUALIFY ROW_NUMBER() OVER (PARTITION BY txn_id ORDER BY loaded_at DESC, txn_row_id DESC) = 1
)
SELECT txn_type,
       status,
       COUNT(*)                                                           AS txns,
       COUNT_IF(is_deleted)                                               AS soft_deleted,
       COUNT_IF(reference_code IS NULL)                                   AS ref_null,
       COUNT_IF(reference_code = '')                                      AS ref_empty,
       COUNT_IF(PARSE_JSON(metadata_json):batch_ref::STRING IS NOT NULL)  AS with_batch_ref,
       COUNT_IF(PARSE_JSON(metadata_json):device.os::STRING = 'ios')      AS ios_txns,
       COUNT_IF(amount = 0)                                               AS zero_amounts,
       COUNT_IF(amount < 0)                                               AS negative_amounts,
       SUM(IFF(is_deleted, 0, amount))                                    AS live_amount,
       MIN(posting_date)                                                  AS first_posting,
       MAX(posting_date)                                                  AS last_posting
FROM latest
GROUP BY txn_type, status
ORDER BY txn_type, status
