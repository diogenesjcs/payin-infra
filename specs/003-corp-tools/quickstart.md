# Quickstart: validar a feature 003

Comandos para validar cada cenário da [spec](spec.md). Rodar dentro da distro, em
`~/src/payin-infra`. Contrato dos alvos em [contracts/cli.md](contracts/cli.md).

## Verificação da issue (F1.2)

```bash
task secrets:init && task up:corp && task vault:init     # vault:init só na primeira vez
task tofu:apply && task tofu:apply                       # segundo apply: "No changes" nos três
curl -sS -o /dev/null -w '%{http_code}\n' https://gitlab.localtest.me/users/sign_in   # 200
curl -sS https://sso.localtest.me/realms/corp/.well-known/openid-configuration | jq -r .issuer
task down && task up:corp
bao status -address=https://vault.localtest.me | grep Sealed                          # false
```

Entrada da pessoa: no navegador do Windows, abrir `https://gitlab.localtest.me`, clicar em
"Keycloak" e entrar com `teste-dev` e a senha de `~/.payin/secrets/keycloak-teste-dev-password`.

## Atalhos usados abaixo

```bash
S=~/.payin/secrets
KC=$(curl -sS https://sso.localtest.me/realms/master/protocol/openid-connect/token \
  -d grant_type=password -d client_id=admin-cli -d username=admin \
  --data-urlencode "password@$S/keycloak-admin-password" | jq -r .access_token)
kc() { curl -sS -H "Authorization: Bearer $KC" "https://sso.localtest.me/admin/realms/$1"; }
gl() { curl -sS -H "PRIVATE-TOKEN: $(cat $S/gitlab-admin-token)" "https://gitlab.localtest.me/api/v4/$1"; }
export BAO_ADDR=https://vault.localtest.me
export BAO_TOKEN=$(cat $S/openbao-root-token)   # só nesta shell de teste
```

## História 1: ferramentas no ar

| Cenário | Comando | Esperado |
|---|---|---|
| US1-1 | `task up:corp; echo "exit=$?"; docker compose ps --format '{{.Service}} {{.Status}}'` | `exit=0`; seis serviços `healthy` |
| US1-2 | `curl -sS -o /dev/null -w '%{http_code}\n' https://gitlab.localtest.me/users/sign_in` | `200` |
| US1-3 | `curl -sS -o /dev/null -w '%{http_code}\n' -D - https://registry.localtest.me/v2/ \| grep -iE '^(HTTP\|www-authenticate)'` | `401` e `Www-Authenticate: Bearer realm="https://gitlab.localtest.me/jwt/auth"` |
| US1-4 | `curl -sS https://sso.localtest.me/realms/master/.well-known/openid-configuration \| jq -r .issuer` | `https://sso.localtest.me/realms/master` |
| US1-5 | `timeout 5 bash -c 'exec 3<>/dev/tcp/127.0.0.1/2222; head -c 20 <&3'` | `SSH-2.0-...` |
| Package Registry | `docker compose exec -T gitlab gitlab-rails runner 'puts Gitlab.config.packages.enabled'` | `true` |
| US1-6 | `task vault:init; stat -c '%a %n' $S/openbao-*; bao status \| grep -E 'Initialized\|Sealed'` | `600` nos dois; `Initialized true`, `Sealed false`; saída sem chave nem token |
| US1-7 | `md5sum $S/openbao-* > /tmp/a; task vault:init; md5sum $S/openbao-* \| diff /tmp/a -` | "já inicializado"; sem diferença |
| US1-8 | `task down && task up:corp && bao status \| grep Sealed` | `Sealed false` |
| US1-9 | `gl projects?search=gitops \| jq length` antes e depois de `task down && task up:corp` | Mesmo número (dados preservados) |
| Cofre não inicializado (borda) | Primeira subida, antes do `vault:init` | `exit=0` com aviso "rode task vault:init" |
| Porta 2222 ocupada (borda) | `sudo python3 -m http.server 2222 --bind 127.0.0.1 & task up:corp` (com o plano parado) | ✘ porta 2222, nenhum contêiner criado |
| FR-008 | `docker inspect $(docker compose ps -q) \| grep -F -f <(cat $S/*) \|\| echo limpo` | `limpo` |
| FR-019 | `docker compose ps --format '{{.Service}} {{.Ports}}'` | Só `127.0.0.1:` em portas publicadas (80, 443, 2222) |

## História 2: configuração por código

| Cenário | Comando | Esperado |
|---|---|---|
| US2-1 | `task tofu:apply; echo "exit=$?"` | Três módulos aplicados, `exit=0`; numa instância nova o gitlab mostra "+ segundo passe" (provider omite `signup_enabled=false` na criação) |
| US2-2 | `task tofu:apply 2>&1 \| grep -c 'No changes'` | `3` |
| US2-3 | `curl -sS https://sso.localtest.me/realms/corp/.well-known/openid-configuration \| jq -r .issuer` | `https://sso.localtest.me/realms/corp` |
| US2-4 grupos | `kc corp/groups \| jq -r '.[].name' \| sort` | `payin-devs`, `payin-oncall`, `platform-admins` |
| US2-4 usuários | `kc corp/users \| jq -r '.[].username' \| sort` | `teste-admin`, `teste-dev`, `teste-oncall` |
| US2-4 clients | `kc corp/clients \| jq -r '.[].clientId' \| grep -xE 'gitlab\|openbao\|argocd\|signoz\|grafana' \| sort` | Os cinco |
| US2-4 scopes | `kc payin/client-scopes \| jq -r '.[].name' \| grep -E '^(payments\|refunds):'` | `payments:read`, `payments:write`, `refunds:write` |
| US2-5 grupos | `gl 'groups?all_available=true&per_page=100' \| jq -r '.[].full_path' \| sort` | `payin`, `payin/contracts`, `payin/libs`, `payin/platform`, `payin/quality`, `payin/services` |
| US2-5 projetos | `gl 'groups/payin%2Fplatform/projects' \| jq -r '.[] \| "\(.path) \(.squash_option) \(.default_branch)"'` | `gitops`, `ci-templates`, `charts`, `speckit-payin`, todos `always main` |
| US2-5 proteção | `gl 'projects/payin%2Fplatform%2Fgitops/protected_branches/main' \| jq '[.push_access_levels[0].access_level, .allow_force_push]'` | `[0, false]` |
| US2-5 sem infra | `gl 'projects?search=infra' \| jq length` | `0` |
| US2-6 montagens | `bao secrets list -format=json \| jq -r 'keys[]'` | Contém `kv/` e `transit/` |
| US2-6 auth | `bao auth list -format=json \| jq -r 'keys[]'` | Contém `oidc/` e `kubernetes/` |
| US2-6 clients | `bao kv list kv/platform` | `argocd/`, `gitlab/`, `grafana/`, `openbao/`, `signoz/` |
| US2-6 valor | `diff <(bao kv get -field=value kv/platform/gitlab/oidc-client-secret) $S/oidc-gitlab-client-secret && echo igual` | `igual` |
| US2-7 | `for f in ~/.payin/tofu/*/terraform.tfstate; do jq -e .encrypted_data "$f" >/dev/null && echo cifrado; done; grep -rlF -f <(cat $S/*) ~/.payin/tofu \|\| echo "sem segredo em claro"` | `cifrado` × 3; `sem segredo em claro` |
| US2-8 | `mv $S/gitlab-admin-token /tmp/gt; task tofu:apply \| grep -i token; stat -c %a $S/gitlab-admin-token` | Token gerado, `600`. Apagar `/tmp/gt` (já revogado) |
| Frase errada (borda) | `cp $S/tofu-state-passphrase /tmp/p; echo outra-frase-qualquer-123 > $S/tofu-state-passphrase; task tofu:plan; echo "exit=$?"; cp /tmp/p $S/tofu-state-passphrase` | `exit` ≠ 0, nada alterado |
| Cofre fechado (borda) | `bao operator seal; task tofu:apply; echo "exit=$?"; task up:corp` | ✘ "OpenBao fechado", `exit` ≠ 0; o `up:corp` reabre |

## História 3: login único

| Cenário | Comando | Esperado |
|---|---|---|
| US3-1 | Navegador: GitLab → "Keycloak" → `teste-dev`; depois `gl 'users?username=teste-dev' \| jq '.[0] \| [.is_admin, .identities[0].provider]'` | Logado; `[false, "openid_connect"]` |
| US3-2 | `gl application/settings \| jq .disable_password_authentication_for_users_with_sso_identities`; navegador: login local com `teste-dev` | `true`; login recusado |
| US3-3 | Navegador: SSO com `teste-admin`; depois `gl 'users?username=teste-admin' \| jq 'length, .[0].is_admin, .[0].identities[0].provider'` | `1`, `true`, `openid_connect` |
| US3-4 | Navegador: login local com `root` e `$S/gitlab-root-password` | Logado |
| US3-5 políticas | `bao read -format=json identity/group/name/platform-admins \| jq -r '.data.policies[]'`; idem `payin-devs` | `platform-admin`; `dev` |
| US3-5 negação | `T=$(bao token create -policy=dev -field=token); BAO_TOKEN=$T bao kv get kv/platform/gitlab/oidc-client-secret; echo "exit=$?"` | `permission denied`, `exit` ≠ 0 |
| US3-5 OIDC (pessoa) | `bao login -method=oidc` e entrar com `teste-dev` no navegador | Token com política `dev` |
| US3-6 | `T=$(bao token create -policy=default -field=token); BAO_TOKEN=$T bao kv get kv/dev/x; echo "exit=$?"` | `Code: 403` (preflight capability check), `exit` ≠ 0 |

## Fechamento

| Critério | Comando | Esperado |
|---|---|---|
| SC-002 | `task down && task up:corp && task tofu:apply 2>&1 \| grep -c 'No changes'` | `3`, OpenBao aberto |
| SC-004 | `task down; /usr/bin/time -f '%es' task up:corp` | < 300 s |
| SC-005 | `for s in $(docker compose ps --services); do docker compose exec -T $s sh -c 'grep "^rss " /sys/fs/cgroup/memory/memory.stat' 2>/dev/null \| awk -v s=$s '{printf "%s %.0f MiB\n", s, $2/1048576}'; done` | Total < 5 GB (o GitLab tem `sh`; os que não têm são medidos pelo `docker stats`) |
| SC-006 | `git ls-files \| grep -E '\.(pem\|key\|tfstate)$\|payin/secrets' \|\| echo "nada versionado"` | `nada versionado` |
| `down:purge` (com aprovação) | `CONFIRM=payin-corp task down:purge; ls ~/.payin/purged/` | Volumes removidos; pasta datada com o estado e os segredos produzidos |
| `down:purge` sem confirmação | `echo nao \| task down:purge; echo "exit=$?"; docker volume ls -q \| grep -c payin-corp` | `exit` ≠ 0; volumes intactos |
