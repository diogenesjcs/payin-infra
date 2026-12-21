# Feature Specification: Borda HTTPS do plano corporativo

**Feature Branch**: `002-corp-edge`

**Created**: 2026-12-21

**Status**: Entregue (2026-12-21)

**Etapas do roadmap**: F1.1 ([issue #6](https://github.com/diogenesjcs/payin-architecture/issues/6))

**Input**: User description: "Segredos locais, CA local e borda do host do plano corporativo: HTTPS válido em `*.localtest.me` no Windows e no WSL, com a borda pronta para os dois planos"

## Clarifications

### Session 2026-12-21

- Q: Os contêineres do plano devem alcançar os endereços corporativos pela borda já nesta feature? → A: Sim, nesta feature; as etapas seguintes só usam.
- Q: Um endereço corporativo das convenções ainda sem serviço deve dar erro na borda ou ir para o cluster? → A: Erro da borda; a lista de endereços corporativos é fixa e nunca vaza para o cluster.
- Q: O painel da borda deve ficar acessível? → A: Sim, somente leitura, em `edge.localtest.me`, registrado nas convenções.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Segredos e CA locais criados com um comando cada (Priority: P1)

A pessoa operadora roda um comando que cria os segredos do bootstrap com valores aleatórios e
outro que cria a CA local e a torna confiável na distro. Rodar de novo não troca nenhum valor
nem a CA, porque os serviços já usam os existentes.

**Why this priority**: todas as etapas seguintes da F1 leem senhas daqui e precisam de
certificados emitidos por esta CA. Sem isso nenhum serviço sobe com HTTPS.

**Independent Test**: numa estação sem `~/.payin/`, rodar os dois comandos, conferir permissões,
conteúdo e confiança; rodar de novo e conferir que nada mudou.

**Acceptance Scenarios**:

1. **Given** uma estação sem `~/.payin/secrets/`, **When** a pessoa roda `task secrets:init`,
   **Then** a pasta existe com permissão 700, cada segredo da lista (FR-002) existe num arquivo
   próprio com permissão 600 e valor aleatório não vazio, e nenhum valor aparece na saída.
2. **Given** os segredos já existem, **When** a pessoa roda `task secrets:init` de novo,
   **Then** nenhum arquivo existente muda (mesmo conteúdo e data de modificação) e só os que
   faltavam são criados.
3. **Given** uma estação sem `~/.payin/ca/`, **When** a pessoa roda `task ca:init`, **Then** a CA
   é criada em `~/.payin/ca/` e um certificado emitido por ela é aceito pelo `curl` da distro sem
   `-k`.
4. **Given** a CA já existe, **When** a pessoa roda `task ca:init` de novo, **Then** a CA não é
   recriada e os certificados já emitidos continuam válidos.

---

### User Story 2 - Ferramentas corporativas por HTTPS válido, sem porta (Priority: P2)

A pessoa sobe o plano corporativo com um comando e abre `https://mail.localtest.me` no navegador
do Windows e com `curl` na distro, sem aviso de certificado. Um acesso por HTTP é redirecionado
para HTTPS. Outro comando para o plano sem apagar dados.

**Why this priority**: é o critério de saída visível da etapa e o caminho que GitLab, Keycloak e
OpenBao vão usar nas etapas seguintes.

**Independent Test**: `task up:corp`, depois os comandos de verificação da issue e a abertura do
endereço no navegador do Windows; `task down` e conferir que nada do plano continua escutando.

**Acceptance Scenarios**:

1. **Given** segredos e CA criados, **When** a pessoa roda `task up:corp`, **Then** o comando
   termina com código 0 só quando a borda e o Mailpit estão prontos para atender.
2. **Given** o plano no ar, **When** a pessoa roda
   `curl -sS -o /dev/null -w '%{http_code}' https://mail.localtest.me` na distro, **Then** a
   resposta é `200`, sem `-k`.
3. **Given** o plano no ar, **When** a pessoa acessa `http://mail.localtest.me`, **Then** a
   resposta é um redirecionamento permanente (301 ou 308) para o mesmo endereço em HTTPS.
4. **Given** a CA confiada no Windows (com aprovação), **When** a pessoa abre
   `https://mail.localtest.me` no navegador do Windows, **Then** a página abre sem aviso de
   certificado.
5. **Given** o plano no ar, **When** a pessoa roda `task down`, **Then** nenhum contêiner do plano
   continua rodando, as portas 80 e 443 ficam livres e os volumes do plano continuam existindo.
6. **Given** o plano no ar, **When** a pessoa roda `task up:corp` de novo, **Then** o comando
   termina com código 0 sem recriar o que já está rodando com a mesma configuração.
7. **Given** o plano no ar, **When** um contêiner ligado à rede do plano faz
   `curl https://mail.localtest.me`, **Then** a resposta é `200`, sem `-k`.
8. **Given** o plano no ar, **When** a pessoa abre `https://edge.localtest.me`, **Then** vê o
   painel da borda, somente leitura, com as rotas configuradas.

---

### User Story 3 - Endereços que não são do plano corporativo vão para o cluster (Priority: P3)

Qualquer `*.localtest.me` que não seja de uma ferramenta corporativa é repassado, sem abrir o
TLS, para `127.0.0.1:8443`, onde ficará o gateway do cluster (F2). Quem termina o TLS é o destino.

**Why this priority**: deixa a borda pronta para a F2 sem mudança, mas o cluster ainda não existe;
por isso a prova é feita com um servidor de teste.

**Independent Test**: com o plano no ar, subir um servidor TLS de teste em 8443 com um
certificado próprio para `teste.localtest.me`, acessar `https://teste.localtest.me` e conferir que
o certificado recebido é o do servidor de teste, não o da borda.

**Acceptance Scenarios**:

1. **Given** um servidor TLS de teste em `127.0.0.1:8443` com certificado para
   `teste.localtest.me`, **When** a pessoa acessa `https://teste.localtest.me`, **Then** a
   resposta vem do servidor de teste e o certificado apresentado é o dele.
2. **Given** nada escutando em 8443, **When** a pessoa acessa `https://teste.localtest.me`,
   **Then** a conexão falha rápido (em até 5 segundos) e os endereços corporativos continuam
   funcionando.
3. **Given** o plano no ar, **When** a pessoa acessa `https://mail.localtest.me`, **Then** o
   certificado apresentado é o da borda, emitido pela CA local.

---

### Edge Cases

- **Segredo existente vazio ou com permissão errada**: `task secrets:init` não sobrescreve o
  valor; corrige a permissão para 600 e avisa do arquivo vazio, terminando com erro.
- **`~/.payin/secrets/` com permissão aberta**: a permissão volta para 700, com aviso.
- **CA existente, mas não confiada na distro** (por exemplo, distro recriada com `~/.payin/`
  restaurado): `task ca:init` reinstala a confiança sem recriar a CA.
- **Docker sem responder** no `task up:corp`: falha no pré-voo, dizendo que o Docker não
  responde, sem tentar subir nada.
- **Contêiner que não fica saudável** no tempo de espera: `task up:corp` termina com código
  diferente de zero, mostra qual serviço falhou e deixa os contêineres no ar para diagnóstico;
  `task down` limpa.
- **`task up:corp` sem segredos ou sem CA**: falha antes de subir qualquer contêiner, dizendo qual
  comando rodar.
- **Porta 80 ou 443 ocupada por outro processo**: `task up:corp` falha identificando a porta, sem
  deixar contêineres pela metade.
- **Certificado da borda perto de vencer ou emitido por outra CA**: `task up:corp` emite um novo
  com a CA local antes de subir.
- **Endereço corporativo planejado mas ainda sem serviço** (por exemplo, `gitlab.localtest.me`
  antes da F1.2, `sonar.localtest.me` até a F6): a borda termina o TLS com o certificado da CA
  local e responde com erro HTTP (404 ou 503), sem repassar ao cluster.
- **Acesso a partir de outra máquina da rede local**: recusado, porque a borda só escuta em
  loopback.
- **Contêiner do plano chamando outra ferramenta pelo endereço público** (por exemplo, um serviço
  enviando requisição para `https://sso.localtest.me` nas etapas seguintes): dentro de um
  contêiner, `*.localtest.me` resolveria para o próprio contêiner. Os contêineres do plano MUST
  chegar à borda por esses endereços e confiar na CA local.
- **Windows sem a CA confiada** (aprovação negada ou ainda não dada): tudo funciona na distro, e o
  navegador do Windows mostra aviso. O README explica como confiar depois.
- **Remover a confiança no Windows**: existe um comando para desfazer, sem apagar a CA.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `task secrets:init` MUST criar `~/.payin/secrets/` com permissão 700 e cada segredo
  num arquivo próprio com permissão 600, conforme as
  [convenções §5](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/conventions.md#5-segredos-locais).
- **FR-002**: A lista de segredos gerados MUST ficar num único lugar versionado (só nomes, nunca
  valores) e incluir, nesta feature, os segredos do bootstrap que as etapas da F1 já nomeiam:
  senha inicial do root do GitLab, senha do admin do Keycloak, senha do banco do Keycloak e frase
  da criptografia do estado do OpenTofu. Features seguintes acrescentam nomes à lista.
- **FR-003**: `task secrets:init` MUST gerar valores aleatórios com pelo menos 32 caracteres,
  nunca sobrescrever um arquivo existente e nunca mostrar valores na saída.
- **FR-004**: `task ca:init` MUST criar a CA local em `~/.payin/ca/` uma única vez e torná-la
  confiável na distro (sistema e `curl`), usando a ferramenta da
  [ADR-0010](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0010-tls-e-dns-locais.md).
- **FR-005**: A confiança da CA no Windows MUST ser um comando separado, só para o usuário atual,
  executado com aprovação da pessoa operadora, e MUST existir um comando que a remove.
- **FR-006**: `task up:corp` MUST subir a borda do host
  ([ADR-0037](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0037-borda-do-host.md))
  e o Mailpit, com as imagens fixadas no repositório, e só terminar com sucesso quando os dois
  estiverem prontos.
- **FR-007**: A borda MUST escutar nas portas 80 e 443 do host, redirecionar 80 para 443 e
  terminar o TLS dos endereços corporativos das
  [convenções §1](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/conventions.md#1-endereços-e-portas)
  com um certificado `*.localtest.me` emitido pela CA local.
- **FR-008**: A borda MUST repassar por SNI, sem terminar o TLS, qualquer outro `*.localtest.me`
  para `127.0.0.1:8443`. A lista de endereços corporativos é fixa (convenções §1, incluindo os
  ainda sem serviço), e um endereço dela nunca é repassado ao cluster.
- **FR-009**: O Mailpit MUST responder em `https://mail.localtest.me` e receber e-mails dos
  contêineres do plano por SMTP dentro da rede do plano, sem porta SMTP publicada no host.
- **FR-010**: Os contêineres ligados à rede do plano MUST alcançar os endereços corporativos pela
  borda, com o certificado aceito, sem configuração própria além de entrar na rede e montar a CA.
- **FR-011**: `task down` MUST parar e remover os contêineres do plano preservando os volumes.
- **FR-012**: `task up:corp` MUST falhar antes de subir contêineres quando faltar um segredo, a CA
  ou uma das portas 80 e 443 estiver ocupada, dizendo o que fazer.
- **FR-013**: `task up:corp`, `task secrets:init` e `task ca:init` MUST ser idempotentes.
- **FR-014**: Nenhum segredo, chave privada ou certificado MUST ser versionado; `git ls-files` não
  lista nada de `~/.payin/` nem arquivos `*.pem` ou `*.key`. As chaves privadas da CA e do
  certificado da borda MUST ter permissão 600.
- **FR-015**: A borda MUST mostrar seu painel, somente leitura, em `https://edge.localtest.me`.
- **FR-016**: As portas do plano MUST ser publicadas só em loopback do host; nenhuma ferramenta do
  plano aceita conexões de outras máquinas da rede.
- **FR-017**: O README MUST listar a ordem dos comandos da etapa e as entradas da pessoa (aprovar a
  confiança no Windows).

### Key Entities

- **Segredo do bootstrap**: nome (versionado), valor (só no disco da estação), etapa que o usa.
- **CA local**: certificado raiz e chave; confiada na distro e, com aprovação, no Windows.
- **Certificado da borda**: curinga `*.localtest.me`, emitido pela CA local, reemitido pelo
  `task up:corp` quando falta, foi emitido por outra CA ou vence em menos de 30 dias.
- **Rota da borda**: endereço, destino e modo (TLS terminado na borda ou repassado por SNI).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: `https://mail.localtest.me` abre sem aviso de certificado no navegador do Windows e
  responde 200 ao `curl` da distro sem `-k`.
- **SC-002**: O repasse por SNI é demonstrado com um servidor de teste em 8443: o certificado
  recebido é o do servidor, não o da borda.
- **SC-003**: Uma segunda execução seguida de `task secrets:init`, `task ca:init` e
  `task up:corp` termina com código 0 e não altera nenhum segredo, a CA nem os contêineres.
- **SC-004**: `task up:corp` com as imagens já baixadas fica pronto em menos de 60 segundos.
- **SC-005**: A borda e o Mailpit juntos usam menos de 150 MB de memória em repouso.
- **SC-006**: `git ls-files` não lista nenhum segredo, chave ou certificado.

## Assumptions

- A estação passa no `task doctor` da feature 001 antes do `task up:corp`. Depois que a borda sobe,
  o item de portas 80 e 443 do diagnóstico falha por desenho (pré-voo); estender o diagnóstico é
  trabalho futuro.
- As imagens da borda e do Mailpit já estão fixadas no `compose.yaml` (F1.0).
- `*.localtest.me` resolve para `127.0.0.1` sem configuração local, no Windows e na distro.
- Com o WSL em modo de rede NAT, as portas publicadas na distro chegam ao Windows por
  `localhost`, como já acontece com o Docker Desktop.
- O navegador de referência do Windows usa o repositório de certificados do Windows (Edge ou
  Chrome). Firefox fica fora do escopo.
- Confiar a CA no Windows pode pedir uma confirmação na tela; essa é a entrada da pessoa listada
  no README.
- A confiança da CA na distro não tem comando para desfazer: a distro é descartável (F0.1), e
  recriá-la remove a confiança.
- O Docker Desktop resolve `host.docker.internal` para o host dentro dos contêineres, inclusive
  para portas escutando só em loopback (medido em 2026-12-21). É assim que a borda alcança o
  `127.0.0.1:8443` do host.
- Os endereços corporativos das fases F1 e F6 são conhecidos pelas convenções; um endereço novo
  exige uma rota nova na borda.
