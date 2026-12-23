#!/usr/bin/env bash
# Smoke test against this project's public endpoint; delete only the item created here.
set -euo pipefail
[[ $# -ge 1 && $# -le 2 ]] || { echo "Usage: $0 BASE_URL [EXPECTED_VERSION]" >&2; exit 2; }
url=${1%/}
version=${2:-}
id=
tmp=$(mktemp -d)
cleanup() {
  if [[ "$id" =~ ^[0-9]+$ ]]; then
    curl -fsS --max-time 10 -X DELETE "$url/api/items/$id" >/dev/null || true
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT
info=$(curl -fsS --max-time 10 "$url/info")
echo "$info" | jq -e '.app=="Music rehearsal rooms" and .owner=="Monique Emilia Tumewu (ENG-2)" and .db_engine=="mysql" and .analytics==false' >/dev/null
if [[ -n "$version" ]]; then echo "$info" | jq -e --arg v "$version" '.version==$v' >/dev/null; fi
echo "$info"
curl -fsS "$url/readyz" | jq -e '.ready and .checks.db and .checks.storage'
title="Release smoke test $(date -u +%s)"
created=$(curl -fsS -X POST "$url/api/items" -H 'Content-Type: application/json' -d "$(jq -nc --arg t "$title" '{title:$t,description:"Temporary release verification"}')")
id=$(echo "$created" | jq -er '.id')
[[ "$id" =~ ^[0-9]+$ ]]
curl -fsS "$url/api/items/$id" | jq -e --arg t "$title" '.title==$t' >/dev/null
curl -fsS -X PUT "$url/api/items/$id" -H 'Content-Type: application/json' -d "$(jq -nc --arg t "$title" '{title:$t,description:"Updated by smoke test"}')" | jq -e '.description=="Updated by smoke test"' >/dev/null
printf 'Music rehearsal release smoke test\n' > "$tmp/sample.txt"
curl -fsS -X POST "$url/api/items/$id/attachment" -F "file=@$tmp/sample.txt" >/dev/null
curl -fsS "$url/api/items/$id/attachment" -o "$tmp/download.txt"
cmp "$tmp/sample.txt" "$tmp/download.txt"
curl -fsS -X DELETE "$url/api/items/$id" >/dev/null
code=$(curl -sS -o /dev/null -w '%{http_code}' "$url/api/items/$id")
[[ "$code" == 404 ]]
id=
echo 'PASS: create, read, update, file upload/download, delete and 404'
curl -fsS -X POST "$url/api/admin/check-password" -H 'Content-Type: application/json' -d '{"password":"Weak1!"}' | jq -e '.ok==false and .min_length==15' >/dev/null
curl -fsS -X POST "$url/api/admin/check-password" -H 'Content-Type: application/json' -d '{"password":"StrongPractice12345"}' | jq -e '.ok==false and .rules.has_symbol==false' >/dev/null
curl -fsS -X POST "$url/api/admin/check-password" -H 'Content-Type: application/json' -d '{"password":"Strong!Practice12345"}' | jq -e '.ok==true' >/dev/null
echo 'PASS: variant password checks'
