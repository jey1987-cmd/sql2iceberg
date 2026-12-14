-- DuckDB oracle: set operations replaced by an anti join, a semi join and a full outer join on the lane key.
WITH express AS (
    SELECT DISTINCT carrier_id, origin_depot_id, dest_depot_id FROM shipments WHERE service_level = 'express' AND NOT is_deleted
),
freight AS (
    SELECT DISTINCT carrier_id, origin_depot_id, dest_depot_id FROM shipments WHERE service_level = 'freight' AND NOT is_deleted
),
joined AS (
    SELECT coalesce(e.carrier_id, f.carrier_id) AS carrier_id,
           coalesce(e.origin_depot_id, f.origin_depot_id) AS origin_depot_id,
           coalesce(e.dest_depot_id, f.dest_depot_id) AS dest_depot_id,
           e.carrier_id IS NOT NULL AS in_express,
           f.carrier_id IS NOT NULL AS in_freight
    FROM express e
    FULL OUTER JOIN freight f
      ON e.carrier_id = f.carrier_id AND e.origin_depot_id = f.origin_depot_id AND e.dest_depot_id = f.dest_depot_id
)
SELECT CASE WHEN in_express AND in_freight THEN 'both' WHEN in_express THEN 'express_only' ELSE 'freight_only' END AS kind,
       carrier_id, origin_depot_id, dest_depot_id
FROM joined
ORDER BY 1, 2, 3, 4
