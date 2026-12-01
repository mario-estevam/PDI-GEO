-- Caderno de Queries Espaciais — v0.1
-- Data: 01/12/2026
-- Escopo: projecoes, diferenca geometry x geography e conversao de formatos.
-- Lote de referencia: Bairro 01-Q001-L001 (18 m x 18 m = 324 m2)

\echo 'C01 - SRID e area em metros'
SELECT
    codigo,
    ST_SRID(geom) AS srid,
    ST_Area(geom) AS area_m2
FROM lotes
WHERE codigo = 'Bairro 01-Q001-L001';

\echo 'C02 - Transformacao para 4674 (oficial) e 4326 (web)'
SELECT
    codigo,
    ST_AsText(ST_Transform(geom, 4674), 6) AS wkt_4674,
    ST_AsText(ST_Transform(geom, 4326), 6) AS wkt_4326
FROM lotes
WHERE codigo = 'Bairro 01-Q001-L001';

\echo 'C03 - Area em 4326: geometria (graus2) x geography (m2)'
SELECT
    ST_Area(ST_Transform(geom, 4326)) AS area_graus2_incorreta,
    ST_Area(ST_Transform(geom, 4326)::geography) AS area_m2_geography
FROM lotes
WHERE codigo = 'Bairro 01-Q001-L001';

\echo 'C04 - GeoJSON em 4326'
SELECT
    ST_AsGeoJSON(ST_Transform(geom, 4326))::jsonb AS geojson
FROM lotes
WHERE codigo = 'Bairro 01-Q001-L001';

\echo 'C05 - WKT, WKB e KML'
SELECT
    ST_AsText(geom) AS wkt,
    encode(ST_AsBinary(geom), 'hex') AS wkb_hex,
    ST_AsKML(ST_Transform(geom, 4326)) AS kml
FROM lotes
WHERE codigo = 'Bairro 01-Q001-L001';

\echo 'C06 - Roundtrip GeoJSON -> geometria -> area'
WITH feature AS (
    SELECT ST_AsGeoJSON(ST_Transform(geom, 4326)) AS geojson
    FROM lotes
    WHERE codigo = 'Bairro 01-Q001-L001'
)
SELECT
    ST_Area(ST_Transform(ST_GeomFromGeoJSON(geojson), 31983)) AS area_roundtrip_m2
FROM feature;

\echo 'C07 - Envelope do zoneamento em 4326'
SELECT
    zona,
    ST_AsText(ST_Envelope(ST_Transform(geom, 4326)), 6) AS bbox_4326
FROM zoneamento
ORDER BY zona;
