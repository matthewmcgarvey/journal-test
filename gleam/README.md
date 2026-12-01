# Accounting API

A proof-of-concept Gleam JSON API backed by PostgreSQL. Monetary amounts are
integer cents.

## Run locally

From this directory, start the Gleam PostgreSQL service from the root Compose
file:

```sh
docker compose -f ../docker-compose.yml up -d postgres-gleam
```

The local development defaults are `app` / `app` and database `accounting` on
host port `5434`. Override the port with `GLEAM_POSTGRES_PORT` in both the
environment used by Compose and the app. Database credentials and name use
`POSTGRES_USER`, `POSTGRES_PASSWORD`, and `POSTGRES_DB`; `POSTGRES_HOST`
defaults to `localhost`. The root Compose file starts all five isolated
databases with `docker compose up -d` from the repository root. Set `PORT` to
change the HTTP port (default `8000`).

Run the service:

```sh
gleam run
```

The application creates its schema on startup and binds to `0.0.0.0`.

## API

All routes use the `/api/v1` prefix:

- `GET /api/v1/accounts`, `POST /api/v1/accounts`, `GET /api/v1/accounts/:id`
- `GET /api/v1/transfers`, `POST /api/v1/transfers`, `GET /api/v1/transfers/:id`
- `GET /api/v1/account_balances`

Create requests use an `account` or `transfer` JSON wrapper. For example:

```json
{
  "account": {
    "external_id": "cash-source",
    "track_balance": false
  }
}
```

Successful single-resource responses are bare JSON objects; index responses
are bare JSON arrays.
Request errors return JSON: `400` for a missing wrapper, `404` for a missing
account or transfer, `409` for a duplicate external ID, and `422` for invalid
input or insufficient tracked balance.

## Structure

- `src/accounting_api/` contains routing, resource handlers, and JSON codecs.
- `src/accounting_domain/` contains domain types, database setup, and
  resource-specific repositories.

## Development

```sh
gleam format
gleam test
```
