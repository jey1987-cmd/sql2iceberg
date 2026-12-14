-- Which carrier lanes (carrier, origin depot, destination depot) are used by express shipments only, by freight only, or by both.
WITH express AS (
    SELECT DISTINCT s.carrier_id, s.origin_depot_id, s.dest_depot_id
    FROM shipments s
    WHERE s.service_level = 'express' AND NOT s.is_deleted
),
freight AS (
    SELECT DISTINCT s.carrier_id, s.origin_depot_id, s.dest_depot_id
    FROM shipments s
    WHERE s.service_level = 'freight' AND NOT s.is_deleted
)
SELECT 'express_only' AS kind, e.carrier_id, e.origin_depot_id, e.dest_depot_id
FROM (SELECT carrier_id, origin_depot_id, dest_depot_id FROM express
      MINUS
      SELECT carrier_id, origin_depot_id, dest_depot_id FROM freight) e
UNION ALL
SELECT 'freight_only', f.carrier_id, f.origin_depot_id, f.dest_depot_id
FROM (SELECT carrier_id, origin_depot_id, dest_depot_id FROM freight
      MINUS
      SELECT carrier_id, origin_depot_id, dest_depot_id FROM express) f
UNION ALL
SELECT 'both', b.carrier_id, b.origin_depot_id, b.dest_depot_id
FROM (SELECT carrier_id, origin_depot_id, dest_depot_id FROM express
      INTERSECT
      SELECT carrier_id, origin_depot_id, dest_depot_id FROM freight) b
ORDER BY 1, 2, 3, 4
