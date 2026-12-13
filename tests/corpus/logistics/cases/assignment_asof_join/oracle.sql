-- DuckDB oracle: the as-of match is a correlated lookup per reading; set differences use anti/semi joins.
CREATE TEMP TABLE r AS
SELECT DISTINCT ON (reading_id) reading_id, device_id, reading_ts, battery_pct
FROM device_readings ORDER BY reading_id, reading_row_id;

CREATE TEMP TABLE rs AS
SELECT r.reading_id, r.device_id, r.battery_pct,
       (SELECT a.shipment_id FROM device_assignments a
        WHERE a.device_id = r.device_id AND a.valid_from <= r.reading_ts
          AND (a.valid_to IS NULL OR r.reading_ts < a.valid_to)
        ORDER BY a.valid_from DESC LIMIT 1) AS shipment_id
FROM r;

CREATE TEMP TABLE ps AS
SELECT shipment_id, count(*) AS readings, min(battery_pct) AS min_battery
FROM rs WHERE shipment_id IS NOT NULL GROUP BY shipment_id;

SELECT kind, label, shipments_tracked, value_a, value_b
FROM (
    SELECT 'by_mode' AS kind, c.mode AS label, count(*) AS shipments_tracked,
           sum(ps.readings) AS value_a, min(ps.min_battery) AS value_b
    FROM ps, shipments s, carriers c
    WHERE s.shipment_id = ps.shipment_id AND c.carrier_id = s.carrier_id
    GROUP BY c.mode
    UNION ALL
    SELECT 'totals', 'unassigned_readings', count(*), 0, 0 FROM rs WHERE shipment_id IS NULL
    UNION ALL
    SELECT 'totals', 'assignments_without_readings', count(DISTINCT a.shipment_id), 0, 0
    FROM device_assignments a WHERE NOT EXISTS (SELECT 1 FROM ps WHERE ps.shipment_id = a.shipment_id)
    UNION ALL
    SELECT 'totals', 'assigned_to_live_shipments', count(DISTINCT a.shipment_id), 0, 0
    FROM device_assignments a WHERE EXISTS (SELECT 1 FROM shipments s WHERE s.shipment_id = a.shipment_id AND s.is_deleted = false)
    UNION ALL
    SELECT 'month_end', strftime(m, '%Y-%m-%d'),
           (SELECT count(*) FROM device_assignments a
            WHERE CAST(a.valid_from AS DATE) <= m AND (a.valid_to IS NULL OR CAST(a.valid_to AS DATE) >= m)),
           0, 0
    FROM (SELECT CAST(last_day(CAST(g AS DATE)) AS DATE) AS m
          FROM generate_series(DATE '2024-01-01', DATE '2025-03-01', INTERVAL 1 MONTH) t(g))
)
ORDER BY kind, label
