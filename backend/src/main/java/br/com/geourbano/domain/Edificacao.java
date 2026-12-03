package br.com.geourbano.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.math.BigDecimal;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;
import org.locationtech.jts.geom.MultiPolygon;

@Entity
@Table(name = "edificacoes")
public class Edificacao {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "lote_id", nullable = false)
    private Long loteId;

    @Column(name = "pavimentos", nullable = false)
    private Integer pavimentos;

    @Column(name = "area_construida_m2", nullable = false)
    private BigDecimal areaConstruidaM2;

    @Column(name = "fora_do_lote", nullable = false)
    private boolean foraDoLote;

    @JdbcTypeCode(SqlTypes.GEOMETRY)
    @Column(name = "geom", nullable = false, columnDefinition = "geometry(MultiPolygon,31983)")
    private MultiPolygon geom;

    public Long getId() {
        return id;
    }

    public void setId(Long id) {
        this.id = id;
    }

    public Long getLoteId() {
        return loteId;
    }

    public void setLoteId(Long loteId) {
        this.loteId = loteId;
    }

    public Integer getPavimentos() {
        return pavimentos;
    }

    public void setPavimentos(Integer pavimentos) {
        this.pavimentos = pavimentos;
    }

    public BigDecimal getAreaConstruidaM2() {
        return areaConstruidaM2;
    }

    public void setAreaConstruidaM2(BigDecimal areaConstruidaM2) {
        this.areaConstruidaM2 = areaConstruidaM2;
    }

    public boolean isForaDoLote() {
        return foraDoLote;
    }

    public void setForaDoLote(boolean foraDoLote) {
        this.foraDoLote = foraDoLote;
    }

    public MultiPolygon getGeom() {
        return geom;
    }

    public void setGeom(MultiPolygon geom) {
        this.geom = geom;
    }
}
