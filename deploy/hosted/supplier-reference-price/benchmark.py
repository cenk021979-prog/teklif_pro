"""Offline Teklif Pro catalogue and checked draft benchmark (Python 3.12+).

Run in a backend environment with aiosqlite installed:
  python benchmark.py --backend path/to/backend --pricing path/to/web_pricing.py
The hosted pricing module must match one of the two verified source hashes.
Uses only in-memory SQLite, synthetic retail products/customer, and a fixed
test exchange rate. No invoices, HTTP, UI, network calls or PDF rendering.
"""
import argparse
import asyncio
import hashlib
import importlib.util
import json
import math
import statistics
import sys
from decimal import Decimal
from datetime import datetime
from pathlib import Path
from time import perf_counter_ns
from types import ModuleType, SimpleNamespace


PRICING_VERSIONS = {
    "b3668ac7af7417f186c7d2032bb931c60cdb18644145aab7bd95a1fe1762f18d": "2026.12.08.3",
    "571e4a51684fc8f978c3c5077f4edaa1a26ec7b21c717add36c9738756c0c1a0": "2026.12.08.4",
}
SIZES = (2, 3, 1)


def load_pricing(path):
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    if digest not in PRICING_VERSIONS:
        raise ValueError("Hosted pricing release hash mismatch")
    sys.path.insert(0, str(path.parent))

    def unexpected_invoice_path(*args, **kwargs):
        raise AssertionError("Unexpected purchase-history path in invoice-free fixture")

    for module_name, names in {"invoice_workflow": ("cost_preview", "direction"),
                                "pricing_policy": ("price_limits",)}.items():
        if importlib.util.find_spec(module_name) is None:
            # A release overlay can be distributed without these modules. Their
            # functions run only on populated purchase histories, outside this test.
            module = ModuleType(module_name)
            for name in names:
                setattr(module, name, unexpected_invoice_path)
            sys.modules[module_name] = module
    spec = importlib.util.spec_from_file_location("web_pricing", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module, digest


def check(condition, reason):
    if not condition:
        raise AssertionError(reason)


def report(samples):
    ordered = sorted(samples)
    return {"samples": len(samples), "p50_ms": round(statistics.median(ordered), 3),
            "p95_ms": round(ordered[math.ceil(0.95 * len(ordered)) - 1], 3)}


async def run(args):
    sys.path.insert(0, str(args.backend.resolve()))
    pricing, digest = load_pricing(args.pricing.resolve())
    from fastapi import HTTPException
    from sqlalchemy import func, select
    from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
    from app.database import Base
    from app.models import AppSetting, Customer, Product, Quote
    from app.schemas.quote import QuoteCreate, QuoteItemCreate
    from app.services import product_service, quote_service

    count = args.catalogue_size
    positions = (0, count // 2, count - 1)
    codes = [f"SYN-{i:06d}" for i in positions]
    engine = create_async_engine("sqlite+aiosqlite:///:memory:")
    sessions = async_sessionmaker(engine, expire_on_commit=False)
    pricing.install()
    token = pricing.actor.set(SimpleNamespace(roles=["sales"], id=1))
    try:
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
        async with sessions() as session:
            customer = Customer(company_name="Synthetic customer")
            products = [Product(name=f"Synthetic product {i}", sku=f"SYN-{i:06d}")
                        for i in range(count)]
            session.add_all([customer, *products])
            await session.flush()
            customer_id = customer.id
            for pos in positions:
                pid = products[pos].id
                session.add_all([
                    AppSetting(key=f"web_official_list_{pid}", value={"usd": "100.00"}),
                    AppSetting(key=f"{pricing.MINIMUM_PREFIX}{pid}", value={"usd": "90.00"}),
                ])
            await session.commit()

        def make_payload(rows, first_list=Decimal("100.00")):
            return QuoteCreate(customer_id=customer_id, title="Synthetic draft", status="draft",
                               exchange_rate=40, exchange_rate_source="SYNTHETIC", items=[
                QuoteItemCreate(product_code=row.sku, description=row.name, quantity=qty,
                                unit="Adet", list_price_usd=first_list if i == 0 else 100,
                                discount_rate=10, vat_rate=20)
                for i, (row, qty) in enumerate(zip(rows, SIZES))
            ])

        async def search(session):
            matches = []
            for sku in codes:
                rows = await product_service.list_products(session, q=sku, limit=10)
                check(len(rows) == 1 and rows[0].sku == sku, "Unexpected catalogue match")
                matches.append(rows[0])
            return matches

        # Prove the same installed create wrapper rejects an effective 89.991
        # price below the floor and writes no draft before timing valid inputs.
        async with sessions() as session:
            rows = await search(session)
            try:
                await quote_service.create_quote(session, make_payload(rows, Decimal("99.99")))
            except HTTPException as error:
                check(error.status_code == 422 and "90" in str(error.detail), "Wrong rejection")
            else:
                raise AssertionError("Under-floor sale accepted")
            check(await session.scalar(select(func.count()).select_from(Quote)) == 0,
                  "Rejected sale created a quote")

        elapsed = {key: [] for key in ("three_catalogue_searches", "checked_draft_create", "combined")}
        seen_codes = set()
        for i in range(args.warmup + args.samples):
            async with sessions() as session:
                start = perf_counter_ns()
                rows = await search(session)
                looked_up = perf_counter_ns()
                quote = await quote_service.create_quote(session, make_payload(rows))
                finished = perf_counter_ns()
                if i >= args.warmup:
                    for name, ns in zip(elapsed, (looked_up - start, finished - looked_up, finished - start)):
                        elapsed[name].append(ns / 1_000_000)
                check(quote.quote_code not in seen_codes, "Duplicate quote code")
                seen_codes.add(quote.quote_code)
                quote_id = quote.id
            async with sessions() as session:
                saved = await quote_service.get_quote(session, quote_id)
                check(saved.status == "draft" and saved.revision_number == 0, "Wrong status/revision")
                check(saved.customer_id == customer_id and saved.customer_company_name == "Synthetic customer",
                      "Customer snapshot mismatch")
                check(sorted((x.product_code, x.quantity, x.unit_price_usd) for x in saved.items)
                      == sorted(zip(codes, SIZES, (90, 90, 90))), "Line snapshot mismatch")
                check((saved.subtotal_usd, saved.vat_total_usd, saved.total_amount_usd, saved.total_amount)
                      == (540, 108, 648, 25920), "Totals mismatch")
        return {"measured_at": datetime.now().astimezone().isoformat(timespec="seconds"),
                "python": sys.version, "pricing_version": PRICING_VERSIONS[digest],
                "pricing_sha256": digest, "benchmark_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                "catalogue_size": count, "lines": len(SIZES),
                "warmup": args.warmup, "concurrency": 1, "sqlite": "in-memory",
                "latency": {name: report(values) for name, values in elapsed.items()}}
    finally:
        pricing.actor.reset(token)
        await engine.dispose()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--backend", type=Path, required=True)
    parser.add_argument("--pricing", type=Path, required=True)
    parser.add_argument("--catalogue-size", type=int, default=200)
    parser.add_argument("--samples", type=int, default=40)
    parser.add_argument("--warmup", type=int, default=5)
    args = parser.parse_args()
    if args.catalogue_size < 3 or args.samples < 1 or args.warmup < 0:
        parser.error("Need at least three catalogue products, one sample and nonnegative warmup")
    print(json.dumps(asyncio.run(run(args)), indent=2))
