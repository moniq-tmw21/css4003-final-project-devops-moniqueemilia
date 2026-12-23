#!/usr/bin/env bash
set -euo pipefail
ns=dv-tumewu-moniqueemil-7242
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml AWS_DEFAULT_REGION=us-east-1 AWS_PAGER=""
[[ $# -eq 1 && "$1" == --confirm-rotation ]] || { echo "Usage: $0 --confirm-rotation (MySQL restarts briefly)"; exit 2; }
k() { kubectl -n "$ns" "$@"; }
agent="$ns-agent"
app="$ns-app"
tmp=$(mktemp -d)
probe=""
cordoned=0
failures=0
cleanup() {
  [[ -z "$probe" ]] || { kill "$probe" 2>/dev/null || true; wait "$probe" 2>/dev/null || true; }
  [[ "$cordoned" == 0 ]] || kubectl uncordon "$agent" >/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT
start_probe() {
  : > "$tmp/probes"
  : > "$tmp/probe-errors"
  (while true; do
    if curl -fsS --max-time 10 http://10.160.10.10/readyz >/dev/null 2>>"$tmp/probe-errors"; then echo OK; else echo FAIL; fi
    sleep 0.5
  done) >> "$tmp/probes" &
  probe=$!
}
end_probe() {
  kill "$probe" 2>/dev/null || true
  wait "$probe" 2>/dev/null || true
  probe=""
  local ok fail
  ok=$(grep -c '^OK$' "$tmp/probes" || true)
  fail=$(grep -c '^FAIL$' "$tmp/probes" || true)
  printf 'Readiness probes: success=%s failed=%s\n' "$ok" "$fail"
  if [[ "$fail" != 0 ]]; then cat "$tmp/probe-errors"; fi
  [[ "$ok" -gt 0 && "$fail" == 0 ]]
}
echo '=== APPLY GRACEFUL SHUTDOWN CONFIG ==='
k patch deployment "$app" --type=strategic -p '{"spec":{"minReadySeconds":5,"template":{"spec":{"terminationGracePeriodSeconds":45,"containers":[{"name":"app","lifecycle":{"preStop":{"exec":{"command":["/bin/sh","-c","sleep 12"]}}},"readinessProbe":{"timeoutSeconds":5},"startupProbe":{"timeoutSeconds":5}}]}}}}'
k rollout status deployment/"$app" --timeout=300s
sleep 20
echo '=== ROLLING UPDATE AND ROLLBACK ==='
start_probe
k set env deployment/"$app" APP_VERSION=acceptance-rollout
k rollout status deployment/"$app" --timeout=300s
curl -fsS http://10.160.10.10/info; echo
k rollout undo deployment/"$app"
k rollout status deployment/"$app" --timeout=300s
curl -fsS http://10.160.10.10/info; echo
if end_probe; then echo 'PASS: rolling config update and rollback, zero failed readiness requests'; else echo 'FAIL: rolling update/rollback had failed requests'; failures=1; fi
echo '=== AGENT CORDON AND SCOPED DRAIN ==='
k get pod -l app="$app" -o wide
start_probe
kubectl cordon "$agent"
cordoned=1
kubectl drain "$agent" --pod-selector="app=$app" --ignore-daemonsets --timeout=180s
k rollout status deployment/"$app" --timeout=300s
k get pod -l app="$app" -o wide
[[ $(k get pod -l app="$app" -o json | jq --arg a "$agent" '[.items[] | select(.spec.nodeName==$a and .metadata.deletionTimestamp==null)]|length') == 0 ]]
kubectl uncordon "$agent"
cordoned=0
if end_probe; then echo 'PASS: targeted application pod drain; agent uncordoned'; else echo 'FAIL: scoped drain had failed requests'; failures=1; fi
echo '=== DATABASE PASSWORD ROTATION ==='
cd /opt/music-platform
new="Aa1!$(openssl rand -hex 24)"
sql() { k exec -i "$ns-mysql-0" -- sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot'; }
printf "ALTER USER 'app_rw'@'%%' IDENTIFIED BY '%s' RETAIN CURRENT PASSWORD;\n" "$new" | sql
echo 'MySQL dual-password transition established'
version=$(aws ssm put-parameter --name "/$ns/secrets/db-password" --type SecureString --overwrite --value "$new" --query Version --output text)
unset new
echo "SSM SecureString new version=$version"
bash ops/sync-secrets.sh
k rollout restart deployment/"$app"
k rollout status deployment/"$app" --timeout=300s
curl -fsS http://10.160.10.10/readyz; echo
echo 'Restarting MySQL so its readiness probe receives the new secret (brief outage expected)'
k rollout restart statefulset/"$ns-mysql"
k rollout status statefulset/"$ns-mysql" --timeout=300s
k rollout status deployment/"$app" --timeout=300s
curl -fsS --retry 10 --retry-delay 3 --max-time 10 http://10.160.10.10/readyz; echo
printf "ALTER USER 'app_rw'@'%%' DISCARD OLD PASSWORD;\n" | sql
curl -fsS http://10.160.10.10/readyz; echo
echo 'PASS: old password discarded; application remains ready'
k get pods -l app="$app" -o wide

exit "$failures"
