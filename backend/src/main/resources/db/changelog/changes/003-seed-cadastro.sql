--liquibase formatted sql

--changeset geourbano:003-seed-cadastro context:seed
--comment: carga sintetica deterministica do cadastro urbano (300.000 lotes)

TRUNCATE TABLE
    lotes_inconsistentes,
    edificacoes,
    lotes,
    areas_verdes,
    areas_risco,
    eixos_viarios,
    zoneamento,
    quadras,
    bairros
RESTART IDENTITY CASCADE;

-- Bairros: grade 6 x 5, cada celula com 2.000 m x 2.000 m.
INSERT INTO bairros (nome, geom)
SELECT
    'Bairro ' || lpad((by * 6 + bx + 1)::text, 2, '0'),
    ST_Multi(ST_MakeEnvelope(
        330000 + bx * 2000,
        7390000 + by * 2000,
        330000 + (bx + 1) * 2000,
        7390000 + (by + 1) * 2000,
        31983
    ))
FROM generate_series(0, 5) AS gx(bx)
CROSS JOIN generate_series(0, 4) AS gy(by)
ORDER BY by, bx;

-- Quadras: 10 x 10 por bairro; celula de 200 m com quadra de 180 m.
INSERT INTO quadras (bairro_id, codigo, geom)
SELECT
    b.id,
    b.nome || '-Q' || lpad((qy * 10 + qx + 1)::text, 3, '0'),
    ST_Multi(ST_MakeEnvelope(
        ST_XMin(b.geom) + qx * 200 + 10,
        ST_YMin(b.geom) + qy * 200 + 10,
        ST_XMin(b.geom) + (qx + 1) * 200 - 10,
        ST_YMin(b.geom) + (qy + 1) * 200 - 10,
        31983
    ))
FROM bairros b
CROSS JOIN generate_series(0, 9) AS gx(qx)
CROSS JOIN generate_series(0, 9) AS gy(qy)
ORDER BY b.id, qy, qx;

-- Lotes: 10 x 10 por quadra; cada lote tem 18 m x 18 m (324 m2).
INSERT INTO lotes (codigo, quadra_id, bairro_id, uso_atual, area_m2, geom)
SELECT
    q.codigo || '-L' || lpad((ly * 10 + lx + 1)::text, 3, '0'),
    q.id,
    q.bairro_id,
    CASE (ly * 10 + lx) % 5
        WHEN 0 THEN 'residencial'
        WHEN 1 THEN 'comercial'
        WHEN 2 THEN 'misto'
        WHEN 3 THEN 'industrial'
        ELSE 'equipamento'
    END,
    324.00,
    ST_Multi(ST_MakeEnvelope(
        ST_XMin(q.geom) + lx * 18,
        ST_YMin(q.geom) + ly * 18,
        ST_XMin(q.geom) + (lx + 1) * 18,
        ST_YMin(q.geom) + (ly + 1) * 18,
        31983
    ))
FROM quadras q
CROSS JOIN generate_series(0, 9) AS gx(lx)
CROSS JOIN generate_series(0, 9) AS gy(ly)
ORDER BY q.id, ly, lx;

-- Eixos viarios: linhas horizontais e verticais a cada 200 m.
INSERT INTO eixos_viarios (nome, hierarquia, geom)
SELECT
    'Via H ' || lpad(i::text, 2, '0'),
    CASE WHEN i % 5 = 0 THEN 'arterial' WHEN i % 2 = 0 THEN 'coletora' ELSE 'local' END,
    ST_Multi(ST_MakeLine(
        ST_SetSRID(ST_MakePoint(330000, 7390000 + i * 200), 31983),
        ST_SetSRID(ST_MakePoint(342000, 7390000 + i * 200), 31983)
    ))
FROM generate_series(0, 50) AS s(i)
UNION ALL
SELECT
    'Via V ' || lpad(i::text, 2, '0'),
    CASE WHEN i % 5 = 0 THEN 'arterial' WHEN i % 2 = 0 THEN 'coletora' ELSE 'local' END,
    ST_Multi(ST_MakeLine(
        ST_SetSRID(ST_MakePoint(330000 + i * 200, 7390000), 31983),
        ST_SetSRID(ST_MakePoint(330000 + i * 200, 7400000), 31983)
    ))
FROM generate_series(0, 60) AS s(i);

-- Zoneamento: 3 colunas x 2 linhas, cobrindo toda a cidade.
INSERT INTO zoneamento (
    zona,
    usos_permitidos,
    taxa_ocupacao_max,
    coeficiente_aproveitamento_max,
    gabarito_max_pavimentos,
    recuo_frontal_m,
    recuo_lateral_m,
    recuo_fundo_m,
    geom
)
SELECT
    z.zona,
    z.usos,
    z.to_max,
    z.ca_max,
    z.gab_max,
    z.recuo_frontal,
    z.recuo_lateral,
    z.recuo_fundo,
    ST_Multi(ST_MakeEnvelope(
        330000 + z.col * 4000,
        7390000 + z.linha * 5000,
        330000 + (z.col + 1) * 4000,
        7390000 + (z.linha + 1) * 5000,
        31983
    ))
FROM (VALUES
    ('ZR1', ARRAY['residencial', 'misto']::text[],             0.50, 1.00,  3, 5.00, 2.00, 3.00, 0, 0),
    ('ZR2', ARRAY['residencial', 'misto', 'comercial']::text[], 0.60, 2.00,  6, 4.00, 2.00, 3.00, 1, 0),
    ('ZC',  ARRAY['comercial', 'misto', 'residencial']::text[], 0.80, 3.00, 12, 3.00, 1.50, 2.00, 2, 0),
    ('ZR3', ARRAY['residencial', 'misto']::text[],             0.70, 2.50, 10, 4.00, 2.00, 3.00, 0, 1),
    ('ZE',  ARRAY['equipamento', 'institucional']::text[],     0.40, 1.00,  3, 6.00, 3.00, 4.00, 1, 1),
    ('ZI',  ARRAY['industrial', 'comercial']::text[],           0.60, 2.00,  8, 5.00, 3.00, 4.00, 2, 1)
) AS z(zona, usos, to_max, ca_max, gab_max, recuo_frontal, recuo_lateral, recuo_fundo, col, linha);

-- Areas verdes: 20 x 15 pracas/parques/equipamentos de 80 m x 80 m.
INSERT INTO areas_verdes (nome, tipo, geom)
SELECT
    'Area Verde ' || lpad((gy * 20 + gx + 1)::text, 3, '0'),
    CASE (gx + gy) % 3
        WHEN 0 THEN 'praca'
        WHEN 1 THEN 'parque'
        ELSE 'equipamento'
    END,
    ST_Multi(ST_MakeEnvelope(
        330000 + 200 + gx * 600,
        7390000 + 200 + gy * 600,
        330000 + 280 + gx * 600,
        7390000 + 280 + gy * 600,
        31983
    ))
FROM generate_series(0, 19) AS s(gx)
CROSS JOIN generate_series(0, 14) AS t(gy)
ORDER BY gy, gx;

-- Areas de risco: dois corredores de alagamento e uma encosta de deslizamento.
WITH city AS (
    SELECT ST_MakeEnvelope(330000, 7390000, 342000, 7400000, 31983) AS geom
)
INSERT INTO areas_risco (tipo, grau, geom)
SELECT
    'alagamento',
    'alto',
    ST_Multi(ST_CollectionExtract(ST_Intersection(
        ST_Buffer(
            ST_SetSRID(ST_MakeLine(
                ST_MakePoint(330000, 7392000),
                ST_MakePoint(342000, 7398000)
            ), 31983),
            600,
            'quad_segs=8'
        ),
        city.geom
    ), 3))
FROM city
UNION ALL
SELECT
    'alagamento',
    'medio',
    ST_Multi(ST_CollectionExtract(ST_Intersection(
        ST_Buffer(
            ST_SetSRID(ST_MakeLine(
                ST_MakePoint(330000, 7396000),
                ST_MakePoint(342000, 7394000)
            ), 31983),
            400,
            'quad_segs=8'
        ),
        city.geom
    ), 3))
FROM city
UNION ALL
SELECT
    'deslizamento',
    'alto',
    ST_Multi(ST_MakeEnvelope(330000, 7390000, 333500, 7393500, 31983));

-- Edificacoes regulares: uma a cada seis lotes (50.000).
INSERT INTO edificacoes (lote_id, pavimentos, area_construida_m2, fora_do_lote, geom)
SELECT
    l.id,
    1 + (l.id % 10)::integer,
    ROUND(
        (18 * (0.40 + ((l.id % 5) * 0.10))) *
        (18 * (0.40 + ((l.id % 5) * 0.10))) *
        (1 + (l.id % 10))::numeric,
        2
    ),
    false,
    ST_Multi(ST_MakeEnvelope(
        ((ST_XMin(l.geom) + ST_XMax(l.geom)) / 2.0) - (18 * (0.40 + ((l.id % 5) * 0.10))) / 2.0,
        ((ST_YMin(l.geom) + ST_YMax(l.geom)) / 2.0) - (18 * (0.40 + ((l.id % 5) * 0.10))) / 2.0,
        ((ST_XMin(l.geom) + ST_XMax(l.geom)) / 2.0) + (18 * (0.40 + ((l.id % 5) * 0.10))) / 2.0,
        ((ST_YMin(l.geom) + ST_YMax(l.geom)) / 2.0) + (18 * (0.40 + ((l.id % 5) * 0.10))) / 2.0,
        31983
    ))
FROM lotes l
WHERE l.id % 6 = 0
ORDER BY l.id;

-- Edificacoes irregulares: 100 casos propositais fora do lote de referencia.
INSERT INTO edificacoes (lote_id, pavimentos, area_construida_m2, fora_do_lote, geom)
SELECT
    l.id,
    2,
    200.00,
    true,
    ST_Multi(ST_MakeEnvelope(
        ST_XMax(l.geom) + 2,
        ST_YMin(l.geom) + 2,
        ST_XMax(l.geom) + 12,
        ST_YMin(l.geom) + 12,
        31983
    ))
FROM lotes l
WHERE l.id % 3000 = 0
ORDER BY l.id;

-- Inconsistencias: 150 lotes deslocados (sobreposicao) e 150 invalidos (bowtie).
INSERT INTO lotes_inconsistentes (codigo, lote_referencia_id, tipo_inconsistencia, geom)
SELECT
    l.codigo || '-OV',
    l.id,
    'sobreposicao',
    ST_Multi(ST_Translate(l.geom, 9, 0))
FROM lotes l
WHERE l.id % 2000 = 2
ORDER BY l.id;

INSERT INTO lotes_inconsistentes (codigo, lote_referencia_id, tipo_inconsistencia, geom)
SELECT
    l.codigo || '-INV',
    l.id,
    'geometria_invalida',
    ST_Multi(ST_MakePolygon(ST_MakeLine(ARRAY[
        ST_SetSRID(ST_MakePoint(ST_XMin(l.geom), ST_YMin(l.geom)), 31983),
        ST_SetSRID(ST_MakePoint(ST_XMax(l.geom), ST_YMax(l.geom)), 31983),
        ST_SetSRID(ST_MakePoint(ST_XMin(l.geom), ST_YMax(l.geom)), 31983),
        ST_SetSRID(ST_MakePoint(ST_XMax(l.geom), ST_YMin(l.geom)), 31983),
        ST_SetSRID(ST_MakePoint(ST_XMin(l.geom), ST_YMin(l.geom)), 31983)
    ])))
FROM lotes l
WHERE l.id % 2000 = 3
ORDER BY l.id;

--rollback TRUNCATE TABLE lotes_inconsistentes, edificacoes, lotes, areas_verdes, areas_risco, eixos_viarios, zoneamento, quadras, bairros RESTART IDENTITY CASCADE;
