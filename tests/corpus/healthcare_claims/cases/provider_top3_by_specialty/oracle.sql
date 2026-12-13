-- DuckDB oracle: latest claim per id through a window in a subquery; ranking in an outer query.
SELECT specialty, provider_id, provider_code, npi_state, paid, claims, provider_rank
FROM (
    SELECT lower(trim(p.specialty)) AS specialty, p.provider_id, p.provider_code,
           CASE WHEN p.npi_like IS NULL THEN 'missing' WHEN trim(p.npi_like) = '' THEN 'blank' ELSE 'present' END AS npi_state,
           pp.paid, pp.claims,
           row_number() OVER (PARTITION BY lower(trim(p.specialty)) ORDER BY pp.paid DESC, p.provider_id) AS provider_rank
    FROM providers p
    JOIN (
        SELECT c.provider_id, sum(l.paid_amount) AS paid, count(DISTINCT c.claim_id) AS claims
        FROM (
            SELECT claim_id, provider_id, is_deleted,
                   row_number() OVER (PARTITION BY claim_id ORDER BY loaded_at DESC, claim_row_id DESC) AS rn
            FROM claims
        ) c
        JOIN claim_lines l ON l.claim_id = c.claim_id
        WHERE c.rn = 1 AND c.is_deleted = false AND l.is_deleted = false
        GROUP BY c.provider_id
    ) pp ON pp.provider_id = p.provider_id
) ranked
WHERE provider_rank <= 3
ORDER BY specialty, provider_rank
