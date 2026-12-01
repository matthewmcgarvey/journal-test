Sequel.migration do
  up do
    run <<~SQL
      CREATE TABLE accounts (
        id SERIAL PRIMARY KEY,
        external_id varchar NOT NULL UNIQUE,
        track_balance boolean NOT NULL DEFAULT true,
        created_at timestamp(6) without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE transfers (
        id SERIAL PRIMARY KEY,
        external_id varchar NOT NULL UNIQUE,
        debit_account_id integer NOT NULL REFERENCES accounts(id),
        credit_account_id integer NOT NULL REFERENCES accounts(id),
        amount integer NOT NULL CHECK (amount > 0),
        created_at timestamp(6) without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
        CONSTRAINT transfers_accounts_differ CHECK (debit_account_id <> credit_account_id)
      );

      CREATE TABLE entries (
        id SERIAL PRIMARY KEY,
        account_id integer NOT NULL REFERENCES accounts(id),
        transfer_id integer NOT NULL REFERENCES transfers(id),
        amount integer NOT NULL CHECK (amount > 0),
        debit boolean NOT NULL,
        UNIQUE (transfer_id, account_id)
      );

      CREATE TABLE account_balances (
        id SERIAL PRIMARY KEY,
        account_id integer NOT NULL REFERENCES accounts(id),
        running_balance integer NOT NULL,
        created_at timestamp(6) without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP
      );
      CREATE INDEX account_balances_account_id_id ON account_balances (account_id, id);

      CREATE FUNCTION prevent_immutable_record_mutation() RETURNS trigger AS $$
      BEGIN
        RAISE EXCEPTION '% records are immutable', TG_TABLE_NAME
          USING ERRCODE = '55000';
      END;
      $$ LANGUAGE plpgsql;

      CREATE TRIGGER prevent_immutable_record_mutation
        BEFORE UPDATE OR DELETE ON accounts
        FOR EACH ROW EXECUTE FUNCTION prevent_immutable_record_mutation();
      CREATE TRIGGER prevent_immutable_record_mutation
        BEFORE UPDATE OR DELETE ON transfers
        FOR EACH ROW EXECUTE FUNCTION prevent_immutable_record_mutation();
      CREATE TRIGGER prevent_immutable_record_mutation
        BEFORE UPDATE OR DELETE ON entries
        FOR EACH ROW EXECUTE FUNCTION prevent_immutable_record_mutation();
      CREATE TRIGGER prevent_immutable_record_mutation
        BEFORE UPDATE OR DELETE ON account_balances
        FOR EACH ROW EXECUTE FUNCTION prevent_immutable_record_mutation();

      CREATE FUNCTION require_tracked_account_for_balance() RETURNS trigger AS $$
      BEGIN
        IF NOT EXISTS (
          SELECT 1 FROM accounts WHERE id = NEW.account_id AND track_balance
        ) THEN
          RAISE EXCEPTION 'Cannot record a balance for an untracked account'
            USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;

      CREATE TRIGGER require_tracked_account_for_balance
        BEFORE INSERT ON account_balances
        FOR EACH ROW EXECUTE FUNCTION require_tracked_account_for_balance();
    SQL
  end

  down do
    run <<~SQL
      DROP TABLE account_balances;
      DROP TABLE entries;
      DROP TABLE transfers;
      DROP TABLE accounts;
      DROP FUNCTION require_tracked_account_for_balance();
      DROP FUNCTION prevent_immutable_record_mutation();
    SQL
  end
end
