# Transaction Journal with Roda

A Roda and Sequel JSON API for recording transfers between accounts. It uses
the same Ruby version as the Rails implementation, but does not use Rails.

## Requirements

- Ruby 4.0.9 and Bundler
- Docker Compose

## Start PostgreSQL

From the repository root:

```sh
docker compose up -d postgres-ruby-roda
```

The service uses `postgres:17-alpine`, persists data in the
`ruby_roda_postgres_data` volume, and publishes host port `5437` by default.
The local defaults are database `transaction_journal_roda_development`,
username `transaction_journal`, and password `local_dev_password`.

Set `RUBY_RODA_POSTGRES_PORT` or `RUBY_RODA_POSTGRES_DB` to override the
connection port or database name. `POSTGRES_USER` and `POSTGRES_PASSWORD`
configure the credentials. These defaults are for local development only.

## Set up and run

```sh
bundle install
bundle exec ruby bin/migrate
bundle exec puma -b tcp://127.0.0.1:3001 config.ru
```

The API is available at `http://127.0.0.1:3001`. Its endpoints and JSON
contract match the Rails implementation. Run the benchmark from the repository
root with `./benchmark-ruby-roda.sh`.
