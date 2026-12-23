#!/usr/bin/env bash
set -euo pipefail
[[ $# -eq 2 && "$2" == "--confirm" ]] || { echo "Usage: $0 s3://PROJECT-BACKUPS/file.sql.gz --confirm" >&2; exit 2; }
ns=dv-tumewu-moniqueemil-7242
[[ "$1" == "s3://$ns-backups-"*.sql.gz ]] || { echo "Wrong project backup" >&2; exit 2; }
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
aws s3 cp "$1" "$tmp" --only-show-errors
gzip -t "$tmp"
gzip -dc "$tmp" | kubectl -n "$ns" exec -i "$ns-mysql-0" -- sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot'
