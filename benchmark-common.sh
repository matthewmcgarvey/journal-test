#!/usr/bin/env bash
set -euo pipefail

BENCHMARK_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DB_POOL_SIZE="${DB_POOL_SIZE:-10}"
if [[ ! "$DB_POOL_SIZE" =~ ^[1-9][0-9]*$ ]]; then
  echo "DB_POOL_SIZE must be a positive integer." >&2
  exit 2
fi
export DB_POOL_SIZE
BENCHMARK_SERVER_PID=""
BENCHMARK_SERVER_LOG=""

_cleanup_benchmark_server() {
  local status=$?
  trap - EXIT INT TERM

  if [[ -n "$BENCHMARK_SERVER_PID" ]]; then
    kill -TERM -- "-$BENCHMARK_SERVER_PID" 2>/dev/null || true
    for ((attempt = 0; attempt < 5; attempt++)); do
      if ! kill -0 -- "-$BENCHMARK_SERVER_PID" 2>/dev/null; then
        break
      fi
      sleep 1
    done
    if kill -0 -- "-$BENCHMARK_SERVER_PID" 2>/dev/null; then
      kill -KILL -- "-$BENCHMARK_SERVER_PID" 2>/dev/null || true
    fi
    wait "$BENCHMARK_SERVER_PID" 2>/dev/null || true
  fi

  if [[ -n "$BENCHMARK_SERVER_LOG" ]]; then
    rm -f -- "$BENCHMARK_SERVER_LOG"
  fi

  exit "$status"
}

_probe_api() {
  local port=$1

  if curl --silent --fail --max-time 1 \
    "http://127.0.0.1:$port/api/v1/accounts" >/dev/null 2>&1; then
    printf 'http://127.0.0.1:%s' "$port"
    return 0
  fi

  if curl --silent --fail --max-time 1 \
    "http://[::1]:$port/api/v1/accounts" >/dev/null 2>&1; then
    printf 'http://[::1]:%s' "$port"
    return 0
  fi

  return 1
}

run_api_benchmark() {
  if (($# < 4)); then
    echo "Usage: run_api_benchmark name port project_dir command... --benchmark-args-- [benchmark options...]" >&2
    return 2
  fi

  local service_name=$1
  local port=$2
  local project_dir=$3
  shift 3

  local -a service_command=()
  local -a benchmark_args=()
  while (($#)); do
    if [[ "$1" == "--benchmark-args--" ]]; then
      shift
      benchmark_args=("$@")
      break
    fi
    service_command+=("$1")
    shift
  done

  if ((${#service_command[@]} == 0)); then
    echo "No start command supplied for $service_name." >&2
    return 2
  fi

  local base_url
  if base_url="$(_probe_api "$port")"; then
    echo "$service_name API is already responding at $base_url; stop it before using this script." >&2
    return 1
  fi

  BENCHMARK_SERVER_LOG="$(mktemp)"
  setsid bash -c 'cd "$1"; shift; exec "$@"' \
    benchmark-service "$project_dir" "${service_command[@]}" \
    >"$BENCHMARK_SERVER_LOG" 2>&1 &
  BENCHMARK_SERVER_PID=$!

  trap _cleanup_benchmark_server EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM

  local ready=false
  for ((attempt = 0; attempt < 60; attempt++)); do
    if base_url="$(_probe_api "$port")"; then
      ready=true
      break
    fi
    if ! kill -0 "$BENCHMARK_SERVER_PID" 2>/dev/null; then
      wait "$BENCHMARK_SERVER_PID" 2>/dev/null || true
      echo "$service_name service exited before becoming ready. Startup output:" >&2
      cat "$BENCHMARK_SERVER_LOG" >&2
      return 1
    fi
    sleep 1
  done

  if [[ "$ready" != true ]]; then
    echo "$service_name service did not become ready at port $port. Startup output:" >&2
    cat "$BENCHMARK_SERVER_LOG" >&2
    return 1
  fi

  echo "$service_name API is ready at $base_url"
  python3 "$BENCHMARK_ROOT/benchmark.py" --base-url "$base_url" "${benchmark_args[@]}"
}
