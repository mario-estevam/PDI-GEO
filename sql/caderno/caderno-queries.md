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
-- FF2F11212 (fronteiras se tocam)
```

### 5.2 Resultados no cadastro (lote de referência)

As queries executáveis estão em `02_predicados_topologicos.sql` (P01–P10). Resultados de ouro:

| Query | Predicado | Par avaliado | Resultado |
|---|---|---|---|
| P01 | `ST_Intersects` | lote 001 × zona | `true` (ZR1) |
| P02 | `ST_Contains` | quadra × lote | `true` |
| P03 | `ST_Within` | lote × zona | `true` |
| P04 | `ST_Touches` | lote 001 × lote 002 | `true` |
| P05 | `ST_Overlaps` | lote 002 × `-OV` | `true`, 162 m² |
| P06 | `ST_Crosses` | eixo × lote | `true` |
| P07 | `ST_Disjoint` | lote 001 × lote 30 | `true` |
| P08 | `ST_Equals` | geometria × ela mesma | `true` |
| P09 | `ST_Covers`/`ST_CoveredBy` | quadra × lote | `true` |
| P10 | `ST_Relate` | lote 001 × 002 | `FF2F11212` |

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

## 7. As 6 regras urbanísticas

As 6 regras combinam os predicados topológicos e a álgebra de negócio para produzir o laudo de conformidade de um lote. As queries executáveis estão em `03_regras_urbanisticas.sql` (R1–R7) e os asserts em `sql/tests/01_regras_urbanisticas.sql`.

**Lote de referência:** `Bairro 01-Q001-L001` — 18 m × 18 m (324 m²), uso `residencial`, zona **ZR1**.

| Regra | O que calcula | Valor de ouro (lote 001) |
|---|---|---|
| R1 uso do solo | `uso_atual` pertence a `usos_permitidos` da zona | `true` (residencial ∈ ZR1) |
| R2 TO/CA | TO = área ocupada / área do lote; CA = área construída / área do lote | TO 0, CA 0 (sem edificação) |
| R3 recuos | recuo frontal / lateral / fundo + distância ao eixo viário | 5 / 2 / 3 m; eixo a 10 m |
| R4 risco | percentual de sobreposição com área de risco | deslizamento alto, 100% |
| R5 integridade | validade, sobreposição, edificação fora, vazio na quadra | válido; 0; 0; 0 m² |
| R6 área verde | distância mínima a área verde ≤ 300 m | 243,24 m (`true`) |
| R7 envelope | `ST_Buffer` negativo com o menor recuo | 196 m² (14 × 14) |

### 7.1 R1 — Uso do solo

Cruza o lote com o zoneamento (`ST_Intersects`) e verifica se o uso atual está na lista de usos permitidos da zona.

```sql
SELECT l.uso_atual, z.zona, l.uso_atual = ANY (z.usos_permitidos) AS uso_permitido
FROM lotes l
JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
WHERE l.codigo = 'Bairro 01-Q001-L001';
-- residencial | ZR1 | true
```

### 7.2 R2 — Taxa de ocupação e coeficiente de aproveitamento

A **taxa de ocupação (TO)** mede quanto do lote é coberto pela projeção das edificações; o **coeficiente de aproveitamento (CA)** mede a área construída total (incluindo pavimentos) em relação à área do lote.

- `TO = Σ ST_Area(ST_Intersection(edif, lote)) / ST_Area(lote)`
- `CA = Σ edificacoes.area_construida_m2 / ST_Area(lote)`

```sql
SELECT
    ROUND((SUM(ST_Area(ST_Intersection(e.geom, l.geom))) / ST_Area(l.geom))::numeric, 4) AS to_calc,
    z.taxa_ocupacao_max,
    ROUND((SUM(e.area_construida_m2) / ST_Area(l.geom))::numeric, 4) AS ca_calc,
    z.coeficiente_aproveitamento_max
FROM lotes l
JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
LEFT JOIN edificacoes e ON e.lote_id = l.id AND e.fora_do_lote = false
WHERE l.codigo = 'Bairro 01-Q001-L001'
GROUP BY l.geom, z.taxa_ocupacao_max, z.coeficiente_aproveitamento_max;
-- to_calc 0 | ca_calc 0 (lote sem edificação)
```

> Caso de borda: o lote `Bairro 01-Q001-L006` tem edificação com pegada de 81 m² e área construída de 567 m², resultando em TO 0,25 (ok) e **CA 1,75 > 1,00** (excede o limite de ZR1).

### 7.3 R3 — Recuos e afastamentos

Os recuos (frontal, lateral e fundo) vêm do zoneamento e medem o afastamento mínimo da edificação em relação aos limites do lote. A distância ao eixo viário mais próximo (`ST_Distance`) referencia o recuo frontal.

```sql
SELECT z.recuo_frontal_m, z.recuo_lateral_m, z.recuo_fundo_m,
       MIN(ST_Distance(l.geom, v.geom)) AS distancia_eixo_m
FROM lotes l
JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
CROSS JOIN eixos_viarios v
WHERE l.codigo = 'Bairro 01-Q001-L001'
GROUP BY z.recuo_frontal_m, z.recuo_lateral_m, z.recuo_fundo_m;
-- 5 | 2 | 3 | 10
```

### 7.4 R4 — Lote em área de risco

`ST_Intersects` encontra as áreas de risco que tocam o lote; `ST_Intersection` quantifica o percentual de sobreposição para graduar a restrição.

```sql
SELECT r.tipo, r.grau,
       ROUND((ST_Area(ST_Intersection(l.geom, r.geom)) / ST_Area(l.geom) * 100)::numeric, 2) AS pct
FROM lotes l
JOIN areas_risco r ON ST_Intersects(l.geom, r.geom)
WHERE l.codigo = 'Bairro 01-Q001-L001';
-- deslizamento | alto | 100.00
```

### 7.5 R5 — Integridade cadastral

Quatro verificações: validade da geometria (`ST_IsValid`), sobreposição com lotes inconsistentes (`ST_Overlaps`), edificação fora do lote (`fora_do_lote`) e vazios na quadra (`ST_Difference` entre a quadra e a união dos lotes).

```sql
-- Vazio na quadra: area da quadra nao coberta pelos lotes
SELECT q.codigo,
       ROUND((ST_Area(q.geom) - ST_Area(ST_Union(l.geom)))::numeric, 2) AS vazio_m2
FROM quadras q
JOIN lotes l ON l.quadra_id = q.id
WHERE q.codigo = 'Bairro 01-Q001'
GROUP BY q.codigo, q.geom;
-- Bairro 01-Q001 | 0.00
```

### 7.6 R6 — Área verde acessível

Mede a distância mínima do lote a qualquer área verde e valida o limite de acessibilidade (300 m), usando `ST_DWithin` quando o objetivo é filtrar (com índice) e `ST_Distance` quando o objetivo é medir.

```sql
SELECT ROUND(MIN(ST_Distance(l.geom, a.geom))::numeric, 2) AS dist_min_m,
       MIN(ST_Distance(l.geom, a.geom)) <= 300 AS dentro_de_300m
FROM lotes l CROSS JOIN areas_verdes a
WHERE l.codigo = 'Bairro 01-Q001-L001'
GROUP BY l.codigo;
-- 243.24 | true
```

### 7.7 R7 (extra) — Envelope construtível

Aplica os recuos encolhendo o lote com `ST_Buffer` negativo. Como o lote de referência tem 18 × 18 m e o recuo lateral de ZR1 é 2 m, o envelope resulta em 14 × 14 m = 196 m².

```sql
SELECT ROUND(ST_Area(ST_Buffer(l.geom, -z.recuo_lateral_m))::numeric, 2) AS area_envelope_m2
FROM lotes l
JOIN zoneamento z ON ST_Intersects(l.geom, z.geom)
WHERE l.codigo = 'Bairro 01-Q001-L001';
-- 196.00
```

> O envelope direcional (recuos frontal/lateral/fundo distintos) é resolvido em JTS na ET-04 e comparado na paridade SQL × JTS.

---

## 8. Construção e conversão de geometrias

### 8.1 Construção

| Função | Resultado |
|---|---|
| `ST_MakePoint(x, y)` | Ponto |
| `ST_MakeLine(geom, geom)` / `ST_MakeLine(array)` | Linha |
| `ST_MakePolygon(linestring)` | Polígono |
| `ST_MakeEnvelope(xmin, ymin, xmax, ymax, srid)` | Retângulo |
| `ST_Multi(...)` | Converte para a versão Multi* (MultiPolygon, etc.) |

O seed do projeto usa `ST_MakeEnvelope` para gerar os 300.000 lotes como retângulos.

### 8.2 Conversão de formatos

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

## 9. Validação de geometria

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

## 10. Índices espaciais (GIST) e performance

### 10.1 Por que GIST

Um índice **GIST (Generalized Search Tree)** acelera predicados como `ST_Intersects` e `ST_DWithin` usando o **bounding box** de cada geometria. Sem ele, o PostGIS faz *Seq Scan* (varre tudo) e compara geometria por geometria — o que ficou evidente no baseline (ET-01R).

```sql
CREATE INDEX idx_lotes_geom ON lotes USING GIST (geom);
```

- **Antes:** `Parallel Seq Scan` (baseline de 1283 ms para risco × 300 mil lotes).
- **Depois (ET-03):** `Bitmap Index Scan`/`Index Scan` com latência na casa dos milissegundos em filtros seletivos.

> O caderno registra o plano `EXPLAIN (ANALYZE, BUFFERS)` antes e depois para comprovar o uso do índice.

### 10.2 Índices do projeto (changeset `005-indices-gist.sql`)

| Tipo | Índices |
|---|---|
| GIST (geometria) | `idx_bairros_geom`, `idx_quadras_geom`, `idx_zoneamento_geom`, `idx_lotes_geom`, `idx_edificacoes_geom`, `idx_areas_risco_geom`, `idx_areas_verdes_geom`, `idx_lotes_inconsistentes_geom` |
| btree (relacionamentos) | `idx_quadras_bairro`, `idx_lotes_bairro`, `idx_lotes_quadra`, `idx_edificacoes_lote` |
| GIST parcial | `idx_lotes_geom_bairro_01` em `lotes(geom) WHERE bairro_id = 1` |

Após a criação: `CLUSTER lotes USING idx_lotes_geom` e `VACUUM ANALYZE` (fora da transação do Liquibase).

### 10.3 EXPLAIN antes × depois (resumo)

| Query | Antes (baseline) | Depois (GIST) |
|---|---|---|
| Q1 risco × lotes | `Parallel Seq Scan`, 1283 ms | `Bitmap Index Scan`, ~622 ms |
| Q2 zoneamento × lotes | `Parallel Seq Scan`, 918 ms | `Index Scan`, ~371 ms |
| Q3 análise de um lote | `Seq Scan` nas camadas, 0,498 ms | `Index Scan` em 4 índices, 0,398 ms |
| Q5 viewport (bbox) | `Parallel Seq Scan`, ~45 ms | `Bitmap Index Scan`, ~1,8 ms |

A galeria completa está em `docs/evidencias/etapa-03-galeria-explain.md` (fora do repositório).

### 10.4 Índice parcial por bairro

O índice parcial só indexa as linhas do bairro 1, ficando menor que o índice total. O planejador o escolhe quando a consulta filtra `bairro_id = 1`:

```sql
-- Q4: risco no bairro 1
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM lotes l
JOIN areas_risco r ON ST_Intersects(l.geom, r.geom)
WHERE l.bairro_id = 1;
-- Index Scan using idx_lotes_geom_bairro_01 (~22 ms para 11.157 lotes)
```

### 10.5 Quando o índice não resolve tudo

O índice acelera o **acesso**, mas não elimina o custo de **processar muitas linhas de saída**:

- Q1 (risco × lotes) devolve ~97 mil interseções reais, porque as 3 áreas de risco cobrem ~32% da área urbana.
- Q2 (zoneamento × lotes) devolve os 300 mil lotes, porque o zoneamento cobre toda a cidade.

Nesses casos o ganho é de 26%–35% (emulação sem índice) ou 52%–60% (baseline histórico). O ganho ≥90% aparece em filtros seletivos, como o viewport Q5 (97%).

### 10.6 Latência p50/p95 (5 execuções, ET-03)

| Query | p50 com índice | p95 com índice | p95 sem índice | Ganho p95 |
|---|---|---|---|---|
| Q1 risco × lotes | 611,8 ms | 681,1 ms | 1051,4 ms | 35,2% |
| Q2 zoneamento × lotes | 303,4 ms | 339,0 ms | 456,0 ms | 25,7% |
| Q3 análise de um lote | 0,700 ms | **0,885 ms** | — | — |
| Q4 índice parcial bairro 1 | 16,4 ms | 22,8 ms | — | — |
| Q5 viewport bbox bairro 1 | 1,068 ms | **1,236 ms** | 41,3 ms | **97,0%** |
| Q6 busca de lote por geometria | 0,108 ms | 0,191 ms | — | — |

> Gate ET-03: p95 < 100 ms na análise de um lote (0,885 ms) e redução ≥ 90% em filtro seletivo (97,0%).

### 10.7 `ST_Subdivide` (opção avaliada)

`ST_Subdivide` reduz o bounding box de polígonos grandes e pode ajudar camadas com muitos vértices. Não foi aplicado: os polígonos de risco são poucos e simples, e o custo dominante é a cardinalidade de saída. Fica documentado como opção futura.

---

## 11. Glossário rápido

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

## 12. Referência aos arquivos do caderno

- `01_projecoes_e_formatos.sql` — v0.1 (projeções, `geometry` × `geography`, conversões).
- `02_predicados_topologicos.sql` — v0.5 (predicados DE-9IM, P01–P10).
- `03_regras_urbanisticas.sql` — v0.5 (as 6 regras R1–R6 + envelope R7).
- `04_performance_indices.sql` — v0.8 (índices GIST, índice parcial, EXPLAIN e p50/p95).
- `../tests/01_regras_urbanisticas.sql` — asserts com valores de ouro (suíte verde, 14/14).
- `../benchmarks/00_baseline.sql` — baseline antes dos índices.
- `../benchmarks/01_apos_indices.sql` — benchmark depois dos índices (6 workloads, 5 execuções, p50/p95).
- Próximo: consolidação v1.0 na ET-05 (paridade SQL × JTS).
