package br.com.geourbano.repository;

import jakarta.persistence.criteria.Expression;
import org.hibernate.spatial.predicate.JTSSpatialPredicates;
import org.locationtech.jts.geom.Geometry;
import org.springframework.data.jpa.domain.Specification;

public final class SpatialSpecifications {

    private SpatialSpecifications() {
    }

    public static <T> Specification<T> intersecta(String atributo, Geometry geometria) {
        return (root, query, cb) -> {
            Expression<Geometry> caminho = root.<Geometry>get(atributo);
            return JTSSpatialPredicates.intersects(cb, caminho, geometria);
        };
    }

    public static <T> Specification<T> aMenosDe(String atributo, Geometry geometria, double distancia) {
        return (root, query, cb) -> {
            Expression<Geometry> caminho = root.<Geometry>get(atributo);
            return JTSSpatialPredicates.distanceWithin(cb, caminho, geometria, distancia);
        };
    }
}
