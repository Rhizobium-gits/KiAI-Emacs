Filter by date in report and total

Add `--since DATE` and `--until DATE` to `report` and `total`, to use only the entries in that range.

- Both ends are included, and either may be left out.
- DATE is `YYYY-MM-DD`.
- When DATE is not a real date of that form, or `--since` is after `--until`, the command prints a message starting with `ledger: ` to standard error and exits with status 2, printing nothing to standard output.
