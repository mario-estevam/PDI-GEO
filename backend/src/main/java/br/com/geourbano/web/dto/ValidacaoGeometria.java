package br.com.geourbano.web.dto;

import java.math.BigDecimal;
import org.locationtech.jts.geom.Geometry;

public record ValidacaoGeometria(
        boolean valida,
        int srid,
        String motivo,
        BigDecimal areaM2,
        Geometry geometriaCorrigida) {
}
