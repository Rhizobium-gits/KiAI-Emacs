Add a monthly summary

`python3 -m ledger monthly FILE` prints one line for each month that has entries, oldest first, whatever the order of the file. Months without entries are not printed.

Each line is, in Python, `f"{month}  {income:>10,}  {spending:>10,}  {net:>10,}"`, where

- `month` is `YYYY-MM`;
- `income` is the sum of the positive amounts of the month;
- `spending` is the sum of the negative amounts of the month, written as a positive number;
- `net` is `income - spending`.
