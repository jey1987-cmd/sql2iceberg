-- DuckDB oracle: own date spine with range(); local time with timezone(zone, instant).
WITH days AS (
    SELECT DATE '2024-03-01' + CAST(i AS INTEGER) AS day FROM range(0, 20) t(i)
),
delivered AS (
    SELECT shipment_id,
           CAST(timezone('America/New_York', delivered_ts) AS DATE) AS local_day,
           hour(timezone('America/New_York', delivered_ts))         AS local_hour,
           weight_kg
    FROM shipments
    WHERE delivered_ts IS NOT NULL AND NOT is_deleted
)
SELECT days.day,
       count(dl.shipment_id) AS deliveries,
       count(dl.shipment_id) FILTER (WHERE dl.local_hour < 12) AS morning,
       coalesce(sum(dl.weight_kg), 0) AS kg
FROM days
LEFT JOIN delivered dl ON dl.local_day = days.day
GROUP BY days.day
ORDER BY days.day
