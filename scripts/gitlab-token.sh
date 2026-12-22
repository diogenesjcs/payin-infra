#!/usr/bin/env bash
# task gitlab:token: token de administração do root para o OpenTofu (spec 003, FR-012; research R9).
#   ./scripts/gitlab-token.sh create   revoga os tokens payin-tofu e cria um novo (90 dias)
#   ./scripts/gitlab-token.sh ensure   cria só se faltar, for recusado ou vencer em menos de 30 dias
# O valor vai direto para ~/.payin/secrets/gitlab-admin-token (600), nunca para a saída.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"
cd "$REPO_ROOT"

TOKEN_FILE="$SECRETS_DIR/gitlab-admin-token"
API="https://gitlab.localtest.me/api/v4"
RENEW_DAYS=30

RUBY=$(cat <<'RB'
user = User.find_by_username!('root')
user.personal_access_tokens.active.where(name: 'payin-tofu').each(&:revoke!)
token = user.personal_access_tokens.create!(
  name: 'payin-tofu',
  scopes: [:api],
  expires_at: 90.days.from_now.to_date,
  organization: user.organizations.first || Organizations::Organization.first
)
puts "TOKEN=#{token.token}"
RB
)

# Devolve 0 se o token atual serve: existe, é aceito e vence em mais de RENEW_DAYS dias.
token_ok() {
  [ -s "$TOKEN_FILE" ] || return 1
  local info exp
  info="$(curl -sS --fail --max-time 10 -H @<(printf 'PRIVATE-TOKEN: %s' "$(cat "$TOKEN_FILE")") "$API/personal_access_tokens/self")" || return 1
  exp="$(jq -r '.expires_at // empty' <<<"$info")"
  [ -n "$exp" ] || return 0
  [ "$(date -d "$exp" +%s)" -gt "$(date -d "+$RENEW_DAYS days" +%s)" ]
}

create() {
  [ -n "$(docker compose ps -q --status running gitlab 2>/dev/null)" ] || die "GitLab parado — rode task up:corp"
  step "gerando token no GitLab (gitlab-rails runner, leva dezenas de segundos)"
  local out tok
  out="$(docker compose exec -T gitlab gitlab-rails runner "$RUBY" 2>&1)" || die "gitlab-rails runner falhou: $(grep -v '^TOKEN=' <<<"$out" | tail -3)"
  tok="$(sed -n 's/^TOKEN=//p' <<<"$out" | tail -1)"
  unset out
  [ -n "$tok" ] || die "o GitLab não devolveu um token"
  rm -f "$TOKEN_FILE"
  (umask 077 && set -o noclobber && printf '%s' "$tok" > "$TOKEN_FILE")
  unset tok
  ok "gitlab-admin-token" "criado, vence em 90 dias (600)"
}

case "${1:-create}" in
  create) section "GitLab"; create; summary ;;
  ensure)
    section "GitLab"
    if token_ok; then ok "gitlab-admin-token" "válido"; else create; fi
    ;;
  *) die "uso: $0 create|ensure" ;;
esac
