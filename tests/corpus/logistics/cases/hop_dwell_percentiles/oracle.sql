-- DuckDB oracle: list aggregates collect each shipment's milestones in time order; hops come from pairing list elements.
CREATE TEMP TABLE live AS
SELECT DISTINCT ON (event_id) event_id, shipment_id, depot_id, event_ts, event_type, is_deleted
FROM shipment_events
ORDER BY event_id, received_ts DESC, event_row_id DESC;

CREATE TEMP TABLE per_ship AS
SELECT shipment_id,
       list(event_type ORDER BY event_ts, event_id) AS types,
       list(depot_id ORDER BY event_ts, event_id) AS depots,
       list(CAST(epoch(event_ts) AS BIGINT) ORDER BY event_ts, event_id) AS secs
FROM live
WHERE is_deleted = false AND event_type IN ('picked_up', 'arrived_hub', 'departed_hub', 'out_for_delivery', 'delivered')
GROUP BY shipment_id;

CREATE TEMP TABLE hop AS
SELECT shipment_id,
       types[i - 1] AS prev_type, types[i] AS event_type, depots[i] AS depot_id,
       CAST(secs[i] - secs[i - 1] AS DOUBLE) AS s
FROM (SELECT shipment_id, types, depots, secs, unnest(range(2, len(types) + 1)) AS i FROM per_ship);

SELECT kind, label, n, min_seconds, median_seconds, p90_seconds, max_seconds
FROM (
    SELECT 'hop' AS kind, prev_type || ' > ' || event_type AS label, count(*) AS n,
           CAST(min(s) AS BIGINT) AS min_seconds, quantile_cont(s, 0.5) AS median_seconds,
           quantile_cont(s, 0.9) AS p90_seconds, CAST(max(s) AS BIGINT) AS max_seconds
    FROM hop GROUP BY 1, 2
    UNION ALL
    SELECT 'hub_dwell', d.code, count(*), CAST(min(s) AS BIGINT), quantile_cont(s, 0.5), quantile_cont(s, 0.9), CAST(max(s) AS BIGINT)
    FROM hop h JOIN depots d ON d.depot_id = h.depot_id
    WHERE h.prev_type = 'arrived_hub' AND h.event_type = 'departed_hub'
    GROUP BY 1, 2
)
ORDER BY kind, label
