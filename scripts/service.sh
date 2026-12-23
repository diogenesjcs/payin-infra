#!/usr/bin/env bash
# task service:new | service:preset (spec 008, FR-006).
#   new <nome> <time>   projeto no GitLab, esqueleto com Spec Kit e pastas do gitops; repetir continua de onde parou
#   preset <pasta>      Spec Kit (se faltar) e o preset payin-base na versão fixada
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"
# shellcheck source=lib/golden.sh
source "$REPO_ROOT/scripts/lib/golden.sh"

PROJECTS="$REPO_ROOT/config/projects.yaml"

cmd_preset() {
  local dir="$1" tmp
  [ -d "$dir/.git" ] || die "$dir não é um repositório git"
  tmp="$(mktemp -d)"
  # shellcheck disable=SC2064  # expande agora: tmp é local
  trap "rm -rf '$tmp'" RETURN
  if [ ! -f "$dir/.specify/init-options.json" ]; then
    (cd "$dir" && specify init --here --force --non-interactive --ignore-agent-tools --integration claude --script sh \
      --integration-options="--no-model-invocation" >/dev/null)
    ok "Spec Kit" "$(jq -r .speckit_version "$dir/.specify/init-options.json")"
  fi
  platform_checkout speckit-payin "$PRESET_REF" "$tmp/payin-base"
  (cd "$dir" && { specify preset remove payin-base >/dev/null 2>&1 || true; } && specify preset add --dev "$tmp/payin-base" >/dev/null)
  ok "preset" "payin-base $PRESET_REF"
}

# Abre um MR a partir da branch, se ainda não houver, e imprime o endereço.
open_mr() { # <projeto codificado> <branch> <título> <descrição> <rótulos>
  local found
  found="$(gitlab_api "/projects/$1/merge_requests?state=opened&source_branch=$(jq -rn --arg b "$2" '$b|@uri')" | jq -r '.[0].web_url // empty')"
  [ -n "$found" ] || found="$(jq -n --arg b "$2" --arg t "$3" --arg d "$4" --arg l "$5" \
      '{source_branch: $b, target_branch: "main", title: $t, description: $d, labels: $l, remove_source_branch: true, squash: true}' \
    | gitlab_api "/projects/$1/merge_requests" -H 'Content-Type: application/json' -d @- | jq -r .web_url)"
  printf '%s' "$found"
}

validate() {
  [[ "$name" =~ ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ ]] && [ "${#name}" -ge 3 ] && [ "${#name}" -le 30 ] \
    || die "nome inválido: '$name' (3 a 30 caracteres: minúsculas, números e hífens simples; começa com letra)"
  [[ "$team" =~ ^[a-z][a-z0-9-]{1,29}$ ]] || die "time inválido: '$team'"
  if gitlab_api "/projects/$project/repository/files/.gitlab-ci.yml?ref=main" >/dev/null 2>&1; then
    die "payin/services/$name já existe e tem pipeline: escolha outro nome"
  fi
  [ ! -e "$dir" ] || [ "$(git -C "$dir" remote get-url gitlab 2>/dev/null)" = "$url" ] || die "$dir já existe e não é um clone de $url"
}

write_skeleton() {
  local f pkg commons
  commons="$(gitlab_api /projects/payin%2Flibs%2Fkotlin-commons | jq -r .id)"
  pkg="${name//-/}"
  cp -a "$REPO_ROOT/scaffold/kotlin-service/." "$dir/"
  find "$dir/src" -type d -name __PKG__ | while read -r f; do rm -rf "${f%__PKG__}$pkg"; mv "$f" "${f%__PKG__}$pkg"; done
  (cd "$REPO_ROOT/scaffold/kotlin-service" && find . -type f) | sed "s/__PKG__/$pkg/" | while read -r f; do
    sed -i -e "s/__NAME__/$name/g" -e "s/__TEAM__/$team/g" -e "s/__PKG__/$pkg/g" \
      -e "s/__CI__/$CI_TEMPLATES_REF/g" -e "s/__COMMONS__/$KOTLIN_COMMONS_VERSION/g" \
      -e "s/__COMMONS_ID__/$commons/g" "$dir/$f"
  done
}

# Constituição do serviço: os princípios da organização, como o preset os traz.
write_constitution() {
  local file="$dir/.specify/memory/constitution.md" principles
  principles="$(cd "$dir" && bash .specify/scripts/bash/resolve-template.sh constitution-template \
    | sed -n '/^### P1\./,$p')"
  [ -n "$principles" ] || die "o preset não trouxe os princípios da organização"
  {
    printf '# Constituição do %s\n\n## Princípios da organização\n\n%s\n' "$name" "$principles"
    printf '\n## Governança\n\nPrevalece sobre qualquer outra prática do repositório. Mudança só por MR com justificativa.\n'
    printf '\n**Versão**: 1.0.0 | **Ratificada**: %s\n' "$(date +%F)"
  } > "$file"
}

gitops_folders() {
  local gitops="payin%2Fplatform%2Fgitops" branch="service/$name" actions="[]" env f
  if gitlab_api "/projects/$gitops/repository/files/$(jq -rn --arg f "services/$name/dev/app.yaml" '$f|@uri')?ref=main" >/dev/null 2>&1; then
    ok "gitops" "services/$name já está na main"; return
  fi
  for env in dev hml; do
    f="$(printf '# Versão do chart service-base usada por este ambiente.\nchartVersion: %s\n' "$SERVICE_BASE_VERSION")"
    actions="$(jq --arg p "services/$name/$env/app.yaml" --arg c "$f"$'\n' '. + [{action: "create", file_path: $p, content: $c}]' <<<"$actions")"
    f="$(printf 'name: %s\nteam: %s\nenvironment: %s\n' "$name" "$team" "$env")"
    actions="$(jq --arg p "services/$name/$env/values.yaml" --arg c "$f"$'\n' '. + [{action: "create", file_path: $p, content: $c}]' <<<"$actions")"
  done
  jq -n --arg b "$branch" --arg m "feat(services): $name em dev e hml" --argjson a "$actions" \
    '{branch: $b, start_branch: "main", force: true, commit_message: $m, actions: $a}' \
    | gitlab_api "/projects/$gitops/repository/commits" -H 'Content-Type: application/json' -d @- >/dev/null
  ok "gitops" "$(open_mr "$gitops" "$branch" "feat(services): $name em dev e hml" "Criado por \`task service:new\`." "")"
}

cmd_new() {
  name="${1:-}" team="${2:-}"
  project="payin%2Fservices%2F$name"; url="https://gitlab.localtest.me/payin/services/$name.git"
  dir="${SERVICES_DIR:-$HOME/src}/$name"
  validate

  section "projeto"
  if ! grep -qE "path: services/$name," "$PROJECTS"; then
    printf '  - {path: services/%s, github: payin-%s, pipeline: true}\n' "$name" "$name" >> "$PROJECTS"
  fi
  if ! gitlab_api "/projects/$project" >/dev/null 2>&1; then
    "$REPO_ROOT/scripts/tofu.sh" apply gitlab >/dev/null || die "tofu:apply falhou; rode task tofu:apply para ver o erro"
  fi
  ok "payin/services/$name" "no GitLab"

  section "esqueleto"
  [ -d "$dir" ] || git_lab clone -q -o gitlab "$url" "$dir"
  git -C "$dir" checkout -q -B scaffold gitlab/main
  write_skeleton
  cmd_preset "$dir"
  write_constitution
  git -C "$dir" add -A
  git -C "$dir" diff --cached --quiet || git -C "$dir" commit -q -m "feat: esqueleto do serviço"
  git_lab -C "$dir" push -q -f gitlab scaffold 2>/dev/null
  # O gitops vem antes: o primeiro deploy procura a pasta do serviço.
  gitops_folders
  ok "esqueleto" "$(open_mr "$project" scaffold "feat: esqueleto do serviço" "Criado por \`task service:new\`; sem comportamento de negócio." no-spec)"
  printf '\nPróximos passos: aceite o MR do gitops e depois o do esqueleto; faça commit do config/projects.yaml.\n'
  printf 'Primeira feature: cd %s e /speckit-specify\n' "$dir"
  summary
}

case "${1:-}" in
  new) cmd_new "${2:-}" "${3:-}" ;;
  preset) section "preset"; cmd_preset "$(cd "${2:-.}" && pwd)"; summary ;;
  *) die "uso: $0 new <nome> <time> | preset [pasta]" ;;
esac
