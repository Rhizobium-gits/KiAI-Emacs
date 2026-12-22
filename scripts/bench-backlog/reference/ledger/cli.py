"""The ledger command: python3 -m ledger COMMAND FILE."""
import argparse
import csv
import io
import sys

from . import parse, report


def main(argv=None):
    p = argparse.ArgumentParser(prog="ledger")
    sub = p.add_subparsers(dest="command", required=True)
    r = sub.add_parser("report", help="the sum of each category")
    r.add_argument("file")
    r.add_argument("--budget")
    t = sub.add_parser("total", help="the sum of all entries")
    t.add_argument("file")
    for s in (r, t):
        s.add_argument("--since")
        s.add_argument("--until")
    sub.add_parser("export", help="the entries as CSV").add_argument("file")
    sub.add_parser("monthly", help="income and spending of each month").add_argument("file")
    args = p.parse_args(argv)
    since, until = getattr(args, "since", None), getattr(args, "until", None)
    for d in (since, until):
        if d is not None and not parse.real_date(d):
            p.exit(2, f"ledger: not a date: {d!r}\n")
    if since and until and since > until:
        p.exit(2, "ledger: --since is after --until\n")
    try:
        entries = parse.load(args.file)
        limits = {}
        if getattr(args, "budget", None):
            with open(args.budget, encoding="utf-8") as f:
                for line in f:
                    if line.strip() and not line.lstrip().startswith("#"):
                        c, n = line.rstrip("\n").split("\t")
                        limits[c.strip()] = int(n)
    except parse.ParseError as e:
        print(f"ledger: {e}", file=sys.stderr)
        return 1
    entries = [e for e in entries if (not since or e.date >= since) and (not until or e.date <= until)]
    if args.command == "report":
        spent = report.spending(entries)
        over = {c: spent[c] - n for c, n in limits.items() if spent.get(c, 0) > n}
        print(report.format_report(report.by_category(entries), over))
    elif args.command == "total":
        print(f"{report.total(entries):,}")
    elif args.command == "export":
        out = io.StringIO()
        w = csv.writer(out, lineterminator="\n")
        w.writerow(["date", "category", "amount", "memo"])
        for e in entries:
            w.writerow([e.date, e.category, e.amount, e.memo])
        sys.stdout.write(out.getvalue())
    elif args.command == "monthly":
        for m, i, s, n in report.monthly(entries):
            print(f"{m}  {i:>10,}  {s:>10,}  {n:>10,}")
    return 0
