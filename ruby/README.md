# Transaction Journal

A Ruby on Rails JSON API for recording transfers between accounts.

## Requirements

- Ruby 4.0.9 and Bundler
- Docker Compose
- PostgreSQL client tools, including `pg_dump`, for schema dumps

## Start PostgreSQL

From this directory, start the Ruby PostgreSQL service from the root Compose
file:

```sh
docker compose -f ../docker-compose.yml up -d postgres-ruby
```

The database uses `postgres:17-alpine`, persists data in the `ruby_postgres_data`
volume, and publishes host port `5432` by default. From the repository root,
`docker compose up -d` starts all five isolated database services.
When migrating from the previous per-project Compose setup, stop its
`ruby-journal-postgres` container before starting the consolidated stack so the
new Ruby service can bind port `5432`; the `ruby_postgres_data` volume is reused.

The local defaults are:

- Database: `transaction_journal_development`
- Username: `transaction_journal`
- Password: `local_dev_password`

Override `POSTGRES_DB`, `POSTGRES_USER`, or `POSTGRES_PASSWORD` to customize
the database credentials. Set `RUBY_POSTGRES_PORT` in the environment used by
Compose and Rails to change the host port. Rails also accepts `DATABASE_HOST`
and the legacy `DATABASE_PORT` / `POSTGRES_PORT` settings. These defaults are
for local development only.

## Set up the application

PostgreSQL may run in Docker Compose; run the Rails application directly on the
host, not in Docker.

```sh
bundle install
bin/rails db:create db:migrate
bin/rails server -b 127.0.0.1
```

The locally running API is available at `http://127.0.0.1:3000`.

## API

All endpoints return JSON.

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/api/v1/accounts` | List accounts and current balances |
| `GET` | `/api/v1/accounts/:id` | Fetch an account and current balance |
| `POST` | `/api/v1/accounts` | Create an account |
| `GET` | `/api/v1/transfers` | List transfers |
| `GET` | `/api/v1/transfers/:id` | Fetch a transfer |
| `POST` | `/api/v1/transfers` | Create a transfer |
| `GET` | `/api/v1/account_balances` | List tracked-account balance snapshots |

Create a tracked account (the default):

```json
{ "account": { "external_id": "customer-1" } }
```

Create an untracked source account:

```json
{ "account": { "external_id": "root", "track_balance": false } }
```

Create a transfer:

```json
{
  "transfer": {
    "external_id": "funding-1",
    "debit_account_id": 1,
    "credit_account_id": 2,
    "amount": 1099
  }
}
```

Transfers must use different accounts and always create debit and credit entries. Balance snapshots and insufficient-funds checks apply only to accounts with `track_balance: true`. Accounts, transfers, entries, and balance snapshots are immutable.

## Run tests

```sh
bin/rails test
```
