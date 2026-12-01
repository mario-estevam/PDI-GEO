--liquibase formatted sql

--changeset geourbano:001-extensao-postgis
CREATE EXTENSION IF NOT EXISTS postgis;
--rollback DROP EXTENSION IF EXISTS postgis;
