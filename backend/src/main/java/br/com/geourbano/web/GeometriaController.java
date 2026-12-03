package br.com.geourbano.web;

import br.com.geourbano.geojson.GeoJsonUtil;
import br.com.geourbano.service.GeometriaService;
import br.com.geourbano.web.dto.ValidacaoGeometria;
import com.fasterxml.jackson.databind.JsonNode;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import java.util.LinkedHashMap;
import java.util.Map;
import org.locationtech.jts.geom.Geometry;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api")
@Tag(name = "Geometria", description = "Validacao de geometria GeoJSON com JTS")
public class GeometriaController {

    private final GeometriaService geometriaService;

    public GeometriaController(GeometriaService geometriaService) {
        this.geometriaService = geometriaService;
    }

    @PostMapping(value = "/validar-geometria", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Valida uma geometria GeoJSON e devolve a versao corrigida quando invalida")
    public Map<String, Object> validar(@RequestBody JsonNode corpo) {
        int srid = corpo.path("srid").asInt(4326);
        Geometry geometria = GeoJsonUtil.deGeoJson(corpo, srid);
        ValidacaoGeometria resultado = geometriaService.validar(geometria);
        Map<String, Object> resposta = new LinkedHashMap<>();
        resposta.put("valida", resultado.valida());
        resposta.put("srid", resultado.srid());
        resposta.put("motivo", resultado.motivo());
        resposta.put("area_m2", resultado.areaM2());
        resposta.put("geometria_corrigida", resultado.geometriaCorrigida() == null
                ? null
                : GeoJsonUtil.paraGeoJson(resultado.geometriaCorrigida()));
        return resposta;
    }
}
