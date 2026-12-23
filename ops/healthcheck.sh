#!/usr/bin/env bash
set -euo pipefail
[[ $# -eq 1 ]] || { echo "Usage: $0 BASE_URL" >&2; exit 2; }
curl -fsS --max-time 10 "$1/healthz"; echo
curl -fsS --max-time 10 "$1/readyz"; echo
curl -fsS --max-time 10 "$1/info"; echo
