-- Caderno de Queries Espaciais — v0.5
-- Data: 02/12/2026
-- Escopo: predicados topologicos (DE-9IM) sobre o cadastro sintetico.
-- Lote de referencia: Bairro 01-Q001-L001 (18 m x 18 m = 324 m2)

\set codigo_lote 'Bairro 01-Q001-L001'

\echo 'P01 - ST_Intersects: lote x zona (compartilham algum ponto)'
SELECT
    l.codigo,
    z.zona,
    ST_Intersects(l.geom, z.geom) AS intersects
FROM lotes l
JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
WHERE l.codigo = :'codigo_lote';

\echo 'P02 - ST_Contains: quadra contem o lote por completo'
SELECT
    l.codigo,
    q.codigo AS quadra,
    ST_Contains(q.geom, l.geom) AS quadra_contem_lote
FROM lotes l
JOIN quadras q ON q.id = l.quadra_id
WHERE l.codigo = :'codigo_lote';

\echo 'P03 - ST_Within: lote esta dentro do zoneamento'
SELECT
    l.codigo,
    z.zona,
    ST_Within(l.geom, z.geom) AS lote_dentro_zona
FROM lotes l
JOIN zoneamento z ON ST_Within(l.geom, z.geom)
WHERE l.codigo = :'codigo_lote';

\echo 'P04 - ST_Touches: lotes vizinhos que so se tocam na fronteira'
SELECT
    a.codigo AS lote_a,
    b.codigo AS lote_b,
    ST_Touches(a.geom, b.geom) AS tocam_fronteira
FROM lotes a
JOIN lotes b ON b.codigo = 'Bairro 01-Q001-L002'
WHERE a.codigo = :'codigo_lote';

\echo 'P05 - ST_Overlaps: lote x lote inconsistente deslocado (sobreposicao)'
SELECT
    l.codigo AS lote,
    li.codigo AS inconsistente,
    ST_Overlaps(l.geom, li.geom) AS overlaps,
    ROUND(ST_Area(ST_Intersection(l.geom, li.geom))::numeric, 2) AS area_sobreposta_m2
FROM lotes l
JOIN lotes_inconsistentes li ON li.lote_referencia_id = l.id
WHERE li.codigo = 'Bairro 01-Q001-L002-OV';

\echo 'P06 - ST_Crosses: linha (eixo) cruzando o lote'
SELECT
    ST_Crosses(
        ST_SetSRID(ST_MakeLine(ST_MakePoint(330019, 7389000), ST_MakePoint(330019, 7391000)), 31983),
        l.geom
    ) AS eixo_cruza_lote
FROM lotes l
WHERE l.codigo = :'codigo_lote';

\echo 'P07 - ST_Disjoint: lotes distantes que nao se tocam'
SELECT
    ST_Disjoint(a.geom, b.geom) AS disjoint
FROM lotes a, lotes b
WHERE a.codigo = :'codigo_lote'
  AND b.codigo = 'Bairro 30-Q001-L001';

\echo 'P08 - ST_Equals: geometria comparada a ela mesma (oraculo de paridade)'
SELECT
    ST_Equals(l.geom, l.geom) AS equals_identico
FROM lotes l
WHERE l.codigo = :'codigo_lote';

\echo 'P09 - ST_Covers / ST_CoveredBy: quadra cobre lote e lote e coberto pela quadra'
SELECT
    ST_Covers(q.geom, l.geom)     AS quadra_cobre_lote,
    ST_CoveredBy(l.geom, q.geom)   AS lote_coberto_pela_quadra
FROM lotes l
JOIN quadras q ON q.id = l.quadra_id
WHERE l.codigo = :'codigo_lote';

\echo 'P10 - ST_Relate: matriz DE-9IM entre lotes vizinhos'
SELECT
    a.codigo AS lote_a,
    b.codigo AS lote_b,
    ST_Relate(a.geom, b.geom) AS matriz_de9im
FROM lotes a
JOIN lotes b ON b.codigo = 'Bairro 01-Q001-L002'
WHERE a.codigo = :'codigo_lote';
