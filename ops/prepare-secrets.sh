#!/usr/bin/env bash
set -euo pipefail
[[ $# -eq 0 ]] || { echo "Usage: $0" >&2; exit 2; }
prefix=/dv-tumewu-moniqueemil-7242/secrets
export AWS_DEFAULT_REGION=us-east-1
for key in k3s-token root-password db-password admin-password ro-password metrics-password secret-key grafana-password; do
  if aws ssm get-parameter --name "$prefix/$key" >/dev/null 2>&1; then
    printf 'Exists: %s\n' "$key"
  else
    value="Aa1!$(openssl rand -hex 24)"
    aws ssm put-parameter --name "$prefix/$key" --type SecureString --value "$value" >/dev/null
    unset value
    printf 'Created: %s\n' "$key"
  fi
done
