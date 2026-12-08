"""Period activity and closing balances from approved, tenant-local accounting records."""
from collections import defaultdict
from datetime import date
from decimal import Decimal


def month_bounds(month):
    start = date.fromisoformat(month + "-01")
    following = date(start.year + (start.month == 12), start.month % 12 + 1, 1)
    return start.isoformat(), following.isoformat()


def money(value):
    return Decimal(str(value))


def report(month, documents, advances, settlements):
    start, end = month_bounds(month)
    totals = defaultdict(lambda: dict.fromkeys(
        ("document_total", "advance_issued", "advance_settled", "advance_balance"), Decimal(0)))
    by_advance = defaultdict(Decimal)
    by_document = defaultdict(Decimal)
    changed_advances = set()
    for row in settlements:
        if row["date"] >= end:
            continue
        amount = money(row["amount"])
        by_advance[row["advance_id"]] += amount
        if row.get("document_id") is not None:
            by_document[row["document_id"]] += amount
        if row["date"] >= start:
            changed_advances.add(row["advance_id"])
            totals[row["currency"]]["advance_settled"] += amount
    period_documents = []
    for row in documents:
        if start <= row["date"] < end:
            amount = money(row["amount"])
            totals[row["currency"]]["document_total"] += amount
            period_documents.append(dict(row, amount=str(amount), settled=str(by_document[row["id"]])))
    open_or_active = []
    for row in advances:
        if row["date"] >= end:
            continue
        currency = row["currency"]
        amount = money(row["amount"])
        settled = by_advance[row["id"]]
        balance = amount - settled
        totals[currency]["advance_balance"] += balance
        if row["date"] >= start:
            totals[currency]["advance_issued"] += amount
        if balance or row["date"] >= start or row["id"] in changed_advances:
            open_or_active.append(dict(row, amount=str(amount), settled=str(settled), balance=str(balance)))
    return dict(month=month, totals=[
        dict(currency=currency, **{key: str(value) for key, value in bucket.items()})
        for currency, bucket in sorted(totals.items())
    ], documents=period_documents, advances=open_or_active)

