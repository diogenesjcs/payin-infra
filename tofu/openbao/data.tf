# --- Dados da plataforma (spec 005, research R3–R6)
#
# Senhas geradas aqui, guardadas em kv/<ambiente>/... e entregues ao namespace pelo External Secrets.
# Rotação: task tofu:apply -- -replace='random_password.data["<amb>/<caminho>"]'.

locals {
  data_envs = ["dev", "hml"]

  # Caminho no cofre (sem o ambiente) → usuário do banco, se houver.
  data_secrets = {
    "prova/db"    = "prova"
    "apicurio/db" = "apicurio"
    "prova/kafka" = null
    "valkey"      = null
  }

  data_paths = {
    for pair in setproduct(local.data_envs, keys(local.data_secrets)) :
    "${pair[0]}/${pair[1]}" => local.data_secrets[pair[1]]
  }
}

resource "random_password" "data" {
  for_each = local.data_paths
  length   = 32
  special  = false
}

resource "vault_kv_secret_v2" "data" {
  for_each = local.data_paths
  mount    = vault_mount.kv.path
  name     = each.key
  data_json = jsonencode(merge(
    { password = random_password.data[each.key].result },
    each.value == null ? {} : { username = each.value },
  ))
}

# CA local, só a parte pública, para os ambientes confiarem no Keycloak (Apicurio, R5).
resource "vault_kv_secret_v2" "env_ca" {
  for_each  = toset(local.data_envs)
  mount     = vault_mount.kv.path
  name      = "${each.key}/ca"
  data_json = jsonencode({ "ca.crt" = file(pathexpand("~/.payin/ca/rootCA.pem")) })
}

# Credenciais client credentials do Apicurio por ambiente (prova e Job da regra global).
resource "vault_kv_secret_v2" "apicurio_service" {
  for_each = { for p in setproduct(local.data_envs, ["probe", "platform"]) : "${p[0]}/${p[1]}" => p[1] }
  mount    = vault_mount.kv.path
  name     = "${split("/", each.key)[0]}/apicurio/${each.value}"
  data_json = jsonencode({
    client_id     = "apicurio-${each.value}"
    client_secret = trimspace(file("${local.secrets}/oidc-apicurio-${each.value}-client-secret"))
  })
}
