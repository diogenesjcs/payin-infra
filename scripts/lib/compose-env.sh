# Segredos do compose com origem `environment` (spec 003, research R1).
# O compose copia o valor para /run/secrets/<nome> no contêiner, com o uid e o modo do serviço;
# a variável existe só no processo do docker compose, nunca no contêiner.
# Uso: source paths.sh; source compose-env.sh; compose_env
compose_env() {
  local name var
  while IFS= read -r name; do
    var="PAYIN_SECRET_$(printf '%s' "$name" | tr 'a-z-' 'A-Z_')"
    [ -s "$SECRETS_DIR/$name" ] || continue
    printf -v "$var" '%s' "$(cat "$SECRETS_DIR/$name")"
    export "${var?}"
  done < <(secret_names)
}
