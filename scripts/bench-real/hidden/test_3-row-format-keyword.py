# Hidden tests for issue #773 (sqlparse).
# Adapted from test_alter_table_row_format_issue773, added to
# tests/test_regressions.py by the fix commit
# 26d7d652218757828b64cfe7914660d529ab21e3 (PR #860).
# Change: the fix's test also requires a top-level token of type exactly
# ``T.Keyword`` with the value ROW_FORMAT. The issue only says that
# ROW_FORMAT "should be its own token" instead of being part of the table's
# Identifier, so that assertion is replaced by "the Identifier is exactly
# 'mytable' and ROW_FORMAT still appears after it". The other assertions
# (Identifier, real name, no alias, the ENGINE sanity check) are kept. The
# issue's own statement (with the trailing semicolon) is checked as well.

import pytest

import sqlparse
from sqlparse import sql


@pytest.mark.parametrize('stmt', [
    'ALTER TABLE mytable ROW_FORMAT=Dynamic',
    'ALTER TABLE mytable ROW_FORMAT=Dynamic;',  # the statement in the issue
])
def test_alter_table_row_format_issue773(stmt):
    p = sqlparse.parse(stmt)[0]
    # The table name should be parsed as a standalone identifier.
    assert isinstance(p.tokens[4], sql.Identifier)
    assert p.tokens[4].get_real_name() == 'mytable'
    assert p.tokens[4].get_alias() is None
    # ROW_FORMAT is its own token, not part of the table's identifier.
    assert str(p.tokens[4]) == 'mytable'
    rest = ''.join(str(t) for t in p.tokens[5:])
    assert 'ROW_FORMAT' in rest
    # Sanity check: ENGINE (already a keyword) behaves the same way.
    e = sqlparse.parse('ALTER TABLE mytable ENGINE=InnoDB')[0]
    assert e.tokens[4].get_real_name() == 'mytable'
