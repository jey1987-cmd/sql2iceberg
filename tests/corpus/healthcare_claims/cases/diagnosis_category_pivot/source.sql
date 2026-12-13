-- Explode the diagnoses JSON array of each original claim and pivot claim counts by diagnosis category.
-- Claims with no 'diagnoses' key or an empty array have no rows after FLATTEN and are counted separately.
-- Codes are padded or lower case in places, so they are normalised; unknown codes fall into 'unmapped'.
WITH latest_claim AS (
    SELECT claim_id,
           claim_class,
           claim_type,
           diagnoses_json,
           is_deleted
    FROM claims
    QUALIFY ROW_NUMBER() OVER (PARTITION BY claim_id ORDER BY loaded_at DESC, claim_row_id DESC) = 1
),
base AS (
    SELECT claim_id,
           claim_class,
           PARSE_JSON(diagnoses_json) AS doc
    FROM latest_claim
    WHERE NOT is_deleted
      AND claim_type = 'original'
),
dx AS (
    SELECT b.claim_id,
           b.claim_class,
           UPPER(TRIM(f.value:code::STRING)) AS dx_code,
           f.value:type::STRING              AS dx_type
    FROM base b,
         LATERAL FLATTEN(input => b.doc:diagnoses) f
),
dx_cat AS (
    SELECT d.claim_id,
           d.claim_class,
           d.dx_type,
           COALESCE(c.category, 'unmapped') AS category
    FROM dx d
    LEFT JOIN dx_categories c ON c.dx_code = d.dx_code
),
by_class AS (
    SELECT claim_class,
           COUNT(DISTINCT claim_id)                                      AS claims_with_dx,
           COUNT(*)                                                      AS dx_rows,
           COUNT_IF(dx_type = 'primary')                                 AS primary_dx,
           COUNT(DISTINCT IFF(category = 'cardio', claim_id, NULL))      AS cardio,
           COUNT(DISTINCT IFF(category = 'respiratory', claim_id, NULL)) AS respiratory,
           COUNT(DISTINCT IFF(category = 'endocrine', claim_id, NULL))   AS endocrine,
           COUNT(DISTINCT IFF(category = 'mental', claim_id, NULL))      AS mental,
           COUNT(DISTINCT IFF(category = 'musculoskeletal', claim_id, NULL)) AS musculoskeletal,
           COUNT(DISTINCT IFF(category = 'injury', claim_id, NULL))      AS injury,
           COUNT(DISTINCT IFF(category = 'unmapped', claim_id, NULL))    AS unmapped
    FROM dx_cat
    GROUP BY claim_class
),
no_dx AS (
    SELECT claim_class,
           COUNT(*) AS claims_without_dx
    FROM base
    WHERE ARRAY_SIZE(doc:diagnoses) IS NULL
       OR ARRAY_SIZE(doc:diagnoses) = 0
    GROUP BY claim_class
)
SELECT b.claim_class,
       b.claims_with_dx,
       COALESCE(n.claims_without_dx, 0) AS claims_without_dx,
       b.dx_rows,
       b.primary_dx,
       b.cardio,
       b.respiratory,
       b.endocrine,
       b.mental,
       b.musculoskeletal,
       b.injury,
       b.unmapped
FROM by_class b
LEFT JOIN no_dx n ON n.claim_class = b.claim_class
ORDER BY b.claim_class
