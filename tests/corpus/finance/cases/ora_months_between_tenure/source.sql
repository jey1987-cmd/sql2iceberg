-- Account tenure in months (to the close date, or to 2025-06-30 for open accounts) by account type.
SELECT a.account_type,
       COUNT(*)                                                                         AS accounts,
       SUM(CASE WHEN a.closed_on IS NULL THEN 1 ELSE 0 END)                             AS open_accounts,
       ROUND(AVG(MONTHS_BETWEEN(NVL(a.closed_on, DATE '2025-06-30'), a.opened_on)), 3)  AS avg_tenure_months,
       ROUND(MAX(MONTHS_BETWEEN(NVL(a.closed_on, DATE '2025-06-30'), a.opened_on)), 4)  AS max_tenure_months,
       MIN(LAST_DAY(a.opened_on))                                                       AS first_month_end
FROM accounts a
GROUP BY a.account_type
ORDER BY a.account_type
