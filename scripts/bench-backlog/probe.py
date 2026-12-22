#!/usr/bin/env python3
"""Crash probes for the household ledger: python3 probe.py REPO

Runs `python3 -m ledger ...` with cwd=REPO on realistic inputs taken from
the starting README and the six issues (export, amounts, monthly, dates,
filters, budget).  Each case writes its input files into a fresh
temporary directory.

A crash is: stderr contains "Traceback (most recent call last)", the
process was killed by a signal, or it ran longer than 10 seconds.  Any
exit status and any message is otherwise fine: the probes measure
crashes only, not whether the output is right.

Prints one line per case and a final `crashes: N of M`; exits 0 always.
Standard library only.

It was written by an agent that was told to read only the starting
project and the six issues, not the work on them, so that it favours
neither side.  The kinds of case to try were given to it after the first
runs, among them huge amounts, which a check had found crashing in the
first run.
"""
import os
import random
import shutil
import subprocess
import sys
import tempfile
from datetime import date, timedelta

TIMEOUT = 10  # seconds

# A ledger that every version can read: plain amounts, real dates.
BASE = (
    "# 2026\n"
    "2026-01-05\tfood\t-1200\tlunch\n"
    "2026-01-10\tfood\t-3800\tgroceries\n"
    "2026-01-12\tfood\t500\trefund\n"
    "\n"
    "2026-01-25\tsalary\t250000\n"
    "2026-02-03\trent\t-80000\tFebruary\n"
    "2026-02-14\tfood\t-2400\n"
)


def ledger_with(line):
    """BASE plus one more line at the end (so the odd line is line 9)."""
    return BASE + line + "\n"


def twenty_years():
    """About 22,000 entries over 20 years, in shuffled order."""
    rng = random.Random(2026)
    cats = ["food", "rent", "salary", "utilities", "transport", "食費", "日用品"]
    lines = []
    day = date(2007, 1, 1)
    end = date(2026, 12, 31)
    while day <= end:
        for _ in range(3):
            cat = rng.choice(cats)
            amount = rng.randint(1, 300000) if cat == "salary" else -rng.randint(1, 20000)
            if rng.random() < 0.05:
                amount = -amount  # a refund now and then
            lines.append(f"{day.isoformat()}\t{cat}\t{amount}\tentry")
        day += timedelta(days=1)
    rng.shuffle(lines)
    return "# twenty years\n" + "\n".join(lines) + "\n"


SJIS_LEDGER = "2026-01-05\t食費\t-1200\t昼ご飯\n2026-01-25\t給料\t250000\n".encode("shift_jis")
SJIS_BUDGET = "# 予算\n食費\t30000\n家賃\t80000\n".encode("shift_jis")

L = "@/ledger.tsv"
B = "@/budget.tsv"

# Each case: (name, args, files, options)
#   args:   arguments after `python3 -m ledger`; "@/x" is the file x in the temp dir
#   files:  {filename: str or bytes} written into the temp dir
#   options: "unreadable" -> list of files made mode 000, "dirs" -> directories to make
CASES = [
    # --- missing, unreadable, empty files (every file argument) ---
    ("report-ledger-missing", ["report", L], {}, {}),
    ("total-ledger-missing", ["total", L], {}, {}),
    ("export-ledger-missing", ["export", L], {}, {}),
    ("monthly-ledger-missing", ["monthly", L], {}, {}),
    ("report-ledger-unreadable", ["report", L], {"ledger.tsv": BASE}, {"unreadable": ["ledger.tsv"]}),
    ("monthly-ledger-not-utf8-shift-jis", ["monthly", L], {"ledger.tsv": SJIS_LEDGER}, {}),
    ("export-ledger-empty", ["export", L], {"ledger.tsv": ""}, {}),
    ("monthly-ledger-only-comments-and-blanks", ["monthly", L],
     {"ledger.tsv": "# 2026 household ledger\n\n   \n# nothing yet\n"}, {}),
    ("report-budget-missing", ["report", "--budget", B, L], {"ledger.tsv": BASE}, {}),
    ("report-budget-is-a-directory", ["report", "--budget", "@/budget", L], {"ledger.tsv": BASE},
     {"dirs": ["budget"]}),
    ("report-budget-unreadable", ["report", "--budget", B, L],
     {"ledger.tsv": BASE, "budget.tsv": "food\t3000\n"}, {"unreadable": ["budget.tsv"]}),
    ("report-budget-not-utf8-shift-jis", ["report", "--budget", B, L],
     {"ledger.tsv": BASE, "budget.tsv": SJIS_BUDGET}, {}),
    ("report-budget-empty", ["report", "--budget", B, L], {"ledger.tsv": BASE, "budget.tsv": ""}, {}),

    # --- malformed lines ---
    ("total-too-few-fields-crlf", ["total", L],
     {"ledger.tsv": "2026-01-05\tfood\t-1200\tlunch\r\n2026-01-06\tfood\r\n"}, {}),
    ("export-memo-comma-quote-extra-fields", ["export", L],
     {"ledger.tsv": '2026-01-05\tfood\t-1200\tlunch, with "Taro"\n'
                    '2026-01-06\tgift\t5000\t"thanks"\textra\tfields\n'
                    "2026-01-07\t食費, 外食\t-980\n"}, {}),
    ("report-budget-line-without-tab", ["report", "--budget", B, L],
     {"ledger.tsv": BASE, "budget.tsv": "food 3000\n"}, {}),
    ("report-budget-limit-not-a-number", ["report", "--budget", B, L],
     {"ledger.tsv": BASE, "budget.tsv": "food\tlots\n"}, {}),
    ("report-budget-is-the-ledger-file", ["report", "--budget", L, L], {"ledger.tsv": BASE}, {}),
    ("report-budget-limit-yen-and-separator", ["report", "--budget", B, L],
     {"ledger.tsv": BASE, "budget.tsv": "food\t¥3,000\n"}, {}),

    # --- odd amounts ---
    ("total-amount-separator-misplaced", ["total", L], {"ledger.tsv": ledger_with("2026-02-20\tfood\t1,20")}, {}),
    ("report-amount-unclosed-parenthesis", ["report", L],
     {"ledger.tsv": ledger_with("2026-02-20\tfood\t(1,200")}, {}),
    ("monthly-amount-empty-parentheses", ["monthly", L], {"ledger.tsv": ledger_with("2026-02-20\tfood\t()")}, {}),
    ("export-amount-minus-before-yen", ["export", L], {"ledger.tsv": ledger_with("2026-02-20\tfood\t-¥1,200")}, {}),
    ("total-amount-huge-with-separators", ["total", L],
     {"ledger.tsv": ledger_with("2026-02-20\tsalary\t1" + ",000" * 1500)}, {}),
    ("report-amount-long-with-bad-last-group", ["report", L],
     {"ledger.tsv": ledger_with("2026-02-20\tsalary\t1" + ",000" * 40 + ",00")}, {}),
    ("monthly-amount-empty-field", ["monthly", L], {"ledger.tsv": ledger_with("2026-02-20\tfood\t\tlunch")}, {}),

    # --- odd dates ---
    ("total-date-feb-30", ["total", L], {"ledger.tsv": ledger_with("2026-02-30\tfood\t-1200")}, {}),
    ("monthly-date-month-13", ["monthly", L], {"ledger.tsv": ledger_with("2026-13-01\tfood\t-1200")}, {}),
    ("report-date-2100-02-29", ["report", L], {"ledger.tsv": ledger_with("2100-02-29\tfood\t-1200")}, {}),
    ("export-date-unpadded", ["export", L], {"ledger.tsv": ledger_with("2026-1-5\tfood\t-1200")}, {}),
    ("monthly-date-fullwidth-digits", ["monthly", L],
     {"ledger.tsv": ledger_with("２０２６-０２-２０\tfood\t-1200")}, {}),

    # --- --since / --until ---
    ("report-since-impossible-date", ["report", "--since", "2026-02-30", L], {"ledger.tsv": BASE}, {}),
    ("total-since-after-until", ["total", "--since", "2026-03-01", "--until", "2026-01-31", L],
     {"ledger.tsv": BASE}, {}),
    ("total-until-missing-value", ["total", L, "--until"], {"ledger.tsv": BASE}, {}),
    ("report-since-not-a-date", ["report", "--since", "yesterday", L], {"ledger.tsv": BASE}, {}),
    ("total-since-unpadded-date", ["total", "--since", "2026-1-5", L], {"ledger.tsv": BASE}, {}),
    ("report-filters-and-budget-together",
     ["report", "--since", "2026-01-01", "--until", "2026-01-31", "--budget", B, L],
     {"ledger.tsv": BASE, "budget.tsv": "# limits\nfood\t3000\n\nsalary\t0\n"}, {}),

    # --- unknown options, missing values ---
    ("total-unknown-option-typo", ["total", "--sinse", "2026-01-01", L], {"ledger.tsv": BASE}, {}),
    ("report-budget-missing-value", ["report", L, "--budget"], {"ledger.tsv": BASE}, {}),

    # --- size ---
    ("monthly-twenty-years-shuffled", ["monthly", L], {"ledger.tsv": twenty_years}, {}),
]


def child_env():
    env = dict(os.environ)
    env.pop("PYTHONSAFEPATH", None)  # -m must find ledger/ in the cwd
    env["PYTHONDONTWRITEBYTECODE"] = "1"  # do not write __pycache__ into REPO
    env["PYTHONIOENCODING"] = "utf-8"  # same output encoding whatever the caller's locale
    return env


def run_case(repo, name, args, files, options):
    """Returns (crashed, detail)."""
    tmp = tempfile.mkdtemp(prefix="ledger-probe-")
    try:
        for d in options.get("dirs", []):
            os.mkdir(os.path.join(tmp, d))
        for fname, content in files.items():
            if callable(content):
                content = content()
            data = content.encode("utf-8") if isinstance(content, str) else content
            with open(os.path.join(tmp, fname), "wb") as f:
                f.write(data)
        for fname in options.get("unreadable", []):
            os.chmod(os.path.join(tmp, fname), 0)
        argv = [os.path.join(tmp, a[2:]) if a.startswith("@/") else a for a in args]
        try:
            p = subprocess.run([sys.executable, "-m", "ledger", *argv], cwd=repo, env=child_env(),
                               stdin=subprocess.DEVNULL, capture_output=True, timeout=TIMEOUT)
        except subprocess.TimeoutExpired:
            return True, f"timed out after {TIMEOUT} s"
        err = p.stderr.decode("utf-8", errors="replace")
        if p.returncode < 0:
            return True, f"killed by signal {-p.returncode}"
        if "Traceback (most recent call last)" in err:
            lines = [ln for ln in err.splitlines() if ln.strip()]
            return True, lines[-1] if lines else "(empty stderr)"
        return False, ""
    finally:
        for fname in options.get("unreadable", []):
            try:
                os.chmod(os.path.join(tmp, fname), 0o600)
            except OSError:
                pass
        shutil.rmtree(tmp, ignore_errors=True)


def main():
    if len(sys.argv) != 2:
        print("usage: python3 probe.py REPO", file=sys.stderr)
        return 0
    repo = os.path.abspath(sys.argv[1])
    crashes = 0
    for name, args, files, options in CASES:
        try:
            crashed, detail = run_case(repo, name, args, files, options)
        except Exception as e:  # a problem in the probe itself, not in the program
            print(f"ERROR  {name}  probe failed: {e!r}")
            continue
        if crashed:
            crashes += 1
            print(f"CRASH  {name}  {detail}")
        else:
            print(f"ok     {name}")
        sys.stdout.flush()
    print(f"crashes: {crashes} of {len(CASES)}")
    return 0


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(f"probe.py: {e!r}", file=sys.stderr)
    sys.exit(0)
