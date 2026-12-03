package br.com.geourbano.geojson;

import com.fasterxml.jackson.databind.JsonNode;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.locationtech.jts.geom.Coordinate;
import org.locationtech.jts.geom.Geometry;
import org.locationtech.jts.geom.GeometryFactory;
import org.locationtech.jts.geom.LineString;
import org.locationtech.jts.geom.LinearRing;
import org.locationtech.jts.geom.MultiLineString;
import org.locationtech.jts.geom.MultiPolygon;
import org.locationtech.jts.geom.Point;
import org.locationtech.jts.geom.Polygon;
import org.locationtech.jts.geom.PrecisionModel;

public final class GeoJsonUtil {

    private GeoJsonUtil() {
    }

    public static Map<String, Object> featureCollection(Geometry geometria, Map<String, Object> propriedades) {
        Map<String, Object> feature = new LinkedHashMap<>();
        feature.put("type", "Feature");
        feature.put("geometry", paraGeoJson(geometria));
        feature.put("properties", propriedades);

        Map<String, Object> colecao = new LinkedHashMap<>();
        colecao.put("type", "FeatureCollection");
        colecao.put("features", List.of(feature));
        return colecao;
    }

    public static Map<String, Object> paraGeoJson(Geometry geometria) {
        if (geometria == null) {
            return null;
        }
        if (geometria instanceof Point ponto) {
            return geometriaMap("Point", posicao(ponto.getCoordinate()));
        }
        if (geometria instanceof MultiLineString multiLinha) {
            List<Object> linhas = new ArrayList<>();
            for (int i = 0; i < multiLinha.getNumGeometries(); i++) {
                linhas.add(posicoes(((LineString) multiLinha.getGeometryN(i)).getCoordinates()));
            }
            return geometriaMap("MultiLineString", linhas);
        }
        if (geometria instanceof LineString linha) {
            return geometriaMap("LineString", posicoes(linha.getCoordinates()));
        }
        if (geometria instanceof MultiPolygon multiPoligono) {
            List<Object> poligonos = new ArrayList<>();
            for (int i = 0; i < multiPoligono.getNumGeometries(); i++) {
                poligonos.add(aneis((Polygon) multiPoligono.getGeometryN(i)));
            }
            return geometriaMap("MultiPolygon", poligonos);
        }
        if (geometria instanceof Polygon poligono) {
            return geometriaMap("Polygon", aneis(poligono));
        }
        throw new IllegalArgumentException("Tipo de geometria nao suportado: " + geometria.getGeometryType());
    }

    public static Geometry deGeoJson(JsonNode node, int srid) {
        if (node == null || node.isNull()) {
            throw new IllegalArgumentException("Corpo GeoJSON ausente");
        }
        JsonNode geom = node.has("geometry") && !node.get("geometry").isNull() ? node.get("geometry") : node;
        String tipo = geom.path("type").asText(null);
        if (tipo == null) {
            throw new IllegalArgumentException("GeoJSON sem campo 'type'");
        }
        GeometryFactory factory = new GeometryFactory(new PrecisionModel(), srid);
        JsonNode coords = geom.path("coordinates");
        return switch (tipo) {
            case "Point" -> factory.createPoint(coordenada(coords));
            case "MultiPoint" -> factory.createMultiPointFromCoords(coordenadas(coords));
            case "LineString" -> factory.createLineString(coordenadas(coords));
            case "MultiLineString" -> factory.createMultiLineString(linhas(coords, factory));
            case "Polygon" -> poligono(coords, factory);
            case "MultiPolygon" -> multiPoligono(coords, factory);
            default -> throw new IllegalArgumentException("Tipo GeoJSON nao suportado: " + tipo);
        };
    }

    private static Map<String, Object> geometriaMap(String tipo, Object coordenadas) {
        Map<String, Object> mapa = new LinkedHashMap<>();
        mapa.put("type", tipo);
        mapa.put("coordinates", coordenadas);
        return mapa;
    }

    private static List<Double> posicao(Coordinate coordenada) {
        return List.of(coordenada.getX(), coordenada.getY());
    }

    private static List<List<Double>> posicoes(Coordinate[] coordenadas) {
        List<List<Double>> lista = new ArrayList<>(coordenadas.length);
        for (Coordinate coordenada : coordenadas) {
            lista.add(posicao(coordenada));
        }
        return lista;
    }

    private static List<List<List<Double>>> aneis(Polygon poligono) {
        List<List<List<Double>>> aneis = new ArrayList<>();
        aneis.add(posicoes(poligono.getExteriorRing().getCoordinates()));
        for (int i = 0; i < poligono.getNumInteriorRing(); i++) {
            aneis.add(posicoes(poligono.getInteriorRingN(i).getCoordinates()));
        }
        return aneis;
    }

    private static Coordinate coordenada(JsonNode node) {
        return new Coordinate(node.get(0).asDouble(), node.get(1).asDouble());
    }

    private static Coordinate[] coordenadas(JsonNode node) {
        if (!node.isArray()) {
            throw new IllegalArgumentException("Coordenadas GeoJSON invalidas");
        }
        Coordinate[] coordenadas = new Coordinate[node.size()];
        for (int i = 0; i < node.size(); i++) {
            coordenadas[i] = coordenada(node.get(i));
        }
        return coordenadas;
    }

    private static LineString[] linhas(JsonNode node, GeometryFactory factory) {
        LineString[] linhas = new LineString[node.size()];
        for (int i = 0; i < node.size(); i++) {
            linhas[i] = factory.createLineString(coordenadas(node.get(i)));
        }
        return linhas;
    }

    private static LinearRing anel(JsonNode node, GeometryFactory factory) {
        Coordinate[] coordenadas = coordenadas(node);
        if (coordenadas.length < 3) {
            throw new IllegalArgumentException("Anel GeoJSON com menos de 3 coordenadas");
        }
        if (!coordenadas[0].equals2D(coordenadas[coordenadas.length - 1])) {
            Coordinate[] fechado = new Coordinate[coordenadas.length + 1];
            System.arraycopy(coordenadas, 0, fechado, 0, coordenadas.length);
            fechado[coordenadas.length] = coordenadas[0].copy();
            coordenadas = fechado;
        }
        return factory.createLinearRing(coordenadas);
    }

    private static Polygon poligono(JsonNode node, GeometryFactory factory) {
        if (!node.isArray() || node.isEmpty()) {
            throw new IllegalArgumentException("Poligono GeoJSON invalido");
        }
        LinearRing shell = anel(node.get(0), factory);
        LinearRing[] buracos = new LinearRing[Math.max(0, node.size() - 1)];
        for (int i = 1; i < node.size(); i++) {
            buracos[i - 1] = anel(node.get(i), factory);
        }
        return factory.createPolygon(shell, buracos);
    }

    private static MultiPolygon multiPoligono(JsonNode node, GeometryFactory factory) {
        Polygon[] poligonos = new Polygon[node.size()];
        for (int i = 0; i < node.size(); i++) {
            poligonos[i] = poligono(node.get(i), factory);
        }
        return factory.createMultiPolygon(poligonos);
    }
}
