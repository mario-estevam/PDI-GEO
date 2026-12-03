package br.com.geourbano.web.dto;

import java.math.BigDecimal;
import java.util.List;
import org.locationtech.jts.geom.Geometry;

public record ResultadoAnalise(
        String lote,
        String status,
        List<RegraResultado> regras,
        BigDecimal areaLoteM2,
        BigDecimal areaConstrutivelM2,
        List<String> restricoes,
        Geometry geometria,
        BigDecimal areaEnvelopeUniformeM2) {
}
