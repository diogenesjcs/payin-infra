#!/usr/bin/env bash
# task golden:check: prova as peças do golden path (spec 007, FR-016). Só leitura.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"
# shellcheck source=lib/openbao.sh
source "$REPO_ROOT/scripts/lib/openbao.sh"
# shellcheck source=lib/golden.sh
source "$REPO_ROOT/scripts/lib/golden.sh"
cd "$REPO_ROOT"

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
k() { kubectl --context "$KUBE_CONTEXT" "$@"; }

section "runners"
runners="$(gitlab_api "/runners/all?per_page=100")"
for d in "kind payin (executor kubernetes)" "kind payin (integration, DinD privilegiado)"; do
  st="$(jq -r --arg d "$d" '[.[] | select(.description == $d and .status == "online")] | length' <<<"$runners")"
  if [ "$st" -ge 1 ]; then ok "runner" "$d online"; else fail "runner" "$d fora do ar"; fi
done
priv() { k -n gitlab-runner get configmap "$1" -o json | jq -r '.data["config.template.toml"]' | grep -c 'privileged = true' || true; }
if [ "$(priv gitlab-runner)" = 0 ] && [ "$(priv gitlab-runner-integration)" = 1 ]; then ok "privilégio" "só no runner integration"
else fail "privilégio" "configuração inesperada dos runners"; fi

section "registry"
for n in $CLUSTER_NODES; do
  code="$(docker exec "$n" curl -sS -o /dev/null -w '%{http_code}' --max-time 5 https://registry.localtest.me/v2/ 2>/dev/null || true)"
  # O registry delega o login ao GitLab; sem ele, o pull com credencial falha.
  auth="$(docker exec "$n" curl -sS -o /dev/null -w '%{http_code}' --max-time 5 'https://gitlab.localtest.me/jwt/auth?service=container_registry' 2>/dev/null || true)"
  if [ "$code" = 401 ] && [ "$auth" = 403 ]; then ok "$n" "alcança o registry e o login do GitLab com TLS válido"
  else fail "$n" "registry respondeu ${code:-nada} (esperado 401) e o login, ${auth:-nada} (esperado 403, anônimo)"; fi
done
for ns in payin-dev payin-hml; do
  if k -n "$ns" get secret registry-payin >/dev/null 2>&1; then ok "$ns" "credencial de pull presente"; else fail "$ns" "sem o Secret registry-payin"; fi
done

section "chart"
cred="$(bao_get platform/registry)"
export HELM_REGISTRY_CONFIG="$tmp/registry.json"
if jq -r .password <<<"$cred" | helm registry login registry.localtest.me -u "$(jq -r .username <<<"$cred")" --password-stdin >/dev/null 2>&1 \
    && helm pull "oci://$CHARTS_REGISTRY/service-base" --version "$SERVICE_BASE_VERSION" -d "$tmp" >/dev/null 2>&1; then
  ok "service-base" "$SERVICE_BASE_VERSION publicado e legível com a credencial de leitura"
else fail "service-base" "$SERVICE_BASE_VERSION não pôde ser baixado"; fi
if k -n argocd get applicationset services -o json 2>/dev/null \
    | jq -e '.status.conditions[]? | select(.type == "ErrorOccurred" and .status == "False")' >/dev/null; then ok "services" "gerador de aplicações sem erro"
else fail "services" "ApplicationSet ausente ou com erro"; fi

section "templates de CI"
for t in spec-check kotlin-service kotlin-library; do
  out="$(printf 'include:\n  - project: payin/platform/ci-templates\n    ref: %s\n    file: /templates/%s.yml\n' "$CI_TEMPLATES_REF" "$t" \
    | jq -Rs '{content: ., dry_run: true}' | gitlab_api "/projects/payin%2Fplatform%2Fci-templates/ci/lint" -H 'Content-Type: application/json' -d @-)"
  if [ "$(jq -r .valid <<<"$out")" = true ]; then ok "$t" "$CI_TEMPLATES_REF válido"; else fail "$t" "$(jq -r '.errors | join("; ")' <<<"$out")"; fi
done
if ! platform_checkout ci-templates "$CI_TEMPLATES_REF" "$tmp/ci" 2>/dev/null; then fail "ci-templates" "sem a tag $CI_TEMPLATES_REF"
elif out="$(bash "$tmp/ci/tests/run.sh" 2>&1)"; then ok "spec-check e versão" "$(tail -1 <<<"$out")"; else fail "spec-check e versão" "$(grep '✘' <<<"$out" | head -3)"; fi

section "preset"
if ! platform_checkout speckit-payin "$PRESET_REF" "$tmp/preset" 2>/dev/null; then fail "payin-base" "sem a tag $PRESET_REF"
elif out="$(bash "$tmp/preset/tests/run.sh" 2>&1)"; then ok "payin-base" "$PRESET_REF compõe os cinco artefatos"; else fail "payin-base" "$(grep '✘' <<<"$out" | paste -sd' ')"; fi

summary
