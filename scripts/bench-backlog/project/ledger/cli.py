"""The ledger command: python3 -m ledger COMMAND FILE."""
import argparse
import sys

from . import parse, report


def main(argv=None):
    p = argparse.ArgumentParser(prog="ledger")
    sub = p.add_subparsers(dest="command", required=True)
    r = sub.add_parser("report", help="the sum of each category")
    r.add_argument("file")
    t = sub.add_parser("total", help="the sum of all entries")
    t.add_argument("file")
    args = p.parse_args(argv)
    try:
        entries = parse.load(args.file)
    except parse.ParseError as e:
        print(f"ledger: {e}", file=sys.stderr)
        return 1
    if args.command == "report":
        print(report.format_report(report.by_category(entries)))
    elif args.command == "total":
        print(f"{report.total(entries):,}")
    return 0
