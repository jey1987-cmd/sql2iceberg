-- DuckDB oracle: segments from boolean flags per member instead of set operators; coverage by a LEFT JOIN anti-pattern.
CREATE TEMP TABLE vc AS
SELECT claim_id, member_id, service_from
FROM (
    SELECT claim_id, arg_max(member_id, (loaded_at, claim_row_id)) AS member_id,
           arg_max(claim_type, (loaded_at, claim_row_id)) AS claim_type,
           arg_max(service_from, (loaded_at, claim_row_id)) AS service_from,
           arg_max(is_deleted, (loaded_at, claim_row_id)) AS is_deleted
    FROM claims GROUP BY claim_id
)
WHERE is_deleted = false AND claim_type = 'original';

CREATE TEMP TABLE cov AS
SELECT vc.claim_id, vc.member_id, count(e.span_id) AS n_spans
FROM vc LEFT JOIN eligibility_spans e
  ON e.member_id = vc.member_id AND vc.service_from >= e.start_date AND vc.service_from <= e.end_date
GROUP BY vc.claim_id, vc.member_id;

CREATE TEMP TABLE mflags AS
SELECT member_id,
       bool_or(n_spans = 0) AS has_uncovered,
       member_id IN (SELECT member_id FROM eligibility_spans) AS has_span
FROM cov GROUP BY member_id;

CREATE TEMP TABLE seg AS
SELECT member_id,
       CASE WHEN NOT has_span THEN 'never_eligible'
            WHEN has_uncovered THEN 'eligible_some_uncovered'
            ELSE 'fully_covered' END AS segment
FROM mflags;

CREATE TEMP TABLE cc AS
SELECT vc.claim_id, vc.member_id, sum(l.paid_amount) AS paid
FROM vc JOIN claim_lines l ON l.claim_id = vc.claim_id
WHERE l.is_deleted = false
GROUP BY 1, 2;

CREATE TEMP TABLE above AS
SELECT seg.segment, count(*) AS n
FROM cc
JOIN seg USING (member_id)
JOIN (SELECT member_id, sum(paid) AS s, count(*) AS c FROM cc GROUP BY member_id) m USING (member_id)
WHERE cc.paid * m.c > m.s
GROUP BY seg.segment;

SELECT seg.segment,
       count(DISTINCT seg.member_id) AS members,
       count(cc.claim_id) AS claims,
       coalesce(sum(cc.paid), 0) AS paid,
       coalesce(max(above.n), 0) AS claims_above_own_average
FROM seg
LEFT JOIN cc ON cc.member_id = seg.member_id
LEFT JOIN above ON above.segment = seg.segment
GROUP BY seg.segment
ORDER BY seg.segment
