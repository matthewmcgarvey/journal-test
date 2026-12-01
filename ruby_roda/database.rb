require "sequel"

module RubyRoda
  DB = Sequel.connect(
    adapter: "postgres",
    host: ENV.fetch("DATABASE_HOST", "127.0.0.1"),
    port: ENV.fetch("RUBY_RODA_POSTGRES_PORT", "5437").to_i,
    database: ENV.fetch("RUBY_RODA_POSTGRES_DB", "transaction_journal_roda_development"),
    user: ENV.fetch("POSTGRES_USER", "transaction_journal"),
    password: ENV.fetch("POSTGRES_PASSWORD", "local_dev_password"),
    max_connections: ENV.fetch("DB_POOL_SIZE", ENV.fetch("MAX_DB_CONNECTIONS", "10")).to_i
  )
end
