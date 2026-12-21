# Research: Borda HTTPS do plano corporativo

**Feature**: [spec.md](spec.md) · **Plano**: [plan.md](plan.md) · **Data**: 2026-12-21

Cada item resolve uma dúvida do contexto técnico. Os itens marcados com *medido* foram testados
na estação em 2026-12-21.

## R1. Segredos do bootstrap

**Decisão:** `config/secrets.list` tem um nome por linha (comentários com `#`). Nesta feature:
`gitlab-root-password`, `keycloak-admin-password`, `keycloak-db-password`,
`tofu-state-passphrase`. Cada nome vira `~/.payin/secrets/<nome>`.

Geração: `openssl rand -base64 48`, só caracteres alfanuméricos, cortado em 40 caracteres (FR-003).
Alfanumérico evita problemas de escape em variáveis de ambiente e URLs de conexão. Arquivo criado
com `umask 077` e `set -o noclobber`, que impede sobrescrever mesmo numa corrida.

Correções sem sobrescrever (casos de borda): pasta fora de 700 e arquivo fora de 600 voltam ao
modo certo com aviso; arquivo vazio gera erro e código de saída diferente de zero.

**Alternativas rejeitadas:** um único arquivo `.env` com todos os segredos (as convenções pedem um
arquivo por segredo; troca de um valor não mexe nos outros); `pwgen` (mais um pacote; `openssl`
já existe).

## R2. CA local e confiança na distro

**Decisão:** `CAROOT=~/.payin/ca mkcert -install`. O mkcert cria `rootCA.pem` e `rootCA-key.pem`
uma única vez e instala a raiz no repositório do sistema (`/usr/local/share/ca-certificates`,
`update-ca-certificates`), o que usa `sudo` (sem senha nesta distro descartável, F0.1). Rodar de
novo não recria a CA e reinstala a confiança se ela faltar (caso de borda da distro recriada).

O mkcert tenta também o NSS (Firefox e Chrome do Linux) quando o `certutil` do NSS existe; não é
o caso desta distro e não é requisito.

**Alternativas rejeitadas:** `openssl` puro para a CA (a ADR-0010 escolheu o mkcert); confiar só
via `CURL_CA_BUNDLE` (ver Complexity Tracking do plano).

## R3. Confiança no Windows

**Decisão:** comando separado, `task ca:trust-windows`, que roda pelo interop
`certutil.exe -user -addstore Root <rootCA.pem em caminho Windows>`. Vai para o repositório
*Raízes confiáveis* do usuário atual, sem privilégio de administrador. O Windows mostra uma
confirmação na tela: é a entrada da pessoa (FR-005, README).

- Idempotência: antes de adicionar, procura o número de série da raiz com
  `certutil.exe -user -store Root <serial>`; se existir, não faz nada.
- Desfazer: `task ca:untrust-windows` roda `certutil.exe -user -delstore Root <serial>`; a CA em
  `~/.payin/ca/` continua.
- Edge e Chrome usam esse repositório; Firefox não, e está fora do escopo.

*Medido:* `certutil.exe -user -store Root` responde pelo interop da distro.

**Alternativas rejeitadas:** `mkcert.exe -install` no Windows (exige outro binário, fora do
`mise.toml`); repositório da máquina (`-enterprise` ou sem `-user`), que exige administrador.

## R4. Provider de rotas do Traefik

**Decisão:** configuração estática em `edge/traefik.yml` e rotas no provider de arquivo
(`edge/dynamic/`, com `watch`). Sem provider Docker.

- Todas as rotas num lugar revisável; a lista de hosts corporativos é explícita (clarificação 2).
- O Traefik não precisa do socket do Docker, que daria a ele controle do Docker Desktop inteiro.
- Etapas seguintes acrescentam uma rota HTTP em `routes.yml` para o serviço novo.

**Alternativas rejeitadas:** rótulos do Docker por serviço (rotas espalhadas, socket montado;
um host corporativo sem serviço sumiria da borda e iria para o cluster, contra a clarificação 2).

## R5. Roteamento: TLS terminado × repasse por SNI

**Decisão:**

| Entrypoint | Regra | Destino |
|---|---|---|
| `web` (:80) | qualquer host | redireciona para `https` (permanente, 308) |
| `websecure` (:443), TCP | `HostSNIRegexp` de `*.localtest.me` **e não** um dos hosts corporativos | `host.docker.internal:8443`, `tls.passthrough: true` |
| `websecure` (:443), HTTP | `Host(mail.localtest.me)` | Mailpit `:8025` |
| `websecure` (:443), HTTP | `Host(edge.localtest.me)` | `api@internal` (painel) |
| `websecure` (:443), HTTP | host corporativo sem rota | 404 do próprio Traefik, com o certificado da CA local |

No Traefik, roteadores TCP com SNI são avaliados antes dos HTTP no mesmo entrypoint. Por isso a
regra TCP exclui os hosts corporativos: eles caem nos roteadores HTTP ou no 404 da borda, nunca no
cluster (FR-008).

Hosts corporativos (convenções §1): `gitlab`, `registry`, `sso`, `vault`, `mail`, `edge`, `sonar`,
`pact`, sempre com `.localtest.me`. A lista aparece em dois arquivos: na regra TCP de `routes.yml`
e nos aliases de rede do `compose.yaml` (R7). Um teste do quickstart confere que as duas listas são
iguais.

## R6. Repasse ao `127.0.0.1:8443` do host

**Problema:** dentro do contêiner do Traefik, `127.0.0.1` é o próprio contêiner.

**Decisão:** o destino do repasse é `host.docker.internal:8443`, que o Docker Desktop resolve para o
host.

*Medido:* de dentro de um contêiner, `host.docker.internal` alcançou tanto uma porta publicada por
outro contêiner em `127.0.0.1` (caso do kind na F2) quanto um processo da distro escutando em
`127.0.0.1` (caso do servidor de teste da US3).

## R7. Contêineres chegando aos endereços corporativos

**Problema:** dentro de um contêiner, `*.localtest.me` resolve para `127.0.0.1`, o próprio
contêiner (caso de borda da spec, clarificação 1).

**Decisão:** o Traefik entra na rede `payin-corp` com aliases para cada host corporativo. O DNS
interno do Docker responde esses nomes com o IP do Traefik para qualquer contêiner da rede, antes
do DNS público.

Confiança: a raiz da CA é montada só leitura em `/etc/payin/ca.pem` nos contêineres que chamam
outros por HTTPS. Cada serviço das etapas seguintes aponta sua ferramenta para esse arquivo
(variável, truststore ou pasta de certificados, conforme a imagem). Nesta feature, só a sonda usa.

**Alternativas rejeitadas:** `extra_hosts` com IP fixo (exige IP estático na rede); usar nomes de
serviço internos (`http://keycloak:8080`) nas integrações (o OIDC exige o mesmo emissor dentro e
fora, então o endereço público precisa funcionar nos dois lados).

## R8. Certificado da borda

**Decisão:** `corp.sh` emite com `CAROOT=~/.payin/ca mkcert` um certificado para
`*.localtest.me` e `localtest.me`, gravado em `~/.payin/ca/edge/cert.pem` e `key.pem` (600), e
montado só leitura no Traefik. Antes de cada `up:corp`, reemite se:

- o arquivo não existe;
- o emissor não é a CA atual (`openssl verify -CAfile rootCA.pem`);
- vence em menos de 30 dias (`openssl x509 -checkend 2592000`).

O curinga cobre um nível só, que é o caso de todos os hosts corporativos. Os hosts de dois níveis
(`api.dev.localtest.me`) são do cluster, com certificado do cert-manager.

## R9. Sonda de teste dentro da rede

**Problema:** o FR-010 precisa ser provado de dentro de um contêiner da rede, com o certificado
verificado. As imagens fixadas não servem: o Mailpit não tem cliente HTTP, e o `wget` do Traefik é
o do busybox, que não verifica certificado.

**Decisão:** serviço `probe` no compose, imagem `curlimages/curl:8.24.0` com digest, no perfil
`test` (o `task up:corp` não o sobe), na rede `payin-corp` e com a CA montada. Uso:
`docker compose run --rm probe --cacert /etc/payin/ca.pem https://mail.localtest.me`.

**Alternativas rejeitadas:** `apk add curl` num contêiner do Traefik (instalação sem versão, a cada
teste); usar a imagem do GitLab (gigante e de outra etapa).

## R10. Prontidão, pré-voo e idempotência do `up:corp`

**Decisão:**

1. Pré-voo, antes de qualquer contêiner: cada nome de `config/secrets.list` existe e não está
   vazio; `rootCA.pem` existe; as portas 80 e 443 estão livres no Windows e na distro **ou** já
   pertencem ao Traefik deste projeto (para o segundo `up:corp` passar). A checagem de porta
   reaproveita a lógica do `doctor.sh`.
2. Certificado da borda (R8).
3. `docker compose up -d --wait --wait-timeout 90`. Healthchecks: Traefik com
   `traefik healthcheck --ping`; Mailpit com `/mailpit readyz`.

O Compose só recria contêineres cuja configuração mudou, o que dá a idempotência do US2-6.
`task down` é `docker compose down --remove-orphans`, sem `-v` (FR-011).

## R11. Painel da borda

**Decisão:** `api.dashboard: true` sem `api.insecure`; acesso só pela rota `edge.localtest.me`
para `api@internal`. O painel do Traefik é somente leitura por natureza (não altera rotas). Sem
autenticação até o SSO existir; o risco fica contido porque a porta só escuta em loopback (FR-016).
