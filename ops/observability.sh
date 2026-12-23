#!/usr/bin/env bash
set -euo pipefail
[[ $# -eq 0 ]] || { echo "Usage: $0 (k3s server, helm installed)" >&2; exit 2; }
ns=dv-tumewu-moniqueemil-7242
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
cd "$(dirname "$0")/.."
# Existing secret admin user entry; actual password comes from SSM.
kubectl -n "$ns" patch secret "$ns-secrets" --type=merge -p '{"stringData":{"grafana-user":"admin"}}'
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update
helm repo add grafana https://grafana.github.io/helm-charts --force-update
helm repo update
helm upgrade --install "$ns-monitoring" prometheus-community/kube-prometheus-stack -n "$ns" --version 69.8.2 -f deploy/observability/monitoring-values.yaml --wait --timeout 10m
helm upgrade --install "$ns-loki" grafana/loki -n "$ns" --version 6.30.1 -f deploy/observability/loki-values.yaml --wait --timeout 10m
helm upgrade --install "$ns-alloy" grafana/alloy -n "$ns" --version 1.0.3 -f deploy/observability/alloy-values.yaml --wait --timeout 10m
kubectl apply -f deploy/observability/rules.yaml
kubectl -n "$ns" create configmap "$ns-dashboard" --from-file=music.json=deploy/observability/dashboard.json --dry-run=client -o yaml | kubectl apply -f -
kubectl -n "$ns" label configmap "$ns-dashboard" grafana_dashboard=1 --overwrite
kubectl apply -f deploy/observability/loki-datasource.yaml
