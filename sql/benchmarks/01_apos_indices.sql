-- GeoUrbano - benchmark DEPOIS dos indices espaciais (ET-03)
-- Reproduz as queries do baseline (00_baseline.sql) e acrescenta workloads seletivos da API/WMS.
-- Uso (a partir da pasta repositorio/):
--   docker compose exec -T db psql -U geourbano -d geourbano -f /dev/stdin < sql/benchmarks/01_apos_indices.sql
--
-- Leitura:
--   Q1, Q2, Q3  -> mesmas queries do baseline (comparacao antes/depois).
--   Q4          -> indice parcial por bairro (bairro_id = 1).
--   Q5          -> viewport WMS (bbox de um bairro).
--   Q6          -> busca de lote por geometria (fluxo GeoJSON da API).
--   Secao 3     -> emulacao SEM indice espacial (enable_indexscan/bitmapscan = off).

\timing on

\echo '============================================================'
\echo 'GeoUrbano - benchmark DEPOIS dos indices (ET-03)'
\echo '============================================================'

\echo ''
\echo '=== 1.1 Planos COM indice (EXPLAIN ANALYZE, BUFFERS) ==='

\echo 'Q1 - cruzamento areas de risco x lotes'
EXPLAIN (ANALYZE, BUFFERS)
SELECT r.tipo, count(*) AS lotes
FROM areas_risco r
JOIN lotes l ON ST_Intersects(l.geom, r.geom)
GROUP BY r.tipo
ORDER BY r.tipo;

\echo 'Q2 - cruzamento zoneamento x lotes'
EXPLAIN (ANALYZE, BUFFERS)
SELECT z.zona, count(*) AS lotes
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
        SELECT 1 FROM areas_risco r WHERE ST_Intersects(l.geom, r.geom)
    ) AS em_risco,
    EXISTS (
        SELECT 1 FROM areas_verdes a WHERE ST_DWithin(l.geom, a.geom, 300)
    ) AS tem_area_verde
FROM lotes l
JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
WHERE l.codigo = 'Bairro 01-Q001-L001';

\echo 'Q4 - indice parcial: lotes do bairro 1 em area de risco'
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) AS lotes_bairro_1_em_risco
FROM lotes l
JOIN areas_risco r ON ST_Intersects(l.geom, r.geom)
WHERE l.bairro_id = 1;

\echo 'Q5 - viewport WMS: lotes no bbox do bairro 1'
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) AS lotes_no_bbox_bairro_1
FROM lotes
WHERE geom && (SELECT geom FROM bairros WHERE id = 1);

\echo 'Q6 - busca de lote por geometria (fluxo GeoJSON da API)'
EXPLAIN (ANALYZE, BUFFERS)
SELECT codigo
FROM lotes
WHERE ST_Intersects(geom, (SELECT geom FROM lotes WHERE codigo = 'Bairro 01-Q001-L001'));

\echo ''
\echo '=== 1.2 Planos SEM indice espacial (emulacao; enable_indexscan/bitmapscan off) ==='

\echo 'Q1 - plano sem indice'
BEGIN;
SET LOCAL enable_indexscan = off;
SET LOCAL enable_bitmapscan = off;
EXPLAIN (ANALYZE, BUFFERS)
SELECT r.tipo, count(*) AS lotes
FROM areas_risco r
JOIN lotes l ON ST_Intersects(l.geom, r.geom)
GROUP BY r.tipo
ORDER BY r.tipo;
COMMIT;

\echo 'Q2 - plano sem indice'
BEGIN;
SET LOCAL enable_indexscan = off;
SET LOCAL enable_bitmapscan = off;
EXPLAIN (ANALYZE, BUFFERS)
SELECT z.zona, count(*) AS lotes
FROM zoneamento z
JOIN lotes l ON ST_Intersects(l.geom, z.geom)
GROUP BY z.zona
ORDER BY z.zona;
COMMIT;

\echo 'Q5 - plano sem indice'
BEGIN;
SET LOCAL enable_indexscan = off;
SET LOCAL enable_bitmapscan = off;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) AS lotes_no_bbox_bairro_1
FROM lotes
WHERE geom && (SELECT geom FROM bairros WHERE id = 1);
COMMIT;

\echo ''
\echo '=== 2. Latencia COM indice (5 execucoes por query) ==='

DROP TABLE IF EXISTS bench_latencia;
CREATE TEMP TABLE bench_latencia (
    query_id text NOT NULL,
    modo text NOT NULL,
    execucao integer NOT NULL,
    ms numeric(12,3) NOT NULL
);

DO $bench$
DECLARE
    queries text[][] := ARRAY[
        ['Q1 risco x lotes', $q1$
            SELECT r.tipo, count(*) AS lotes
            FROM areas_risco r
            JOIN lotes l ON ST_Intersects(l.geom, r.geom)
            GROUP BY r.tipo
            ORDER BY r.tipo
        $q1$],
        ['Q2 zoneamento x lotes', $q2$
            SELECT z.zona, count(*) AS lotes
            FROM zoneamento z
            JOIN lotes l ON ST_Intersects(l.geom, z.geom)
            GROUP BY z.zona
            ORDER BY z.zona
        $q2$],
        ['Q3 analise de um lote', $q3$
            SELECT l.codigo, z.zona, z.taxa_ocupacao_max,
                   z.coeficiente_aproveitamento_max, z.gabarito_max_pavimentos,
                   EXISTS (SELECT 1 FROM areas_risco r WHERE ST_Intersects(l.geom, r.geom)) AS em_risco,
                   EXISTS (SELECT 1 FROM areas_verdes a WHERE ST_DWithin(l.geom, a.geom, 300)) AS tem_area_verde
            FROM lotes l
            JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
            WHERE l.codigo = 'Bairro 01-Q001-L001'
        $q3$],
        ['Q4 indice parcial bairro 1', $q4$
            SELECT count(*) AS lotes_bairro_1_em_risco
            FROM lotes l
            JOIN areas_risco r ON ST_Intersects(l.geom, r.geom)
            WHERE l.bairro_id = 1
        $q4$],
        ['Q5 viewport bbox bairro 1', $q5$
            SELECT count(*) AS lotes_no_bbox_bairro_1
            FROM lotes
            WHERE geom && (SELECT geom FROM bairros WHERE id = 1)
        $q5$],
        ['Q6 busca lote por geometria', $q6$
            SELECT codigo
            FROM lotes
            WHERE ST_Intersects(geom, (SELECT geom FROM lotes WHERE codigo = 'Bairro 01-Q001-L001'))
        $q6$]
    ];
    j integer;
    i integer;
    t0 timestamptz;
BEGIN
    PERFORM set_config('jit', 'off', true);
    PERFORM set_config('enable_indexscan', 'on', true);
    PERFORM set_config('enable_bitmapscan', 'on', true);
    PERFORM set_config('enable_indexonlyscan', 'on', true);

    FOR j IN 1..array_length(queries, 1) LOOP
        FOR i IN 1..5 LOOP
            t0 := clock_timestamp();
            EXECUTE queries[j][2];
            INSERT INTO bench_latencia (query_id, modo, execucao, ms)
            VALUES (
                queries[j][1],
                'com_indice',
                i,
                round((extract(epoch FROM clock_timestamp() - t0) * 1000)::numeric, 3)
            );
        END LOOP;
    END LOOP;
END
$bench$;

\echo ''
\echo '=== 3. Latencia SEM indice espacial (emulacao; Q1, Q2 e Q5) ==='

DO $bench$
DECLARE
    queries text[][] := ARRAY[
        ['Q1 risco x lotes', $q1$
            SELECT r.tipo, count(*) AS lotes
            FROM areas_risco r
            JOIN lotes l ON ST_Intersects(l.geom, r.geom)
            GROUP BY r.tipo
            ORDER BY r.tipo
        $q1$],
        ['Q2 zoneamento x lotes', $q2$
            SELECT z.zona, count(*) AS lotes
            FROM zoneamento z
            JOIN lotes l ON ST_Intersects(l.geom, z.geom)
            GROUP BY z.zona
            ORDER BY z.zona
        $q2$],
        ['Q5 viewport bbox bairro 1', $q5$
            SELECT count(*) AS lotes_no_bbox_bairro_1
            FROM lotes
            WHERE geom && (SELECT geom FROM bairros WHERE id = 1)
        $q5$]
    ];
    j integer;
    i integer;
    t0 timestamptz;
BEGIN
    PERFORM set_config('jit', 'off', true);
    PERFORM set_config('enable_indexscan', 'off', true);
    PERFORM set_config('enable_bitmapscan', 'off', true);
    PERFORM set_config('enable_indexonlyscan', 'off', true);

    FOR j IN 1..array_length(queries, 1) LOOP
        FOR i IN 1..5 LOOP
            t0 := clock_timestamp();
            EXECUTE queries[j][2];
            INSERT INTO bench_latencia (query_id, modo, execucao, ms)
            VALUES (
                queries[j][1],
                'sem_indice',
                i,
                round((extract(epoch FROM clock_timestamp() - t0) * 1000)::numeric, 3)
            );
        END LOOP;
    END LOOP;
END
$bench$;

\echo ''
\echo '=== 4. Amostras coletadas ==='
SELECT query_id, modo, execucao, ms
FROM bench_latencia
ORDER BY query_id, modo, execucao;

\echo ''
\echo '=== 5. Resumo p50/p95 por query ==='
SELECT
    query_id,
    round((percentile_cont(0.5) WITHIN GROUP (ORDER BY ms) FILTER (WHERE modo = 'com_indice'))::numeric, 3) AS p50_com_ms,
    round((percentile_cont(0.95) WITHIN GROUP (ORDER BY ms) FILTER (WHERE modo = 'com_indice'))::numeric, 3) AS p95_com_ms,
    round((percentile_cont(0.5) WITHIN GROUP (ORDER BY ms) FILTER (WHERE modo = 'sem_indice'))::numeric, 3) AS p50_sem_ms,
    round((percentile_cont(0.95) WITHIN GROUP (ORDER BY ms) FILTER (WHERE modo = 'sem_indice'))::numeric, 3) AS p95_sem_ms,
    round(
        (1 - (
            (percentile_cont(0.95) WITHIN GROUP (ORDER BY ms) FILTER (WHERE modo = 'com_indice'))
            / NULLIF((percentile_cont(0.95) WITHIN GROUP (ORDER BY ms) FILTER (WHERE modo = 'sem_indice')), 0)
        ))::numeric * 100,
        1
    ) AS ganho_p95_pct
FROM bench_latencia
GROUP BY query_id
ORDER BY query_id;
