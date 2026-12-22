"""Sums of ledger entries."""
from collections import defaultdict


def by_category(entries):
    """The sum of the amounts of each category, sorted by category."""
    totals = defaultdict(int)
    for e in entries:
        totals[e.category] += e.amount
    return dict(sorted(totals.items()))


def total(entries):
    return sum(e.amount for e in entries)


def format_report(totals):
    width = max((len(c) for c in totals), default=0)
    return "\n".join(f"{c.ljust(width)}  {amount:>10,}" for c, amount in totals.items())
