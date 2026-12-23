# Hidden tests for issue #845 (sqlparse).
# Taken from the tests added in tests/test_split.py by the fix commit
# 8f978caa7cc777d845d358bfc82ea30110395d32 (five of its six tests, unchanged).
# The first two are the two cases of the issue. The other three already pass
# at the base and guard against a fix that treats every FOR as the start of
# a block (FOR UPDATE / FOR SHARE, FOR ... LOOP).
# Dropped: test_split_procedural_case_end_case (a procedural
# "CASE ... END CASE;" inside BEGIN ... END). It fails at the base, but the
# issue only names FOR / IF / WHILE blocks and an inline CASE ... END
# expression, so a fix that follows the issue need not handle END CASE.

import sqlparse


def test_split_anonymous_begin_end_for():  # issue845 Case 1
    sql = """
BEGIN
    SELECT 1;
    FOR R DO
        SELECT 1;
    END FOR;
END;
"""
    stmts = sqlparse.split(sql)
    assert len(stmts) == 1
    assert "END FOR;" in stmts[0]


def test_split_anonymous_begin_end_case_inline():  # issue845 Case 2
    sql = """
BEGIN
    SELECT 1;
    IF 1 THEN
        SELECT CASE WHEN 1 THEN 2 ELSE 3 END AS COUNT;
    ELSE
        SELECT 2;
    END IF;
END;
"""
    stmts = sqlparse.split(sql)
    assert len(stmts) == 1
    assert "END AS COUNT;" in stmts[0]


def test_split_for_update_in_begin_end():
    # FOR UPDATE / FOR SHARE inside a BEGIN ... END block must not break
    # level balancing
    sql = """
BEGIN
    SELECT * FROM foo FOR UPDATE;
    SELECT * FROM bar FOR SHARE;
END;
SELECT 3;
"""
    stmts = sqlparse.split(sql)
    assert len(stmts) == 2
    assert "SELECT 3;" in stmts[1]


def test_split_multiple_for_loops_in_begin_end():
    # multiple sequential loops inside a BEGIN ... END block balance correctly
    sql = """
BEGIN
    FOR x IN select_query LOOP
        SELECT 1;
    END LOOP;
    FOR y IN select_query LOOP
        SELECT 2;
    END LOOP;
END;
SELECT 3;
"""
    stmts = sqlparse.split(sql)
    assert len(stmts) == 2
    assert "SELECT 3;" in stmts[1]


def test_split_standalone_for_update():
    # standalone FOR UPDATE statements split correctly
    sql = "SELECT * FROM foo FOR UPDATE; SELECT 3;"
    stmts = sqlparse.split(sql)
    assert len(stmts) == 2
    assert stmts[0] == "SELECT * FROM foo FOR UPDATE;"
    assert stmts[1] == "SELECT 3;"
