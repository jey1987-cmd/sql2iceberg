-- DuckDB oracle: latest row per claim via arg_max, month via year/month arithmetic.
WITH latest AS (
    SELECT claim_id,
           arg_max(claim_type, (loaded_at, claim_row_id)) AS claim_type,
           arg_max(service_from, (loaded_at, claim_row_id)) AS service_from,
           arg_max(paid_amount, (loaded_at, claim_row_id)) AS paid_amount,
           arg_max(is_deleted, (loaded_at, claim_row_id)) AS is_deleted
    FROM claims
    GROUP BY claim_id
)
SELECT make_date(year(service_from), month(service_from), 1) AS service_month,
       count(*) FILTER (WHERE claim_type = 'original') AS originals,
       count(*) FILTER (WHERE claim_type = 'reversal') AS reversals,
       count(*) FILTER (WHERE claim_type = 'adjustment') AS adjustments,
       coalesce(sum(paid_amount) FILTER (WHERE claim_type = 'original'), 0) AS gross_paid,
       coalesce(sum(paid_amount) FILTER (WHERE claim_type = 'reversal'), 0) AS reversed_paid,
       coalesce(sum(paid_amount) FILTER (WHERE claim_type = 'adjustment'), 0) AS adjusted_paid,
       sum(paid_amount) AS net_paid,
       round(100.0 * count(*) FILTER (WHERE claim_type = 'reversal')
             / nullif(count(*) FILTER (WHERE claim_type = 'original'), 0), 1) AS reversal_rate_pct
FROM latest
WHERE is_deleted = false
GROUP BY 1
ORDER BY 1
