Show which categories went over budget

Add `--budget FILE` to `report`. The budget file has one line per category, `category<TAB>limit`, limit being a whole number of yen; blank lines and lines starting with `#` are skipped.

The spending of a category is the sum of its negative amounts, as a positive number: a refund (a positive amount) in the category does not lower it. When the spending of a category is over its limit, its line in the report gets ` OVER by N` at the end, where N is how much it is over, with thousands separators, such as `food        -5,000 OVER by 1,500`. At the limit or under it, or without a limit, the line is as before.
