SELECT procedure_code,
       count(*) AS lines,
       sum(units) AS units,
       CAST(sum(units) AS BIGINT) // count(*) AS avg_units_whole,
       CAST(sum(CASE WHEN paid_amount > 0 THEN 1 ELSE 0 END) * 100 AS BIGINT) // nullif(count(*), 0) AS paid_pct_whole
FROM claim_lines
WHERE NOT is_deleted
GROUP BY procedure_code
HAVING count(*) >= 100
ORDER BY procedure_code
