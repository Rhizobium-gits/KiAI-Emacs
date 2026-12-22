Read amounts with separators, a yen sign and parentheses

Amounts can be written in more ways:

- with thousands separators: `1,200` and `-1,200`; a separator must come every three digits;
- with a yen sign in front: `¥1,200` or `￥1,200`;
- in parentheses, for spending: `(1,200)` and `(300)` mean -1200 and -300.

Anything else is an error as it is now, for example `1,20`, `12,00,0`, `1.5`, `--3` or `(1,200`: a ParseError whose message starts with `line N: `, N being the line in the file, so that the command prints `ledger: line N: ...` and exits with status 1.
