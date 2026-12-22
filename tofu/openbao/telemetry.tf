# --- Telemetria (spec 006, research R6)
#
# ClickHouse e usuário root do SigNoz: o chart traz senhas padrão públicas, que não são usadas.
# Kafka: o KafkaUser "otel" de cada ambiente lê a senha em kv/<amb>/otel/kafka; o coletor central roda
# em observability e lê a mesma senha em kv/platform/otel/kafka-<amb>, porque o papel eso-platform não
# alcança kv/<amb>.

resource "random_password" "signoz" {
  for_each = toset(["clickhouse", "root"])
  length   = 32
  special  = false
  # O SigNoz exige maiúscula, minúscula e número na senha do root.
  min_upper   = 1
  min_lower   = 1
  min_numeric = 1
}

resource "vault_kv_secret_v2" "signoz" {
  for_each  = random_password.signoz
  mount     = vault_mount.kv.path
  name      = "platform/signoz/${each.key}"
  data_json = jsonencode({ password = each.value.result })
}

resource "random_password" "otel_kafka" {
  for_each = toset(local.data_envs)
  length   = 32
  special  = false
}

resource "vault_kv_secret_v2" "otel_kafka_env" {
  for_each  = random_password.otel_kafka
  mount     = vault_mount.kv.path
  name      = "${each.key}/otel/kafka"
  data_json = jsonencode({ password = each.value.result })
}

resource "vault_kv_secret_v2" "otel_kafka_platform" {
  for_each  = random_password.otel_kafka
  mount     = vault_mount.kv.path
  name      = "platform/otel/kafka-${each.key}"
  data_json = jsonencode({ password = each.value.result })
}
