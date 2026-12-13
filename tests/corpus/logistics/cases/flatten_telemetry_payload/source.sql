-- Telemetry payloads (JSON text): temperatures are an array whose length varies or whose key is missing,
-- geo is a nested object, shock and events are optional. FLATTEN the temperature array, summarise per tracker model.
WITH latest_reading AS (
    SELECT reading_id, device_id, payload
    FROM device_readings
    QUALIFY ROW_NUMBER() OVER (PARTITION BY reading_id ORDER BY reading_row_id) = 1
),
parsed AS (
    SELECT reading_id,
           device_id,
           PARSE_JSON(payload) AS doc
    FROM latest_reading
),
per_reading AS (
    SELECT reading_id,
           device_id,
           ARRAY_SIZE(doc:temps)            AS n_temps,
           ARRAY_SIZE(doc:events)           AS n_events,
           doc:geo.lat::DOUBLE              AS lat,
           IFF(doc:shock IS NOT NULL, 1, 0) AS has_shock
    FROM parsed
),
temps AS (
    SELECT p.reading_id,
           p.device_id,
           f.value::DOUBLE AS temp_c
    FROM parsed p,
         LATERAL FLATTEN(input => p.doc:temps) f
),
reading_stats AS (
    SELECT d.model,
           COUNT(*)                                  AS readings,
           COUNT_IF(r.n_temps IS NULL)               AS temps_key_missing,
           COUNT_IF(r.n_temps = 0)                   AS temps_empty,
           SUM(COALESCE(r.n_events, 0))              AS event_values,
           COUNT_IF(r.lat IS NOT NULL)               AS with_geo,
           COUNT_IF(r.lat > 0)                       AS northern,
           SUM(r.has_shock)                          AS shock_readings
    FROM per_reading r
    JOIN devices d ON d.device_id = r.device_id
    GROUP BY d.model
),
temp_stats AS (
    SELECT d.model,
           COUNT(*)                                  AS temp_values,
           MIN(t.temp_c)                             AS min_temp,
           MAX(t.temp_c)                             AS max_temp,
           COUNT_IF(t.temp_c > 8.0)                  AS over_8,
           COUNT(DISTINCT t.reading_id)              AS readings_with_temps
    FROM temps t
    JOIN devices d ON d.device_id = t.device_id
    GROUP BY d.model
)
SELECT rs.model,
       rs.readings,
       rs.temps_key_missing,
       rs.temps_empty,
       ts.readings_with_temps,
       ts.temp_values,
       ts.min_temp,
       ts.max_temp,
       ts.over_8,
       rs.event_values,
       rs.with_geo,
       rs.northern,
       rs.shock_readings
FROM reading_stats rs
JOIN temp_stats ts ON ts.model = rs.model
ORDER BY rs.model
