#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT_DIR/benchmark-common.sh"

SERVICE_PORT="${PORT:-8000}"
run_api_benchmark "Gleam" "$SERVICE_PORT" "$ROOT_DIR/gleam" \
  env PORT="$SERVICE_PORT" gleam run --benchmark-args-- "$@"
