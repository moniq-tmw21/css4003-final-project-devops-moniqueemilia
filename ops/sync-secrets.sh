#!/usr/bin/env bash
set -euo pipefail
[[ $# -eq 0 ]] || { echo "Usage: $0 (run on k3s server as root)" >&2; exit 2; }
export AWS_DEFAULT_REGION=us-east-1
ns=dv-tumewu-moniqueemil-7242
prefix="/$ns/secrets"
umask 077
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
declare -A names=( [root-password]=MYSQL_ROOT_PASSWORD [db-password]=DB_PASSWORD [admin-password]=ADMIN_PASSWORD [ro-password]=RO_PASSWORD [metrics-password]=METRICS_PASSWORD [secret-key]=SECRET_KEY [grafana-password]=GF_SECURITY_ADMIN_PASSWORD )
for key in "${!names[@]}"; do
 aws ssm get-parameter --name "$prefix/$key" --with-decryption --query Parameter.Value --output text | tr -d '\n' >"$dir/${names[$key]}"
 test -s "$dir/${names[$key]}"
done
printf '[client]\nuser=metrics\npassword=%s\n' "$(cat "$dir/METRICS_PASSWORD")" > "$dir/exporter.cnf"
printf 'admin' > "$dir/grafana-user"
kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
kubectl -n "$ns" create secret generic "$ns-secrets" --from-file="$dir" --dry-run=client -o yaml | kubectl apply -f -
