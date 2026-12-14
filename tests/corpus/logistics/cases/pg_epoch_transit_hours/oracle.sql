SELECT service_level,
       count(*) AS delivered,
       round(avg((epoch(delivered_ts) - epoch(picked_up_ts)) / 3600.0), 1) AS avg_transit_hours,
       round(max((epoch(delivered_ts) - epoch(picked_up_ts)) / 3600.0), 1) AS max_transit_hours
FROM shipments
WHERE delivered_ts IS NOT NULL AND picked_up_ts IS NOT NULL AND delivered_ts >= picked_up_ts AND NOT is_deleted
GROUP BY service_level
ORDER BY service_level
