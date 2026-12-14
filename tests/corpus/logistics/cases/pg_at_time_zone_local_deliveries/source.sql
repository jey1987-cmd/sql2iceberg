-- Deliveries per New York calendar day over a window that contains the US spring-forward change (2024-03-10).
-- Days without deliveries stay in the result because the calendar is the left side of the join.
WITH days AS (
    SELECT full_date AS day
    FROM dim_date
    WHERE full_date BETWEEN DATE '2024-03-01' AND DATE '2024-03-20'
),
delivered AS (
    SELECT shipment_id,
           (delivered_ts AT TIME ZONE 'America/New_York')::date                AS local_day,
           EXTRACT(HOUR FROM (delivered_ts AT TIME ZONE 'America/New_York'))   AS local_hour,
           weight_kg
    FROM shipments
    WHERE delivered_ts IS NOT NULL
      AND NOT is_deleted
)
SELECT days.day,
       COUNT(dl.shipment_id)                                            AS deliveries,
       COUNT(dl.shipment_id) FILTER (WHERE dl.local_hour < 12)          AS morning,
       COALESCE(SUM(dl.weight_kg), 0)                                   AS kg
FROM days
LEFT JOIN delivered dl ON dl.local_day = days.day
GROUP BY days.day
ORDER BY days.day
