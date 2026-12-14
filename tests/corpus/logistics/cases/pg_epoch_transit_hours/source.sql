-- Hours from pick-up to delivery per service level, from the difference of two timestamptz values.
SELECT service_level,
       COUNT(*)                                                                         AS delivered,
       ROUND(AVG(EXTRACT(EPOCH FROM (delivered_ts - picked_up_ts)) / 3600.0), 1)        AS avg_transit_hours,
       ROUND(MAX(EXTRACT(EPOCH FROM (delivered_ts - picked_up_ts)) / 3600.0), 1)        AS max_transit_hours
FROM shipments
WHERE delivered_ts IS NOT NULL
  AND picked_up_ts IS NOT NULL
  AND delivered_ts >= picked_up_ts
  AND NOT is_deleted
GROUP BY service_level
ORDER BY service_level
