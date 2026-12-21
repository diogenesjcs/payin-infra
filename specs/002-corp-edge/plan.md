# Implementation Plan: Borda HTTPS do plano corporativo

**Branch**: `002-corp-edge` | **Date**: 2026-12-21 | **Spec**: [spec.md](./spec.md)

**Etapa**: F1.1 ([issue #6](https://github.com/diogenesjcs/payin-architecture/issues/6))

## Summary

Três scripts idempotentes, chamados por alvos finos do Taskfile: `secrets-init.sh` gera os
segredos listados em `config/secrets.list`; `ca.sh` cria a CA com mkcert em `~/.payin/ca/`, confia
nela na distro e, por comando separado, no Windows do usuário atual; `corp.sh` faz o pré-voo, emite
o certificado curinga da borda e sobe o `compose.yaml` com `--wait`. O compose ganha o Traefik
(portas 80 e 443 só em loopback, rotas por arquivo) e o Mailpit, numa rede `payin-corp` em que o
Traefik responde pelos nomes corporativos. O que não é corporativo segue por SNI para
`host.docker.internal:8443`. Detalhes em [research.md](research.md).

## Technical Context

**Language/Version**: Bash 5 (scripts), Taskfile v3, Compose Specification, YAML do Traefik v3

**Primary Dependencies**: Traefik v3.8.3, Mailpit v1.35.1 (imagens fixadas na F1.0), mkcert 1.4.4,
openssl (da distro), Docker Desktop 28.5; sonda de teste `curlimages/curl` 8.24.0
([R9](research.md#r9-sonda-de-teste-dentro-da-rede))

**Storage**: arquivos em `~/.payin/` (segredos, CA, certificado da borda); volume `mailpit-data`

**Testing**: cenários de aceite como comandos no [quickstart.md](quickstart.md); sem framework novo

**Target Platform**: distro `Ubuntu-24.04` no WSL2; Windows 11 com Docker Desktop (Edge ou Chrome)

**Project Type**: repositório de infraestrutura (scripts, compose e configuração)

**Performance Goals**: `task up:corp` pronto em < 60 s com imagens baixadas (SC-004)

**Constraints**: portas só em loopback; nenhum segredo ou chave no Git; tudo idempotente; confiança
no Windows só com aprovação

**Scale/Scope**: 2 serviços, 4 segredos, 1 certificado curinga, 8 endereços corporativos fixos

## ADRs aplicáveis

| ADR | Como se aplica |
|---|---|
| [0003](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0003-ambiente-local-com-fidelidade-corporativa.md) | Plano corporativo em compose; Mailpit como SMTP de teste |
| [0010](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0010-tls-e-dns-locais.md) | `*.localtest.me` e CA local com mkcert |
| [0028](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0028-iac-com-opentofu-e-taskfile.md) | Alvos do Taskfile finos, lógica em scripts |
| [0036](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0036-politica-de-versoes.md) | Imagens com tag e digest no `compose.yaml` |
| [0037](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0037-borda-do-host.md) | Traefik na borda: TLS terminado nos hosts corporativos, SNI para o kind |
| [Convenções §1 e §5](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/conventions.md) | Endereços, portas em loopback, `~/.payin/secrets/` e `~/.payin/ca/` |

Nenhuma ferramenta nova de plataforma. A sonda `curlimages/curl` é utilitário de teste, como o
`jq` na 001, e fica num perfil que o `task up:corp` não sobe.

## Consumo de recursos

| Componente | Esperado em repouso | Limite no compose |
|---|---|---|
| Traefik | 40 a 60 MB | 128 MB |
| Mailpit | 15 a 30 MB | 64 MB |
| Total | < 150 MB (SC-005) | 192 MB |
| Disco | ~250 MB de imagens; volume do Mailpit pequeno | — |

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Princípio | Verificação | Resultado |
|---|---|---|
| I. Tudo como código | `compose.yaml`, `edge/*.yml`, `config/secrets.list`, `scripts/*.sh`, `Taskfile.yml` | ✔ |
| II. Recriável sem passos manuais | Todos os alvos idempotentes; a única entrada (confirmar a CA no Windows) fica listada no README e na issue | ✔ |
| III. Nenhum segredo no Git | Valores só em `~/.payin/`; a lista versionada tem só nomes; `.gitignore` já cobre `*.pem` e `*.key` | ✔ |
| IV. Versões fixadas no código | Imagens com digest; mkcert pelo `mise.toml`; sonda também com digest | ✔ |
| V. Decisões vêm das ADRs | Traefik e mkcert por ADR; endereços e caminhos pelas convenções (atualizadas em `a440fdd`) | ✔ |
| VI. Verificável por comando | Cada cenário da spec tem comando no quickstart | ✔ |
| VII. Orçamento de recursos | Consumo declarado acima, com limite no compose; medição no fechamento da etapa | ✔ |

Reavaliação após a fase 1: sem mudanças. **Gate aprovado**, com uma exceção registrada abaixo.

## Complexity Tracking

| Exceção | Por que é necessária | Alternativa mais simples rejeitada |
|---|---|---|
| `task ca:init` usa `sudo` (a 001 evitava `sudo` nos alvos) | Confiar na CA no sistema da distro exige gravar em `/usr/local/share/ca-certificates` e rodar `update-ca-certificates`; o `curl` da distro só aceita o certificado assim (US1-3) | Exportar `CURL_CA_BUNDLE` no `~/.bashrc`: só vale para o `curl` em shells interativos, não para outras ferramentas nem scripts |

## Project Structure

### Documentation (this feature)

```text
specs/002-corp-edge/
├── spec.md
├── plan.md              # este arquivo
├── research.md          # fase 0
├── data-model.md        # fase 1
├── quickstart.md        # fase 1: verificação da issue e cenários
├── contracts/
│   └── cli.md           # contrato dos alvos task desta feature
├── checklists/
│   └── requirements.md
└── tasks.md             # /speckit-tasks
```

### Source Code (repository root)

```text
compose.yaml             # traefik, mailpit, probe (perfil test); rede payin-corp
config/
└── secrets.list         # nomes dos segredos do bootstrap (FR-002)
edge/
├── traefik.yml          # configuração estática: entrypoints, provider de arquivo, painel, ping
└── dynamic/
    ├── tls.yml          # certificado padrão (curinga da CA local)
    └── routes.yml       # rotas HTTP corporativas e rota TCP de repasse por SNI
scripts/
├── secrets-init.sh      # task secrets:init
├── ca.sh                # task ca:init | ca:trust-windows | ca:untrust-windows
├── corp.sh              # task up:corp | down (pré-voo, certificado da borda, compose)
└── lib/
    ├── output.sh        # já existe (✔/✘)
    └── paths.sh         # caminhos de ~/.payin e da CA, compartilhados
Taskfile.yml             # alvos novos
README.md                # ordem dos comandos da F1.1 e entrada da pessoa (FR-017)
```

**Structure Decision**: mesmo padrão da 001: lógica em `scripts/`, alvos finos. A configuração do
Traefik fica em `edge/`, montada só leitura no contêiner; nada de rótulos do Docker para rotas,
porque o provider de arquivo deixa todas as rotas revisáveis num lugar só e não exige montar o
socket do Docker no Traefik ([R4](research.md#r4-provider-de-rotas-do-traefik)).
