-- DuckDB oracle: the same logic with explicit joins and FILTER; the rounding probe uses round() on DECIMAL.
WITH lm AS (
    SELECT member_id, arg_max(plan_id, (loaded_at, member_row_id)) AS plan_id FROM members GROUP BY member_id
),
lc AS (
    SELECT claim_id,
           arg_max(member_id, (loaded_at, claim_row_id)) AS member_id,
           arg_max(claim_type, (loaded_at, claim_row_id)) AS claim_type,
           arg_max(is_deleted, (loaded_at, claim_row_id)) AS is_deleted
    FROM claims GROUP BY claim_id
),
x AS (
    SELECT pl.plan_type, l.allowed_amount, l.paid_amount, l.member_coinsurance, l.copay, l.deductible_applied,
           round(l.allowed_amount * l.coinsurance_rate, 2) AS coins_r
    FROM claim_lines l
    JOIN lc c ON c.claim_id = l.claim_id
    JOIN lm m ON m.member_id = c.member_id
    JOIN plans pl ON pl.plan_id = m.plan_id
    WHERE c.is_deleted = false AND l.is_deleted = false AND l.is_denied = false AND c.claim_type != 'reversal'
)
SELECT plan_type,
       count(*) AS lines,
       sum(allowed_amount) AS allowed,
       sum(paid_amount) AS paid,
       sum(member_coinsurance) AS coinsurance_stored,
       sum(coins_r) AS coinsurance_rounded,
       count(*) FILTER (WHERE coins_r != member_coinsurance) AS rounding_mismatch_lines,
       round(sum(paid_amount)::DOUBLE / nullif(sum(allowed_amount)::DOUBLE, 0), 4) AS paid_to_allowed,
       round(sum(member_coinsurance + copay + deductible_applied)::DOUBLE / nullif(sum(allowed_amount)::DOUBLE, 0), 4) AS member_share
FROM x
GROUP BY plan_type
ORDER BY plan_type
