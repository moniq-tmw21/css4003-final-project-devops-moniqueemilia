#!/usr/bin/env bash
set -euo pipefail
[[ $# -eq 3 ]] || { echo "Usage: $0 IMAGE_URI FILES_BUCKET BACKUP_BUCKET (on k3s server)" >&2; exit 2; }
ns=dv-tumewu-moniqueemil-7242
[[ "$1" == *"/$ns-app:"* && "$2" == "$ns-files-"* && "$3" == "$ns-backups-"* ]] || { echo "Wrong project" >&2; exit 2; }
export AWS_DEFAULT_REGION=us-east-1
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
cd "$(dirname "$0")/.."
bash ops/sync-secrets.sh
registry=${1%%/*}
# docker-registry uses token immediately; do not echo or log.
token=$(aws ecr get-login-password)
kubectl -n "$ns" create secret docker-registry "$ns-ecr" --docker-server="$registry" --docker-username=AWS --docker-password="$token" --dry-run=client -o yaml | kubectl apply -f -
unset token
sha=$(git rev-parse HEAD)
tag=${1##*:}
version="$tag"
[[ "$tag" != "$sha" ]] || version="sha-${sha:0:12}"
sed -e "s@APP_VERSION_PLACEHOLDER@$version@g" -e "s@GIT_SHA_PLACEHOLDER@$sha@g" -e "s@APP_IMAGE_PLACEHOLDER@$1@g" -e "s@FILES_BUCKET_PLACEHOLDER@$2@g" -e "s@BACKUP_BUCKET_PLACEHOLDER@$3@g" k8s/platform.yaml | kubectl apply -f -
kubectl -n "$ns" rollout status statefulset/"$ns-mysql" --timeout=600s
kubectl -n "$ns" rollout status deployment/"$ns-app" --timeout=600s
