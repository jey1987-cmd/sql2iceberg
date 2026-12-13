-- 30-day inpatient readmissions per admission month, measured two ways:
-- (a) LAG over the member's previous stay, (b) a correlated EXISTS over any earlier stay.
-- They differ for members whose stays overlap or nest (the previous stay by admit date may end late), so both are reported.
-- A stay is an original inpatient claim (latest row, not soft-deleted); reversals do not cancel the stay.
WITH latest_claim AS (
    SELECT claim_id,
           member_id,
           claim_class,
           claim_type,
           service_from,
           service_to,
           is_deleted
    FROM claims
    QUALIFY ROW_NUMBER() OVER (PARTITION BY claim_id ORDER BY loaded_at DESC, claim_row_id DESC) = 1
),
stays AS (
    SELECT claim_id,
           member_id,
           service_from AS admit_date,
           service_to   AS discharge_date
    FROM latest_claim
    WHERE claim_class = 'inpatient'
      AND claim_type = 'original'
      AND NOT is_deleted
),
with_prev AS (
    SELECT claim_id,
           member_id,
           admit_date,
           LAG(discharge_date) OVER (PARTITION BY member_id ORDER BY admit_date, claim_id) AS prev_discharge
    FROM stays
),
lag_flags AS (
    SELECT claim_id,
           admit_date,
           IFF(prev_discharge IS NOT NULL
               AND DATEDIFF('day', prev_discharge, admit_date) BETWEEN 1 AND 30, 1, 0) AS readmit_lag,
           DATEDIFF('day', prev_discharge, admit_date)                                 AS days_since_prev
    FROM with_prev
),
exists_flags AS (
    SELECT s.claim_id
    FROM stays s
    WHERE EXISTS (
        SELECT 1
        FROM stays p
        WHERE p.member_id = s.member_id
          AND p.discharge_date < s.admit_date
          AND DATEDIFF('day', p.discharge_date, s.admit_date) <= 30
    )
)
SELECT CAST(DATE_TRUNC('month', f.admit_date) AS DATE)      AS admit_month,
       COUNT(*)                                             AS admissions,
       SUM(f.readmit_lag)                                   AS readmit_lag,
       COUNT(x.claim_id)                                    AS readmit_exists,
       MIN(IFF(f.readmit_lag = 1, f.days_since_prev, NULL)) AS shortest_gap_days,
       ROUND(100.0 * SUM(f.readmit_lag) / COUNT(*), 1)      AS readmit_rate_pct
FROM lag_flags f
LEFT JOIN exists_flags x ON x.claim_id = f.claim_id
GROUP BY CAST(DATE_TRUNC('month', f.admit_date) AS DATE)
ORDER BY admit_month
