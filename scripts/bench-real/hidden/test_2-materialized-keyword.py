# Hidden tests for issue #752 (sqlparse).
# Adapted from test_materialized_view_issue752, added to
# tests/test_regressions.py by the fix commit
# ac3b9e0b25627feb42a7053074b6549df81dcfaf (PR #854).
# Change: the fix's test asserts ``ttype == T.Keyword`` exactly. The issue
# only asks that the token is a keyword (``is_keyword``) and that its
# ``normalized`` value is "MATERIALIZED", so a fix that files the word under
# a keyword subtype is accepted too. The keyword_case='upper' assertion is
# kept: it follows from MATERIALIZED being a keyword. The issue's own
# example is added as a second test.

import sqlparse


def test_materialized_view_issue752():
    p = sqlparse.parse('CREATE MATERIALIZED VIEW v AS SELECT 1')[0]
    assert p.tokens[2].is_keyword
    assert p.tokens[2].normalized == 'MATERIALIZED'
    formatted = sqlparse.format('create materialized view v as select 1',
                                keyword_case='upper')
    assert formatted == 'CREATE MATERIALIZED VIEW v AS SELECT 1'


def test_materialized_view_issue752_example_from_issue():
    parsed = sqlparse.parse('create materialized view x.y.z as select 1 as id')[0]
    assert parsed.tokens[2].is_keyword
    assert parsed.tokens[2].normalized == 'MATERIALIZED'
