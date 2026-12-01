#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT_DIR/benchmark-common.sh"

SERVICE_PORT="${APP_PORT:-8080}"
run_api_benchmark "Go" "$SERVICE_PORT" "$ROOT_DIR/golang" \
  env APP_PORT="$SERVICE_PORT" go run ./cmd/server --benchmark-args-- "$@"
