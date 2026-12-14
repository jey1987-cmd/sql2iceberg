-- DuckDB oracle: Oracle's rule written out. A last-day input gives the last day of the target month;
-- other inputs keep their day, clamped to the end of a shorter month.
SELECT account_id,
       opened_on,
       CAST(CASE WHEN opened_on = last_day(opened_on) THEN last_day(opened_on + INTERVAL 1 MONTH) ELSE opened_on + INTERVAL 1 MONTH END AS DATE) AS plus_1_month,
       CAST(CASE WHEN opened_on = last_day(opened_on) THEN last_day(opened_on + INTERVAL 6 MONTH) ELSE opened_on + INTERVAL 6 MONTH END AS DATE) AS plus_6_months,
       CAST(CASE WHEN opened_on = last_day(opened_on) THEN last_day(opened_on + INTERVAL 12 MONTH) ELSE opened_on + INTERVAL 12 MONTH END AS DATE) AS plus_12_months
FROM accounts
WHERE opened_on = last_day(opened_on)
ORDER BY opened_on, account_id
