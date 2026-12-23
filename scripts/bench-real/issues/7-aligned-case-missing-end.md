# reindent_aligned=True raises ValueError (token_index) on a malformed CASE input

`sqlparse.format(sql, reindent_aligned=True)` raises an unhandled `ValueError` while aligning a malformed `CASE` construct. The call should handle the input or raise a clear parse error rather than failing inside `token_index` with `list.index(x): x not in list`.

**Minimal reproducer:**
```python
import sqlparse
sqlparse.format("CASE 'a' := WHERE END SELECT GO # ->>", reindent_aligned=True)
```

**Traceback:**
```
Traceback (most recent call last):
  (reproducer above)
    import sqlparse; sqlparse.format("CASE 'a' := WHERE END SELECT GO # ->>", reindent_aligned=True)
                     ~~~~~~~~~~~~~~~^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
  File "sqlparse/__init__.py", line 60, in format
    return "".join(stack.run(sql, encoding))
           ~~~~~~~^^^^^^^^^^^^^^^^^^^^^^^^^^
  File "sqlparse/engine/filter_stack.py", line 44, in run
    filter_.process(stmt)
    ~~~~~~~~~~~~~~~^^^^^^
  File "sqlparse/filters/aligned_indent.py", line 135, in process
    self._process(stmt)
    ~~~~~~~~~~~~~^^^^^^
  File "sqlparse/filters/aligned_indent.py", line 132, in _process
    func(tlist)
    ~~~~^^^^^^^
  File "sqlparse/filters/aligned_indent.py", line 47, in _process_statement
    self._process(sql.TokenList(tlist.tokens))
    ~~~~~~~~~~~~~^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
  File "sqlparse/filters/aligned_indent.py", line 132, in _process
    func(tlist)
    ~~~~^^^^^^^
  File "sqlparse/filters/aligned_indent.py", line 127, in _process_default
    self._process(sgroup)
    ~~~~~~~~~~~~~^^^^^^^^
  File "sqlparse/filters/aligned_indent.py", line 132, in _process
    func(tlist)
    ~~~~^^^^^^^
  File "sqlparse/filters/aligned_indent.py", line 84, in _process_case
    tlist.insert_before(stmt, self.nl(offset_ - len(str(stmt))))
    ~~~~~~~~~~~~~~~~~~~^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
  File "sqlparse/sql.py", line 348, in insert_before
    where = self.token_index(where)
  File "sqlparse/sql.py", line 313, in token_index
    return start + self.tokens[start:].index(token)
                   ~~~~~~~~~~~~~~~~~~~~~~~~~^^^^^^^
ValueError: list.index(x): x not in list
```

**Cause (from the traceback):** in `AlignedIndentFilter._process_case`, `insert_before` is called with a token that is not present in the list at that point, so `token_index` → `list.index` raises `ValueError`. (The input is deliberately malformed SQL; the point is the failure mode, not the input being valid.)

**Expected:** the input is formatted, or a clear parse error is raised — not an unhandled `ValueError`.

(From https://github.com/andialbrecht/sqlparse/issues/886.)
