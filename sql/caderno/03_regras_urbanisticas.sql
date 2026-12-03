-- Caderno de Queries Espaciais — v0.5
-- Data: 02/12/2026
-- Escopo: as 6 regras urbanisticas em SQL + envelope construtivel.
-- Lote de referencia: Bairro 01-Q001-L001 (18 m x 18 m = 324 m2, ZR1)

\set codigo_lote 'Bairro 01-Q001-L001'

\echo '============================================================'
\echo 'R1 - Uso do solo compativel com o zoneamento'
\echo '============================================================'
SELECT
    l.codigo,
    l.uso_atual,
    z.zona,
    z.usos_permitidos,
    (l.uso_atual = ANY (z.usos_permitidos)) AS uso_permitido
FROM lotes l
JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
WHERE l.codigo = :'codigo_lote';

\echo '============================================================'
\echo 'R2 - Taxa de ocupacao (TO) e coeficiente de aproveitamento (CA)'
\echo '============================================================'
SELECT
    l.codigo,
    z.zona,
    ROUND(ST_Area(l.geom)::numeric, 2) AS area_lote_m2,
    COALESCE(ROUND(SUM(ST_Area(ST_Intersection(e.geom, l.geom)))::numeric, 2), 0) AS area_ocupada_m2,
    COALESCE(SUM(e.area_construida_m2), 0) AS area_construida_total_m2,
    COALESCE(ROUND((SUM(ST_Area(ST_Intersection(e.geom, l.geom))) / ST_Area(l.geom))::numeric, 4), 0) AS to_calculado,
    z.taxa_ocupacao_max AS to_max,
    COALESCE(ROUND((SUM(e.area_construida_m2) / ST_Area(l.geom))::numeric, 4), 0) AS ca_calculado,
    z.coeficiente_aproveitamento_max AS ca_max,
    (COALESCE(SUM(ST_Area(ST_Intersection(e.geom, l.geom))), 0) / ST_Area(l.geom) <= z.taxa_ocupacao_max) AS to_ok,
    (COALESCE(SUM(e.area_construida_m2), 0) / ST_Area(l.geom) <= z.coeficiente_aproveitamento_max) AS ca_ok
FROM lotes l
JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
LEFT JOIN edificacoes e ON e.lote_id = l.id AND e.fora_do_lote = false
WHERE l.codigo = :'codigo_lote'
GROUP BY l.codigo, l.geom, z.zona, z.taxa_ocupacao_max, z.coeficiente_aproveitamento_max;

\echo '============================================================'
\echo 'R3 - Recuos e afastamentos'
\echo '============================================================'
SELECT
    l.codigo,
    z.zona,
    z.recuo_frontal_m,
    z.recuo_lateral_m,
    z.recuo_fundo_m,
    ROUND(MIN(ST_Distance(l.geom, v.geom))::numeric, 2) AS distancia_eixo_m
FROM lotes l
JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
CROSS JOIN eixos_viarios v
WHERE l.codigo = :'codigo_lote'
GROUP BY l.codigo, z.zona, z.recuo_frontal_m, z.recuo_lateral_m, z.recuo_fundo_m;

\echo '============================================================'
\echo 'R4 - Lote em area de risco (percentual de sobreposicao)'
\echo '============================================================'
SELECT
    l.codigo,
    r.tipo,
    r.grau,
    ROUND(ST_Area(ST_Intersection(l.geom, r.geom))::numeric, 2) AS area_sobreposta_m2,
    ROUND((ST_Area(ST_Intersection(l.geom, r.geom)) / ST_Area(l.geom) * 100)::numeric, 2) AS pct_sobreposicao
FROM lotes l
JOIN areas_risco r ON ST_Intersects(l.geom, r.geom)
WHERE l.codigo = :'codigo_lote'
ORDER BY pct_sobreposicao DESC;

\echo '============================================================'
\echo 'R5 - Integridade cadastral (validade, sobreposicao, edificacao fora)'
\echo '============================================================'
-- 5a. Validade geometrica do proprio lote
SELECT
    codigo,
    ST_IsValid(geom) AS valido
FROM lotes
WHERE codigo = :'codigo_lote';

-- 5b. Lote sobreposto por inconsistencia cadastral
SELECT
    l.codigo,
    count(li.id) AS sobreposicoes
FROM lotes l
LEFT JOIN lotes_inconsistentes li
    ON li.tipo_inconsistencia = 'sobreposicao'
   AND ST_Overlaps(l.geom, li.geom)
WHERE l.codigo = :'codigo_lote'
GROUP BY l.codigo;

-- 5c. Edificacao fora do lote (pegada extrapola o limite)
SELECT
    l.codigo,
    count(e.id) AS edificacoes_fora
FROM lotes l
LEFT JOIN edificacoes e
    ON e.lote_id = l.id
   AND e.fora_do_lote = true
WHERE l.codigo = :'codigo_lote'
GROUP BY l.codigo;

-- 5d. Vazios na quadra (area da quadra nao coberta por lotes)
SELECT
    q.codigo AS quadra,
    ROUND(ST_Area(q.geom)::numeric, 2) AS area_quadra_m2,
    ROUND((ST_Area(q.geom) - ST_Area(ST_Union(l.geom)))::numeric, 2) AS vazio_m2
FROM quadras q
JOIN lotes l ON l.quadra_id = q.id
WHERE q.codigo = 'Bairro 01-Q001'
GROUP BY q.codigo, q.geom;

\echo '============================================================'
\echo 'R6 - Area verde acessivel (ate 300 m)'
\echo '============================================================'
SELECT
    l.codigo,
    ROUND(MIN(ST_Distance(l.geom, a.geom))::numeric, 2) AS dist_min_m,
    (MIN(ST_Distance(l.geom, a.geom)) <= 300) AS dentro_de_300m
FROM lotes l
CROSS JOIN areas_verdes a
WHERE l.codigo = :'codigo_lote'
GROUP BY l.codigo;

\echo '============================================================'
\echo 'R7 (extra) - Envelope construtivel apos recuos'
\echo '============================================================'
-- ST_Buffer negativo encolhe o lote simulando recuo uniforme.
-- Obs.: cantos ficam arredondados; usar a menor das tres medidas de recuo.
SELECT
    l.codigo,
    z.recuo_lateral_m AS recuo_usado_m,
    ROUND(ST_Area(l.geom)::numeric, 2) AS area_lote_m2,
    ROUND(ST_Area(ST_Buffer(l.geom, -z.recuo_lateral_m))::numeric, 2) AS area_envelope_m2
FROM lotes l
JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
WHERE l.codigo = :'codigo_lote';
