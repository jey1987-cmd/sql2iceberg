-- DuckDB has no months_between: the Oracle rule is written out. Whole months from the year/month fields, plus
-- (day1 - day2) / 31 unless both dates have the same day of month or both are last days of their months.
WITH t AS (
    SELECT account_type, opened_on, closed_on,
           coalesce(closed_on, DATE '2025-06-30') AS d1
    FROM accounts
),
m AS (
    SELECT account_type, opened_on, closed_on,
           (year(d1) - year(opened_on)) * 12 + (month(d1) - month(opened_on))
           + CASE WHEN day(d1) = day(opened_on) OR (d1 = last_day(d1) AND opened_on = last_day(opened_on)) THEN 0
                  ELSE (day(d1) - day(opened_on)) / 31.0 END AS months
    FROM t
)
SELECT account_type,
       count(*) AS accounts,
       sum(CASE WHEN closed_on IS NULL THEN 1 ELSE 0 END) AS open_accounts,
       round(avg(months), 3) AS avg_tenure_months,
       round(max(months), 4) AS max_tenure_months,
       min(last_day(opened_on)) AS first_month_end
FROM m
GROUP BY account_type
ORDER BY account_type
