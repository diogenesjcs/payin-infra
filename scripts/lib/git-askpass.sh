#!/usr/bin/env bash
# Responde ao git com o token do GitLab lido do arquivo (ver git_lab em golden.sh).
case "$1" in
  Username*) echo root ;;
  *) cat "${PAYIN_HOME:-$HOME/.payin}/secrets/gitlab-admin-token" ;;
esac
