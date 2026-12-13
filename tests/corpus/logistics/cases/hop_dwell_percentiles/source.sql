-- Time between consecutive tracking milestones (hops) and hub dwell time, with median and 90th percentile.
-- Events are deduplicated first (latest received row per event_id) and retracted events are dropped.
WITH latest_event AS (
    SELECT event_id, shipment_id, depot_id, event_ts, event_type, is_deleted
    FROM shipment_events
    QUALIFY ROW_NUMBER() OVER (PARTITION BY event_id ORDER BY received_ts DESC, event_row_id DESC) = 1
),
milestone AS (
    SELECT event_id, shipment_id, depot_id, event_ts, event_type
    FROM latest_event
    WHERE NOT is_deleted
      AND event_type IN ('picked_up', 'arrived_hub', 'departed_hub', 'out_for_delivery', 'delivered')
),
sequenced AS (
    SELECT shipment_id,
           depot_id,
           event_type,
           event_ts,
           LAG(event_type) OVER (PARTITION BY shipment_id ORDER BY event_ts, event_id) AS prev_type,
           LAG(event_ts)   OVER (PARTITION BY shipment_id ORDER BY event_ts, event_id) AS prev_ts
    FROM milestone
),
hops AS (
    SELECT shipment_id,
           depot_id,
           prev_type || ' > ' || event_type                    AS hop,
           event_type,
           prev_type,
           DATEDIFF('second', prev_ts, event_ts)               AS hop_seconds
    FROM sequenced
    WHERE prev_ts IS NOT NULL
),
hop_stats AS (
    SELECT 'hop'                                                                 AS kind,
           hop                                                                   AS label,
           COUNT(*)                                                              AS n,
           MIN(hop_seconds)                                                      AS min_seconds,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY CAST(hop_seconds AS DOUBLE)) AS median_seconds,
           PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY CAST(hop_seconds AS DOUBLE)) AS p90_seconds,
           MAX(hop_seconds)                                                      AS max_seconds
    FROM hops
    GROUP BY hop
),
hub_stats AS (
    SELECT 'hub_dwell'                                                           AS kind,
           d.code                                                                AS label,
           COUNT(*)                                                              AS n,
           MIN(h.hop_seconds)                                                    AS min_seconds,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY CAST(h.hop_seconds AS DOUBLE)) AS median_seconds,
           PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY CAST(h.hop_seconds AS DOUBLE)) AS p90_seconds,
           MAX(h.hop_seconds)                                                    AS max_seconds
    FROM hops h
    JOIN depots d ON d.depot_id = h.depot_id
    WHERE h.prev_type = 'arrived_hub'
      AND h.event_type = 'departed_hub'
    GROUP BY d.code
)
SELECT kind, label, n, min_seconds, median_seconds, p90_seconds, max_seconds
FROM hop_stats
UNION ALL
SELECT kind, label, n, min_seconds, median_seconds, p90_seconds, max_seconds
FROM hub_stats
ORDER BY kind, label
