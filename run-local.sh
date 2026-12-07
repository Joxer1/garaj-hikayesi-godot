#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ ! -f "$(pwd)/public/index.html" ]]; then
  echo "Hazır web çıktısı public/index.html bulunamadı." >&2
  exit 2
fi
export GARAGE_STATIC_DIR="$(pwd)/public"
export GARAGE_DB="${GARAGE_DB:-$(pwd)/server/data/garage.sqlite3}"
cd server
exec ./run.sh
