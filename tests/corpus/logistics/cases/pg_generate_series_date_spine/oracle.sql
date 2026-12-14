SELECT DATE '2024-02-26' + CAST(i AS INTEGER) AS day,
       dd.is_weekend,
       dd.is_month_end
FROM range(0, 7) t(i)
JOIN dim_date dd ON dd.full_date = DATE '2024-02-26' + CAST(i AS INTEGER)
ORDER BY 1
