#!/usr/bin/env bash
set -euo pipefail
ns=dv-tumewu-moniqueemil-7242
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
[[ $# -eq 1 && -f "$1" ]] || { echo "Usage: $0 RULES_YAML"; exit 2; }
k() { kubectl -n "$ns" "$@"; }
exporter="$ns-mysql-exporter"
original=$(k get deploy "$exporter" -o jsonpath='{.spec.template.spec.containers[0].args[1]}')
[[ "$original" == "--mysqld.address=$ns-mysql:3306" ]]
tmp=$(mktemp -d)
changed=0
pf=""
patch_address() {
  k patch deployment "$exporter" --type=json -p "$(jq -nc --arg addr "$1" '[{op:"replace",path:"/spec/template/spec/containers/0/args/1",value:$addr}]')"
}
cleanup() {
  if [[ "$changed" == 1 ]]; then patch_address "$original" || true; k rollout status deployment/"$exporter" --timeout=180s || true; fi
  [[ -z "$pf" ]] || kill "$pf" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT
kubectl apply -f "$1"
k port-forward svc/"$ns-prometheus" 19090:9090 > "$tmp/prom.log" 2>&1 &
pf=$!
sleep 5
query() { curl -fsSG http://127.0.0.1:19090/api/v1/query --data-urlencode "query=$1"; }
alert() { curl -fsS http://127.0.0.1:19090/api/v1/rules | jq -c '.data.groups[].rules[]|select(.name=="RehearsalDatabaseUnavailable")|{name,state,query,alerts}'; }
echo '=== BASELINE ==='
query 'min(mysql_up)' | jq -c '.data.result'
curl -fsS http://10.160.10.10/readyz; echo
echo '=== SIMULATE EXPORTER CONNECTION FAILURE (DB STAYS ONLINE) ==='
changed=1
patch_address '--mysqld.address=127.0.0.1:1'
k rollout status deployment/"$exporter" --timeout=180s
fired=0
for i in $(seq 1 20); do
  a=$(alert)
  echo "$a"
  if jq -e '.state=="firing"' <<<"$a" >/dev/null; then fired=1; break; fi
  sleep 10
done
curl -fsS http://10.160.10.10/readyz; echo
patch_address "$original"
k rollout status deployment/"$exporter" --timeout=180s
changed=0
[[ "$fired" == 1 ]] || { echo 'FAIL: alert did not fire'; exit 1; }
echo 'PASS: database connection alert fired during exporter fault drill'
for i in $(seq 1 18); do
  a=$(alert)
  echo "$a"
  if jq -e '.state=="inactive"' <<<"$a" >/dev/null; then
    echo 'PASS: alert resolved after restoring exporter'
    query 'min(mysql_up)' | jq -c '.data.result'
    exit 0
  fi
  sleep 10
done
echo 'Alert did not resolve within the verification window'; exit 1
