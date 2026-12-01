--liquibase formatted sql

--changeset geourbano:004-analyze
--comment: atualiza estatisticas apos a carga

ANALYZE bairros;
ANALYZE quadras;
ANALYZE eixos_viarios;
ANALYZE zoneamento;
ANALYZE lotes;
ANALYZE edificacoes;
ANALYZE areas_risco;
ANALYZE areas_verdes;
ANALYZE lotes_inconsistentes;
