#!/usr/bin/env bash
set -euo pipefail
[[ $# -eq 1 ]] || { echo "Usage: $0 BACKUP_BUCKET (on server)" >&2; exit 2; }
ns=dv-tumewu-moniqueemil-7242
[[ "$1" == "$ns-backups-"* ]] || { echo "Wrong project bucket" >&2; exit 2; }
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
kubectl -n "$ns" exec "$ns-mysql-0" -- sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysqldump -uroot --single-transaction --no-tablespaces --databases campus' | gzip > "$tmp"
gzip -t "$tmp"
aws s3 cp "$tmp" "s3://$1/campus-$(date -u +%Y%m%dT%H%M%SZ).sql.gz" --only-show-errors
