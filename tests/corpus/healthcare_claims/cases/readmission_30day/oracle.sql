-- DuckDB oracle: stays are numbered per member; both definitions are computed with self-joins on dates.
CREATE TEMP TABLE stays AS
SELECT claim_id, member_id, service_from AS admit, service_to AS disch
FROM (
    SELECT claim_id, arg_max(member_id, (loaded_at, claim_row_id)) AS member_id,
           arg_max(claim_class, (loaded_at, claim_row_id)) AS claim_class,
           arg_max(claim_type, (loaded_at, claim_row_id)) AS claim_type,
           arg_max(service_from, (loaded_at, claim_row_id)) AS service_from,
           arg_max(service_to, (loaded_at, claim_row_id)) AS service_to,
           arg_max(is_deleted, (loaded_at, claim_row_id)) AS is_deleted
    FROM claims GROUP BY claim_id
)
WHERE claim_class = 'inpatient' AND claim_type = 'original' AND is_deleted = false;

CREATE TEMP TABLE numbered AS
SELECT *, row_number() OVER (PARTITION BY member_id ORDER BY admit, claim_id) AS k FROM stays;

CREATE TEMP TABLE flags AS
SELECT cur.claim_id, cur.admit,
       CASE WHEN prev.disch IS NOT NULL AND (cur.admit - prev.disch) BETWEEN 1 AND 30 THEN 1 ELSE 0 END AS readmit_lag,
       cur.admit - prev.disch AS days_since_prev,
       EXISTS (SELECT 1 FROM stays p WHERE p.member_id = cur.member_id AND p.disch < cur.admit
                                        AND (cur.admit - p.disch) <= 30) AS readmit_exists
FROM numbered cur
LEFT JOIN numbered prev ON prev.member_id = cur.member_id AND prev.k = cur.k - 1;

SELECT make_date(year(admit), month(admit), 1) AS admit_month,
       count(*) AS admissions,
       sum(readmit_lag) AS readmit_lag,
       count(*) FILTER (WHERE readmit_exists) AS readmit_exists,
       min(days_since_prev) FILTER (WHERE readmit_lag = 1) AS shortest_gap_days,
       round(100.0 * sum(readmit_lag) / count(*), 1) AS readmit_rate_pct
FROM flags
GROUP BY 1
ORDER BY 1
