package br.com.geourbano.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.math.BigDecimal;
import java.util.Arrays;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;
import org.locationtech.jts.geom.MultiPolygon;

@Entity
@Table(name = "zoneamento")
public class Zona {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "zona", nullable = false)
    private String zona;

    @JdbcTypeCode(SqlTypes.ARRAY)
    @Column(name = "usos_permitidos", nullable = false, columnDefinition = "text[]")
    private String[] usosPermitidos;

    @Column(name = "taxa_ocupacao_max", nullable = false)
    private BigDecimal taxaOcupacaoMax;

    @Column(name = "coeficiente_aproveitamento_max", nullable = false)
    private BigDecimal coeficienteAproveitamentoMax;

    @Column(name = "gabarito_max_pavimentos", nullable = false)
    private Integer gabaritoMaxPavimentos;

    @Column(name = "recuo_frontal_m", nullable = false)
    private BigDecimal recuoFrontalM;

    @Column(name = "recuo_lateral_m", nullable = false)
    private BigDecimal recuoLateralM;

    @Column(name = "recuo_fundo_m", nullable = false)
    private BigDecimal recuoFundoM;

    @JdbcTypeCode(SqlTypes.GEOMETRY)
    @Column(name = "geom", nullable = false, columnDefinition = "geometry(MultiPolygon,31983)")
    private MultiPolygon geom;

    public boolean permiteUso(String uso) {
        return usosPermitidos != null && Arrays.asList(usosPermitidos).contains(uso);
    }

    public Long getId() {
        return id;
    }

    public void setId(Long id) {
        this.id = id;
    }

    public String getZona() {
        return zona;
    }

    public void setZona(String zona) {
        this.zona = zona;
    }

    public String[] getUsosPermitidos() {
        return usosPermitidos;
    }

    public void setUsosPermitidos(String[] usosPermitidos) {
        this.usosPermitidos = usosPermitidos;
    }

    public BigDecimal getTaxaOcupacaoMax() {
        return taxaOcupacaoMax;
    }

    public void setTaxaOcupacaoMax(BigDecimal taxaOcupacaoMax) {
        this.taxaOcupacaoMax = taxaOcupacaoMax;
    }

    public BigDecimal getCoeficienteAproveitamentoMax() {
        return coeficienteAproveitamentoMax;
    }

    public void setCoeficienteAproveitamentoMax(BigDecimal coeficienteAproveitamentoMax) {
        this.coeficienteAproveitamentoMax = coeficienteAproveitamentoMax;
    }

    public Integer getGabaritoMaxPavimentos() {
        return gabaritoMaxPavimentos;
    }

    public void setGabaritoMaxPavimentos(Integer gabaritoMaxPavimentos) {
        this.gabaritoMaxPavimentos = gabaritoMaxPavimentos;
    }

    public BigDecimal getRecuoFrontalM() {
        return recuoFrontalM;
    }

    public void setRecuoFrontalM(BigDecimal recuoFrontalM) {
        this.recuoFrontalM = recuoFrontalM;
    }

    public BigDecimal getRecuoLateralM() {
        return recuoLateralM;
    }

    public void setRecuoLateralM(BigDecimal recuoLateralM) {
        this.recuoLateralM = recuoLateralM;
    }

    public BigDecimal getRecuoFundoM() {
        return recuoFundoM;
    }

    public void setRecuoFundoM(BigDecimal recuoFundoM) {
        this.recuoFundoM = recuoFundoM;
    }

    public MultiPolygon getGeom() {
        return geom;
    }

    public void setGeom(MultiPolygon geom) {
        this.geom = geom;
    }
}
