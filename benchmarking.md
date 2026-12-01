# Running the API Benchmarks

The benchmark exercises account creation, funding, transfers, and balance
verification. Each run creates persistent database records; use a development
database whose data you are willing to keep, or a disposable database.

## Prerequisites

- Start the PostgreSQL services from the repository root:

  ```sh
  docker compose up -d
  ```

- Install each project's runtime and dependencies. The launch scripts do not
  install dependencies.
- Have Bash, `curl`, `setsid`, and Python 3 available.

The launch scripts run the required project migrations, start the API, wait for
it to become ready, run the benchmark, and stop the API afterward. They expect
the database services to already be running. If an API is already responding
on the script's HTTP port, stop it before using the corresponding script.

## Run one API

From the repository root, run the script for the API you want to measure:

```sh
./benchmark-elixir.sh
./benchmark-gleam.sh
./benchmark-go.sh
./benchmark-ocaml.sh
./benchmark-ruby.sh
./benchmark-ruby-roda.sh
```

By default, each script runs 1,000 tracked accounts, 100,000 transfers, 100 cents
per transfer, and a maximum concurrency of 10. For example:

```sh
./benchmark-go.sh --accounts 20 --transfers 2000 --amount 250 --concurrency 25
```

The wrappers pass benchmark options through to [`benchmark.py`](./benchmark.py).
The defaults use these local API and database ports:

| API | API port | Database port |
|---|---:|---:|
| Elixir | 4000 | 5433 |
| Gleam | 8000 | 5434 |
| Go | 8080 | 5435 |
| OCaml | 4001 | 5436 |
| Ruby | 3000 | 5432 |
| Ruby Roda | 3001 | 5437 |

Change an API port with `PORT` for Elixir, Gleam, OCaml, Ruby, or Ruby Roda;
use `APP_PORT` for Go. The scripts use the database port environment variables
documented by each project (for example, `ELIXIR_POSTGRES_PORT`,
`RUBY_POSTGRES_PORT`, or `RUBY_RODA_POSTGRES_PORT`).

Each benchmark server uses a database pool cap of 10 connections per server
process. Set `DB_POOL_SIZE` to change the cap consistently across APIs. Go
limits both open and idle connections to that value; OCaml passes it to
Caqti's `CAQTI_POOL_MAX_SIZE` setting.

The Rails and Phoenix benchmark scripts run in production mode. Rails uses
`POSTGRES_DB` (default `transaction_journal_development`) for its production
primary database. Phoenix builds its production `DATABASE_URL` from the
PostgreSQL environment variables above and generates a temporary
`SECRET_KEY_BASE` for each run; set `DATABASE_URL` or `SECRET_KEY_BASE` to
override those defaults.

## Run all and save a report

Run all six APIs sequentially with the default workload and create a
timestamped Markdown report under `benchmark-runs/`:

```sh
./run-benchmarks.sh
```

Pass benchmark options through to every API when needed:

```sh
./run-benchmarks.sh --accounts 20 --transfers 2000 --amount 250 --concurrency 25
```

The script continues after a failed API, records failures in the report, and
returns a nonzero exit status if any run fails.

## Run against an already-running API

Use the Python script directly when the API is already running:

```sh
python3 benchmark.py --base-url http://127.0.0.1:8080
python3 benchmark.py --base-url http://localhost:8000 \
  --accounts 20 --transfers 2000 --concurrency 25
python3 benchmark.py --base-url 'http://[::1]:4000' --amount 250
```

The target must be an HTTP(S) origin on `localhost` or a loopback IP address.
Remote hosts, credentials, URL paths, query strings, and fragments are rejected.

## Options

| Option | Default | Description |
|---|---:|---|
| `--base-url URL` | `http://127.0.0.1:8080` | Local API origin; used for direct runs. |
| `--accounts N` | `1000` | Number of tracked accounts to create; minimum 2. |
| `--transfers N` | `100000` | Number of concurrent-workload transfers; minimum 1. |
| `--amount CENTS` | `100` | Amount per transfer in integer cents; must be positive. |
| `--concurrency N` | `10` | Maximum simultaneous transfer requests; minimum 1. |
| `--timeout SECONDS` | `5` | Timeout for each HTTP request; must be positive. |

The source account is untracked and funds each tracked account with
`transfers × amount` cents before the timed workload. After the transfers, the
benchmark reads each account and checks its expected balance. A run fails if a
transfer does not return HTTP 201, a transfer response is malformed, or any
final balance differs from the expected value. The total funding amount per
account must fit in a signed 64-bit balance.

Setup time is reported separately. Throughput and transfer latency cover only
the concurrent transfer workload; final balance checks are excluded from that
timing. For a previous local comparison, see
[`benchmark-results.md`](./benchmark-results.md).
