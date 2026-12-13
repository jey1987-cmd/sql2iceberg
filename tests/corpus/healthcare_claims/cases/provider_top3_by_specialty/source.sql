-- Top 3 providers per specialty by net paid (reversals included), with the state of the NPI-like id.
-- Specialty text is padded and mixed case, so it is normalised with LOWER(TRIM(...)).
WITH latest_claim AS (
    SELECT claim_id,
           provider_id,
           is_deleted
    FROM claims
    QUALIFY ROW_NUMBER() OVER (PARTITION BY claim_id ORDER BY loaded_at DESC, claim_row_id DESC) = 1
),
provider_paid AS (
    SELECT c.provider_id,
           SUM(l.paid_amount)         AS paid,
           COUNT(DISTINCT c.claim_id) AS claims
    FROM latest_claim c
    JOIN claim_lines l ON l.claim_id = c.claim_id
    WHERE NOT c.is_deleted
      AND NOT l.is_deleted
    GROUP BY c.provider_id
)
SELECT LOWER(TRIM(p.specialty)) AS specialty,
       p.provider_id,
       p.provider_code,
       CASE WHEN p.npi_like IS NULL THEN 'missing'
            WHEN TRIM(p.npi_like) = '' THEN 'blank'
            ELSE 'present' END   AS npi_state,
       pp.paid,
       pp.claims,
       ROW_NUMBER() OVER (PARTITION BY LOWER(TRIM(p.specialty)) ORDER BY pp.paid DESC, p.provider_id) AS provider_rank
FROM providers p
JOIN provider_paid pp ON pp.provider_id = p.provider_id
QUALIFY ROW_NUMBER() OVER (PARTITION BY LOWER(TRIM(p.specialty)) ORDER BY pp.paid DESC, p.provider_id) <= 3
ORDER BY specialty, provider_rank
