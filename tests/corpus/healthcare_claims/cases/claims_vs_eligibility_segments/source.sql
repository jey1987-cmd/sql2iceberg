-- Members with claims, split into segments by whether the service date falls inside their eligibility spans.
-- Uses EXCEPT / INTERSECT / UNION ALL, a correlated NOT EXISTS with a range predicate, and correlated scalar subqueries.
WITH latest_claim AS (
    SELECT claim_id,
           member_id,
           claim_type,
           service_from,
           is_deleted
    FROM claims
    QUALIFY ROW_NUMBER() OVER (PARTITION BY claim_id ORDER BY loaded_at DESC, claim_row_id DESC) = 1
),
valid_claims AS (
    SELECT claim_id, member_id, service_from
    FROM latest_claim
    WHERE NOT is_deleted
      AND claim_type = 'original'
),
claim_members AS (
    SELECT DISTINCT member_id FROM valid_claims
),
elig_members AS (
    SELECT DISTINCT member_id FROM eligibility_spans
),
uncovered AS (
    SELECT c.claim_id,
           c.member_id
    FROM valid_claims c
    WHERE NOT EXISTS (
        SELECT 1
        FROM eligibility_spans e
        WHERE e.member_id = c.member_id
          AND c.service_from BETWEEN e.start_date AND e.end_date
    )
),
uncovered_members AS (
    SELECT DISTINCT member_id FROM uncovered
),
segments AS (
    SELECT member_id, 'never_eligible' AS segment
    FROM (SELECT member_id FROM claim_members EXCEPT SELECT member_id FROM elig_members)
    UNION ALL
    SELECT member_id, 'eligible_some_uncovered' AS segment
    FROM (SELECT member_id FROM uncovered_members INTERSECT SELECT member_id FROM elig_members)
    UNION ALL
    SELECT member_id, 'fully_covered' AS segment
    FROM (SELECT member_id FROM claim_members EXCEPT SELECT member_id FROM uncovered_members)
),
claim_cost AS (
    SELECT c.claim_id,
           c.member_id,
           SUM(l.paid_amount) AS paid
    FROM valid_claims c
    JOIN claim_lines l ON l.claim_id = c.claim_id
    WHERE NOT l.is_deleted
    GROUP BY c.claim_id, c.member_id
),
above_own_average AS (
    SELECT s.segment,
           COUNT(*) AS claims_above_own_average
    FROM segments s
    JOIN claim_cost k ON k.member_id = s.member_id
    WHERE k.paid * (SELECT COUNT(*) FROM claim_cost x WHERE x.member_id = k.member_id)
          > (SELECT SUM(x.paid) FROM claim_cost x WHERE x.member_id = k.member_id)
    GROUP BY s.segment
)
SELECT s.segment,
       COUNT(DISTINCT s.member_id)               AS members,
       COUNT(k.claim_id)                         AS claims,
       COALESCE(SUM(k.paid), 0)                  AS paid,
       COALESCE(MAX(a.claims_above_own_average), 0) AS claims_above_own_average
FROM segments s
LEFT JOIN claim_cost k ON k.member_id = s.member_id
LEFT JOIN above_own_average a ON a.segment = s.segment
GROUP BY s.segment
ORDER BY s.segment
