# Quickstart: validar a feature 002

Comandos para validar cada cenário da [spec](spec.md). Rodar dentro da distro, em
`~/src/payin-infra`. Contrato dos alvos em [contracts/cli.md](contracts/cli.md).

## Verificação da issue (F1.1)

```bash
task secrets:init && task ca:init && task up:corp
curl -sS -o /dev/null -w '%{http_code}\n' https://mail.localtest.me      # 200, sem -k
curl -sS -o /dev/null -w '%{http_code}\n' http://mail.localtest.me       # 301 (o Traefik usa 301; a spec aceita 301 ou 308)
# repasse por SNI: ver US3-1 abaixo
git ls-files | grep -E '\.(pem|key)$|payin/secrets' || echo "nada versionado"
```

Entrada da pessoa: `task ca:trust-windows`, confirmar a janela do Windows e abrir
`https://mail.localtest.me` no Edge ou no Chrome.

## História 1: segredos e CA

| Cenário | Comando | Esperado |
|---|---|---|
| US1-1 criação | `task secrets:init; stat -c '%a %n' ~/.payin/secrets ~/.payin/secrets/*` | `700` na pasta, `600` em cada um dos 4 arquivos; saída sem valores |
| US1-1 tamanho | `wc -c ~/.payin/secrets/*` | 40 bytes cada (sem quebra de linha) |
| US1-2 idempotência | `md5sum ~/.payin/secrets/* > /tmp/a; stat -c %Y ~/.payin/secrets/* >> /tmp/a; task secrets:init; md5sum ~/.payin/secrets/* > /tmp/b; stat -c %Y ~/.payin/secrets/* >> /tmp/b; diff /tmp/a /tmp/b` | Sem diferença |
| US1-2 só os que faltam | `mv ~/.payin/secrets/tofu-state-passphrase /tmp/; task secrets:init; ls ~/.payin/secrets` | O arquivo volta com valor novo; os outros intactos. Restaurar o original de `/tmp` |
| Borda: arquivo vazio | `cp ~/.payin/secrets/keycloak-db-password /tmp/kdb; : > ~/.payin/secrets/keycloak-db-password; task secrets:init; echo "exit=$?"` | Aviso e `exit` ≠ 0, arquivo não preenchido. Restaurar de `/tmp/kdb` |
| Borda: permissão | `chmod 644 ~/.payin/secrets/gitlab-root-password; task secrets:init; stat -c %a ~/.payin/secrets/gitlab-root-password` | `600`, com aviso |
| US1-3 CA confiada | `task ca:init; openssl verify -CAfile /etc/ssl/certs/ca-certificates.crt ~/.payin/ca/rootCA.pem` | `OK` |
| US1-4 CA não recriada | `md5sum ~/.payin/ca/rootCA.pem; task ca:init; md5sum ~/.payin/ca/rootCA.pem` | Mesmo hash |

## História 2: HTTPS do plano

| Cenário | Comando | Esperado |
|---|---|---|
| US2-1 subida | `time task up:corp; echo "exit=$?"` | `exit=0`; < 60 s com imagens baixadas (SC-004) |
| US2-2 HTTPS | `curl -sS -o /dev/null -w '%{http_code}' https://mail.localtest.me` | `200` |
| US2-3 redirecionamento | `curl -sS -o /dev/null -w '%{http_code} %{redirect_url}' http://mail.localtest.me` | `301 https://mail.localtest.me/` (spec: 301 ou 308) |
| US2-4 Windows | `task ca:trust-windows`; abrir `https://mail.localtest.me` no navegador | Sem aviso de certificado |
| US2-4 Windows (comando) | `curl.exe -sS --ssl-no-revoke -o NUL -w '%{http_code}' https://mail.localtest.me` | `200`. O `curl.exe` usa o repositório do Windows; `--ssl-no-revoke` porque certificados do mkcert não têm lista de revogação (navegadores não exigem) |
| US2-5 down | `task down; docker compose ps -a -q \| wc -l; docker volume ls -q \| grep payin-corp` | `0` contêineres; volume `payin-corp_mailpit-data` existe; portas 80 e 443 livres (`task doctor` volta a passar) |
| US2-6 idempotência | `task up:corp; docker compose ps --format '{{.Name}} {{.CreatedAt}}' > /tmp/a; task up:corp; docker compose ps --format '{{.Name}} {{.CreatedAt}}' > /tmp/b; diff /tmp/a /tmp/b` | Sem diferença |
| US2-7 de dentro da rede | `docker compose run --rm probe -sS -o /dev/null -w '%{http_code}' --cacert /etc/payin/ca.pem https://mail.localtest.me` | `200` |
| US2-8 painel | `curl -sS https://edge.localtest.me/api/http/routers \| jq -r '.[].name'` | Lista as rotas `mail` e `edge` |
| SMTP interno | `printf 'Subject: teste\r\n\r\ncorpo\r\n' \| docker compose run --rm -T probe -sS --url smtp://mailpit:1025/payin.test --mail-from a@payin.test --mail-rcpt b@payin.test --upload-file -; curl -sS https://mail.localtest.me/api/v1/messages \| jq .total` | Total aumenta em 1 |
| Porta SMTP não publicada | `docker compose port mailpit 1025` | Vazio ou `:0` |
| Loopback (FR-016) | `docker compose ps --format '{{.Ports}}'` | Só `127.0.0.1:80` e `127.0.0.1:443` |

## História 3: repasse por SNI

Servidor de teste com certificado próprio, fora da CA local:

```bash
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=teste.localtest.me' \
  -keyout /tmp/teste.key -out /tmp/teste.crt 2>/dev/null
openssl s_server -accept 127.0.0.1:8443 -cert /tmp/teste.crt -key /tmp/teste.key -www -quiet &
```

| Cenário | Comando | Esperado |
|---|---|---|
| US3-1 repassado | `echo \| openssl s_client -connect 127.0.0.1:443 -servername teste.localtest.me 2>/dev/null \| openssl x509 -noout -subject -issuer` | `subject=CN=teste.localtest.me` e o mesmo `issuer` (autoassinado), não a CA local |
| US3-1 resposta | `curl -sS -k https://teste.localtest.me \| head -3` | Página do `s_server` |
| US3-2 sem destino | `kill %1; time curl -sS -k https://teste.localtest.me; echo "exit=$?"` | Falha em < 5 s; `curl https://mail.localtest.me` continua `200` |
| US3-3 corporativo | `echo \| openssl s_client -connect 127.0.0.1:443 -servername mail.localtest.me 2>/dev/null \| openssl x509 -noout -issuer` | `issuer` da CA do mkcert |
| Corporativo sem serviço | `curl -sS -o /dev/null -w '%{http_code}' https://gitlab.localtest.me` | `404`, sem `-k` (certificado da borda) |
| Listas iguais (R5) | `diff <(grep -oE '[a-z]+\.localtest\.me' edge/dynamic/routes.yml \| sort -u) <(docker compose config --format json \| jq -r '.services.traefik.networks."payin-corp".aliases[]' \| sort -u)` | Sem diferença |

## Recursos e segredos

| Item | Comando | Esperado |
|---|---|---|
| SC-005 memória | `for s in traefik mailpit; do docker compose exec -T $s sh -c 'grep '^rss ' /sys/fs/cgroup/memory/memory.stat'; done` | Soma do RSS < 150 MB. O `docker stats` também conta o cache de arquivos, que o kernel libera sob o limite |
| SC-006 nada versionado | `git ls-files \| grep -E '\.(pem\|key)$'` | Vazio |
| Sem valores na saída | `task secrets:init 2>&1 \| grep -F -f <(cat ~/.payin/secrets/*)` | Vazio |
