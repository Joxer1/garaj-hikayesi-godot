#!/bin/sh
set -eu
cd "$(dirname "$0")"
exec python -m uvicorn app:app --host "${GARAGE_HOST:-127.0.0.1}" --port "${PORT:-8000}" --workers 1 --ws-max-size 8192 --no-access-log
