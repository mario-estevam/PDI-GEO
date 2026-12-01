# Caderno de Queries Espaciais — GeoUrbano

> Documento explicativo do caderno de consultas. Cada conceito é apresentado com o **porquê**, a **função** e um **exemplo** usando os dados sintéticos do projeto.
>
> As queries executáveis estão nesta mesma pasta (`sql/caderno/`), ex.: `01_projecoes_e_formatos.sql`.

---

## 1. O que é este caderno

É a especificação executável e didática das consultas espaciais do GeoUrbano. Ele serve para:

1. Explicar os conceitos de geometria e projeção usados no projeto.
2. Documentar as funções do PostGIS que aparecem nas regras de negócio.
3. Servir de oráculo para os testes de paridade SQL × JTS.
4. Registrar o baseline e a evolução de performance (índices GIST).

A evolução segue as versões: v0.1 (projeções/formatos) → v0.5 (predicados e regras) → v0.8 (performance) → v1.0 (consolidado).

---

## 2. Sistemas de referência (CRS) e SRID

### 2.1 O que é um CRS

Um **CRS (Coordinate Reference System)** define como as coordenadas devem ser interpretadas. Ele determina:

- o **datum** (modelo da Terra);
- se as coordenadas são **geográficas** (graus) ou **projetadas** (metros);
- o **elipsoide** e a projeção cartográfica.

### 2.2 O que é o SRID

**SRID (Spatial Reference IDentifier)** é o código que identifica qual CRS uma geometria usa. O PostGIS usa os códigos **EPSG**.

| SRID | Nome | Unidade | Uso no projeto |
|---|---|---|---|
| `31983` | SIRGAS 2000 / UTM zone 23S | metros | CRS principal (áreas, distâncias, recuos) |
| `4674` | SIRGAS 2000 (geográfico) | graus | dado oficial brasileiro |
| `4326` | WGS 84 (geográfico) | graus | web e GeoJSON |

### 2.3 Por que ter três SRIDs

- Em **graus** (4326/4674), um "grau" não representa uma distância fixa. Não faz sentido somar metros a graus.
- Em **metros** (31983, UTM), `ST_Area` retorna m² e `ST_Distance` retorna metros diretamente.
- Por isso o projeto **armazena em 31983** e **converte para 4326** apenas para publicar na web/GeoJSON.

> Regra prática: **medir em metros (31983 ou `geography`); publicar em 4326.**

### 2.4 As três funções de SRID

| Função | O que faz | Cuidado |
|---|---|---|
| `ST_SRID(geom)` | Retorna o SRID atual da geometria | Só inspeciona, não altera nada |
| `ST_SetSRID(geom, srid)` | **Declara** o SRID sem alterar coordenadas | Se o SRID declarado estiver errado, os resultados ficam errados |
| `ST_Transform(geom, srid)` | **Reprojeta** as coordenadas para outro CRS | É a operação correta para mudar de sistema |

**Exemplo (lote `Bairro 01-Q001-L001`):**

```sql
SELECT ST_SRID(geom) AS srid,
       ST_AsText(ST_Transform(geom, 4326), 6) AS em_4326
FROM lotes
WHERE codigo = 'Bairro 01-Q001-L001';
```

Resultado: `srid = 31983`; a geometria transformada para 4326 vira coordenadas em graus (ex.: `-46.665925 -23.591497`).

---

## 3. Geometria × Geografia

O PostGIS tem dois tipos principais:

| Tipo | Interpretação | Distância/área |
|---|---|---|
| `geometry` | Geometria em um plano (cartesianas) | Na unidade do CRS (m ou graus) |
| `geography` | Geometria na superfície da Terra (geodésica) | Sempre em metros |

**Por que isso importa:** calcular `ST_Area` ou `ST_Distance` sobre uma `geometry` em 4326 usa a unidade do CRS, que é **grau** — o resultado não tem significado físico.

**Exemplo real do projeto:**

```sql
SELECT ST_Area(ST_Transform(geom, 4326))          AS area_em_graus2,
       ST_Area(ST_Transform(geom, 4326)::geography) AS area_em_m2
FROM lotes
WHERE codigo = 'Bairro 01-Q001-L001';
```

| Método | Resultado |
|---|---|
| `geometry` em 4326 | `0.0000000286` (graus², sem sentido) |
| `geography` | `324,0279 m²` |
| `geometry` em 31983 | `324 m²` (valor de projeto) |

---

## 4. Funções de medida

### 4.1 `ST_Area`

Calcula a área de uma geometria.

```sql
-- Área em metros quadrados (CRS projetado 31983)
SELECT ST_Area(geom) AS area_m2
FROM lotes
WHERE codigo = 'Bairro 01-Q001-L001';
-- 324
```

### 4.2 `ST_Distance`

Distância entre duas geometrias.

```sql
-- Distância entre duas geometrias na unidade do CRS
SELECT ST_Distance(a.geom, b.geom) AS dist_m
FROM lotes a, areas_verdes b
WHERE a.codigo = 'Bairro 01-Q001-L001'
LIMIT 1;
```

### 4.3 `ST_DWithin`

Testa se duas geometrias estão dentro de uma distância. É mais eficiente que comparar `ST_Distance(...) < X` porque pode usar o índice espacial.

```sql
-- Lotes a até 300 m de qualquer área verde
SELECT l.codigo
FROM lotes l
JOIN areas_verdes a ON ST_DWithin(l.geom, a.geom, 300)
WHERE l.codigo = 'Bairro 01-Q001-L001';
```

> Em `geometry`, a distância é na unidade do CRS. Em `geography`, `ST_DWithin(geog, geog, 300)` interpreta 300 como **metros**.

---

## 5. Predicados topológicos

Predicados respondem "qual a relação entre duas geometrias?" com `true`/`false`. Eles usam o modelo **DE-9IM** (Dimensionally Extended 9-Intersection Model), que cruza interior, fronteira e exterior das duas geometrias.

| Função | Verdadeiro quando | Exemplo no cadastro |
|---|---|---|
| `ST_Intersects` | Compartilham qualquer ponto | lote × zona; lote × risco |
| `ST_Contains` | A contém B por completo | quadra contém o lote |
| `ST_Within` | A está dentro de B | lote dentro do zoneamento |
| `ST_Touches` | Só se tocam na fronteira | lote encostado no vizinho |
| `ST_Overlaps` | Mesma dimensão e interseção parcial | lote sobreposto a outro lote |
| `ST_Crosses` | Dimensões diferentes que se cruzam | linha (via) cruzando lote |
| `ST_Disjoint` | Não se tocam | lote fora de qualquer risco |
| `ST_Equals` | Geometricamente iguais | conferência de paridade |

**Exemplo (regra de risco):**

```sql
SELECT l.codigo, r.tipo
FROM lotes l
JOIN areas_risco r ON ST_Intersects(l.geom, r.geom)
WHERE l.codigo = 'Bairro 01-Q001-L001';
```

### 5.1 DE-9IM em uma linha

O DE-9IM é uma matriz 3×3 (interior, fronteira, exterior de A × interior, fronteira, exterior de B) onde cada célula indica a dimensão da interseção. Por exemplo, `ST_Intersects` é verdadeiro se **alguma** célula do par (interior-interior, interior-fronteira, fronteira-interior, fronteira-fronteira) for não vazia.

Para inspecionar a relação exata:

```sql
SELECT ST_Relate(a.geom, b.geom) AS matriz_de9im
FROM lotes a, lotes b
WHERE a.codigo = 'Bairro 01-Q001-L001'
  AND b.codigo = 'Bairro 01-Q001-L002';
```

---

## 6. Álgebra de negócio

Operações que **produzem novas geometrias** para as regras urbanísticas.

| Função | O que faz | Uso |
|---|---|---|
| `ST_Buffer` | Cria um polígono ao redor (ou por dentro, com raio negativo) | Envelope construtível, área de influência |
| `ST_Intersection` | Geometria comum entre duas | Área de sobreposição lote × risco |
| `ST_Union` | Une geometrias | Juntar quadras para achar vazios |
| `ST_Difference` | A menos B | Lote menos recuos (envelope) |
| `ST_Translate` | Desloca a geometria | Simular sobreposição cadastral |
| `ST_Scale` | Redimensiona | Variar o tamanho de uma pegada |

**Exemplo (envelope construtível simplificado):**

```sql
-- Recua 3 m em todas as bordas do lote
SELECT ST_Buffer(geom, -3) AS envelope
FROM lotes
WHERE codigo = 'Bairro 01-Q001-L001';
```

> `ST_Buffer` com raio **negativo** encolhe o polígono, simulando os recuos.

---

## 7. Construção e conversão de geometrias

### 7.1 Construção

| Função | Resultado |
|---|---|
| `ST_MakePoint(x, y)` | Ponto |
| `ST_MakeLine(geom, geom)` / `ST_MakeLine(array)` | Linha |
| `ST_MakePolygon(linestring)` | Polígono |
| `ST_MakeEnvelope(xmin, ymin, xmax, ymax, srid)` | Retângulo |
| `ST_Multi(...)` | Converte para a versão Multi* (MultiPolygon, etc.) |

O seed do projeto usa `ST_MakeEnvelope` para gerar os 300.000 lotes como retângulos.

### 7.2 Conversão de formatos

| Função | Formato |
|---|---|
| `ST_AsText` | WKT (texto) |
| `ST_AsBinary` | WKB (binário) |
| `ST_AsGeoJSON` | GeoJSON |
| `ST_AsKML` | KML |
| `ST_GeomFromText` | WKT → geometria |
| `ST_GeomFromGeoJSON` | GeoJSON → geometria |

> `ST_GeomFromGeoJSON` assume que o GeoJSON usa WGS 84 (SRID 4326). Para usar em cálculo, transforme para 31983.

**Exemplo (roundtrip):**

```sql
WITH feature AS (
    SELECT ST_AsGeoJSON(ST_Transform(geom, 4326)) AS geojson
    FROM lotes
    WHERE codigo = 'Bairro 01-Q001-L001'
)
SELECT ST_Area(ST_Transform(ST_GeomFromGeoJSON(geojson), 31983)) AS area_roundtrip_m2
FROM feature;
-- ~323,9996 m²
```

---

## 8. Validação de geometria

| Função | O que faz |
|---|---|
| `ST_IsValid` | `true` se a geometria é topologicamente válida |
| `ST_IsValidReason` | Texto com o motivo da invalidez |
| `ST_MakeValid` | Corrige a geometria inválida |

O projeto cria, propositalmente, 150 lotes inválidos (em `lotes_inconsistentes`) para exercitar a validação.

```sql
SELECT codigo, ST_IsValidReason(geom) AS motivo
FROM lotes_inconsistentes
WHERE tipo_inconsistencia = 'geometria_invalida'
LIMIT 1;
-- Ex.: Self-intersection[330055 7390019]
```

---

## 9. Índices espaciais (GIST)

Um índice **GIST (Generalized Search Tree)** acelera predicados como `ST_Intersects` e `ST_DWithin` usando o **bounding box** de cada geometria. Sem ele, o PostGIS faz *Seq Scan* (varre tudo) e compara geometria por geometria — o que ficou evidente no baseline.

```sql
CREATE INDEX idx_lotes_geom ON lotes USING GIST (geom);
```

- **Antes:** `Parallel Seq Scan` (baseline ~1,2 s para risco × 300 mil lotes).
- **Depois (ET-03):** espera-se *Bitmap Index Scan* e latência na casa dos milissegundos.

> O caderno registra o plano `EXPLAIN (ANALYZE, BUFFERS)` antes e depois para comprovar o uso do índice.

---

## 10. Glossário rápido

| Termo | Significado |
|---|---|
| CRS | Sistema de referência de coordenadas |
| SRID | Código EPSG que identifica o CRS |
| EPSG | Autoridade europeia que cataloga CRS |
| UTM | Projeção universal transversa de Mercator (metros) |
| WKT / WKB | Formatos de texto e binário para geometria |
| DE-9IM | Modelo de 9 interseções para relações topológicas |
| GIST | Índice espacial generalizado |
| Bounding box | Retângulo mínimo que envolve uma geometria |
| Geography | Tipo geodésico (mede em metros na esfera) |
| Geometry | Tipo cartesiano (mede na unidade do CRS) |

---

## 11. Referência aos arquivos do caderno

- `01_projecoes_e_formatos.sql` — v0.1 (projeções, `geometry` × `geography`, conversões).
- `../benchmarks/00_baseline.sql` — baseline antes dos índices.
- Próximos: `02_predicados_topologicos.sql` e `03_regras_urbanisticas.sql` (v0.5, ET-02).
