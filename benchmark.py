#!/usr/bin/env python3
"""Benchmark transfers and verify balances against a local journal API.

Examples:
    python3 benchmark.py --base-url http://127.0.0.1:8080
    python3 benchmark.py --base-url http://localhost:8000 --accounts 20 \
        --transfers 2000 --concurrency 25
    python3 benchmark.py --base-url http://localhost:3000 --amount 250

Use a root-level benchmark-<project>.sh script to start a project API, run this
benchmark against it, and stop the service. Pass benchmark options to the
script.

The script creates persistent records: one untracked source account, tracked
accounts, funding transfers, and benchmark transfers. Use a disposable database.
"""

import argparse
import ipaddress
import json
import math
import statistics
import threading
import time
import urllib.error
import urllib.request
import uuid
from collections import Counter
from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, wait
from urllib.parse import urlsplit, urlunsplit


_thread_state = threading.local()
_MAX_BALANCE = 2**63 - 1


def parse_args():
    parser = argparse.ArgumentParser(
        description=(
            "Benchmark concurrent transfers on a local journal API and "
            "verify balances."
        )
    )
    parser.add_argument(
        "--base-url",
        default="http://127.0.0.1:8080",
        help="service origin (default: http://127.0.0.1:8080)",
    )
    parser.add_argument(
        "--accounts",
        type=int,
        default=1000,
        help="tracked accounts to create (default: 1000; minimum: 2)",
    )
    parser.add_argument(
        "--transfers",
        type=int,
        default=100000,
        help="benchmark transfers to create (default: 100000)",
    )
    parser.add_argument(
        "--amount",
        type=int,
        default=100,
        help="amount per transfer in integer cents (default: 100)",
    )
    parser.add_argument(
        "--concurrency",
        type=int,
        default=10,
        help="maximum simultaneous benchmark transfers (default: 10)",
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=5.0,
        help="per-request timeout in seconds (default: 5)",
    )
    args = parser.parse_args()

    if args.accounts < 2:
        parser.error("--accounts must be at least 2")
    if args.transfers < 1:
        parser.error("--transfers must be at least 1")
    if args.amount < 1:
        parser.error("--amount must be at least 1 cent")
    if args.transfers * args.amount > _MAX_BALANCE:
        parser.error("--transfers multiplied by --amount must fit a signed 64-bit balance")
    if args.concurrency < 1:
        parser.error("--concurrency must be at least 1")
    if args.timeout <= 0:
        parser.error("--timeout must be greater than 0")

    return args


def make_target(base_url, path):
    try:
        base = urlsplit(base_url)
        path_parts = urlsplit(path)
        _ = base.port
    except ValueError as error:
        raise ValueError(f"invalid URL: {error}") from error

    if (
        base.scheme not in ("http", "https")
        or not base.hostname
        or base.username is not None
        or base.password is not None
        or base.path not in ("", "/")
        or base.query
        or base.fragment
    ):
        raise ValueError(
            "base URL must be an HTTP(S) origin without credentials or a path"
        )

    host = base.hostname
    try:
        loopback = ipaddress.ip_address(host).is_loopback
    except ValueError:
        loopback = host.lower().rstrip(".") == "localhost"
    if not loopback:
        raise ValueError("benchmark target must be localhost or a loopback IP address")

    if (
        path_parts.scheme
        or path_parts.netloc
        or path_parts.fragment
        or not path_parts.path.startswith("/api/v1/")
    ):
        raise ValueError(
            "path must be a local /api/v1/ endpoint and cannot include a fragment"
        )

    origin = urlunsplit((base.scheme, base.netloc, "", "", ""))
    return f"{origin}{path}"


def _opener():
    opener = getattr(_thread_state, "opener", None)
    if opener is None:
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        _thread_state.opener = opener
    return opener


def request_once(url, timeout, payload=None):
    started = time.perf_counter()
    body = None if payload is None else json.dumps(payload).encode("utf-8")
    headers = {} if body is None else {"Content-Type": "application/json"}
    request = urllib.request.Request(
        url,
        data=body,
        headers=headers,
        method="GET" if body is None else "POST",
    )
    try:
        with _opener().open(request, timeout=timeout) as response:
            response_body = response.read().decode("utf-8")
            return response.getcode(), time.perf_counter() - started, response_body, None
    except urllib.error.HTTPError as error:
        response_body = error.read().decode("utf-8", errors="replace")
        return error.code, time.perf_counter() - started, response_body, None
    except (urllib.error.URLError, TimeoutError, OSError) as error:
        reason = getattr(error, "reason", error)
        return None, time.perf_counter() - started, "", str(reason)


def response_resource(result, expected_status, resource, operation):
    status, _, body, error = result
    if error:
        raise RuntimeError(f"{operation}: request failed: {error}")
    if status != expected_status:
        raise RuntimeError(
            f"{operation}: expected HTTP {expected_status}, got {status}: {body[:300]}"
        )
    try:
        value = json.loads(body)
    except json.JSONDecodeError as error:
        raise RuntimeError(f"{operation}: response was not valid JSON: {body[:300]}") from error
    if (
        not isinstance(value, dict)
        or "id" not in value
        or not isinstance(value.get("external_id"), str)
    ):
        raise RuntimeError(f"{operation}: expected a bare {resource} object: {body[:300]}")
    return value


def create_resource(base_url, path, wrapper, fields, resource, timeout):
    url = make_target(base_url, path)
    result = request_once(url, timeout, {wrapper: fields})
    return response_resource(result, 201, resource, f"create {resource}")


def create_account(base_url, external_id, track_balance, timeout):
    account = create_resource(
        base_url,
        "/api/v1/accounts",
        "account",
        {"external_id": external_id, "track_balance": track_balance},
        "account",
        timeout,
    )
    if not isinstance(account.get("id"), int) or isinstance(account.get("id"), bool):
        raise RuntimeError("create account: response id must be an integer")
    return account


def create_transfer(base_url, external_id, debit_id, credit_id, amount, timeout):
    transfer = create_resource(
        base_url,
        "/api/v1/transfers",
        "transfer",
        {
            "external_id": external_id,
            "debit_account_id": debit_id,
            "credit_account_id": credit_id,
            "amount": amount,
        },
        "transfer",
        timeout,
    )
    if not isinstance(transfer.get("id"), int) or isinstance(transfer.get("id"), bool):
        raise RuntimeError("create transfer: response id must be an integer")
    return transfer


def transfer_request(base_url, external_id, debit_id, credit_id, amount, timeout):
    return request_once(
        make_target(base_url, "/api/v1/transfers"),
        timeout,
        {
            "transfer": {
                "external_id": external_id,
                "debit_account_id": debit_id,
                "credit_account_id": credit_id,
                "amount": amount,
            }
        },
    )


def run_transfer_workload(base_url, accounts, run_id, count, amount, concurrency, timeout):
    worker_count = min(count, concurrency)
    results = []
    next_transfer = 0
    pending = {}

    def submit(executor, index):
        debit_index = index % len(accounts)
        credit_index = (debit_index + 1) % len(accounts)
        future = executor.submit(
            transfer_request,
            base_url,
            f"benchmark-{run_id}-transfer-{index}",
            accounts[debit_index]["id"],
            accounts[credit_index]["id"],
            amount,
            timeout,
        )
        pending[future] = (index, debit_index, credit_index)

    with ThreadPoolExecutor(max_workers=worker_count) as executor:
        started = time.perf_counter()
        while next_transfer < count and len(pending) < worker_count:
            submit(executor, next_transfer)
            next_transfer += 1

        while pending:
            completed, _ = wait(pending, return_when=FIRST_COMPLETED)
            for future in completed:
                index, debit_index, credit_index = pending.pop(future)
                results.append((index, debit_index, credit_index, future.result()))
                if next_transfer < count:
                    submit(executor, next_transfer)
                    next_transfer += 1
        elapsed = time.perf_counter() - started

    return results, elapsed


def percentile(sorted_samples, fraction):
    index = max(0, math.ceil(len(sorted_samples) * fraction) - 1)
    return sorted_samples[index] * 1000


def main():
    args = parse_args()
    try:
        make_target(args.base_url, "/api/v1/accounts")
    except ValueError as error:
        raise SystemExit(f"benchmark configuration error: {error}") from error

    run_id = uuid.uuid4().hex[:12]
    source_external_id = f"benchmark-{run_id}-source"
    funding_amount = args.transfers * args.amount
    setup_started = time.perf_counter()

    try:
        print(
            f"Preparing {args.accounts} tracked accounts; "
            f"funding each with {funding_amount} cents."
        )
        source = create_account(args.base_url, source_external_id, False, args.timeout)
        accounts = []
        for index in range(args.accounts):
            accounts.append(
                create_account(
                    args.base_url,
                    f"benchmark-{run_id}-account-{index}",
                    True,
                    args.timeout,
                )
            )

        for index, account in enumerate(accounts):
            create_transfer(
                args.base_url,
                f"benchmark-{run_id}-funding-{index}",
                source["id"],
                account["id"],
                funding_amount,
                args.timeout,
            )
    except RuntimeError as error:
        raise SystemExit(f"benchmark setup failed: {error}") from error

    setup_elapsed = time.perf_counter() - setup_started
    print(f"Setup complete in {setup_elapsed:.3f}s.")
    print(
        f"Creating {args.transfers} transfers at concurrency "
        f"{min(args.concurrency, args.transfers)}..."
    )

    results, elapsed = run_transfer_workload(
        args.base_url,
        accounts,
        run_id,
        args.transfers,
        args.amount,
        args.concurrency,
        args.timeout,
    )

    statuses = Counter(
        status
        for _, _, _, (status, _, _, error) in results
        if status is not None and error is None
    )
    errors = Counter(
        error for _, _, _, (_, _, _, error) in results if error is not None
    )
    latencies = sorted(duration for _, _, _, (_, duration, _, _) in results)
    successful = 0
    contract_errors = []
    expected_balances = [funding_amount] * len(accounts)

    for transfer_index, debit_index, credit_index, result in results:
        status, _, body, error = result
        if error is not None or status != 201:
            continue
        successful += 1
        expected_balances[debit_index] -= args.amount
        expected_balances[credit_index] += args.amount
        try:
            response = json.loads(body)
            if (
                not isinstance(response, dict)
                or "transfer" in response
                or not isinstance(response.get("id"), int)
                or isinstance(response.get("id"), bool)
                or response.get("amount") != args.amount
                or response.get("external_id")
                != f"benchmark-{run_id}-transfer-{transfer_index}"
                or response.get("debit_account_id") != accounts[debit_index]["id"]
                or response.get("credit_account_id") != accounts[credit_index]["id"]
            ):
                raise ValueError("expected a bare transfer object with matching fields")
        except (json.JSONDecodeError, ValueError) as error:
            contract_errors.append(f"transfer response: {error}")

    print(f"Transfer elapsed: {elapsed:.3f}s")
    print(f"Throughput: {args.transfers / elapsed:.2f} transfers/s")
    print(f"Successful transfers (HTTP 201): {successful}/{args.transfers}")
    print(
        "Transfer latency: "
        f"min {latencies[0] * 1000:.2f}ms | "
        f"mean {statistics.fmean(latencies) * 1000:.2f}ms | "
        f"p50 {percentile(latencies, 0.50):.2f}ms | "
        f"p95 {percentile(latencies, 0.95):.2f}ms | "
        f"p99 {percentile(latencies, 0.99):.2f}ms | "
        f"max {latencies[-1] * 1000:.2f}ms"
    )
    print(
        "HTTP statuses: "
        + (
            ", ".join(f"{code}: {count}" for code, count in sorted(statuses.items()))
            or "none"
        )
    )
    if errors:
        print("Transport errors:")
        for error, count in errors.most_common():
            print(f"  {count}: {error}")
    if contract_errors:
        print(f"Unexpected transfer response shapes: {len(contract_errors)}")
        for error in contract_errors[:5]:
            print(f"  {error}")

    print("Checking current balances...")
    balance_errors = []
    for account, expected in zip(accounts, expected_balances):
        result = request_once(
            make_target(args.base_url, f"/api/v1/accounts/{account['id']}"),
            args.timeout,
        )
        status, _, body, error = result
        if error is not None or status != 200:
            balance_errors.append(
                f"account {account['id']}: expected HTTP 200, got "
                f"{error if error is not None else status}: {body[:200]}"
            )
            continue
        try:
            response = json.loads(body)
        except json.JSONDecodeError:
            balance_errors.append(f"account {account['id']}: response was not valid JSON")
            continue
        if (
            not isinstance(response, dict)
            or response.get("id") != account["id"]
            or response.get("track_balance") is not True
        ):
            balance_errors.append(
                f"account {account['id']}: expected a bare tracked account object"
            )
            continue
        actual = response.get("current_balance")
        if not isinstance(actual, int) or isinstance(actual, bool) or actual != expected:
            balance_errors.append(
                f"account {account['id']}: expected balance {expected}, got {actual}"
            )

    if balance_errors:
        print(f"Balance verification failed for {len(balance_errors)} account(s):")
        for error in balance_errors[:10]:
            print(f"  {error}")
    else:
        print(f"Balance verification passed for all {len(accounts)} accounts.")

    failed_transfers = args.transfers - successful
    return 1 if failed_transfers or contract_errors or balance_errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
