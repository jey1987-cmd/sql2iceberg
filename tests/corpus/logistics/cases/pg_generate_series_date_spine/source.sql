-- A one-week date spine across the 2024 leap day, joined to the calendar table for weekend and month-end flags.
SELECT g.d::date AS day,
       dd.is_weekend,
       dd.is_month_end
FROM generate_series(DATE '2024-02-26', DATE '2024-03-03', INTERVAL '1 day') AS g(d)
JOIN dim_date dd ON dd.full_date = g.d::date
ORDER BY 1
