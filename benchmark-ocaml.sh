#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT_DIR/benchmark-common.sh"

SERVICE_PORT="${PORT:-4001}"
export CAQTI_POOL_MAX_SIZE="$DB_POOL_SIZE"
(
  cd "$ROOT_DIR/ocaml"
  opam exec --switch=. -- dune exec journal-migrate
)

run_api_benchmark "OCaml" "$SERVICE_PORT" "$ROOT_DIR/ocaml" \
  env PORT="$SERVICE_PORT" opam exec --switch=. -- dune exec journal-server \
  --benchmark-args-- "$@"
