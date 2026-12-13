-- Carrier scorecard with conditional aggregation: delivery outcomes, billing, credit notes and data-quality counts.
SELECT c.code                                                         AS carrier,
       c.mode,
       COUNT(*)                                                       AS shipments,
       COUNT_IF(s.status = 'delivered')                               AS delivered,
       COUNT_IF(s.status = 'in_transit')                              AS in_transit,
       COUNT_IF(s.return_flag)                                        AS returned,
       COUNT_IF(s.damage_flag)                                        AS damaged,
       SUM(IFF(s.freight_cost > 0, s.freight_cost, 0))                AS billed,
       SUM(IFF(s.freight_cost < 0, s.freight_cost, 0))                AS credits,
       SUM(s.fuel_surcharge)                                          AS fuel_surcharge,
       SUM(IFF(s.weight_kg = 0, 1, 0))                                AS zero_weight,
       SUM(IFF(s.recipient_phone IS NULL, 1, 0))                      AS phone_null,
       SUM(IFF(s.recipient_phone = '', 1, 0))                         AS phone_empty,
       ROUND(100.0 * COUNT_IF(s.damage_flag) / COUNT(*), 1)           AS damage_rate_pct,
       LISTAGG(DISTINCT s.service_level, '|') WITHIN GROUP (ORDER BY s.service_level) AS service_levels
FROM shipments s
JOIN carriers c ON c.carrier_id = s.carrier_id
WHERE NOT s.is_deleted
GROUP BY c.code, c.mode
ORDER BY c.code
