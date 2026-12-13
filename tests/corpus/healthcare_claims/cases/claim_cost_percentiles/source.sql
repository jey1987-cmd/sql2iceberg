-- Claim cost distribution per claim class: median and 95th percentile of paid per original claim,
-- and how much of the total paid sits in the claims above the 95th percentile.
-- The comparisons carry a 1e-6 margin so a claim equal to an interpolated percentile is treated the same by every engine.
WITH latest_claim AS (
    SELECT claim_id,
           claim_class,
           claim_type,
           is_deleted
    FROM claims
    QUALIFY ROW_NUMBER() OVER (PARTITION BY claim_id ORDER BY loaded_at DESC, claim_row_id DESC) = 1
),
claim_net AS (
    SELECT c.claim_id,
           c.claim_class,
           SUM(l.paid_amount) AS paid
    FROM latest_claim c
    JOIN claim_lines l ON l.claim_id = c.claim_id
    WHERE NOT c.is_deleted
      AND NOT l.is_deleted
      AND c.claim_type = 'original'
    GROUP BY c.claim_id, c.claim_class
    HAVING SUM(l.paid_amount) > 0
),
pct AS (
    SELECT claim_class,
           COUNT(*)                                                           AS claims,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY CAST(paid AS DOUBLE))  AS p50,
           PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY CAST(paid AS DOUBLE))  AS p95,
           MAX(paid)                                                          AS max_paid,
           SUM(paid)                                                          AS total_paid
    FROM claim_net
    GROUP BY claim_class
),
outliers AS (
    SELECT n.claim_class,
           COUNT_IF(CAST(n.paid AS DOUBLE) > p.p95 + 0.000001)                AS claims_above_p95,
           SUM(IFF(CAST(n.paid AS DOUBLE) > p.p95 + 0.000001, n.paid, 0))     AS paid_above_p95,
           COUNT_IF(CAST(n.paid AS DOUBLE) <= p.p50 + 0.000001)               AS claims_at_or_below_median
    FROM claim_net n
    JOIN pct p ON p.claim_class = n.claim_class
    GROUP BY n.claim_class
)
SELECT p.claim_class,
       p.claims,
       p.p50,
       p.p95,
       p.max_paid,
       p.total_paid,
       o.claims_above_p95,
       o.paid_above_p95,
       o.claims_at_or_below_median,
       ROUND(100.0 * CAST(o.paid_above_p95 AS DOUBLE) / NULLIF(CAST(p.total_paid AS DOUBLE), 0), 1) AS share_above_p95_pct
FROM pct p
JOIN outliers o ON o.claim_class = p.claim_class
ORDER BY p.claim_class
