# Journal

An API-only Phoenix service for recording financial transfers in integer cents.
This proof of concept uses PostgreSQL for storage. All project databases are
defined in the repository-root Docker Compose file.

## Run locally

1. From this directory, start the Elixir database with
   `docker compose -f ../docker-compose.yml up -d postgres-elixir`.
2. Install dependencies and create/migrate the database with `mix setup`.
3. Start the API with `mix phx.server`.
4. Run tests with `mix test`.

The Compose service and development/test database connection use these
environment variables:

| Variable | Default | Purpose |
| --- | --- | --- |
| `POSTGRES_USER` | `app` | Local PostgreSQL user |
| `POSTGRES_PASSWORD` | `app` | Local PostgreSQL password |
| `POSTGRES_DB` | `accounting` | Development database name |
| `ELIXIR_POSTGRES_PORT` | `5433` | Host port mapped to the Elixir PostgreSQL service |
| `POSTGRES_HOST` | `localhost` | PostgreSQL host used by the app |
| `POSTGRES_TEST_DB` | `accounting_test` | Test database name |

These defaults are for local development only. The root Compose file starts all
five isolated databases with `docker compose up -d` when run from the repository
root. Export `ELIXIR_POSTGRES_PORT` before starting Compose and the app to change
the Elixir database port. The other `POSTGRES_*` variables configure credentials
and database names. Tests use the `_test` database by default.

## API

All routes are prefixed with `/api/v1`. Successful single-resource responses
are bare JSON objects; index responses are arrays. Amounts and balances are
integer cents.

- `GET /accounts`
- `GET /accounts/:id`
- `POST /accounts` with `{"account":{"external_id":"...","track_balance":true}}`
- `GET /transfers`
- `GET /transfers/:id`
- `POST /transfers` with `{"transfer":{"external_id":"...","debit_account_id":1,"credit_account_id":2,"amount":250}}`
- `GET /account_balances` (optional `account_id` query parameter)

Accounts and ledger records are immutable. Fund tracked accounts by transferring
from an untracked source account. Insufficient tracked debit balances are
rejected.
