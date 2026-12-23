# Hidden tests for issue #886 (sqlparse).
# Adapted from test_format_malformed_input_does_not_crash, added to
# tests/test_regressions.py by the fix commit
# 3512a9d86912720ae67181ad2e9fd9cc28a73408 (no PR; it also fixes #885).
# Changes:
#   - The issue accepts two outcomes: the input "is formatted, or a clear
#     parse error is raised". The fix's test only accepts a string, so here
#     sqlparse's own parse error (sqlparse.exceptions.SQLParseError) is
#     accepted as well. Any other exception fails.
#   - Added the issue's own reproducer. Kept the fix's two reindent_aligned
#     inputs: at the base they fail exactly as the issue describes (a CASE
#     whose END is not found at the CASE's level, so _process_case calls
#     insert_before(None) and token_index raises ValueError).
#   - The strip_whitespace / reindent cases of that test belong to #885.

import pytest

import sqlparse
from sqlparse.exceptions import SQLParseError


@pytest.mark.parametrize('sql', [
    "CASE 'a' := WHERE END SELECT GO # ->>",  # the reproducer in the issue
    'case , end',
    'case when a then begin b end else c end',
])
def test_reindent_aligned_malformed_case_does_not_crash(sql):
    try:
        result = sqlparse.format(sql, reindent_aligned=True)
    except SQLParseError:
        return  # "a clear parse error" is allowed by the issue
    assert isinstance(result, str)
