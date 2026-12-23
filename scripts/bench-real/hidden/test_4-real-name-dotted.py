# Hidden tests for issue #332 (sqlparse).
# Adapted from test_get_real_name_multi_part_dotted, added to
# tests/test_parse.py by the fix commit
# f66d12c245412f28c58f045b646eb53c0e691b8b (PR #865).
# Dropped from the fix's test, because the issue does not determine them:
#   - get_parent_name() of "db.schema.tbl.col" == 'db' (the issue says
#     nothing about the parent name; 'db' or 'tbl' could both be argued);
#   - get_real_name() of the function call "mydb.sch.func(1)" == 'func'
#     (the issue is about column names only).
# Added: the issue's own example (a three-part column name with an alias in
# a select list), checked the way the issue's script reads it.

import sqlparse
from sqlparse.sql import Identifier, IdentifierList


def test_get_real_name_multi_part_dotted():
    # for a fully-qualified name the real name is the component after the
    # *last* dot, not an intermediate one.
    ident = sqlparse.parse("db.schema.tbl.col")[0].tokens[0]
    assert 'col' == ident.get_real_name()
    assert 'col' == ident.get_name()

    aliased = sqlparse.parse("x.y.z AS w")[0].tokens[0]
    assert 'z' == aliased.get_real_name()
    assert 'w' == aliased.get_alias()

    # two-part names stay correct
    assert 'b' == sqlparse.parse("a.b")[0].tokens[0].get_real_name()


def test_get_real_name_example_from_issue():
    sql = '''
select a, db1.table1.a1    # here
as BBB
from test_table
'''
    stmt = sqlparse.parse(sql)[0]
    found = {}
    for item in stmt.tokens:
        if isinstance(item, IdentifierList):
            for identifier in item.get_identifiers():
                if identifier.has_alias():
                    found[identifier.get_alias()] = identifier.get_real_name()
    assert found == {'BBB': 'a1'}
