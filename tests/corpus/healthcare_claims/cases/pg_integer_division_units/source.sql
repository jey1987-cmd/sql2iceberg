-- Average units per line and share of paid lines, as whole numbers, per procedure code.
-- SUM(int) and COUNT(*) are bigint, so "/" is integer division in PostgreSQL.
SELECT procedure_code,
       COUNT(*)                                                         AS lines,
       SUM(units)                                                       AS units,
       SUM(units) / COUNT(*)                                            AS avg_units_whole,
       SUM(CASE WHEN paid_amount > 0 THEN 1 ELSE 0 END) * 100 / NULLIF(COUNT(*), 0)  AS paid_pct_whole
FROM claim_lines
WHERE NOT is_deleted
GROUP BY procedure_code
HAVING COUNT(*) >= 100
ORDER BY procedure_code
