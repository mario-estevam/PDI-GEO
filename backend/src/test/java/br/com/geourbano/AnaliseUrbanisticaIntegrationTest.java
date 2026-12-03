package br.com.geourbano;

import static org.assertj.core.api.Assertions.assertThat;

import br.com.geourbano.service.AnaliseUrbanisticaService;
import br.com.geourbano.web.dto.RegraResultado;
import br.com.geourbano.web.dto.ResultadoAnalise;
import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.testcontainers.utility.DockerImageName;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@Testcontainers
class AnaliseUrbanisticaIntegrationTest {

    private static final DockerImageName POSTGIS = DockerImageName.parse("postgis/postgis:16-3.4")
            .asCompatibleSubstituteFor("postgres");

    @Container
    @ServiceConnection
    static PostgreSQLContainer<?> postgis = new PostgreSQLContainer<>(POSTGIS)
            .withDatabaseName("geourbano")
            .withUsername("geourbano")
            .withPassword("geourbano_dev");

    @Autowired
    private AnaliseUrbanisticaService analiseService;

    @Autowired
    private TestRestTemplate restTemplate;

    @Test
    void loteDeReferenciaProduzLaudoComValoresDeOuro() {
        ResultadoAnalise resultado = analiseService.analisar("Bairro 01-Q001-L001");

        assertThat(resultado.status()).isEqualTo("RESTRITO");
        assertThat(resultado.areaLoteM2()).isEqualByComparingTo("324.00");
        assertThat(resultado.areaConstrutivelM2()).isEqualByComparingTo("140.00");
        assertThat(resultado.areaEnvelopeUniformeM2()).isEqualByComparingTo("196.00");
        assertThat(resultado.restricoes()).containsExactly("risco_deslizamento_alto");

        assertThat(regra(resultado, "uso_solo").resultado()).isEqualTo("OK");
        assertThat(regra(resultado, "uso_solo").detalhe()).contains("residencial permitido em ZR1");
        assertThat(regra(resultado, "taxa_ocupacao_ca").resultado()).isEqualTo("OK");
        assertThat(regra(resultado, "taxa_ocupacao_ca").detalhe()).contains("TO 0.0000", "CA 0.0000");
        assertThat(regra(resultado, "recuos").resultado()).isEqualTo("OK");
        assertThat(regra(resultado, "recuos").detalhe()).contains("frontal 5.00 m", "eixo mais proximo a 10.00 m");
        assertThat(regra(resultado, "risco").resultado()).isEqualTo("NAO");
        assertThat(regra(resultado, "risco").detalhe()).contains("deslizamento alto: 100.00%");
        assertThat(regra(resultado, "integridade_cadastral").resultado()).isEqualTo("OK");
        assertThat(regra(resultado, "area_verde").resultado()).isEqualTo("OK");
        assertThat(regra(resultado, "area_verde").detalhe()).contains("243.24 m");
        assertThat(regra(resultado, "envelope_construtivel").resultado()).isEqualTo("OK");
        assertThat(regra(resultado, "envelope_construtivel").detalhe()).contains("140.00 m2");
    }

    @Test
    void loteComCaExcedidoAvaliadoComoNaoConforme() {
        ResultadoAnalise resultado = analiseService.analisar("Bairro 01-Q001-L006");

        RegraResultado regraToCa = regra(resultado, "taxa_ocupacao_ca");
        assertThat(regraToCa.resultado()).isEqualTo("NAO");
        assertThat(regraToCa.detalhe()).contains("CA 1.7500 / max 1.0000");
    }

    @Test
    void loteSobrepostoDetectadoPelaIntegridade() {
        ResultadoAnalise resultado = analiseService.analisar("Bairro 01-Q001-L002");

        RegraResultado integridade = regra(resultado, "integridade_cadastral");
        assertThat(integridade.resultado()).isEqualTo("NAO");
        assertThat(integridade.detalhe()).contains("sobreposicoes=1", "162.00 m2");
        assertThat(resultado.restricoes()).contains("sobreposicao_cadastral");
    }

    @Test
    void analiseViaHttpRetornaFeatureCollectionComLaudo() {
        ResponseEntity<JsonNode> resposta = restTemplate.getForEntity(
                "/api/lotes/{codigo}/analise-urbanistica", JsonNode.class, "Bairro 01-Q001-L001");

        assertThat(resposta.getStatusCode()).isEqualTo(HttpStatus.OK);
        JsonNode corpo = resposta.getBody();
        assertThat(corpo.path("type").asText()).isEqualTo("FeatureCollection");
        JsonNode feature = corpo.path("features").get(0);
        assertThat(feature.path("geometry").path("type").asText()).isEqualTo("MultiPolygon");
        assertThat(feature.path("properties").path("lote").asText()).isEqualTo("Bairro 01-Q001-L001");
        assertThat(feature.path("properties").path("status").asText()).isEqualTo("RESTRITO");
        assertThat(feature.path("properties").path("srid").asInt()).isEqualTo(31983);
    }

    @Test
    void envelopeConstrutivelRetornaGeoJsonComAreaDirecional() {
        ResponseEntity<JsonNode> resposta = restTemplate.postForEntity(
                "/api/lotes/{codigo}/envelope-construtivel", null, JsonNode.class, "Bairro 01-Q001-L001");

        assertThat(resposta.getStatusCode()).isEqualTo(HttpStatus.OK);
        JsonNode corpo = resposta.getBody();
        assertThat(corpo.path("type").asText()).isEqualTo("FeatureCollection");
        JsonNode propriedades = corpo.path("features").get(0).path("properties");
        assertThat(propriedades.path("area_envelope_direcional_m2").decimalValue()).isEqualByComparingTo("140.00");
        assertThat(propriedades.path("area_envelope_uniforme_m2").decimalValue()).isEqualByComparingTo("196.00");
        assertThat(propriedades.path("srid").asInt()).isEqualTo(31983);
    }

    @Test
    void validarGeometriaValidaEDevolveCorrecaoQuandoInvalida() {
        JsonNode valida = postarGeometria("""
                {"type":"Polygon","coordinates":[[[0,0],[10,0],[10,10],[0,10],[0,0]]]}
                """);
        assertThat(valida.path("valida").asBoolean()).isTrue();
        assertThat(valida.path("area_m2").decimalValue()).isEqualByComparingTo("100.00");
        assertThat(valida.path("geometria_corrigida").isNull()).isTrue();

        JsonNode invalida = postarGeometria("""
                {"type":"Polygon","coordinates":[[[0,0],[10,10],[10,0],[0,10],[0,0]]]}
                """);
        assertThat(invalida.path("valida").asBoolean()).isFalse();
        assertThat(invalida.path("motivo").asText()).contains("Self-intersection");
        assertThat(invalida.path("geometria_corrigida").isNull()).isFalse();
    }

    @Test
    void loteInexistenteRetorna404() {
        ResponseEntity<JsonNode> resposta = restTemplate.getForEntity(
                "/api/lotes/{codigo}/analise-urbanistica", JsonNode.class, "LOTE-INEXISTENTE");

        assertThat(resposta.getStatusCode()).isEqualTo(HttpStatus.NOT_FOUND);
        assertThat(resposta.getBody().path("erro").asText()).isEqualTo("lote_nao_encontrado");
    }

    private JsonNode postarGeometria(String json) {
        HttpHeaders headers = new HttpHeaders();
        headers.setContentType(MediaType.APPLICATION_JSON);
        ResponseEntity<JsonNode> resposta = restTemplate.postForEntity(
                "/api/validar-geometria", new HttpEntity<>(json, headers), JsonNode.class);
        assertThat(resposta.getStatusCode()).isEqualTo(HttpStatus.OK);
        return resposta.getBody();
    }

    private RegraResultado regra(ResultadoAnalise resultado, String id) {
        return resultado.regras().stream()
                .filter(regra -> regra.id().equals(id))
                .findFirst()
                .orElseThrow(() -> new AssertionError("Regra ausente: " + id));
    }
}
