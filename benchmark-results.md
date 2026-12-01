# Local API Benchmark Results

**Run date:** December 1, 2026  
**Environment:** Local Linux host with the PostgreSQL services accepting connections. Each API was started and benchmarked sequentially using its root-level script: [Elixir](./benchmark-elixir.sh), [Gleam](./benchmark-gleam.sh), [Go](./benchmark-go.sh), [OCaml](./benchmark-ocaml.sh), [Ruby](./benchmark-ruby.sh), and [Ruby Roda](./benchmark-ruby-roda.sh). Rails and Phoenix ran in production mode. Each server used a 10-connection pool cap (`DB_POOL_SIZE=10`).

## Workload

Each run used the updated benchmark defaults:

- 1,000 tracked accounts and one untracked funding account
- 100,000 transfers of 100 cents each
- Maximum concurrency of 10
- Each tracked account funded with 10,000,000 cents before the timed workload

The reported transfer time and throughput cover the concurrent transfer workload. Account creation, funding, service startup, and final balance checks are outside that timed interval.

## Results

| API | API URL | Setup | Transfer time | Throughput | Mean latency | p50 | p95 | p99 | Outcome |
|---|---|---:|---:|---:|---:|---:|---:|---:|---|
| OCaml | `http://[::1]:4001` | 4.306 s | 81.243 s | **1,230.88 transfers/s** | 7.90 ms | 6.67 ms | 17.56 ms | 26.10 ms | 100,000/100,000; balances passed |
| Go | `http://127.0.0.1:8080` | 11.467 s | 84.814 s | **1,179.05 transfers/s** | 8.24 ms | 7.02 ms | **16.61 ms** | **25.97 ms** | 100,000/100,000; balances passed |
| Ruby Roda | `http://127.0.0.1:3001` | 5.460 s | 142.994 s | **699.33 transfers/s** | 14.17 ms | 13.92 ms | 21.50 ms | 30.85 ms | 100,000/100,000; balances passed |
| Elixir | `http://127.0.0.1:4000` | 5.596 s | 161.591 s | **618.84 transfers/s** | 15.90 ms | 8.13 ms | 57.13 ms | 69.45 ms | 100,000/100,000; balances passed |
| Gleam | `http://127.0.0.1:8000` | 10.044 s | 196.154 s | **509.80 transfers/s** | 19.33 ms | 9.38 ms | 81.11 ms | 96.87 ms | 100,000/100,000; balances passed |
| Ruby | `http://127.0.0.1:3000` | 8.332 s | 262.521 s | **380.92 transfers/s** | 26.14 ms | 26.55 ms | 38.69 ms | 46.17 ms | 100,000/100,000; balances passed |

## Findings

- OCaml led this run at 1,231 transfers/s, followed by Go at 1,179 transfers/s. Go had the lowest p95 and p99 latency.
- Ruby Roda reached 699 transfers/s, Elixir 619, and Gleam 510 transfers/s.
- Rails Ruby reached 381 transfers/s and had the highest mean and median latency.
- All six APIs returned HTTP 201 for every benchmark transfer and passed the final balance checks.

## Caveats

- These are single-run results, not averages. They are useful as a local snapshot, not a statistically robust or language-only comparison; the measurements include each API's HTTP, application, database, and persistence behavior.
- The APIs ran sequentially to avoid competing with one another, but their databases were not reset. Existing data and database cache state may differ between projects.
- The Compose setup uses PostgreSQL 17 for Ruby and PostgreSQL 16 for the other projects, so database versions are not identical.
- The benchmark writes persistent accounts, funding transfers, and test transfers to each project's configured primary database. The Rails production config points its primary database at `transaction_journal_development`; its configured production cache, queue, and cable databases were also created by an earlier run. The scripts stop their API processes but do not delete records or databases.
