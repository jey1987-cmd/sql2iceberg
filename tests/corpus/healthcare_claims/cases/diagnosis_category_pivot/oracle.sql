-- DuckDB oracle: JSON text read with json_extract / from_json, pivot built with FILTER.
CREATE TEMP TABLE base AS
SELECT claim_id, claim_class, diagnoses_json AS j
FROM (
    SELECT claim_id,
           arg_max(claim_class, (loaded_at, claim_row_id)) AS claim_class,
           arg_max(claim_type, (loaded_at, claim_row_id)) AS claim_type,
           arg_max(diagnoses_json, (loaded_at, claim_row_id)) AS diagnoses_json,
           arg_max(is_deleted, (loaded_at, claim_row_id)) AS is_deleted
    FROM claims GROUP BY claim_id
)
WHERE is_deleted = false AND claim_type = 'original';

CREATE TEMP TABLE dx AS
SELECT claim_id, claim_class, upper(trim(u.code)) AS code, u.type AS dx_type
FROM (
    SELECT claim_id, claim_class,
           unnest(from_json(json_extract(j, '$.diagnoses'), '[{"code":"VARCHAR","type":"VARCHAR"}]')) AS u
    FROM base
);

CREATE TEMP TABLE dxc AS
SELECT dx.claim_id, dx.claim_class, dx.dx_type, coalesce(c.category, 'unmapped') AS category
FROM dx LEFT JOIN dx_categories c ON c.dx_code = dx.code;

SELECT g.claim_class,
       g.claims_with_dx,
       (SELECT count(*) FROM base b WHERE b.claim_class = g.claim_class
          AND (json_extract(b.j, '$.diagnoses') IS NULL OR json_array_length(json_extract(b.j, '$.diagnoses')) = 0)) AS claims_without_dx,
       g.dx_rows, g.primary_dx, g.cardio, g.respiratory, g.endocrine, g.mental, g.musculoskeletal, g.injury, g.unmapped
FROM (
    SELECT claim_class,
           count(DISTINCT claim_id) AS claims_with_dx,
           count(*) AS dx_rows,
           count(*) FILTER (WHERE dx_type = 'primary') AS primary_dx,
           count(DISTINCT claim_id) FILTER (WHERE category = 'cardio') AS cardio,
           count(DISTINCT claim_id) FILTER (WHERE category = 'respiratory') AS respiratory,
           count(DISTINCT claim_id) FILTER (WHERE category = 'endocrine') AS endocrine,
           count(DISTINCT claim_id) FILTER (WHERE category = 'mental') AS mental,
           count(DISTINCT claim_id) FILTER (WHERE category = 'musculoskeletal') AS musculoskeletal,
           count(DISTINCT claim_id) FILTER (WHERE category = 'injury') AS injury,
           count(DISTINCT claim_id) FILTER (WHERE category = 'unmapped') AS unmapped
    FROM dxc GROUP BY claim_class
) g
ORDER BY g.claim_class
