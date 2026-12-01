--liquibase formatted sql

--changeset geourbano:002-schema-cadastro
--comment: schema do cadastro urbano sintetico (CRS 31983)

CREATE TABLE bairros (
    id bigserial PRIMARY KEY,
    nome text NOT NULL UNIQUE,
    geom geometry(MultiPolygon, 31983) NOT NULL,
    CONSTRAINT bairros_geom_valida CHECK (ST_IsValid(geom))
);

CREATE TABLE quadras (
    id bigserial PRIMARY KEY,
    bairro_id bigint NOT NULL REFERENCES bairros(id),
    codigo text NOT NULL UNIQUE,
    geom geometry(MultiPolygon, 31983) NOT NULL,
    CONSTRAINT quadras_geom_valida CHECK (ST_IsValid(geom))
);

CREATE TABLE eixos_viarios (
    id bigserial PRIMARY KEY,
    nome text NOT NULL,
    hierarquia text NOT NULL CHECK (hierarquia IN ('local', 'coletora', 'arterial')),
    geom geometry(MultiLineString, 31983) NOT NULL
);

CREATE TABLE zoneamento (
    id bigserial PRIMARY KEY,
    zona text NOT NULL UNIQUE,
    usos_permitidos text[] NOT NULL,
    taxa_ocupacao_max numeric(5,4) NOT NULL CHECK (taxa_ocupacao_max > 0 AND taxa_ocupacao_max <= 1),
    coeficiente_aproveitamento_max numeric(5,2) NOT NULL CHECK (coeficiente_aproveitamento_max > 0),
    gabarito_max_pavimentos integer NOT NULL CHECK (gabarito_max_pavimentos > 0),
    recuo_frontal_m numeric(6,2) NOT NULL CHECK (recuo_frontal_m >= 0),
    recuo_lateral_m numeric(6,2) NOT NULL CHECK (recuo_lateral_m >= 0),
    recuo_fundo_m numeric(6,2) NOT NULL CHECK (recuo_fundo_m >= 0),
    geom geometry(MultiPolygon, 31983) NOT NULL,
    CONSTRAINT zoneamento_geom_valido CHECK (ST_IsValid(geom))
);

CREATE TABLE lotes (
    id bigserial PRIMARY KEY,
    codigo text NOT NULL UNIQUE,
    quadra_id bigint NOT NULL REFERENCES quadras(id),
    bairro_id bigint NOT NULL REFERENCES bairros(id),
    uso_atual text NOT NULL CHECK (uso_atual IN ('residencial', 'comercial', 'misto', 'industrial', 'equipamento')),
    area_m2 numeric(12,2) NOT NULL CHECK (area_m2 > 0),
    geom geometry(MultiPolygon, 31983) NOT NULL,
    CONSTRAINT lotes_geom_valido CHECK (ST_IsValid(geom))
);

CREATE TABLE edificacoes (
    id bigserial PRIMARY KEY,
    lote_id bigint NOT NULL REFERENCES lotes(id),
    pavimentos integer NOT NULL CHECK (pavimentos > 0),
    area_construida_m2 numeric(12,2) NOT NULL CHECK (area_construida_m2 > 0),
    fora_do_lote boolean NOT NULL DEFAULT false,
    geom geometry(MultiPolygon, 31983) NOT NULL,
    CONSTRAINT edificacoes_geom_valida CHECK (ST_IsValid(geom))
);

CREATE TABLE areas_risco (
    id bigserial PRIMARY KEY,
    tipo text NOT NULL CHECK (tipo IN ('alagamento', 'deslizamento')),
    grau text NOT NULL CHECK (grau IN ('baixo', 'medio', 'alto')),
    geom geometry(MultiPolygon, 31983) NOT NULL,
    CONSTRAINT areas_risco_geom_valida CHECK (ST_IsValid(geom))
);

CREATE TABLE areas_verdes (
    id bigserial PRIMARY KEY,
    nome text NOT NULL,
    tipo text NOT NULL CHECK (tipo IN ('praca', 'parque', 'equipamento')),
    geom geometry(MultiPolygon, 31983) NOT NULL,
    CONSTRAINT areas_verdes_geom_valida CHECK (ST_IsValid(geom))
);

CREATE TABLE lotes_inconsistentes (
    id bigserial PRIMARY KEY,
    codigo text NOT NULL UNIQUE,
    lote_referencia_id bigint REFERENCES lotes(id),
    tipo_inconsistencia text NOT NULL CHECK (tipo_inconsistencia IN ('sobreposicao', 'geometria_invalida')),
    geom geometry(MultiPolygon, 31983) NOT NULL
);

COMMENT ON TABLE bairros IS 'Limites sinteticos dos bairros do municipio de teste.';
COMMENT ON TABLE quadras IS 'Quadras delimitadas pelos eixos viarios.';
COMMENT ON TABLE eixos_viarios IS 'Eixos de ruas e avenidas usados para recuos e frente de lote.';
COMMENT ON TABLE zoneamento IS 'Zonas urbanas com parametros de uso, ocupacao, gabarito e recuos.';
COMMENT ON TABLE lotes IS 'Parcelas cadastrais validas; base principal de analise.';
COMMENT ON TABLE edificacoes IS 'Pegadas de edificacoes; base para taxa de ocupacao e coeficiente de aproveitamento.';
COMMENT ON TABLE areas_risco IS 'Poligonos de alagamento e deslizamento.';
COMMENT ON TABLE areas_verdes IS 'Pracas, parques e equipamentos publicos.';
COMMENT ON TABLE lotes_inconsistentes IS 'Casos propositais de sobreposicao e geometria invalida para diagnostico.';

--rollback DROP TABLE IF EXISTS lotes_inconsistentes, areas_verdes, areas_risco, edificacoes, lotes, zoneamento, eixos_viarios, quadras, bairros CASCADE;
