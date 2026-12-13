-- DuckDB oracle: month spine from generate_series (not dim_date), membership by EXISTS per member and month.
CREATE TEMP TABLE sp AS
SELECT CAST(g AS DATE) AS ms, CAST(g + INTERVAL 1 MONTH - INTERVAL 1 DAY AS DATE) AS me
FROM generate_series(DATE '2024-01-01', DATE '2025-06-01', INTERVAL 1 MONTH) t(g);

CREATE TEMP TABLE mm AS
SELECT sp.ms, count(*) AS member_months
FROM sp, (SELECT DISTINCT member_id FROM eligibility_spans) u
WHERE EXISTS (SELECT 1 FROM eligibility_spans e
              WHERE e.member_id = u.member_id AND e.start_date <= sp.me AND e.end_date >= sp.ms)
GROUP BY sp.ms;

CREATE TEMP TABLE cp AS
SELECT make_date(year(c.service_from), month(c.service_from), 1) AS ms, c.claim_class, sum(l.paid_amount) AS paid
FROM (
    SELECT claim_id, arg_max(claim_class, (loaded_at, claim_row_id)) AS claim_class,
           arg_max(service_from, (loaded_at, claim_row_id)) AS service_from,
           arg_max(is_deleted, (loaded_at, claim_row_id)) AS is_deleted
    FROM claims GROUP BY claim_id
) c
JOIN claim_lines l ON l.claim_id = c.claim_id
WHERE c.is_deleted = false AND l.is_deleted = false
GROUP BY 1, 2;

SELECT mm.ms AS month_start,
       mm.member_months,
       coalesce((SELECT sum(paid) FROM cp WHERE cp.ms = mm.ms), 0) AS paid,
       coalesce((SELECT sum(paid) FROM cp WHERE cp.ms = mm.ms AND claim_class = 'inpatient'), 0) AS inpatient_paid,
       coalesce((SELECT sum(paid) FROM cp WHERE cp.ms = mm.ms AND claim_class = 'professional'), 0) AS professional_paid,
       round(coalesce((SELECT sum(paid) FROM cp WHERE cp.ms = mm.ms), 0)::DOUBLE / nullif(mm.member_months, 0), 2) AS pmpm
FROM mm
ORDER BY mm.ms
