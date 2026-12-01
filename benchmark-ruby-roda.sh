#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT_DIR/benchmark-common.sh"

SERVICE_PORT="${PORT:-3001}"
(
  cd "$ROOT_DIR/ruby_roda"
  bundle exec ruby bin/migrate
)

run_api_benchmark "Ruby Roda" "$SERVICE_PORT" "$ROOT_DIR/ruby_roda" \
  bundle exec puma -b "tcp://127.0.0.1:$SERVICE_PORT" config.ru --benchmark-args-- "$@"
