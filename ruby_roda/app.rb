require "json"
require "time"
require "roda"
require_relative "database"

module RubyRoda
  class App < Roda
    MAX_INTEGER = 2**31 - 1

    route do |r|
      r.on "api", "v1" do
        r.on "accounts" do
          r.is do
            r.get do
              json_response(account_dataset.all.map { |account| account_json(account) })
            end

            r.post do
              begin
                create_account(request_payload(r, "account"))
              rescue JSON::ParserError
                json_response({ error: "Request body must be valid JSON" }, 400)
              rescue Sequel::UniqueConstraintViolation
                validation_response("external_id", "has already been taken")
              end
            end
          end

          r.on /(\d+)/ do |id|
            r.get do
              account = account_dataset.where(Sequel[:accounts][:id] => id.to_i).first
              account ? json_response(account_json(account)) : json_response({ error: "Not found" }, 404)
            end
          end
        end

        r.on "transfers" do
          r.is do
            r.get do
              transfers = DB[:transfers].order(:id).all.map { |transfer| transfer_json(transfer) }
              json_response(transfers)
            end

            r.post do
              begin
                create_transfer(request_payload(r, "transfer"))
              rescue JSON::ParserError
                json_response({ error: "Request body must be valid JSON" }, 400)
              rescue Sequel::UniqueConstraintViolation
                validation_response("external_id", "has already been taken")
              end
            end
          end

          r.on /(\d+)/ do |id|
            r.get do
              transfer = DB[:transfers].where(id: id.to_i).first
              transfer ? json_response(transfer_json(transfer)) : json_response({ error: "Not found" }, 404)
            end
          end
        end

        r.get "account_balances" do
          balances = DB[:account_balances].order(:id).all.map do |balance|
            {
              id: balance[:id],
              account_id: balance[:account_id],
              running_balance: balance[:running_balance],
              created_at: serialize_time(balance[:created_at])
            }
          end
          json_response(balances)
        end

        json_response({ error: "Not found" }, 404)
      end

      json_response({ error: "Not found" }, 404)
    end

    private

    def account_dataset
      current_balance = DB[:account_balances]
        .where(account_id: Sequel[:accounts][:id])
        .order(Sequel.desc(:id))
        .limit(1)
        .select(:running_balance)
      DB[:accounts].select_all(:accounts)
        .select_append(current_balance.as(:current_balance))
        .order(Sequel[:accounts][:id])
    end

    def request_payload(request, wrapper)
      body = JSON.parse(request.body.read)
      return {} unless body.is_a?(Hash) && body[wrapper].is_a?(Hash)

      body[wrapper]
    end

    def create_account(attributes)
      external_id = attributes["external_id"]
      track_balance = attributes.fetch("track_balance", true)
      errors = {}
      errors["external_id"] = ["can't be blank"] unless external_id.is_a?(String) && !external_id.strip.empty?
      unless track_balance == true || track_balance == false
        errors["track_balance"] = ["is not included in the list"]
      end
      errors["external_id"] = ["has already been taken"] if
        external_id.is_a?(String) && DB[:accounts].where(external_id: external_id).any?
      return validation_response(errors) unless errors.empty?

      account = DB.transaction do
        id = DB[:accounts].insert(external_id: external_id, track_balance: track_balance)
        if track_balance
          DB[:account_balances].insert(account_id: id, running_balance: 0)
        end
        account_dataset.where(Sequel[:accounts][:id] => id).first
      end
      json_response(account_json(account), 201)
    end

    def create_transfer(attributes)
      external_id = attributes["external_id"]
      debit_id = attributes["debit_account_id"]
      credit_id = attributes["credit_account_id"]
      amount = attributes["amount"]
      errors = {}
      errors["external_id"] = ["can't be blank"] unless external_id.is_a?(String) && !external_id.strip.empty?
      errors["external_id"] = ["has already been taken"] if
        external_id.is_a?(String) && DB[:transfers].where(external_id: external_id).any?
      errors["debit_account_id"] = ["is not a valid integer"] unless valid_integer_id?(debit_id)
      errors["credit_account_id"] = ["is not a valid integer"] unless valid_integer_id?(credit_id)
      errors["amount"] = ["must be greater than 0"] unless
        amount.is_a?(Integer) && amount.positive? && amount <= MAX_INTEGER
      if valid_integer_id?(debit_id) && valid_integer_id?(credit_id) && debit_id == credit_id
        errors["credit_account_id"] = ["must differ from debit_account_id"]
      end
      return validation_response(errors) unless errors.empty?

      transfer = DB.transaction do
        accounts = DB[:accounts].where(id: [debit_id, credit_id]).order(:id).for_update.all
        raise Sequel::ForeignKeyConstraintViolation, "Account not found" unless accounts.length == 2

        accounts_by_id = accounts.to_h { |account| [account[:id], account] }
        debit_account = accounts_by_id.fetch(debit_id)
        credit_account = accounts_by_id.fetch(credit_id)
        debit_balance = current_balance(debit_id) if debit_account[:track_balance]
        if debit_account[:track_balance] && debit_balance < amount
          raise InsufficientFunds
        end

        transfer_id = DB[:transfers].insert(
          external_id: external_id,
          debit_account_id: debit_id,
          credit_account_id: credit_id,
          amount: amount
        )
        DB[:entries].insert(
          account_id: debit_id, transfer_id: transfer_id, amount: amount, debit: true
        )
        DB[:entries].insert(
          account_id: credit_id, transfer_id: transfer_id, amount: amount, debit: false
        )
        record_balance(debit_account, debit_balance - amount) if debit_account[:track_balance]
        if credit_account[:track_balance]
          record_balance(credit_account, current_balance(credit_id) + amount)
        end
        DB[:transfers].where(id: transfer_id).first
      end
      json_response(transfer_json(transfer), 201)
    rescue InsufficientFunds
      json_response({ error: "Debit account has insufficient funds" }, 422)
    rescue Sequel::ForeignKeyConstraintViolation
      json_response({ error: "Account not found" }, 404)
    end

    def valid_integer_id?(value)
      value.is_a?(Integer) && value.positive? && value <= MAX_INTEGER
    end

    def current_balance(account_id)
      DB[:account_balances].where(account_id: account_id)
        .order(Sequel.desc(:id)).get(:running_balance) ||
        raise("Tracked account #{account_id} has no balance snapshot")
    end

    def record_balance(account, balance)
      DB[:account_balances].insert(account_id: account[:id], running_balance: balance)
    end

    def account_json(account)
      {
        id: account[:id],
        external_id: account[:external_id],
        track_balance: account[:track_balance],
        current_balance: account[:track_balance] ? account[:current_balance] : nil,
        created_at: serialize_time(account[:created_at])
      }
    end

    def transfer_json(transfer)
      {
        id: transfer[:id],
        external_id: transfer[:external_id],
        debit_account_id: transfer[:debit_account_id],
        credit_account_id: transfer[:credit_account_id],
        amount: transfer[:amount],
        created_at: serialize_time(transfer[:created_at])
      }
    end

    def serialize_time(value)
      value.utc.iso8601(6)
    end

    def validation_response(field, message)
      validation_response({ field => [message] })
    end

    def validation_response(errors)
      json_response({ errors: errors }, 422)
    end

    def json_response(value, status = 200)
      response.status = status
      response["Content-Type"] = "application/json; charset=utf-8"
      JSON.generate(value)
    end
  end

  class InsufficientFunds < StandardError; end
end
