WITH latest AS (
    SELECT claim_id,
           arg_max(member_id, (loaded_at, claim_row_id)) AS member_id,
           arg_max(claim_class, (loaded_at, claim_row_id)) AS claim_class,
           arg_max(paid_amount, (loaded_at, claim_row_id)) AS paid_amount,
           arg_max(status, (loaded_at, claim_row_id)) AS status,
           arg_max(is_deleted, (loaded_at, claim_row_id)) AS is_deleted
    FROM claims
    GROUP BY claim_id
)
SELECT claim_id, member_id, claim_class, paid_amount
FROM latest
WHERE NOT is_deleted AND status = 'paid'
ORDER BY paid_amount DESC NULLS LAST, claim_id
LIMIT 10
