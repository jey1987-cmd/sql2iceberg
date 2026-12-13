-- Incremental provider load: merge a snapshot of updates into a copy of providers, then summarise the result.
-- Changed providers are updated, unknown provider ids are inserted. Works on a copy so the seed table is not changed.
CREATE OR REPLACE TABLE providers_work AS
SELECT * FROM providers;

MERGE INTO providers_work t
USING provider_updates u
   ON t.provider_id = u.provider_id
WHEN MATCHED AND (
        t.specialty IS DISTINCT FROM u.specialty
     OR t.network_status IS DISTINCT FROM u.network_status
     OR t.is_active <> u.is_active
) THEN UPDATE SET
    specialty = u.specialty,
    network_status = u.network_status,
    is_active = u.is_active
WHEN NOT MATCHED THEN INSERT
    (provider_id, provider_code, npi_like, provider_name, specialty, region, is_active, joined_on, network_status)
VALUES
    (u.provider_id, 'PRV-' || LPAD(CAST(u.provider_id AS STRING), 5, '0'), NULL,
     'New Clinic ' || CAST(u.provider_id AS STRING), u.specialty, 'North', u.is_active,
     TO_DATE('2025-07-01'), u.network_status);

WITH latest_claim AS (
    SELECT claim_id,
           provider_id,
           is_deleted
    FROM claims
    QUALIFY ROW_NUMBER() OVER (PARTITION BY claim_id ORDER BY loaded_at DESC, claim_row_id DESC) = 1
),
provider_paid AS (
    SELECT c.provider_id,
           SUM(l.paid_amount) AS paid
    FROM latest_claim c
    JOIN claim_lines l ON l.claim_id = c.claim_id
    WHERE NOT c.is_deleted
      AND NOT l.is_deleted
    GROUP BY c.provider_id
)
SELECT LOWER(TRIM(p.specialty))                    AS specialty,
       COALESCE(p.network_status, 'unknown')       AS network_status,
       COUNT(*)                                    AS providers,
       COUNT_IF(p.is_active)                       AS active_providers,
       COUNT_IF(p.joined_on >= TO_DATE('2025-07-01')) AS new_providers,
       COUNT_IF(p.npi_like IS NULL)                AS npi_null,
       COUNT_IF(p.npi_like = '')                   AS npi_blank,
       SUM(COALESCE(pp.paid, 0))                   AS paid
FROM providers_work p
LEFT JOIN provider_paid pp ON pp.provider_id = p.provider_id
GROUP BY LOWER(TRIM(p.specialty)), COALESCE(p.network_status, 'unknown')
ORDER BY specialty, network_status
