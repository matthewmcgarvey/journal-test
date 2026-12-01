#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT_DIR/benchmark-common.sh"

SERVICE_PORT="${PORT:-4000}"
(
  cd "$ROOT_DIR/elixir"
  mix ecto.migrate
)

run_api_benchmark "Elixir" "$SERVICE_PORT" "$ROOT_DIR/elixir" \
  env PORT="$SERVICE_PORT" mix phx.server --benchmark-args-- "$@"
