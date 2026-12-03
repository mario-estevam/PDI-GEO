-- Testes SQL — ET-02 — Regras urbanisticas e integridade cadastral
-- Data: 02/12/2026
-- Formato: asserts com valores de ouro determinados pelo seed sintetico.
-- Execucao: Get-Content sql/tests/01_regras_urbanisticas.sql -Raw |
--           docker compose exec -T db psql -U geourbano -d geourbano -P pager=off

\set ON_ERROR_STOP on
\set codigo_lote 'Bairro 01-Q001-L001'

CREATE TEMP TABLE checks (teste text, esperado text, obtido text, ok boolean);

-- T01 — area do lote de referencia (18 x 18 = 324 m2)
INSERT INTO checks
SELECT 'T01 area do lote = 324 m2',
       '324.00',
       to_char(area_m2, 'FM999999990.00'),
       round(area_m2, 2) = 324.00
FROM lotes WHERE codigo = :'codigo_lote';

-- T02 — SRID principal e 31983 (UTM 23S)
INSERT INTO checks
SELECT 'T02 SRID = 31983',
       '31983',
       ST_SRID(geom)::text,
       ST_SRID(geom) = 31983
FROM lotes WHERE codigo = :'codigo_lote';

-- T03 — zona do lote de referencia e ZR1
INSERT INTO checks
SELECT 'T03 zona = ZR1',
       'ZR1',
       z.zona,
       z.zona = 'ZR1'
FROM lotes l JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
WHERE l.codigo = :'codigo_lote';

-- T04 — R1 uso do solo permitido (residencial em ZR1)
INSERT INTO checks
SELECT 'T04 R1 uso permitido',
       'true',
       (l.uso_atual = ANY (z.usos_permitidos))::text,
       (l.uso_atual = ANY (z.usos_permitidos)) = true
FROM lotes l JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
WHERE l.codigo = :'codigo_lote';

-- T05 — R2 TO calculado = 0 (lote 001 sem edificacao)
INSERT INTO checks
SELECT 'T05 R2 TO = 0.00',
       '0.00',
       to_char((COALESCE(SUM(ST_Area(ST_Intersection(e.geom, l.geom))), 0) / ST_Area(l.geom))::numeric, 'FM999999990.00'),
       round((COALESCE(SUM(ST_Area(ST_Intersection(e.geom, l.geom))), 0) / ST_Area(l.geom))::numeric, 4) = 0
FROM lotes l
LEFT JOIN edificacoes e ON e.lote_id = l.id AND e.fora_do_lote = false
WHERE l.codigo = :'codigo_lote'
GROUP BY l.geom;

-- T06 — R3 recuos de ZR1 (frontal 5 / lateral 2 / fundo 3)
INSERT INTO checks
SELECT 'T06 R3 recuo frontal = 5',
       '5.00',
       to_char(z.recuo_frontal_m, 'FM999999990.00'),
       z.recuo_frontal_m = 5.00
FROM lotes l JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
WHERE l.codigo = :'codigo_lote';

-- T07 — R4 risco = deslizamento alto com 100% de sobreposicao
INSERT INTO checks
SELECT 'T07 R4 risco deslizamento 100%',
       '100.00',
       to_char(round((ST_Area(ST_Intersection(l.geom, r.geom)) / ST_Area(l.geom) * 100)::numeric, 2), 'FM999999990.00'),
       round((ST_Area(ST_Intersection(l.geom, r.geom)) / ST_Area(l.geom) * 100)::numeric, 2) = 100.00
FROM lotes l
JOIN areas_risco r ON ST_Intersects(l.geom, r.geom) AND r.tipo = 'deslizamento'
WHERE l.codigo = :'codigo_lote';

-- T08 — R5 lote valido
INSERT INTO checks
SELECT 'T08 R5 geometria valida',
       'true',
       ST_IsValid(geom)::text,
       ST_IsValid(geom) = true
FROM lotes WHERE codigo = :'codigo_lote';

-- T09 — R5 lote de referencia sem sobreposicao cadastral
INSERT INTO checks
SELECT 'T09 R5 sem sobreposicao',
       '0',
       count(li.id)::text,
       count(li.id) = 0
FROM lotes l
LEFT JOIN lotes_inconsistentes li ON li.tipo_inconsistencia = 'sobreposicao' AND ST_Overlaps(l.geom, li.geom)
WHERE l.codigo = :'codigo_lote'
GROUP BY l.codigo;

-- T10 — R6 area verde a 243,24 m (dentro de 300 m)
INSERT INTO checks
SELECT 'T10 R6 area verde <= 300 m',
       'true',
       (MIN(ST_Distance(l.geom, a.geom)) <= 300)::text,
       (MIN(ST_Distance(l.geom, a.geom)) <= 300) = true
FROM lotes l CROSS JOIN areas_verdes a
WHERE l.codigo = :'codigo_lote'
GROUP BY l.codigo;

-- T11 — R7 envelope construtivel = 196 m2 (recuo lateral 2 m)
INSERT INTO checks
SELECT 'T11 R7 envelope = 196 m2',
       '196.00',
       to_char(round(ST_Area(ST_Buffer(l.geom, -z.recuo_lateral_m))::numeric, 2), 'FM999999990.00'),
       round(ST_Area(ST_Buffer(l.geom, -z.recuo_lateral_m))::numeric, 2) = 196.00
FROM lotes l JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
WHERE l.codigo = :'codigo_lote';

-- T12 — R2 caso de borda: lote 006 excede o CA (1.75 > 1.00)
INSERT INTO checks
SELECT 'T12 R2 CA lote 006 = 1.75 (excede)',
       'true',
       (ROUND((SUM(e.area_construida_m2) / ST_Area(l.geom))::numeric, 4) > z.coeficiente_aproveitamento_max)::text,
       (ROUND((SUM(e.area_construida_m2) / ST_Area(l.geom))::numeric, 4) > z.coeficiente_aproveitamento_max) = true
FROM lotes l
JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
JOIN edificacoes e ON e.lote_id = l.id AND e.fora_do_lote = false
WHERE l.codigo = 'Bairro 01-Q001-L006'
GROUP BY l.geom, z.coeficiente_aproveitamento_max;

-- T13 — R5 sobreposicao cadastral: 162 m2 sobrepostos (lote 002 x -OV)
INSERT INTO checks
SELECT 'T13 R5 area de sobreposicao = 162 m2',
       '162.00',
       to_char(round(ST_Area(ST_Intersection(l.geom, li.geom))::numeric, 2), 'FM999999990.00'),
       round(ST_Area(ST_Intersection(l.geom, li.geom))::numeric, 2) = 162.00
FROM lotes l
JOIN lotes_inconsistentes li ON li.lote_referencia_id = l.id
WHERE li.codigo = 'Bairro 01-Q001-L002-OV';

-- T14 — R5 geometria invalida detectada (bowtie)
INSERT INTO checks
SELECT 'T14 R5 geometria invalida detectada',
       'false',
       ST_IsValid(geom)::text,
       ST_IsValid(geom) = false
FROM lotes_inconsistentes
WHERE codigo = 'Bairro 01-Q001-L003-INV';

-- Resultado
SELECT teste, esperado, obtido, ok FROM checks ORDER BY teste;

DO $$
DECLARE falhas int;
BEGIN
    SELECT count(*) INTO falhas FROM checks WHERE NOT ok;
    IF falhas > 0 THEN
        RAISE EXCEPTION '% teste(s) falhou(ram)', falhas;
    END IF;
END $$;

DROP TABLE checks;
