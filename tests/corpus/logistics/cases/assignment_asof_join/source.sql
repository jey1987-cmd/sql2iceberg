-- As-of join of telemetry to the SCD2 device-assignment history (valid_from <= reading < valid_to, open rows have NULL valid_to),
-- a set difference (assignments with no readings), and a calendar spine of month-ends (dim_date) counting open assignments.
WITH latest_reading AS (
    SELECT reading_id, device_id, reading_ts, battery_pct
    FROM device_readings
    QUALIFY ROW_NUMBER() OVER (PARTITION BY reading_id ORDER BY reading_row_id) = 1
),
reading_shipment AS (
    SELECT r.reading_id,
           r.device_id,
           r.battery_pct,
           a.shipment_id
    FROM latest_reading r
    LEFT JOIN device_assignments a
           ON a.device_id = r.device_id
          AND r.reading_ts >= a.valid_from
          AND (a.valid_to IS NULL OR r.reading_ts < a.valid_to)
),
per_shipment AS (
    SELECT shipment_id,
           COUNT(*)          AS readings,
           MIN(battery_pct)  AS min_battery
    FROM reading_shipment
    WHERE shipment_id IS NOT NULL
    GROUP BY shipment_id
),
silent_assignment AS (
    SELECT shipment_id FROM device_assignments
    EXCEPT
    SELECT shipment_id FROM per_shipment
),
both_sets AS (
    SELECT shipment_id FROM device_assignments
    INTERSECT
    SELECT shipment_id FROM shipments WHERE NOT is_deleted
),
month_end AS (
    SELECT full_date
    FROM dim_date
    WHERE is_month_end
      AND full_date BETWEEN '2024-01-01' AND '2025-03-31'
),
open_on_month_end AS (
    SELECT m.full_date,
           COUNT(a.assignment_id) AS open_assignments
    FROM month_end m
    LEFT JOIN device_assignments a
           ON CAST(CAST(a.valid_from AS TIMESTAMP_NTZ) AS DATE) <= m.full_date
          AND (a.valid_to IS NULL OR CAST(CAST(a.valid_to AS TIMESTAMP_NTZ) AS DATE) >= m.full_date)
    GROUP BY m.full_date
)
SELECT 'by_mode' AS kind,
       c.mode AS label,
       COUNT(*) AS shipments_tracked,
       SUM(p.readings) AS value_a,
       MIN(p.min_battery) AS value_b
FROM per_shipment p
JOIN shipments s ON s.shipment_id = p.shipment_id
JOIN carriers c  ON c.carrier_id = s.carrier_id
GROUP BY c.mode
UNION ALL
SELECT 'totals', 'unassigned_readings', COUNT(*), 0, 0 FROM reading_shipment WHERE shipment_id IS NULL
UNION ALL
SELECT 'totals', 'assignments_without_readings', COUNT(*), 0, 0 FROM silent_assignment
UNION ALL
SELECT 'totals', 'assigned_to_live_shipments', COUNT(*), 0, 0 FROM both_sets
UNION ALL
SELECT 'month_end', CAST(full_date AS VARCHAR), open_assignments, 0, 0 FROM open_on_month_end
ORDER BY kind, label
