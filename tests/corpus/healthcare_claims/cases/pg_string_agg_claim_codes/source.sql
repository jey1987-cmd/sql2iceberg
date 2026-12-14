-- Procedure codes per claim, in line order and as a sorted distinct list, for claims with at least six live lines.
SELECT cl.claim_id,
       COUNT(*)                                                                 AS lines,
       string_agg(cl.procedure_code, ',' ORDER BY cl.line_no)                   AS code_list,
       string_agg(DISTINCT cl.procedure_code, '|' ORDER BY cl.procedure_code)   AS distinct_codes,
       SUM(cl.paid_amount)                                                      AS paid
FROM claim_lines cl
WHERE NOT cl.is_deleted
GROUP BY cl.claim_id
HAVING COUNT(*) >= 6
ORDER BY SUM(cl.paid_amount) DESC NULLS LAST, cl.claim_id
