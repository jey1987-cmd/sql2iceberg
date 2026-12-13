-- Allowed versus paid by plan type, plus a probe of coinsurance rounding.
-- member_coinsurance was stored rounded half-to-even; ROUND() rounds half away from zero, so half-cent ties differ.
WITH latest_member AS (
    SELECT member_id,
           plan_id
    FROM members
    QUALIFY ROW_NUMBER() OVER (PARTITION BY member_id ORDER BY loaded_at DESC, member_row_id DESC) = 1
),
latest_claim AS (
    SELECT claim_id,
           member_id,
           claim_type,
           is_deleted
    FROM claims
    QUALIFY ROW_NUMBER() OVER (PARTITION BY claim_id ORDER BY loaded_at DESC, claim_row_id DESC) = 1
),
line_calc AS (
    SELECT pl.plan_type,
           l.allowed_amount,
           l.paid_amount,
           l.member_coinsurance,
           l.copay,
           l.deductible_applied,
           ROUND(l.allowed_amount * l.coinsurance_rate, 2) AS coinsurance_rounded
    FROM latest_claim c
    JOIN claim_lines l   ON l.claim_id = c.claim_id
    JOIN latest_member m ON m.member_id = c.member_id
    JOIN plans pl        ON pl.plan_id = m.plan_id
    WHERE NOT c.is_deleted
      AND NOT l.is_deleted
      AND NOT l.is_denied
      AND c.claim_type <> 'reversal'
)
SELECT plan_type,
       COUNT(*)                                                    AS lines,
       SUM(allowed_amount)                                         AS allowed,
       SUM(paid_amount)                                            AS paid,
       SUM(member_coinsurance)                                     AS coinsurance_stored,
       SUM(coinsurance_rounded)                                    AS coinsurance_rounded,
       COUNT_IF(coinsurance_rounded <> member_coinsurance)         AS rounding_mismatch_lines,
       ROUND(CAST(SUM(paid_amount) AS DOUBLE)
             / NULLIF(CAST(SUM(allowed_amount) AS DOUBLE), 0), 4)  AS paid_to_allowed,
       ROUND(CAST(SUM(member_coinsurance + copay + deductible_applied) AS DOUBLE)
             / NULLIF(CAST(SUM(allowed_amount) AS DOUBLE), 0), 4)  AS member_share
FROM line_calc
GROUP BY plan_type
ORDER BY plan_type
