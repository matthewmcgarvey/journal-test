#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT_DIR/benchmark-common.sh"

SERVICE_PORT="${PORT:-3000}"
(
  cd "$ROOT_DIR/ruby"
  bin/rails db:migrate
)

run_api_benchmark "Ruby" "$SERVICE_PORT" "$ROOT_DIR/ruby" \
  bin/rails server -b 127.0.0.1 -p "$SERVICE_PORT" --benchmark-args-- "$@"
