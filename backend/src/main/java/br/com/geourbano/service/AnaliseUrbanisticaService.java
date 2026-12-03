package br.com.geourbano.service;

import br.com.geourbano.domain.AreaRisco;
import br.com.geourbano.domain.AreaVerde;
import br.com.geourbano.domain.Edificacao;
import br.com.geourbano.domain.EixoViario;
import br.com.geourbano.domain.Lote;
import br.com.geourbano.domain.LoteInconsistente;
import br.com.geourbano.domain.Zona;
import br.com.geourbano.repository.AreaRiscoRepository;
import br.com.geourbano.repository.AreaVerdeRepository;
import br.com.geourbano.repository.EdificacaoRepository;
import br.com.geourbano.repository.EixoViarioRepository;
import br.com.geourbano.repository.LoteInconsistenteRepository;
import br.com.geourbano.repository.LoteRepository;
import br.com.geourbano.repository.SpatialSpecifications;
import br.com.geourbano.repository.ZonaRepository;
import br.com.geourbano.web.dto.RegraResultado;
import br.com.geourbano.web.dto.ResultadoAnalise;
import br.com.geourbano.web.dto.ResultadoEnvelope;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import org.locationtech.jts.geom.Envelope;
import org.locationtech.jts.geom.Geometry;
import org.locationtech.jts.geom.GeometryFactory;
import org.locationtech.jts.geom.PrecisionModel;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AnaliseUrbanisticaService {

    private static final double LIMITE_AREA_VERDE_M = 300.0;
    private static final double EPSILON = 1e-9;
    private static final String TIPO_SOBREPOSICAO = "sobreposicao";

    private final LoteRepository loteRepository;
    private final ZonaRepository zonaRepository;
    private final AreaRiscoRepository areaRiscoRepository;
    private final EdificacaoRepository edificacaoRepository;
    private final LoteInconsistenteRepository loteInconsistenteRepository;
    private final AreaVerdeRepository areaVerdeRepository;
    private final EixoViarioRepository eixoViarioRepository;

    public AnaliseUrbanisticaService(
            LoteRepository loteRepository,
            ZonaRepository zonaRepository,
            AreaRiscoRepository areaRiscoRepository,
            EdificacaoRepository edificacaoRepository,
            LoteInconsistenteRepository loteInconsistenteRepository,
            AreaVerdeRepository areaVerdeRepository,
            EixoViarioRepository eixoViarioRepository) {
        this.loteRepository = loteRepository;
        this.zonaRepository = zonaRepository;
        this.areaRiscoRepository = areaRiscoRepository;
        this.edificacaoRepository = edificacaoRepository;
        this.loteInconsistenteRepository = loteInconsistenteRepository;
        this.areaVerdeRepository = areaVerdeRepository;
        this.eixoViarioRepository = eixoViarioRepository;
    }

    @Transactional(readOnly = true)
    public ResultadoAnalise analisar(String codigo) {
        Lote lote = buscarLote(codigo);
        Zona zona = buscarZona(lote);
        List<Edificacao> edificacoes = edificacaoRepository.findByLoteId(lote.getId());
        List<AreaRisco> riscos = areaRiscoRepository.findAll(SpatialSpecifications.intersecta("geom", lote.getGeom()));
        List<LoteInconsistente> inconsistencias = loteInconsistenteRepository
                .findByLoteReferenciaIdAndTipoInconsistencia(lote.getId(), TIPO_SOBREPOSICAO);
        List<AreaVerde> areasVerdes = areaVerdeRepository.findAll();
        List<EixoViario> eixos = eixoViarioRepository.findAll();

        double areaLote = lote.getGeom().getArea();
        EixoViario eixoMaisProximo = eixos.stream()
                .min(Comparator.comparingDouble(eixo -> lote.getGeom().distance(eixo.getGeom())))
                .orElse(null);
        double distanciaEixo = eixoMaisProximo == null ? Double.NaN : lote.getGeom().distance(eixoMaisProximo.getGeom());

        List<RegraResultado> regras = new ArrayList<>();
        List<String> restricoes = new ArrayList<>();

        regras.add(avaliarUsoSolo(lote, zona));
        regras.add(avaliarToCa(lote, zona, edificacoes, areaLote));
        regras.add(avaliarRecuos(zona, distanciaEixo));
        regras.add(avaliarRisco(lote, riscos, areaLote, restricoes));
        regras.add(avaliarIntegridade(lote, inconsistencias, edificacoes, restricoes));
        regras.add(avaliarAreaVerde(areasVerdes, lote.getGeom()));

        Geometry envelope = calcularEnvelopeDirecional(lote, zona, eixoMaisProximo);
        double areaEnvelope = envelope == null ? 0.0 : envelope.getArea();
        regras.add(avaliarEnvelope(zona, areaEnvelope));

        boolean restrito = !riscos.isEmpty();
        boolean irregular = regras.stream().anyMatch(regra -> "NAO".equals(regra.resultado()));
        String status = restrito ? "RESTRITO" : (irregular ? "IRREGULAR" : "REGULAR");

        return new ResultadoAnalise(
                lote.getCodigo(),
                status,
                List.copyOf(regras),
                arredondar(areaLote),
                arredondar(areaEnvelope),
                List.copyOf(restricoes),
                lote.getGeom(),
                arredondar(calcularEnvelopeUniforme(lote, zona).getArea()));
    }

    @Transactional(readOnly = true)
    public ResultadoEnvelope calcularEnvelope(String codigo) {
        Lote lote = buscarLote(codigo);
        Zona zona = buscarZona(lote);
        if (zona == null) {
            throw new IllegalStateException("Zona nao encontrada para o lote " + codigo);
        }
        List<EixoViario> eixos = eixoViarioRepository.findAll();
        EixoViario eixoMaisProximo = eixos.stream()
                .min(Comparator.comparingDouble(eixo -> lote.getGeom().distance(eixo.getGeom())))
                .orElse(null);
        Geometry envelope = calcularEnvelopeDirecional(lote, zona, eixoMaisProximo);
        if (envelope == null) {
            throw new IllegalStateException("Nao foi possivel calcular o envelope construtivel do lote " + codigo);
        }
        return new ResultadoEnvelope(
                lote.getCodigo(),
                arredondar(envelope.getArea()),
                arredondar(calcularEnvelopeUniforme(lote, zona).getArea()),
                zona.getRecuoFrontalM(),
                zona.getRecuoLateralM(),
                zona.getRecuoFundoM(),
                envelope);
    }

    private Lote buscarLote(String codigo) {
        return loteRepository.findByCodigo(codigo).orElseThrow(() -> new LoteNaoEncontradoException(codigo));
    }

    private Zona buscarZona(Lote lote) {
        return zonaRepository.findAll(SpatialSpecifications.intersecta("geom", lote.getGeom())).stream()
                .findFirst()
                .orElse(null);
    }

    private RegraResultado avaliarUsoSolo(Lote lote, Zona zona) {
        if (zona == null) {
            return new RegraResultado("uso_solo", "NAO", "Zona nao encontrada para o lote");
        }
        boolean permitido = zona.permiteUso(lote.getUsoAtual());
        String detalhe = lote.getUsoAtual() + (permitido ? " permitido em " : " nao permitido em ") + zona.getZona();
        return new RegraResultado("uso_solo", permitido ? "OK" : "NAO", detalhe);
    }

    private RegraResultado avaliarToCa(Lote lote, Zona zona, List<Edificacao> edificacoes, double areaLote) {
        double areaOcupada = 0.0;
        double areaConstruida = 0.0;
        for (Edificacao edificacao : edificacoes) {
            if (edificacao.isForaDoLote()) {
                continue;
            }
            areaOcupada += edificacao.getGeom().intersection(lote.getGeom()).getArea();
            areaConstruida += edificacao.getAreaConstruidaM2().doubleValue();
        }
        double to = areaLote > 0 ? areaOcupada / areaLote : 0.0;
        double ca = areaLote > 0 ? areaConstruida / areaLote : 0.0;
        if (zona == null) {
            return new RegraResultado("taxa_ocupacao_ca", "NAO",
                    String.format(Locale.ROOT, "TO %.4f; CA %.4f; zona nao encontrada", to, ca));
        }
        boolean ok = to <= zona.getTaxaOcupacaoMax().doubleValue() + EPSILON
                && ca <= zona.getCoeficienteAproveitamentoMax().doubleValue() + EPSILON;
        String detalhe = String.format(Locale.ROOT, "TO %.4f / max %.4f; CA %.4f / max %.4f",
                to, zona.getTaxaOcupacaoMax().doubleValue(), ca, zona.getCoeficienteAproveitamentoMax().doubleValue());
        return new RegraResultado("taxa_ocupacao_ca", ok ? "OK" : "NAO", detalhe);
    }

    private RegraResultado avaliarRecuos(Zona zona, double distanciaEixo) {
        if (zona == null) {
            return new RegraResultado("recuos", "NAO", "Zona nao encontrada");
        }
        String detalhe = String.format(Locale.ROOT,
                "frontal %.2f m, lateral %.2f m, fundo %.2f m; eixo mais proximo a %.2f m",
                zona.getRecuoFrontalM().doubleValue(), zona.getRecuoLateralM().doubleValue(),
                zona.getRecuoFundoM().doubleValue(), distanciaEixo);
        boolean ok = !Double.isNaN(distanciaEixo) && distanciaEixo + EPSILON >= zona.getRecuoFrontalM().doubleValue();
        return new RegraResultado("recuos", ok ? "OK" : "NAO", detalhe);
    }

    private RegraResultado avaliarRisco(Lote lote, List<AreaRisco> riscos, double areaLote, List<String> restricoes) {
        if (riscos.isEmpty()) {
            return new RegraResultado("risco", "OK", "Sem sobreposicao com areas de risco");
        }
        List<String> partes = new ArrayList<>();
        for (AreaRisco risco : riscos) {
            double percentual = areaLote > 0
                    ? lote.getGeom().intersection(risco.getGeom()).getArea() / areaLote * 100.0
                    : 0.0;
            partes.add(String.format(Locale.ROOT, "%s %s: %.2f%%", risco.getTipo(), risco.getGrau(), percentual));
            restricoes.add("risco_" + risco.getTipo() + "_" + risco.getGrau());
        }
        return new RegraResultado("risco", "NAO", String.join("; ", partes));
    }

    private RegraResultado avaliarIntegridade(Lote lote, List<LoteInconsistente> inconsistencias,
            List<Edificacao> edificacoes, List<String> restricoes) {
        boolean valido = lote.getGeom().isValid();
        int sobreposicoes = 0;
        double areaSobreposta = 0.0;
        for (LoteInconsistente inconsistente : inconsistencias) {
            if (lote.getGeom().overlaps(inconsistente.getGeom())) {
                sobreposicoes++;
                areaSobreposta += lote.getGeom().intersection(inconsistente.getGeom()).getArea();
            }
        }
        long foraDoLote = edificacoes.stream()
                .filter(edificacao -> edificacao.isForaDoLote() || !lote.getGeom().covers(edificacao.getGeom()))
                .count();
        if (!valido) {
            restricoes.add("geometria_invalida");
        }
        if (sobreposicoes > 0) {
            restricoes.add("sobreposicao_cadastral");
        }
        if (foraDoLote > 0) {
            restricoes.add("edificacao_fora_do_lote");
        }
        boolean ok = valido && sobreposicoes == 0 && foraDoLote == 0;
        String detalhe = String.format(Locale.ROOT,
                "valida=%s; sobreposicoes=%d (%.2f m2); edificacoes_fora=%d; vazios_quadra=consultar query do caderno",
                valido, sobreposicoes, areaSobreposta, foraDoLote);
        return new RegraResultado("integridade_cadastral", ok ? "OK" : "NAO", detalhe);
    }

    private RegraResultado avaliarAreaVerde(List<AreaVerde> areasVerdes, Geometry lote) {
        double menorDistancia = areasVerdes.stream()
                .mapToDouble(areaVerde -> lote.distance(areaVerde.getGeom()))
                .min()
                .orElse(Double.NaN);
        if (Double.isNaN(menorDistancia)) {
            return new RegraResultado("area_verde", "NAO", "Nenhuma area verde cadastrada");
        }
        boolean ok = menorDistancia <= LIMITE_AREA_VERDE_M + EPSILON;
        String detalhe = String.format(Locale.ROOT, "%.2f m (limite %.0f m)", menorDistancia, LIMITE_AREA_VERDE_M);
        return new RegraResultado("area_verde", ok ? "OK" : "NAO", detalhe);
    }

    private RegraResultado avaliarEnvelope(Zona zona, double areaEnvelope) {
        if (zona == null) {
            return new RegraResultado("envelope_construtivel", "NAO", "Zona nao encontrada");
        }
        boolean ok = areaEnvelope > 0;
        String detalhe = String.format(Locale.ROOT, "area util %.2f m2 (recuos %.2f/%.2f/%.2f m)", areaEnvelope,
                zona.getRecuoFrontalM().doubleValue(), zona.getRecuoLateralM().doubleValue(),
                zona.getRecuoFundoM().doubleValue());
        return new RegraResultado("envelope_construtivel", ok ? "OK" : "NAO", detalhe);
    }

    private Geometry calcularEnvelopeUniforme(Lote lote, Zona zona) {
        if (zona == null) {
            return lote.getGeom().getFactory().createPolygon();
        }
        double menorRecuo = Math.min(zona.getRecuoFrontalM().doubleValue(),
                Math.min(zona.getRecuoLateralM().doubleValue(), zona.getRecuoFundoM().doubleValue()));
        return lote.getGeom().buffer(-menorRecuo);
    }

    private Geometry calcularEnvelopeDirecional(Lote lote, Zona zona, EixoViario eixo) {
        if (zona == null || eixo == null) {
            return null;
        }
        Envelope loteEnvelope = lote.getGeom().getEnvelopeInternal();
        double frontal = zona.getRecuoFrontalM().doubleValue();
        double lateral = zona.getRecuoLateralM().doubleValue();
        double fundo = zona.getRecuoFundoM().doubleValue();

        double minX = loteEnvelope.getMinX() + lateral;
        double maxX = loteEnvelope.getMaxX() - lateral;
        double minY = loteEnvelope.getMinY() + fundo;
        double maxY = loteEnvelope.getMaxY() - fundo;

        Envelope eixoEnvelope = eixo.getGeom().getEnvelopeInternal();
        boolean eixoHorizontal = eixoEnvelope.getHeight() <= eixoEnvelope.getWidth();
        if (eixoHorizontal) {
            if (eixoEnvelope.getMaxY() <= loteEnvelope.getMinY()) {
                minY = loteEnvelope.getMinY() + frontal;
            } else {
                maxY = loteEnvelope.getMaxY() - frontal;
            }
        } else if (eixoEnvelope.getMaxX() <= loteEnvelope.getMinX()) {
            minX = loteEnvelope.getMinX() + frontal;
        } else {
            maxX = loteEnvelope.getMaxX() - frontal;
        }

        if (minX >= maxX - EPSILON || minY >= maxY - EPSILON) {
            return null;
        }
        GeometryFactory factory = new GeometryFactory(new PrecisionModel(), lote.getGeom().getSRID());
        return factory.toGeometry(new Envelope(minX, maxX, minY, maxY));
    }

    private BigDecimal arredondar(double valor) {
        if (Double.isNaN(valor) || Double.isInfinite(valor)) {
            return BigDecimal.ZERO.setScale(2, RoundingMode.HALF_UP);
        }
        return BigDecimal.valueOf(valor).setScale(2, RoundingMode.HALF_UP);
    }
}
