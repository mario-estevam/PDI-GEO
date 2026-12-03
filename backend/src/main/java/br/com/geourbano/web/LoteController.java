package br.com.geourbano.web;

import br.com.geourbano.geojson.GeoJsonUtil;
import br.com.geourbano.service.AnaliseUrbanisticaService;
import br.com.geourbano.web.dto.ResultadoAnalise;
import br.com.geourbano.web.dto.ResultadoEnvelope;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/lotes")
@Tag(name = "Lotes", description = "Analise urbanistica e envelope construtivel")
public class LoteController {

    private final AnaliseUrbanisticaService analiseService;

    public LoteController(AnaliseUrbanisticaService analiseService) {
        this.analiseService = analiseService;
    }

    @GetMapping(value = "/{codigo}/analise-urbanistica", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Analisa a conformidade urbanistica de um lote e retorna GeoJSON")
    public Map<String, Object> analisar(@PathVariable String codigo) {
        ResultadoAnalise resultado = analiseService.analisar(codigo);
        Map<String, Object> propriedades = new LinkedHashMap<>();
        propriedades.put("lote", resultado.lote());
        propriedades.put("status", resultado.status());
        propriedades.put("regras", resultado.regras());
        propriedades.put("area_lote_m2", resultado.areaLoteM2());
        propriedades.put("area_construtivel_m2", resultado.areaConstrutivelM2());
        propriedades.put("restricoes", resultado.restricoes());
        propriedades.put("area_envelope_uniforme_m2", resultado.areaEnvelopeUniformeM2());
        propriedades.put("srid", resultado.geometria().getSRID());
        return GeoJsonUtil.featureCollection(resultado.geometria(), propriedades);
    }

    @PostMapping(value = "/{codigo}/envelope-construtivel", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Calcula o envelope construtivel aplicando recuos direcionais")
    public Map<String, Object> envelope(@PathVariable String codigo) {
        ResultadoEnvelope resultado = analiseService.calcularEnvelope(codigo);
        Map<String, Object> propriedades = new LinkedHashMap<>();
        propriedades.put("lote", resultado.lote());
        propriedades.put("area_envelope_direcional_m2", resultado.areaEnvelopeDirecionalM2());
        propriedades.put("area_envelope_uniforme_m2", resultado.areaEnvelopeUniformeM2());
        propriedades.put("recuo_frontal_m", resultado.recuoFrontalM());
        propriedades.put("recuo_lateral_m", resultado.recuoLateralM());
        propriedades.put("recuo_fundo_m", resultado.recuoFundoM());
        propriedades.put("srid", resultado.geometria().getSRID());
        return GeoJsonUtil.featureCollection(resultado.geometria(), propriedades);
    }
}
