\timing on

\echo '============================================================'
\echo 'GeoUrbano - baseline ANTES dos indices espaciais'
\echo 'Execute com: docker compose exec -T db psql -U geourbano -d geourbano -f /dev/stdin < sql/benchmarks/00_baseline.sql'
\echo '============================================================'

\echo 'Q1 - cruzamento areas de risco x lotes'
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    r.tipo,
    count(*) AS lotes
FROM areas_risco r
JOIN lotes l ON ST_Intersects(l.geom, r.geom)
GROUP BY r.tipo
ORDER BY r.tipo;

\echo 'Q2 - cruzamento zoneamento x lotes'
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    z.zona,
    count(*) AS lotes
FROM zoneamento z
JOIN lotes l ON ST_Intersects(l.geom, z.geom)
GROUP BY z.zona
ORDER BY z.zona;

\echo 'Q3 - analise de um lote (zoneamento, risco e area verde)'
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    l.codigo,
    z.zona,
    z.taxa_ocupacao_max,
    z.coeficiente_aproveitamento_max,
    z.gabarito_max_pavimentos,
    EXISTS (
        SELECT 1
        FROM areas_risco r
        WHERE ST_Intersects(l.geom, r.geom)
    ) AS em_risco,
    EXISTS (
        SELECT 1
        FROM areas_verdes a
        WHERE ST_DWithin(l.geom, a.geom, 300)
    ) AS tem_area_verde
FROM lotes l
JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
WHERE l.codigo = 'Bairro 01-Q001-L001';
