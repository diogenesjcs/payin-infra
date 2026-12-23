#!/usr/bin/env bash
# Login no SigNoz como um navegador faria (spec 006, US3): segue o redirecionamento do Gateway até o
# Keycloak, envia o formulário e volta. Imprime só o código HTTP final.
# Uso: login.sh <usuário de teste>; a senha vem de ~/.payin/secrets/keycloak-<usuário>-password.
set -euo pipefail

USER_NAME="${1:?uso: login.sh <usuário>}"
PASS_FILE="$HOME/.payin/secrets/keycloak-$USER_NAME-password"
URL="https://signoz.localtest.me/"
[ -r "$PASS_FILE" ] || { echo "senha ausente: $PASS_FILE" >&2; exit 2; }

dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT
curl_s() { curl -sS --max-time 20 -b "$dir/jar" -c "$dir/jar" "$@"; }

curl_s -L -o "$dir/login.html" "$URL"
# A ação do formulário vem com entidades HTML.
action="$(grep -oE 'action="[^"]+"' "$dir/login.html" | head -1 | sed -e 's/^action="//' -e 's/"$//' -e 's/&amp;/\&/g')"
case "$action" in
  https://sso.localtest.me/realms/corp/*) ;;
  *) echo "a página de login do Keycloak não apareceu" >&2; exit 1 ;;
esac

# Senha por arquivo, nunca por argumento.
printf %s "$(cat "$PASS_FILE")" > "$dir/pass"
code="$(curl_s -L -o "$dir/out.html" -w '%{http_code} %{url_effective}' \
  --data-urlencode "username=$USER_NAME" --data-urlencode "password@$dir/pass" "$action")"
case "$code" in
  *" https://sso.localtest.me/"*) echo "login recusado pelo Keycloak (${code%% *})" >&2; exit 1 ;;
esac

# Com a sessão, a API responde a quem tem grupo; sem grupo, o Gateway nega.
curl_s -o "$dir/api.json" -w '%{http_code}\n' "${URL}api/v1/global/config"
[ -z "${VERBOSE:-}" ] || head -c 400 "$dir/api.json"
