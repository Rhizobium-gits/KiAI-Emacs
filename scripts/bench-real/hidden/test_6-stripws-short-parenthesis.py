# Hidden tests for issue #885 (sqlparse).
# Adapted from test_format_malformed_input_does_not_crash, added to
# tests/test_regressions.py by the fix commit
# 3512a9d86912720ae67181ad2e9fd9cc28a73408 (no PR; it also fixes #886).
# Changes:
#   - The issue accepts two outcomes: the input "is parsed/formatted, or a
#     clear parse error is raised". The fix's test only accepts a string, so
#     here sqlparse's own parse error (sqlparse.exceptions.SQLParseError) is
#     accepted as well. Any other exception fails.
#   - Kept only the inputs that go through strip_whitespace=True, which is
#     what the issue is about: the issue's "( AS )", the fix's "( as )", and
#     the fix's "( :: )" (that one is run with strip_whitespace=True here
#     instead of reindent=True; it is the same short-parenthesis case the
#     issue describes). The fix's reindent=True cases are not used, because
#     reindent also runs the reindent filter, which the issue does not cover.
#   - The reindent_aligned cases of that test belong to issue #886.

import pytest

import sqlparse
from sqlparse.exceptions import SQLParseError


@pytest.mark.parametrize('sql', [
    '( AS )',  # the reproducer in the issue
    '( as )',
    '( :: )',
])
def test_strip_whitespace_short_parenthesis_does_not_crash(sql):
    try:
        result = sqlparse.format(sql, strip_whitespace=True)
    except SQLParseError:
        return  # "a clear parse error" is allowed by the issue
    assert isinstance(result, str)
