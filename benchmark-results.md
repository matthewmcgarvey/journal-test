# Local API Benchmark Results

**Run date:** December 1, 2026  
**Environment:** Local Linux host with the project's PostgreSQL containers already running. Each API was started and benchmarked sequentially using its root-level script: [Elixir](./benchmark-elixir.sh), [Gleam](./benchmark-gleam.sh), [Go](./benchmark-go.sh), [OCaml](./benchmark-ocaml.sh), or [Ruby](./benchmark-ruby.sh).

## Workload

Each run used the benchmark defaults:

- 10 tracked accounts and one untracked funding account
- 1,000 transfers of 100 cents each
- Maximum concurrency of 10
- Accounts funded before the timed transfer workload

The reported transfer time and throughput cover the concurrent transfer workload. Account creation, funding, service startup, and final balance checks are outside that timed interval.

## Results

| API | API URL | Setup | Transfer time | Throughput | Mean latency | p50 | p95 | p99 | Outcome |
|---|---|---:|---:|---:|---:|---:|---:|---:|---|
| Go | `http://127.0.0.1:8080` | 0.058 s | 0.970 s | **1,031.45 transfers/s** | 9.47 ms | 7.17 ms | 23.57 ms | 30.00 ms | 1,000/1,000; balances passed |
| OCaml | `http://[::1]:4001` | 0.053 s | 0.972 s | **1,029.15 transfers/s** | 9.45 ms | 7.57 ms | **19.62 ms** | 38.01 ms | 1,000/1,000; balances passed |
| Gleam | `http://127.0.0.1:8000` | 0.089 s | 1.108 s | **902.80 transfers/s** | 10.81 ms | 8.26 ms | 25.51 ms | 32.76 ms | 1,000/1,000; balances passed |
| Elixir | `http://127.0.0.1:4000` | 0.199 s | 1.532 s | **652.81 transfers/s** | 15.07 ms | 14.72 ms | 21.19 ms | 24.54 ms | 1,000/1,000; balances passed |
| Ruby | `http://127.0.0.1:3000` | 0.264 s | 11.603 s | **86.18 transfers/s** | 115.42 ms | 111.76 ms | 138.40 ms | 143.29 ms | 1,000/1,000; balances passed |

## Findings

- Go and OCaml had nearly identical throughput in this run; OCaml was about 0.2% below Go. OCaml had the lowest p95 latency at 19.62 ms.
- Gleam reached 87.5% of Go's throughput, followed by Elixir at 63.3%.
- Ruby reached 8.4% of Go's throughput in this workload and had the highest median and p95 latency.
- All five APIs returned HTTP 201 for every benchmark transfer and passed the final balance checks.

## Caveats

- These are single-run results, not averages. They are useful as a local snapshot, not a statistically robust or language-only comparison; the measurements include each API's HTTP, application, database, and persistence behavior.
- The APIs ran sequentially to avoid competing with one another, but their databases were not reset. Existing data and database cache state may differ between projects.
- The Compose setup uses PostgreSQL 17 for Ruby and PostgreSQL 16 for the other projects, so database versions are not identical.
- The benchmark writes persistent accounts, funding transfers, and test transfers to each project's development database. The benchmark scripts stop their API processes after completion but do not delete those records.
