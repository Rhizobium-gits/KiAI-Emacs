Dates that do not exist are accepted

A date such as `2026-02-30` or `2026-13-01` is read without an error. It should be rejected like any other bad date: a ParseError whose message starts with `line N: `, N being the line in the file (blank lines and comments count), and the command exits with status 1.

Leap years: `2024-02-29` is a real date; `2026-02-29` and `2100-02-29` are not.
