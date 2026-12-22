Add a command that writes the entries as CSV

`python3 -m ledger export FILE` prints the entries of FILE as CSV, in the order of the file.

- The first line is the header `date,category,amount,memo`.
- The amount is a plain whole number, such as `-1200`: no thousands separators.
- A field that contains a comma, a double quote or a line break is quoted as RFC 4180 says: in double quotes, with each double quote in it doubled.
- An entry without a memo ends with an empty field, such as `2026-01-05,food,-1200,`.
- Lines end with `\n`.
