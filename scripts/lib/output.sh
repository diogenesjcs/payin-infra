#!/usr/bin/env bash
# Saída padronizada dos scripts (contrato: specs/001-workstation/contracts/cli.md).
# Uso: source scripts/lib/output.sh; section "versões"; ok kubectl 1.38.0; fail k9s "encontrado=… esperado=…"; summary

OUT_TOTAL=0
OUT_FAILED=0
OUT_NAME_WIDTH=${OUT_NAME_WIDTH:-22}

section() {
  printf '== %s\n' "$1"
}

ok() {
  OUT_TOTAL=$((OUT_TOTAL + 1))
  printf '\u2714 %-*s %s\n' "$OUT_NAME_WIDTH" "$1" "${2:-}"
}

fail() {
  OUT_TOTAL=$((OUT_TOTAL + 1))
  OUT_FAILED=$((OUT_FAILED + 1))
  printf '\u2718 %-*s %s\n' "$OUT_NAME_WIDTH" "$1" "${2:-}"
}

# Imprime o resumo e devolve 0 se nenhum item falhou, 1 caso contrário.
summary() {
  printf '\n'
  if [ "$OUT_FAILED" -eq 0 ]; then
    printf 'todos os %d itens passaram\n' "$OUT_TOTAL"
    return 0
  fi
  printf '%d de %d itens falharam\n' "$OUT_FAILED" "$OUT_TOTAL"
  return 1
}

# Mensagens de etapa e erro, para scripts que não são diagnóstico.
step() { printf '\u2192 %s\n' "$*"; }
die()  { printf '\u2718 %s\n' "$*" >&2; exit 1; }
