SELECT c.code AS carrier,
       c.mode,
       count(*) AS shipments,
       count(*) FILTER (WHERE s.status = 'delivered') AS delivered,
       count(*) FILTER (WHERE s.status = 'in_transit') AS in_transit,
       count(*) FILTER (WHERE s.return_flag) AS returned,
       count(*) FILTER (WHERE s.damage_flag) AS damaged,
       coalesce(sum(s.freight_cost) FILTER (WHERE s.freight_cost > 0), 0) AS billed,
       coalesce(sum(s.freight_cost) FILTER (WHERE s.freight_cost < 0), 0) AS credits,
       sum(s.fuel_surcharge) AS fuel_surcharge,
       count(*) FILTER (WHERE s.weight_kg = 0) AS zero_weight,
       count(*) FILTER (WHERE s.recipient_phone IS NULL) AS phone_null,
       count(*) FILTER (WHERE s.recipient_phone = '') AS phone_empty,
       round(100.0 * count(*) FILTER (WHERE s.damage_flag) / count(*), 1) AS damage_rate_pct,
       string_agg(DISTINCT s.service_level, '|' ORDER BY s.service_level) AS service_levels
FROM shipments s
JOIN carriers c ON c.carrier_id = s.carrier_id
WHERE s.is_deleted = false
GROUP BY c.code, c.mode
ORDER BY c.code
