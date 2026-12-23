# Hidden tests for issue #601 (sqlparse).
# Taken from test_between_leading_dot_float_issue601 and
# test_keyword_before_qualified_name_still_grouped, added to
# tests/test_regressions.py by the fix commit
# a194d3187b04b0aed7a935c3401f068236fb6264 (PR #868), unchanged.
# The second one already passes at the base; it guards member access such as
# ``schema.name``, which a fix must keep working.
# Added: the issue's own query, checked the way the issue states the
# expectation (the WHERE clause must come out like the "0.03" spelling).

import pytest

import sqlparse
from sqlparse import sql, tokens as T


@pytest.mark.parametrize('sql', [
    'a BETWEEN .03 AND .06',
    'a between .03 and .06',
])
def test_between_leading_dot_float_issue601(sql):
    # A keyword followed by a float literal written without a leading zero
    # (e.g. ``.03``) must not be reclassified as an identifier because of the
    # following period.  BETWEEN has to stay a keyword and the literals have to
    # remain standalone number tokens.
    p = sqlparse.parse(sql)[0]
    kw = p.token_next_by(m=(T.Keyword, 'BETWEEN'))[1]
    assert kw is not None
    floats = list(p.flatten())
    floats = [t for t in floats if t.ttype is T.Number.Float]
    assert [t.value for t in floats] == ['.03', '.06']
    # 'and' must remain a keyword too, not be absorbed into an identifier.
    assert p.token_next_by(m=(T.Keyword, 'AND'))[1] is not None


def test_keyword_before_qualified_name_still_grouped():
    # Regression guard: member access such as ``schema.name`` (with or
    # without surrounding spaces) must keep working.
    for stmt in ('select foo.bar', 'select foo . bar', 'select a.b.c'):
        p = sqlparse.parse(stmt)[0]
        ident = p.token_next_by(i=sql.Identifier)[1]
        assert ident is not None


def _where_shape(query):
    statement = sqlparse.parse(query)[0]
    where = [t for t in statement.tokens if isinstance(t, sql.Where)][0]
    return [(type(t).__name__, t.ttype, str(t).lower().lstrip('0'))
            for t in where.tokens if not t.is_whitespace]


def test_between_example_from_issue():
    template = """select
    l_discount
from
    lineitem
where
    l_discount between {} and {};"""
    without_zero = _where_shape(template.format('.03', '.06'))
    with_zero = _where_shape(template.format('0.03', '0.06'))
    assert without_zero == with_zero
