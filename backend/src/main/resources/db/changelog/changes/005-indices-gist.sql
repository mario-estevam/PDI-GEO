--liquibase formatted sql

--changeset geourbano:005-indices-gist context:indices
--comment: indices espaciais e de juncao (ET-03)

CREATE INDEX idx_bairros_geom ON bairros USING GIST (geom);
CREATE INDEX idx_quadras_geom ON quadras USING GIST (geom);
CREATE INDEX idx_zoneamento_geom ON zoneamento USING GIST (geom);
CREATE INDEX idx_lotes_geom ON lotes USING GIST (geom);
CREATE INDEX idx_edificacoes_geom ON edificacoes USING GIST (geom);
CREATE INDEX idx_areas_risco_geom ON areas_risco USING GIST (geom);
CREATE INDEX idx_areas_verdes_geom ON areas_verdes USING GIST (geom);
CREATE INDEX idx_lotes_inconsistentes_geom ON lotes_inconsistentes USING GIST (geom);

CREATE INDEX idx_quadras_bairro ON quadras (bairro_id);
CREATE INDEX idx_lotes_bairro ON lotes (bairro_id);
CREATE INDEX idx_lotes_quadra ON lotes (quadra_id);
CREATE INDEX idx_edificacoes_lote ON edificacoes (lote_id);

CREATE INDEX idx_lotes_geom_bairro_01 ON lotes USING GIST (geom) WHERE bairro_id = 1;

ANALYZE bairros;
ANALYZE quadras;
ANALYZE eixos_viarios;
ANALYZE zoneamento;
ANALYZE lotes;
ANALYZE edificacoes;
ANALYZE areas_risco;
ANALYZE areas_verdes;
ANALYZE lotes_inconsistentes;

--rollback DROP INDEX IF EXISTS idx_lotes_geom_bairro_01, idx_edificacoes_lote, idx_lotes_quadra, idx_lotes_bairro, idx_quadras_bairro, idx_lotes_inconsistentes_geom, idx_areas_verdes_geom, idx_areas_risco_geom, idx_edificacoes_geom, idx_lotes_geom, idx_zoneamento_geom, idx_quadras_geom, idx_bairros_geom CASCADE;
