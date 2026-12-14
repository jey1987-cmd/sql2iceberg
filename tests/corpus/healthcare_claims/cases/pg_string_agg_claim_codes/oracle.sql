SELECT claim_id,
       count(*) AS lines,
       string_agg(procedure_code, ',' ORDER BY line_no) AS code_list,
       string_agg(DISTINCT procedure_code, '|' ORDER BY procedure_code) AS distinct_codes,
       sum(paid_amount) AS paid
FROM claim_lines
WHERE NOT is_deleted
GROUP BY claim_id
HAVING count(*) >= 6
ORDER BY sum(paid_amount) DESC NULLS LAST, claim_id
