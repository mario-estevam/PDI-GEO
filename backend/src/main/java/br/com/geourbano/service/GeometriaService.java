package br.com.geourbano.service;

import br.com.geourbano.web.dto.ValidacaoGeometria;
import java.math.BigDecimal;
import java.math.RoundingMode;
import org.locationtech.jts.geom.Geometry;
import org.locationtech.jts.geom.util.GeometryFixer;
import org.locationtech.jts.operation.valid.IsValidOp;
import org.locationtech.jts.operation.valid.TopologyValidationError;
import org.springframework.stereotype.Service;

@Service
public class GeometriaService {

    public ValidacaoGeometria validar(Geometry geometria) {
        IsValidOp operacao = new IsValidOp(geometria);
        TopologyValidationError erro = operacao.getValidationError();
        boolean valida = erro == null;
        Geometry corrigida = valida ? null : GeometryFixer.fix(geometria);
        return new ValidacaoGeometria(
                valida,
                geometria.getSRID(),
                valida ? null : erro.getMessage(),
                arredondar(geometria.getArea()),
                corrigida);
    }

    private BigDecimal arredondar(double valor) {
        if (Double.isNaN(valor) || Double.isInfinite(valor)) {
            return BigDecimal.ZERO.setScale(2, RoundingMode.HALF_UP);
        }
        return BigDecimal.valueOf(valor).setScale(2, RoundingMode.HALF_UP);
    }
}
