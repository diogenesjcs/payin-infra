---
description: "Tarefas da feature 002-corp-edge"
---

# Tasks: Borda HTTPS do plano corporativo

**Input**: Design documents from `/specs/002-corp-edge/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/cli.md](contracts/cli.md), [quickstart.md](quickstart.md)

**Tests**: os testes de cada história são os cenários do [quickstart](quickstart.md), rodados como
comandos (plano: sem framework de teste novo). Cada história termina com a execução deles.

**Organization**: uma fase por história. Uma tarefa = um commit (constituição, fluxo).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: pode rodar em paralelo (arquivos diferentes, sem dependência)
- **[Story]**: história da spec (US1, US2, US3)

---

## Phase 1: Setup

**Purpose**: utilitários comuns aos três scripts

- [ ] T001 Criar `scripts/lib/paths.sh` com `PAYIN_HOME=~/.payin`, `SECRETS_DIR`, `CA_DIR` (`CAROOT`), `EDGE_CERT_DIR=~/.payin/ca/edge` e `SECRETS_LIST=config/secrets.list` (data-model.md `Segredo do bootstrap.valor`, `CA local.raiz`, `Certificado da borda.certificado e chave`)
- [ ] T002 [P] Extrair de `scripts/doctor.sh` a leitura de portas (Windows por `netstat.exe`, distro por `ss`) para `scripts/lib/ports.sh` com a função `port_busy <porta>` (devolve onde está ocupada ou vazio); `doctor.sh` passa a usá-la sem mudar a saída (cenários US2-3 da 001 continuam passando)

---

## Phase 2: Foundational

**Purpose**: lista de segredos, base do pré-voo e das etapas seguintes

- [ ] T003 Criar `config/secrets.list` com `gitlab-root-password`, `keycloak-admin-password`, `keycloak-db-password`, `tofu-state-passphrase`, um por linha, com comentário apontando para as convenções §5 (data-model.md `Segredo do bootstrap.nome`; FR-002)

**Checkpoint**: lista igual à de [research.md §R1](research.md#r1-segredos-do-bootstrap) e às convenções

---

## Phase 3: User Story 1 — Segredos e CA locais (P1) 🎯 MVP

**Goal**: `task secrets:init` e `task ca:init` idempotentes

**Independent Test**: cenários da [História 1 do quickstart](quickstart.md#história-1-segredos-e-ca)

- [ ] T004 [US1] Criar `scripts/secrets-init.sh`: pasta 700; para cada nome de `config/secrets.list`, se o arquivo faltar, gerar 40 caracteres alfanuméricos com `openssl rand` e gravar com `umask 077` e `noclobber`, sem quebra de linha (data-model.md `Segredo do bootstrap.valor`; FR-001, FR-003, research R1)
- [ ] T005 [US1] Em `scripts/secrets-init.sh`: corrigir pasta fora de 700 e arquivo fora de 600 com aviso; arquivo vazio gera ✘ e código ≠ 0 sem ser preenchido; nenhuma linha de saída contém valor (spec, casos de borda; contrato)
- [ ] T006 [P] [US1] Criar `scripts/ca.sh init`: `CAROOT=$CA_DIR mkcert -install`; não recria a CA existente; reinstala a confiança na distro se faltar; chaves com permissão 600 (data-model.md `CA local.chave`, `CA local.confiança na distro`; FR-004, FR-014, research R2)
- [ ] T007 [US1] Em `scripts/ca.sh`: subcomandos `trust-windows` e `untrust-windows` com `certutil.exe -user` pelo interop, idempotentes pelo número de série da raiz; recusa da confirmação dá ✘ e código ≠ 0 (data-model.md `CA local.confiança no Windows`; FR-005, research R3)
- [ ] T008 [US1] Acrescentar ao `Taskfile.yml` os alvos `secrets:init`, `ca:init`, `ca:trust-windows` e `ca:untrust-windows`, finos, chamando os scripts (contrato)
- [ ] T009 [US1] Rodar os cenários da História 1 do quickstart e anotar os resultados para o fechamento da F1.1 (SC-003, parte de segredos e CA)

**Checkpoint**: segredos e CA prontos; US1 entregue

---

## Phase 4: User Story 2 — HTTPS do plano corporativo (P2)

**Goal**: `task up:corp` / `task down` com Traefik e Mailpit, HTTPS válido e contêineres chegando aos hosts corporativos

**Independent Test**: cenários da [História 2 do quickstart](quickstart.md#história-2-https-do-plano)

- [ ] T010 [P] [US2] Criar `edge/traefik.yml`: entrypoints `web` (:80, redireciona para `websecure` com 308) e `websecure` (:443); provider de arquivo em `/etc/traefik/dynamic` com `watch`; `api.dashboard: true` sem `insecure`; `ping`; log de acesso em stdout (research R4, R11)
- [ ] T011 [P] [US2] Criar `edge/dynamic/tls.yml` com o certificado padrão em `/certs/cert.pem` e `/certs/key.pem` (data-model.md `Certificado da borda.nomes`; FR-007)
- [ ] T012 [US2] Criar `edge/dynamic/routes.yml` com as rotas HTTP `mail` (Mailpit `:8025`) e `edge` (`api@internal`) em `websecure` com TLS (data-model.md `Rota da borda.host`, `Rota da borda.destino`; FR-007, FR-015)
- [ ] T013 [US2] Em `compose.yaml`: rede `payin-corp`; serviço `traefik` (`<<: *img-traefik`, portas `127.0.0.1:80:80` e `127.0.0.1:443:443`, `edge/` e `~/.payin/ca/edge` montados só leitura, aliases de rede com os 8 hosts corporativos, healthcheck `traefik healthcheck --ping`, `mem_limit: 128m`); serviço `mailpit` (`<<: *img-mailpit`, volume `mailpit-data`, sem portas no host, healthcheck `/mailpit readyz`, `mem_limit: 64m`) (FR-006, FR-009, FR-010, FR-016, research R7)
- [ ] T014 [US2] Em `compose.yaml`: imagem `curlimages/curl:8.24.0` com digest em `x-images`; serviço `probe` no perfil `test`, na rede `payin-corp`, com `~/.payin/ca/rootCA.pem` em `/etc/payin/ca.pem` (research R9)
- [ ] T015 [US2] Criar `scripts/corp.sh up`: pré-voo (Docker responde; cada segredo de `config/secrets.list` existe e não está vazio; `rootCA.pem` existe; portas 80 e 443 livres por `port_busy` ou já do Traefik deste projeto), sem subir nada se falhar (FR-012, research R10)
- [ ] T016 [US2] Em `scripts/corp.sh up`: emitir o certificado da borda com mkcert quando faltar, divergir da CA ou vencer em < 30 dias, chave 600 (data-model.md `Certificado da borda.validade`; FR-014, research R8)
- [ ] T017 [US2] Em `scripts/corp.sh up`: `docker compose up -d --wait --wait-timeout 90`; em falha, mostrar o serviço não saudável e terminar com ≠ 0 sem derrubar nada (spec, casos de borda; contrato)
- [ ] T018 [US2] Criar `scripts/corp.sh down` (`docker compose down --remove-orphans`, sem `-v`) e os alvos `up:corp` e `down` no `Taskfile.yml` (FR-011, contrato)
- [ ] T019 [US2] README: seção da F1.1 com a ordem dos comandos, a entrada da pessoa (`task ca:trust-windows` e a confirmação do Windows), como desfazer, e o aviso de que `task doctor` acusa 80 e 443 com o plano no ar (FR-017)
- [ ] T020 [US2] Rodar os cenários da História 2 do quickstart, incluindo o navegador do Windows depois de `task ca:trust-windows` **com aprovação do usuário**, e anotar os resultados (SC-001, SC-003, SC-004)

**Checkpoint**: `https://mail.localtest.me` sem aviso no Windows; US2 entregue

---

## Phase 5: User Story 3 — Repasse por SNI ao cluster (P3)

**Goal**: qualquer `*.localtest.me` não corporativo vai para `host.docker.internal:8443` sem abrir o TLS

**Independent Test**: cenários da [História 3 do quickstart](quickstart.md#história-3-repasse-por-sni)

- [ ] T021 [US3] Em `edge/dynamic/routes.yml`: roteador TCP em `websecure` com `HostSNIRegexp` de `*.localtest.me` excluindo os 8 hosts corporativos, `tls.passthrough: true`, serviço TCP para `host.docker.internal:8443` (data-model.md `Rota da borda.modo`; FR-008, research R5, R6)
- [ ] T022 [US3] Rodar os cenários da História 3 do quickstart (servidor de teste em 8443, sem destino, host corporativo, corporativo sem serviço, listas iguais) e anotar os resultados (SC-002)

**Checkpoint**: repasse demonstrado; US3 entregue

---

## Phase 6: Polish & Cross-Cutting

- [ ] T023 Medir memória em repouso com `docker stats` e anotar para o fechamento (SC-005, princípio VII)
- [ ] T024 [P] Conferir `git ls-files` sem segredos, chaves ou certificados e a saída dos alvos sem valores (SC-006, FR-003)
- [ ] T025 Atualizar `specs/README.md` com a 002 (entregue, F1.1) e marcar a spec como entregue

---

## Dependencies & Execution Order

| Fase | Depende de |
|---|---|
| Setup (T001–T002) | — |
| Foundational (T003) | — |
| US1 (T004–T009) | T001, T003 |
| US2 (T010–T020) | US1 (segredos e CA existem), T002 |
| US3 (T021–T022) | US2 (borda no ar) |
| Polish (T023–T025) | US1–US3 |

Dentro das histórias: T004 → T005; T006 → T007; T010, T011 em paralelo → T012 → T013 → T014;
T015 → T016 → T017 → T018.

## Parallel Example

```text
Setup:  T001 e T002 juntos (arquivos diferentes).
US1:    T004 (secrets-init.sh) e T006 (ca.sh) juntos.
US2:    T010 (traefik.yml) e T011 (tls.yml) juntos.
```

## Implementation Strategy

1. **MVP = US1**: segredos e CA já destravam a F1.2 a F1.4 no que é leitura de segredos.
2. **US2**: borda e Mailpit; o fechamento da F1.1 depende do navegador do Windows (aprovação).
3. **US3**: uma rota a mais e a prova com servidor de teste.
4. Cada tarefa vira um commit em Conventional Commits; os cenários de cada história rodam antes de
   passar para a próxima.
