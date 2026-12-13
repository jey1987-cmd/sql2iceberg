-- DuckDB oracle: JSON text is read with json_extract / from_json and unnested.
CREATE TEMP TABLE r AS
SELECT DISTINCT ON (reading_id) reading_id, device_id, payload
FROM device_readings ORDER BY reading_id, reading_row_id;

CREATE TEMP TABLE per_reading AS
SELECT reading_id, device_id,
       CASE WHEN json_extract(payload, '$.temps') IS NULL THEN NULL
            ELSE json_array_length(json_extract(payload, '$.temps')) END AS n_temps,
       CASE WHEN json_extract(payload, '$.events') IS NULL THEN NULL
            ELSE json_array_length(json_extract(payload, '$.events')) END AS n_events,
       CAST(json_extract(payload, '$.geo.lat') AS DOUBLE) AS lat,
       json_extract(payload, '$.shock') IS NOT NULL AS has_shock
FROM r;

CREATE TEMP TABLE temps AS
SELECT reading_id, device_id, unnest(from_json(json_extract(payload, '$.temps'), '["DOUBLE"]')) AS temp_c
FROM r WHERE json_extract(payload, '$.temps') IS NOT NULL;

SELECT rs.model, rs.readings, rs.temps_key_missing, rs.temps_empty, ts.readings_with_temps, ts.temp_values,
       ts.min_temp, ts.max_temp, ts.over_8, rs.event_values, rs.with_geo, rs.northern, rs.shock_readings
FROM (
    SELECT d.model,
           count(*) AS readings,
           count(*) FILTER (WHERE n_temps IS NULL) AS temps_key_missing,
           count(*) FILTER (WHERE n_temps = 0) AS temps_empty,
           coalesce(sum(n_events), 0) AS event_values,
           count(lat) AS with_geo,
           count(*) FILTER (WHERE lat > 0) AS northern,
           count(*) FILTER (WHERE has_shock) AS shock_readings
    FROM per_reading p JOIN devices d ON d.device_id = p.device_id
    GROUP BY d.model
) rs
JOIN (
    SELECT d.model, count(*) AS temp_values, min(temp_c) AS min_temp, max(temp_c) AS max_temp,
           count(*) FILTER (WHERE temp_c > 8.0) AS over_8, count(DISTINCT reading_id) AS readings_with_temps
    FROM temps t JOIN devices d ON d.device_id = t.device_id
    GROUP BY d.model
) ts ON ts.model = rs.model
ORDER BY rs.model
