# Constituição do payin-infra

Repositório de infraestrutura do laboratório pay-in: estação de trabalho, plano corporativo
(GitLab, Keycloak, OpenBao, borda do host) e cluster local. As decisões ficam no repositório de
arquitetura ([payin-architecture](https://github.com/diogenesjcs/payin-architecture)); aqui fica a
implementação.

## Princípios

### I. Tudo como código

Todo recurso da plataforma MUST nascer de um arquivo versionado neste repositório: `mise.toml`,
`Taskfile.yml`, `compose.yaml`, módulos do OpenTofu, manifestos e scripts.

- Nenhuma configuração feita só em interface web ou em comando avulso é considerada entregue.
- Uma correção manual de emergência MUST virar código no mesmo dia ou ser desfeita.

**Por quê:** só o que está no Git pode ser revisado, recriado e reproduzido em outra máquina.

### II. Recriável sem passos manuais (inegociável)

O ambiente MUST poder ser destruído e recriado do zero apenas com comandos `task`.

- Todo alvo do `Taskfile.yml` MUST ser idempotente: rodar duas vezes seguidas dá o mesmo
  resultado e não falha.
- Entradas do usuário (senhas iniciais, aprovações, login no navegador) MUST estar listadas no
  README e na issue da etapa. Fora delas, nenhum passo manual é permitido.
- Cada fase registra o tempo de recriação medido.

**Por quê:** é o critério de pronto de todas as fases do roadmap.

### III. Nenhum segredo no Git

Nenhum segredo MUST ser commitado, nem cifrado.

- Segredos do bootstrap ficam em `~/.payin/secrets/` (pasta 700, arquivos 600), gerados por
  `task secrets:init`, que nunca sobrescreve valores existentes.
- Depois que o OpenBao existe, segredos novos MUST nascer nele.
- O repositório tem `.env.example` só com nomes e `.gitignore` com `.env` e o estado do OpenTofu.

**Por quê:** a regra vale igual em produção, e o repositório é público.

### IV. Versões fixadas no código

Toda ferramenta, imagem, chart e provider MUST ter versão fixada no código, conforme a
[ADR-0036](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0036-politica-de-versoes.md).

- Ferramentas da estação em `mise.toml`; imagens com tag e digest; providers com lock file.
- `latest`, faixas de versão e instalação sem versão são proibidos.
- `task doctor` MUST falhar quando a versão instalada divergir da fixada.
- Versões são fixadas no plano do bloco que introduz o componente e mudam só por correção de
  segurança ou bug que bloqueie o trabalho.

**Por quê:** recriar o ambiente MUST dar o mesmo resultado em qualquer dia.

### V. Decisões vêm das ADRs

Ferramentas, produtos e padrões MUST seguir as ADRs do repositório de arquitetura.

- Uma escolha não coberta por ADR interrompe o trabalho: a etapa recebe o rótulo `decisao` e uma
  ADR nova é proposta ao usuário antes de continuar.
- Nomes, hosts, portas, namespaces e caminhos MUST vir de
  [`docs/conventions.md`](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/conventions.md).
  Item ausente é decidido e registrado lá antes do uso.

**Por quê:** evita decisões implícitas espalhadas no código.

### VI. Verificável por comando

Cada capacidade entregue MUST ter um comando que prova que funciona.

- Critérios de aceite das specs são escritos como comandos com resultado esperado.
- Os comandos de verificação vão para o `quickstart.md` da feature e, quando fizer sentido, para
  o `task doctor`.

**Por quê:** "funciona na minha máquina" não é critério de saída.

### VII. Orçamento de recursos

A estação tem 32 GB de RAM e o WSL recebe 24 GB.

- Componentes novos MUST declarar no plano o consumo de memória esperado.
- A etapa MUST registrar o consumo medido e compará-lo com o orçamento do roadmap.
- Componentes que não cabem no perfil em uso ficam em perfis opcionais, desligados por padrão.

**Por quê:** o ambiente inteiro precisa caber numa máquina de desenvolvimento.

## Restrições adicionais

- **Sem menções a empresas, empregadores ou projetos reais** em arquivos, commits, issues ou
  comentários. Nomes de ferramentas e produtos podem ser citados.
- **Documentação em português**, com frases curtas e tabelas para comparações. Identificadores,
  comandos e código ficam em inglês.
- **Operação dentro do WSL** (distro `Ubuntu-24.04`), com o clone no sistema de arquivos Linux,
  nunca em `/mnt/c`.
- **Ações que mudam a máquina** (distros, `.wslconfig`, Docker Desktop, confiança em CA no Windows)
  exigem aprovação explícita do usuário antes de rodar.

## Fluxo de desenvolvimento

- **Um bloco do roadmap = uma feature** `specs/NNN-*` ([ADR-0039](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0039-roadmap-condensado-e-sdd-por-bloco.md)), seguindo o
  [processo SDD](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/sdd-process.md)
  (§11 para repositórios de plataforma).
- **Specs descrevem capacidades**, verificáveis por comando. Ferramentas aparecem na spec só
  quando uma ADR já as decidiu.
- **Portões obrigatórios:** `clarify` até zerar `[NEEDS CLARIFICATION]`; `checklist` com foco em
  operação (recriação, idempotência, segredos, portas, memória); `analyze` limpo; spec, plano,
  checklist e tarefas revisados pelo usuário **num único PR por bloco**; `converge` até
  `Converged` antes do PR de implementação.
- **Checklists e aprovações são do usuário.** O agente nunca marca checklist nem aprova spec ou
  plano, salvo instrução explícita do usuário.
- **Specs entregues não mudam** (*flow-forward*): mudança de comportamento gera feature nova com
  `Substitui:` ou `Estende:`, e `specs/README.md` é atualizado no mesmo commit.
- **Commits** seguem Conventional Commits. Uma tarefa = um commit.

## Governança

Esta constituição vale acima de qualquer outra prática do repositório. Em conflito com uma ADR, a
ADR vence e esta constituição é emendada.

- **Emendas** são feitas com `/speckit-constitution`, num commit próprio, com aprovação do usuário.
- **Versionamento semântico:** MAJOR remove ou redefine princípio; MINOR acrescenta princípio ou
  seção; PATCH corrige redação.
- **Conformidade:** todo plano MUST ter a seção de verificação da constituição, e o `analyze`
  trata violação como problema crítico.
- **Orientação de sessão** para agentes fica em `AGENTS.md`.
- **A partir da F5**, o preset `payin-base` é aplicado e esta constituição permanece como
  acréscimo de infraestrutura.

**Versão**: 1.1.0 | **Ratificada**: 2026-12-21 | **Última emenda**: 2026-12-21
