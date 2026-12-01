#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT_DIR/benchmark-common.sh"

SERVICE_PORT="${PORT:-4000}"
DATABASE_URL="${DATABASE_URL:-ecto://${POSTGRES_USER:-app}:${POSTGRES_PASSWORD:-app}@${POSTGRES_HOST:-localhost}:${ELIXIR_POSTGRES_PORT:-5433}/${POSTGRES_DB:-accounting}}"
SECRET_KEY_BASE="${SECRET_KEY_BASE:-$(cd "$ROOT_DIR/elixir" && mix phx.gen.secret)}"
(
  cd "$ROOT_DIR/elixir"
  env MIX_ENV=prod DATABASE_URL="$DATABASE_URL" SECRET_KEY_BASE="$SECRET_KEY_BASE" mix ecto.migrate
)

run_api_benchmark "Elixir" "$SERVICE_PORT" "$ROOT_DIR/elixir" \
  env MIX_ENV=prod PORT="$SERVICE_PORT" DATABASE_URL="$DATABASE_URL" SECRET_KEY_BASE="$SECRET_KEY_BASE" mix phx.server --benchmark-args-- "$@"
