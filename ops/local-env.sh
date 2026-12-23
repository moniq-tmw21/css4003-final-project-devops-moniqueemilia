#!/usr/bin/env bash
set -euo pipefail
[[ $# -eq 0 ]] || { echo "Usage: $0" >&2; exit 2; }
[[ ! -e .env ]] || { echo ".env already exists; refusing to replace" >&2; exit 1; }
umask 077
python3 - <<'PY'
from pathlib import Path
import secrets
s=Path('.env.example').read_text()
for name in ('DB_PASSWORD','MYSQL_ROOT_PASSWORD','GRAFANA_ADMIN_PASSWORD'):
    s=s.replace(name+'=\n',name+'=Aa1!'+secrets.token_hex(20)+'\n')
s=s.replace('SECRET_KEY=\n','SECRET_KEY='+secrets.token_urlsafe(48)+'\n')
Path('.env').write_text(s)
PY
