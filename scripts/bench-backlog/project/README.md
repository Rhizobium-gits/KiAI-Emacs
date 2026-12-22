# ledger

A household account book in plain text.

    python3 -m ledger report FILE    # the sum of each category
    python3 -m ledger total FILE     # the sum of all entries

A ledger file has one entry per line, separated by tabs:
`date<TAB>category<TAB>amount<TAB>memo`.  The date is YYYY-MM-DD, the
amount a whole number of yen, negative for spending; the memo may be
left out.  Blank lines and lines that start with `#` are skipped.

Tests: `python3 -m unittest`
