# Local API Benchmark Results

**Run date:** December 1, 2026  
**Environment:** Local Linux host with the PostgreSQL services accepting connections. Each API was started and benchmarked sequentially using its root-level script: [Elixir](./benchmark-elixir.sh), [Gleam](./benchmark-gleam.sh), [Go](./benchmark-go.sh), [OCaml](./benchmark-ocaml.sh), [Ruby](./benchmark-ruby.sh), and [Ruby Roda](./benchmark-ruby-roda.sh).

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
| OCaml | `http://[::1]:4001` | 0.052 s | 0.962 s | **1,039.10 transfers/s** | 9.36 ms | 7.96 ms | **19.64 ms** | 34.41 ms | 1,000/1,000; balances passed |
| Go | `http://127.0.0.1:8080` | 0.056 s | 0.978 s | **1,022.34 transfers/s** | 9.49 ms | 6.93 ms | 24.41 ms | 29.38 ms | 1,000/1,000; balances passed |
| Gleam | `http://127.0.0.1:8000` | 0.089 s | 1.034 s | **967.53 transfers/s** | 10.11 ms | 8.18 ms | 23.24 ms | 29.51 ms | 1,000/1,000; balances passed |
| Ruby Roda | `http://127.0.0.1:3001` | 0.079 s | 1.453 s | **688.39 transfers/s** | 14.30 ms | 14.07 ms | 19.90 ms | 24.84 ms | 1,000/1,000; balances passed |
| Elixir | `http://127.0.0.1:4000` | 0.187 s | 1.553 s | **643.89 transfers/s** | 15.12 ms | 14.41 ms | 21.64 ms | 39.67 ms | 1,000/1,000; balances passed |
| Ruby | `http://127.0.0.1:3000` | 0.266 s | 11.486 s | **87.06 transfers/s** | 114.26 ms | 111.00 ms | 136.60 ms | 141.79 ms | 1,000/1,000; balances passed |

## Findings

- OCaml and Go led this run at 1,039 and 1,022 transfers/s, respectively. OCaml also had the lowest p95 latency at 19.64 ms.
- Gleam reached 968 transfers/s. Ruby Roda reached 688 transfers/s, slightly ahead of Elixir at 644 transfers/s.
- Rails Ruby reached 87 transfers/s and had the highest median and p95 latency.
- All six APIs returned HTTP 201 for every benchmark transfer and passed the final balance checks.

## Caveats

- These are single-run results, not averages. They are useful as a local snapshot, not a statistically robust or language-only comparison; the measurements include each API's HTTP, application, database, and persistence behavior.
- The APIs ran sequentially to avoid competing with one another, but their databases were not reset. Existing data and database cache state may differ between projects.
- The Compose setup uses PostgreSQL 17 for Ruby and PostgreSQL 16 for the other projects, so database versions are not identical.
- The benchmark writes persistent accounts, funding transfers, and test transfers to each project's development database. The benchmark scripts stop their API processes after completion but do not delete those records.
