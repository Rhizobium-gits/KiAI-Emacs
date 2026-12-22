"""Read a ledger file.

One entry per line, separated by tabs:

    date<TAB>category<TAB>amount<TAB>memo

date is YYYY-MM-DD, amount a whole number of yen (negative for
spending) and memo may be left out.  Blank lines and lines that start
with # are skipped.
"""
import re
from dataclasses import dataclass


class ParseError(ValueError):
    """A line of a ledger file that cannot be read."""


@dataclass
class Entry:
    date: str
    category: str
    amount: int
    memo: str = ""


DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def parse_amount(text, lineno):
    try:
        return int(text)
    except ValueError:
        raise ParseError(f"line {lineno}: bad amount {text!r}") from None


def parse_line(line, lineno):
    fields = line.rstrip("\n").split("\t")
    if len(fields) < 3:
        raise ParseError(f"line {lineno}: expected a date, a category and an amount")
    date, category, amount = (f.strip() for f in fields[:3])
    memo = fields[3].strip() if len(fields) > 3 else ""
    if not DATE.match(date):
        raise ParseError(f"line {lineno}: bad date {date!r}")
    return Entry(date, category, parse_amount(amount, lineno), memo)


def parse(text):
    entries = []
    for lineno, line in enumerate(text.splitlines(), 1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        entries.append(parse_line(line, lineno))
    return entries


def load(path):
    with open(path, encoding="utf-8") as f:
        return parse(f.read())
