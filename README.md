# GeoUrbano

Análise de Conformidade Urbanística e Cadastral com PostGIS, Java e GeoServer.

## Stack

| Camada | Tecnologia |
|---|---|
| Banco | PostGIS 16-3.4 |
| Migrações | Liquibase |
| Middleware OGC | GeoServer 2.25.x |
| Java | Java 17 + Spring Boot 3.3 + Hibernate Spatial + JTS + GeoTools |
| Visualização | WMS/WFS + Leaflet |
| Infraestrutura | Docker Compose |

## Estrutura (code-only)

```text
.
├── backend/            # Spring Boot + Liquibase
│   └── src/main/resources/db/changelog/
├── sql/
│   ├── caderno/        # caderno de queries
│   ├── benchmarks/     # baseline e EXPLAIN
│   └── tests/          # testes SQL
├── geoserver/
│   ├── sld/
│   └── requests/
├── frontend/
├── docker-compose.yml
├── .env.example
├── .gitignore
└── README.md
```

Documentação, plano, requisitos e relatórios ficam fora do repositório (na raiz do workspace `PDI/`).

## Como subir o ambiente

1. Crie o `.env` a partir do exemplo e ajuste as senhas:

   ```powershell
   Copy-Item .env.example .env
   ```

2. Suba os serviços:

   ```powershell
   docker compose up -d
   ```

3. Suba o backend para o Liquibase criar o schema e carregar o seed:

   ```powershell
   cd backend
   .\mvnw.cmd spring-boot:run
   ```

   Requisitos para o backend: JDK 17. O `.\mvnw.cmd` baixa o Maven automaticamente; garanta que `JAVA_HOME` aponte para um JDK 17.

4. Acesse:

   - Adminer: http://localhost:8081
   - GeoServer: http://localhost:8080/geoserver
   - Backend: http://localhost:8082

## Migrações (Liquibase)

- Changelogs: `backend/src/main/resources/db/changelog/`.
- Contextos: `seed` (carga sintética), `indices` (GIST na ET-03) e `prod` (sem seed).
- `spring.jpa.hibernate.ddl-auto=validate`; o schema pertence ao Liquibase.
- Não existe mais `db/init`.

Para recarregar do zero:

```powershell
docker compose down -v
docker compose up -d
cd backend
.\mvnw.cmd spring-boot:run
```

## SQL de estudo

- `sql/caderno/` — consultas do caderno.
- `sql/benchmarks/` — baseline e comparação antes/depois.
- `sql/tests/` — testes SQL.

## Estado

- ET-00: preparação do workspace concluída.
- ET-01: fundação Docker, schema, seed e baseline concluídos.
- ET-01R: refatoração code-only + Liquibase concluída.
- ET-02: predicados topológicos e as 6 regras urbanísticas concluídos.
- ET-03: índices GIST, índice parcial, CLUSTER e benchmark p50/p95 concluídos.
- ET-04: próxima etapa, com o núcleo Java (Hibernate Spatial, JTS e API GeoJSON).
