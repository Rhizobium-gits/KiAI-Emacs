"""Sums of ledger entries."""
from collections import defaultdict


def by_category(entries):
    """The sum of the amounts of each category, sorted by category."""
    totals = defaultdict(int)
    for e in entries:
        totals[e.category] += e.amount
    return dict(sorted(totals.items()))


def monthly(entries):
    """(month, income, spending, net) for each month with entries, oldest first."""
    months = {}
    for e in entries:
        m = months.setdefault(e.date[:7], [0, 0])
        if e.amount > 0:
            m[0] += e.amount
        else:
            m[1] -= e.amount
    return [(k, i, s, i - s) for k, (i, s) in sorted(months.items())]


def spending(entries):
    """The spending of each category, as a positive number."""
    out = defaultdict(int)
    for e in entries:
        if e.amount < 0:
            out[e.category] -= e.amount
    return out


def total(entries):
    return sum(e.amount for e in entries)


def format_report(totals, over=None):
    width = max((len(c) for c in totals), default=0)
    over = over or {}
    return "\n".join(f"{c.ljust(width)}  {amount:>10,}" + (f" OVER by {over[c]:,}" if c in over else "")
                     for c, amount in totals.items())
