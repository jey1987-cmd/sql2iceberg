-- Member months and per-member-per-month paid cost, from eligibility spans joined to a month spine.
-- A member counts in a month when any span overlaps the month; overlapping spans must not double count.
WITH months AS (
    SELECT full_date            AS month_start,
           LAST_DAY(full_date)  AS month_end
    FROM dim_date
    WHERE day_of_month = 1
      AND full_date BETWEEN '2024-01-01' AND '2025-06-01'
),
member_months AS (
    SELECT DISTINCT
           m.month_start,
           e.member_id
    FROM months m
    JOIN eligibility_spans e
      ON e.start_date <= m.month_end
     AND e.end_date   >= m.month_start
),
mm_counts AS (
    SELECT month_start,
           COUNT(*) AS member_months
    FROM member_months
    GROUP BY month_start
),
latest_claim AS (
    SELECT claim_id,
           claim_class,
           service_from,
           is_deleted
    FROM claims
    QUALIFY ROW_NUMBER() OVER (PARTITION BY claim_id ORDER BY loaded_at DESC, claim_row_id DESC) = 1
),
claim_paid AS (
    SELECT CAST(DATE_TRUNC('month', c.service_from) AS DATE) AS month_start,
           c.claim_class,
           SUM(l.paid_amount)                                AS paid
    FROM latest_claim c
    JOIN claim_lines l ON l.claim_id = c.claim_id
    WHERE NOT c.is_deleted
      AND NOT l.is_deleted
    GROUP BY CAST(DATE_TRUNC('month', c.service_from) AS DATE), c.claim_class
),
monthly AS (
    SELECT month_start,
           SUM(paid)                                      AS paid,
           SUM(IFF(claim_class = 'inpatient', paid, 0))   AS inpatient_paid,
           SUM(IFF(claim_class = 'professional', paid, 0)) AS professional_paid
    FROM claim_paid
    GROUP BY month_start
)
SELECT mc.month_start,
       mc.member_months,
       COALESCE(mo.paid, 0)              AS paid,
       COALESCE(mo.inpatient_paid, 0)    AS inpatient_paid,
       COALESCE(mo.professional_paid, 0) AS professional_paid,
       ROUND(CAST(COALESCE(mo.paid, 0) AS DOUBLE) / NULLIF(mc.member_months, 0), 2) AS pmpm
FROM mm_counts mc
LEFT JOIN monthly mo ON mo.month_start = mc.month_start
ORDER BY mc.month_start
