package br.com.geourbano.web.dto;

import java.math.BigDecimal;
import org.locationtech.jts.geom.Geometry;

public record ResultadoEnvelope(
        String lote,
        BigDecimal areaEnvelopeDirecionalM2,
        BigDecimal areaEnvelopeUniformeM2,
        BigDecimal recuoFrontalM,
        BigDecimal recuoLateralM,
        BigDecimal recuoFundoM,
        Geometry geometria) {
}
