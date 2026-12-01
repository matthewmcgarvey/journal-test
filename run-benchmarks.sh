#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT_DIR/benchmark-common.sh"

REPORT_DIR="$ROOT_DIR/benchmark-runs"
RUN_ID="$(date '+%Y%m%d-%H%M%S')"
RUN_STARTED_AT="$(date '+%Y-%m-%d %H:%M:%S %Z')"
REPORT_PATH="$REPORT_DIR/benchmark-results-$RUN_ID.md"
RUN_DIR="$(mktemp -d)"
RUN_FAILED=0

cleanup() {
  rm -rf -- "$RUN_DIR"
}
trap cleanup EXIT

mkdir -p -- "$REPORT_DIR"

api_names=(Elixir Gleam Go OCaml Ruby "Ruby Roda")
api_scripts=(
  benchmark-elixir.sh
  benchmark-gleam.sh
  benchmark-go.sh
  benchmark-ocaml.sh
  benchmark-ruby.sh
  benchmark-ruby-roda.sh
)
api_ids=(elixir gleam go ocaml ruby ruby-roda)

export PYTHONUNBUFFERED=1

for index in "${!api_scripts[@]}"; do
  api_id="${api_ids[$index]}"
  log_path="$RUN_DIR/$api_id.log"
  status_path="$RUN_DIR/$api_id.status"

  printf '\n===== %s =====\n' "${api_names[$index]}"
  if "$ROOT_DIR/${api_scripts[$index]}" "$@" 2>&1 | tee "$log_path"; then
    status=0
  else
    status=$?
    RUN_FAILED=1
  fi
  printf '%s\n' "$status" >"$status_path"
done

python3 - "$REPORT_PATH" "$RUN_DIR" "$DB_POOL_SIZE" "$RUN_STARTED_AT" "$@" <<'PY'
from datetime import datetime
from pathlib import Path
import re
import shlex
import sys

report_path = Path(sys.argv[1])
run_dir = Path(sys.argv[2])
pool_size = sys.argv[3]
started_at = sys.argv[4]
benchmark_args = sys.argv[5:]

apis = [
    ("elixir", "Elixir"),
    ("gleam", "Gleam"),
    ("go", "Go"),
    ("ocaml", "OCaml"),
    ("ruby", "Ruby"),
    ("ruby-roda", "Ruby Roda"),
]


def match(pattern, text):
    return re.search(pattern, text, re.MULTILINE)


def value(found, index=1, suffix=""):
    return f"{found.group(index)}{suffix}" if found else "-"


records = []
for api_id, name in apis:
    text = (run_dir / f"{api_id}.log").read_text(errors="replace")
    status = int((run_dir / f"{api_id}.status").read_text().strip())
    accounts = match(r"Preparing (\d+) tracked accounts;", text)
    transfer_count = match(r"Creating (\d+) transfers at concurrency (\d+)", text)
    funding = match(r"funding each with (\d+) cents\.", text)
    amount = "-"
    if transfer_count and funding:
        amount = str(int(funding.group(1)) // int(transfer_count.group(1)))

    success = match(r"Successful transfers \(HTTP 201\): (\d+)/(\d+)", text)
    balances = match(r"Balance verification passed for all (\d+) accounts\.", text)
    passed = (
        status == 0
        and transfer_count is not None
        and success is not None
        and success.group(1) == transfer_count.group(1)
        and success.group(2) == transfer_count.group(1)
        and balances is not None
        and accounts is not None
        and balances.group(1) == accounts.group(1)
    )
    outcome = (
        "Passed"
        if passed
        else f"Failed (exit {status})"
        if status
        else "Incomplete"
    )

    latency = match(
        r"Transfer latency: min ([\d.]+)ms \| mean ([\d.]+)ms "
        r"\| p50 ([\d.]+)ms \| p95 ([\d.]+)ms \| p99 ([\d.]+)ms",
        text,
    )
    records.append(
        {
            "id": api_id,
            "name": name,
            "text": text,
            "status": status,
            "accounts": accounts.group(1) if accounts else "-",
            "transfers": transfer_count.group(1) if transfer_count else "-",
            "concurrency": transfer_count.group(2) if transfer_count else "-",
            "amount": amount,
            "url": value(match(r"API is ready at (\S+)", text)),
            "setup": value(match(r"Setup complete in ([\d.]+)s", text), suffix=" s"),
            "elapsed": value(match(r"Transfer elapsed: ([\d.]+)s", text), suffix=" s"),
            "throughput": value(
                match(r"Throughput: ([\d.]+) transfers/s", text),
                suffix=" transfers/s",
            ),
            "success": (
                f"{success.group(1)}/{success.group(2)}"
                if success
                else "-"
            ),
            "latency": (
                [f"{latency.group(i)} ms" for i in range(2, 6)]
                if latency
                else ["-"] * 4
            ),
            "outcome": outcome,
        }
    )

workload = next((record for record in records if record["accounts"] != "-"), None)
options = shlex.join(benchmark_args) if benchmark_args else "benchmark defaults"
lines = [
    "# API Benchmark Run",
    "",
    f"- Started: {started_at}",
    f"- Completed: {datetime.now().astimezone().strftime('%Y-%m-%d %H:%M:%S %Z')}",
    f"- Database pool cap: {pool_size} connections per server process",
    f"- Options: `{options}`",
]
if workload:
    account_unit = "account" if workload["accounts"] == "1" else "accounts"
    transfer_unit = "transfer" if workload["transfers"] == "1" else "transfers"
    lines.append(
        "- Workload: "
        f"{workload['accounts']} tracked {account_unit}, "
        f"{workload['transfers']} {transfer_unit}, "
        f"{workload['amount']} cents per transfer, concurrency {workload['concurrency']}"
    )
lines.extend(
    [
        "",
        "Each run creates persistent records in its configured database; the script "
        "does not reset or clean up database contents.",
        "",
        "| API | URL | Setup | Transfer time | Throughput | Mean | p50 | p95 | p99 | Successful | Outcome |",
        "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---|",
    ]
)
for record in records:
    mean, p50, p95, p99 = record["latency"]
    lines.append(
        f"| {record['name']} | `{record['url']}` | {record['setup']} | "
        f"{record['elapsed']} | {record['throughput']} | {mean} | {p50} | "
        f"{p95} | {p99} | {record['success']} | {record['outcome']} |"
    )

failures = [record for record in records if record["outcome"] != "Passed"]
if failures:
    lines.extend(["", "## Failed or incomplete runs", ""])
    for record in failures:
        tail = "\n".join(
            line for line in record["text"].splitlines()[-20:]
        )
        lines.extend(
            [
                f"### {record['name']}",
                "",
                "```text",
                tail or "No output was captured.",
                "```",
                "",
            ]
        )

report_path.write_text("\n".join(lines) + "\n")
print(f"\nMarkdown report written to {report_path}")
PY

exit "$RUN_FAILED"
