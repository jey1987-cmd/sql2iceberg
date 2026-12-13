SELECT carrier, lane, shipments, freight, total_weight_kg, min_freight, credit_notes, lane_rank
FROM (
    SELECT c.code AS carrier, r.lane,
           count(*) AS shipments,
           sum(s.freight_cost) AS freight,
           sum(s.weight_kg) AS total_weight_kg,
           min(s.freight_cost) AS min_freight,
           count(*) FILTER (WHERE s.freight_cost < 0) AS credit_notes,
           rank() OVER (PARTITION BY c.code ORDER BY sum(s.freight_cost) DESC, r.lane) AS lane_rank
    FROM shipments s, routes r, carriers c
    WHERE r.route_id = s.route_id AND c.carrier_id = s.carrier_id AND s.is_deleted = false
    GROUP BY c.code, r.lane
) ranked
WHERE lane_rank <= 2
ORDER BY carrier, lane_rank
