-- Top 2 lanes per carrier by billed freight. Credit notes (negative freight) and zero-cost replacements are included.
SELECT c.code                         AS carrier,
       r.lane,
       COUNT(*)                       AS shipments,
       SUM(s.freight_cost)            AS freight,
       SUM(s.weight_kg)               AS total_weight_kg,
       MIN(s.freight_cost)            AS min_freight,
       COUNT_IF(s.freight_cost < 0)   AS credit_notes,
       RANK() OVER (PARTITION BY c.code ORDER BY SUM(s.freight_cost) DESC, r.lane) AS lane_rank
FROM shipments s
JOIN routes r   ON r.route_id = s.route_id
JOIN carriers c ON c.carrier_id = s.carrier_id
WHERE NOT s.is_deleted
GROUP BY c.code, r.lane
QUALIFY RANK() OVER (PARTITION BY c.code ORDER BY SUM(s.freight_cost) DESC, r.lane) <= 2
ORDER BY c.code, lane_rank
