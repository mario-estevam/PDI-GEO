-- Caderno de Queries Espaciais — v0.8
-- Data: 02/12/2026
-- Escopo: performance e indices espaciais (GIST, indice parcial, CLUSTER, EXPLAIN, p50/p95).
--
-- Uso (a partir da pasta repositorio/):
--   docker compose exec -T db psql -U geourbano -d geourbano -f /dev/stdin < sql/caderno/04_performance_indices.sql
--
-- Valores observados na ET-03; latencias variam com cache e carga da maquina.

\echo 'C01 - Indices espaciais e de juncao existentes'
-- GIST: bairros, quadras, zoneamento, lotes, edificacoes, areas_risco, areas_verdes, lotes_inconsistentes.
-- btree: quadras.bairro_id, lotes.bairro_id, lotes.quadra_id, edificacoes.lote_id.
-- Parcial: lotes(geom) WHERE bairro_id = 1.
SELECT tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public'
  AND indexname LIKE 'idx_%'
ORDER BY tablename, indexname;

\echo 'C02 - Tamanho fisico dos indices'
SELECT indexrelname,
       pg_size_pretty(pg_relation_size(indexrelid)) AS tamanho
FROM pg_stat_user_indexes
WHERE relname IN ('lotes', 'edificacoes', 'areas_risco', 'zoneamento')
ORDER BY pg_relation_size(indexrelid) DESC;

\echo 'C03 - Cruzamento risco x lotes: GIST -> Bitmap Index Scan'
-- Antes: Parallel Seq Scan on lotes (1283 ms).
-- Depois: Bitmap Index Scan on idx_lotes_geom (~622 ms).
-- Custo dominado pela cardinalidade: ~97 mil lotes intersectam as 3 areas de risco.
EXPLAIN (ANALYZE, BUFFERS)
SELECT r.tipo, count(*) AS lotes
FROM areas_risco r
JOIN lotes l ON ST_Intersects(l.geom, r.geom)
GROUP BY r.tipo
ORDER BY r.tipo;

\echo 'C04 - Cruzamento zoneamento x lotes: GIST -> Index Scan'
-- Antes: Parallel Seq Scan on lotes (918 ms).
-- Depois: Index Scan using idx_lotes_geom (~371 ms).
EXPLAIN (ANALYZE, BUFFERS)
SELECT z.zona, count(*) AS lotes
FROM zoneamento z
JOIN lotes l ON ST_Intersects(l.geom, z.geom)
GROUP BY z.zona
ORDER BY z.zona;

\echo 'C05 - Analise de um lote: indices em zoneamento, risco e area verde'
-- Depois: Index Scan em lotes_codigo_key, idx_zoneamento_geom, idx_areas_risco_geom, idx_areas_verdes_geom.
-- Execution Time < 1 ms.
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    l.codigo,
    z.zona,
    z.taxa_ocupacao_max,
    z.coeficiente_aproveitamento_max,
    z.gabarito_max_pavimentos,
    EXISTS (
        SELECT 1 FROM areas_risco r WHERE ST_Intersects(l.geom, r.geom)
    ) AS em_risco,
    EXISTS (
        SELECT 1 FROM areas_verdes a WHERE ST_DWithin(l.geom, a.geom, 300)
    ) AS tem_area_verde
FROM lotes l
JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
WHERE l.codigo = 'Bairro 01-Q001-L001';

\echo 'C06 - Indice parcial por bairro'
-- O planejador escolhe idx_lotes_geom_bairro_01 quando a consulta filtra bairro_id = 1.
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) AS lotes_bairro_1_em_risco
FROM lotes l
JOIN areas_risco r ON ST_Intersects(l.geom, r.geom)
WHERE l.bairro_id = 1;

\echo 'C07 - Viewport de mapa (bbox): GIST -> Bitmap Index Scan'
-- Sem indice: Parallel Seq Scan (~45 ms). Com GIST: ~1,8 ms.
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) AS lotes_no_bbox_bairro_1
FROM lotes
WHERE geom && (SELECT geom FROM bairros WHERE id = 1);

\echo 'C08 - Busca de lote por geometria (fluxo GeoJSON da API)'
-- Resolve em < 1 ms com GIST.
EXPLAIN (ANALYZE, BUFFERS)
SELECT codigo
FROM lotes
WHERE ST_Intersects(geom, (SELECT geom FROM lotes WHERE codigo = 'Bairro 01-Q001-L001'));

\echo 'C09 - Comparacao controlada: viewport SEM indice espacial'
-- Emulacao: desliga index scan e bitmap scan apenas dentro da transacao.
-- Antes: Parallel Seq Scan on lotes (~45 ms).
BEGIN;
SET LOCAL enable_indexscan = off;
SET LOCAL enable_bitmapscan = off;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) AS lotes_no_bbox_bairro_1
FROM lotes
WHERE geom && (SELECT geom FROM bairros WHERE id = 1);
COMMIT;

\echo 'C10 - Latencia p50/p95 do viewport em 5 execucoes'
-- Esperado: p95 de ~1 a 2 ms com o indice.
DROP TABLE IF EXISTS caderno_latencia;
CREATE TEMP TABLE caderno_latencia (
    execucao integer,
    ms numeric(12,3)
);

DO $c10$
DECLARE
    i integer;
    t0 timestamptz;
BEGIN
    PERFORM set_config('jit', 'off', true);
    FOR i IN 1..5 LOOP
        t0 := clock_timestamp();
        PERFORM count(*)
        FROM lotes
        WHERE geom && (SELECT geom FROM bairros WHERE id = 1);
        INSERT INTO caderno_latencia (execucao, ms)
        VALUES (i, round((extract(epoch FROM clock_timestamp() - t0) * 1000)::numeric, 3));
    END LOOP;
END
$c10$;

SELECT count(*) AS execucoes,
       round((percentile_cont(0.5) WITHIN GROUP (ORDER BY ms))::numeric, 3) AS p50_ms,
       round((percentile_cont(0.95) WITHIN GROUP (ORDER BY ms))::numeric, 3) AS p95_ms
FROM caderno_latencia;

\echo 'C11 - Uso acumulado dos indices'
-- idx_scan > 0 confirma que o planejador utilizou os indices nas execucoes acima.
SELECT indexrelname, idx_scan, idx_tup_read, idx_tup_fetch
FROM pg_stat_user_indexes
WHERE indexrelname IN (
    'idx_lotes_geom',
    'idx_lotes_geom_bairro_01',
    'idx_zoneamento_geom',
    'idx_areas_risco_geom',
    'idx_areas_verdes_geom'
)
ORDER BY idx_scan DESC;

\echo 'C12 - Estado das tabelas apos CLUSTER e ANALYZE'
SELECT relname, last_vacuum, last_analyze, n_live_tup
FROM pg_stat_user_tables
WHERE relname IN ('lotes', 'edificacoes')
ORDER BY relname;
