-- DuckDB oracle: the merge outcome written as UPDATE ... FROM plus INSERT, so it does not depend on MERGE support.
CREATE TABLE providers_work AS SELECT * FROM providers;

UPDATE providers_work
SET specialty = u.specialty, network_status = u.network_status, is_active = u.is_active
FROM provider_updates u
WHERE providers_work.provider_id = u.provider_id
  AND (providers_work.specialty IS DISTINCT FROM u.specialty
       OR providers_work.network_status IS DISTINCT FROM u.network_status
       OR providers_work.is_active != u.is_active);

INSERT INTO providers_work
SELECT u.provider_id, 'PRV-' || lpad(u.provider_id::VARCHAR, 5, '0'), NULL, 'New Clinic ' || u.provider_id::VARCHAR,
       u.specialty, 'North', u.is_active, DATE '2025-07-01', u.network_status
FROM provider_updates u
WHERE u.provider_id NOT IN (SELECT provider_id FROM providers);

CREATE TEMP TABLE pp AS
SELECT c.provider_id, sum(l.paid_amount) AS paid
FROM (
    SELECT claim_id, arg_max(provider_id, (loaded_at, claim_row_id)) AS provider_id,
           arg_max(is_deleted, (loaded_at, claim_row_id)) AS is_deleted
    FROM claims GROUP BY claim_id
) c
JOIN claim_lines l ON l.claim_id = c.claim_id
WHERE c.is_deleted = false AND l.is_deleted = false
GROUP BY c.provider_id;

SELECT lower(trim(p.specialty)) AS specialty,
       coalesce(p.network_status, 'unknown') AS network_status,
       count(*) AS providers,
       count(*) FILTER (WHERE p.is_active) AS active_providers,
       count(*) FILTER (WHERE p.joined_on >= DATE '2025-07-01') AS new_providers,
       count(*) FILTER (WHERE p.npi_like IS NULL) AS npi_null,
       count(*) FILTER (WHERE p.npi_like = '') AS npi_blank,
       sum(coalesce(pp.paid, 0)) AS paid
FROM providers_work p
LEFT JOIN pp ON pp.provider_id = p.provider_id
GROUP BY 1, 2
ORDER BY 1, 2
