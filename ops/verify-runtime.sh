#!/usr/bin/env bash
# Runs only on the CSS4003 k3s server. No production rows are deleted.
set -euo pipefail
ns=dv-tumewu-moniqueemil-7242
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml AWS_DEFAULT_REGION=us-east-1 AWS_PAGER=""
[[ $# -eq 1 && "$1" == "$ns-backups-"* ]] || { echo "Usage: $0 PROJECT_BACKUP_BUCKET"; exit 2; }
bucket=$1
k() { kubectl -n "$ns" "$@"; }
tmp=$(mktemp -d)
pids=()
cleanup() { for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done; rm -rf "$tmp"; }
trap cleanup EXIT
date -u
kubectl get nodes -o wide
k get hpa
echo "=== PASSWORD POLICY / DATABASE GRANTS ==="
k exec -i "$ns-mysql-0" -- bash -s <<'MYSQL'
set -euo pipefail
root() { MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot "$@"; }
root -e "SHOW VARIABLES LIKE 'validate_password.%'; SHOW GRANTS FOR 'app_rw'@'%'; SHOW GRANTS FOR 'app_ro'@'%';"
root -e 'CREATE TABLE IF NOT EXISTS campus.acceptance_privilege (id INT PRIMARY KEY)'
if MYSQL_PWD="$RO_PASSWORD" mysql -h127.0.0.1 -uapp_ro campus -e 'INSERT INTO acceptance_privilege VALUES(1)'; then
  echo "FAIL: app_ro can insert"; exit 1
else echo "PASS: app_ro INSERT denied"; fi
if MYSQL_PWD="$MYSQL_PASSWORD" mysql -h127.0.0.1 -uapp_rw campus -e 'DROP TABLE acceptance_privilege'; then
  echo "FAIL: app_rw can drop tables"; exit 1
else echo "PASS: app_rw DROP denied"; fi
root -e 'DROP TABLE campus.acceptance_privilege'
MYSQL
echo "=== BACKUP CRONJOB ==="
job="$ns-backup-verify-$(date +%s)"
k create job "$job" --from=cronjob/"$ns-backup"
k wait --for=condition=complete "job/$job" --timeout=300s
k logs "job/$job" -c dump
k logs "job/$job" -c upload
k get job "$job"
key=$(aws s3api list-objects-v2 --bucket "$bucket" --query 'sort_by(Contents[?ends_with(Key, `.sql.gz`)],&LastModified)[-1].Key' --output text)
[[ "$key" == campus-*.sql.gz ]]
aws s3 cp "s3://$bucket/$key" "$tmp/backup.gz" --only-show-errors
gzip -t "$tmp/backup.gz"
echo "PASS: s3://$bucket/$key gzip validated"
echo "=== ISOLATED RESTORE DRILL ==="
# Restore only an isolated schema, never the live campus database.
drill="campus_restore_$(date +%s)"
gzip -dc "$tmp/backup.gz" | sed -E "s/^CREATE DATABASE .*\`campus\`.*/CREATE DATABASE IF NOT EXISTS \`$drill\`;/;s/^USE \`campus\`;/USE \`$drill\`;/" > "$tmp/drill.sql"
grep -Fq "USE \`$drill\`;" "$tmp/drill.sql"
if grep -Eq '^USE `campus`;' "$tmp/drill.sql"; then echo 'Unsafe SQL target'; exit 1; fi
root_sql() { k exec -i "$ns-mysql-0" -- sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot'; }
printf 'CREATE DATABASE IF NOT EXISTS `%s`;\n' "$drill" | root_sql
restore() { k exec -i "$ns-mysql-0" -- sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot --one-database "$1"' sh "$drill" < "$tmp/drill.sql"; }
restore
count() { printf 'SELECT COUNT(*) FROM `%s`.items;\n' "$drill" | root_sql | tail -1; }
before=$(count)
printf 'DELETE FROM `%s`.items;\n' "$drill" | root_sql
after_drop=$(count)
restore
after_restore=$(count)
printf 'Restore rows: before=%s after_delete=%s restored=%s\n' "$before" "$after_drop" "$after_restore"
[[ "$before" -gt 0 && "$after_drop" == 0 && "$after_restore" == "$before" ]]
printf 'DROP DATABASE `%s`;\n' "$drill" | root_sql
echo "PASS: isolated restore drill"
echo "=== PROMETHEUS / LOKI ==="
k port-forward svc/"$ns-prometheus" 19090:9090 > "$tmp/prom.log" 2>&1 & pids+=("$!")
k port-forward svc/"$ns-loki" 13100:3100 > "$tmp/loki.log" 2>&1 & pids+=("$!")
sleep 4
curl -fsS http://127.0.0.1:19090/api/v1/targets | jq -r --arg ns "$ns" '.data.activeTargets[] | select(.labels.namespace==$ns and (.labels.service|contains("-app") or contains("-mysql-exporter"))) | [.labels.service,.health,.lastError] | @tsv'
curl -fsS http://127.0.0.1:19090/api/v1/rules | jq -r '.data.groups[].rules[] | select(.name|startswith("Rehearsal")) | [.name,.state,.query] | @tsv'
rid="music-check-$(date +%s)"
curl -fsS -H "x-request-id: $rid" http://10.160.10.10/healthz; echo
for i in $(seq 1 12); do
  curl -fsSG http://127.0.0.1:13100/loki/api/v1/query_range --data-urlencode "query={namespace=\"$ns\",container=\"app\"} |= \"$rid\"" --data-urlencode limit=10 > "$tmp/log.json"
  if jq -e --arg rid "$rid" '[.data.result[].values[][1] | fromjson? | select(.request_id==$rid)] | length>0' "$tmp/log.json" >/dev/null; then
    jq -r --arg rid "$rid" '.data.result[].values[][1] | fromjson? | select(.request_id==$rid)' "$tmp/log.json"
    echo "PASS: Loki request_id $rid"; exit 0
  fi
  sleep 5
done
echo 'FAIL: request_id not found in Loki'; exit 1
