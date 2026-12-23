#!/usr/bin/env bash
set -euo pipefail
ns=dv-tumewu-moniqueemil-7242
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
k() { kubectl -n "$ns" "$@"; }
tmp=$(mktemp -d)
pids=()
cleanup() { for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done; rm -rf "$tmp"; }
trap cleanup EXIT
k port-forward svc/"$ns-loki" 13100:3100 > "$tmp/loki.log" 2>&1 & pids+=("$!")
sleep 4
rid="music-app-check-$(date +%s)"
curl -fsS -H "x-request-id: $rid" http://10.160.10.10/healthz; echo
found=0
for i in $(seq 1 12); do
  curl -fsSG http://127.0.0.1:13100/loki/api/v1/query_range --data-urlencode "query={namespace=\"$ns\",container=\"app\"} |= \"$rid\"" --data-urlencode limit=10 > "$tmp/log.json"
  if jq -e --arg rid "$rid" '[.data.result[].values[][1] | fromjson? | select(.request_id==$rid)]|length>0' "$tmp/log.json" >/dev/null; then
    jq -r --arg rid "$rid" '.data.result[].values[][1] | fromjson? | select(.request_id==$rid)' "$tmp/log.json"
    found=1; break
  fi
  sleep 5
done
[[ "$found" == 1 ]] || { echo 'FAIL: app JSON log missing'; exit 1; }
echo 'PASS: Loki request_id matched exact app JSON'
echo '=== CPU HPA ==='
k get hpa
python3 - <<'PYLOAD' > "$tmp/load.txt" 2>&1 &
import concurrent.futures, time, urllib.request
deadline=time.monotonic()+180
url='http://10.160.10.10/api/items?limit=100'
def worker():
    counts=[0,0]
    while time.monotonic()<deadline:
        try:
            with urllib.request.urlopen(url,timeout=3) as r: r.read()
            counts[0]+=1
        except Exception: counts[1]+=1
    return counts
with concurrent.futures.ThreadPoolExecutor(max_workers=32) as ex:
    res=list(ex.map(lambda _:worker(),range(32)))
print('LOAD HTTP success:',sum(x[0] for x in res),'errors:',sum(x[1] for x in res))
PYLOAD
load=$!; pids+=("$load")
max=0
for i in $(seq 1 12); do
  sleep 15
  k get hpa
  n=$(k get deploy "$ns-app" -o jsonpath='{.spec.replicas}')
  if (( n>max )); then max=$n; fi
done
wait "$load"
cat "$tmp/load.txt"
echo "Maximum desired replicas: $max"
if (( max>2 )); then echo 'PASS: HPA scaled above 2 replicas'; else echo 'NOT VERIFIED: HPA did not scale above 2'; fi
k get pods -l app="$ns-app" -o wide
