SELECT claim_class,
       count(*) AS claims,
       sum(paid_amount) AS paid,
       round(100 * sum(paid_amount) / nullif(sum(allowed_amount), 0), 2) AS paid_pct_of_allowed
FROM (
    SELECT claim_id,
           arg_max(claim_class, (loaded_at, claim_row_id)) AS claim_class,
           arg_max(status, (loaded_at, claim_row_id)) AS status,
           arg_max(is_deleted, (loaded_at, claim_row_id)) AS is_deleted,
           arg_max(allowed_amount, (loaded_at, claim_row_id)) AS allowed_amount,
           arg_max(paid_amount, (loaded_at, claim_row_id)) AS paid_amount
    FROM claims
    GROUP BY claim_id
) latest
WHERE NOT is_deleted AND status = 'paid'
GROUP BY claim_class
ORDER BY claim_class
