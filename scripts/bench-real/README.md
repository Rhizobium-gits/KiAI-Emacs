# realbench: 7 real sqlparse issues on one base commit

A benchmark for comparing ways of having AI coding agents fix several issues
at once. Every task is a real GitHub issue of
[sqlparse](https://github.com/andialbrecht/sqlparse) (BSD-3-Clause), every
hidden test comes from the maintainers' fix, and every fix was made after the
base commit.

- **Base:** tag `0.5.5`, commit `0d240230939bfb3b751b504878b1c7df04a3cab3`
  (2025-12-19).
- **Size at the base:** package 4,146 lines (21 files), tests 3,459 lines
  (12 files). The project's own suite: 479 passed, 2 xfailed, 1 xpassed in
  about 1 second.
- **Tasks:** 7 issues, 21 hidden test cases. `python3 verify.py` passes every
  check (`verify.txt`).

## Files

| Path | What it is | Shown to agents? |
|---|---|---|
| `base/` | The tree at the base, from `git archive` (no history) | yes, as a new repository with one commit |
| `make_base.sh` | Recreates `base/` from the public repository and checks it against a manifest hash | no |
| `issues/<id>.md` | The task text: the issue's title and body | yes |
| `hidden/test_<id>.py` | Hidden tests, one file per issue | no |
| `fixes/<id>.patch` | The source-only part of the real fix, rebased onto the base (only used by `verify.py`) | no |
| `suite.json` | Everything in machine-readable form, including what was cut from each issue and how each hidden test was changed | no |
| `verify.py`, `verify.txt` | The check script and its output | no |
| `requirements-verify.txt` | Exact pytest version used for `verify.py` | no |

## The tasks

| id | Issue | Fix | Files of the fix | Hidden tests (fail at base / total) |
|---|---|---|---|---|
| `1-split-anonymous-begin-end` | [#845](https://github.com/andialbrecht/sqlparse/issues/845): `split()` breaks an anonymous `BEGIN ... END` block that contains `END FOR;` / `END IF;` or an inline `CASE ... END` | [8f978ca](https://github.com/andialbrecht/sqlparse/commit/8f978caa7cc777d845d358bfc82ea30110395d32) (no PR) | `engine/statement_splitter.py`, `keywords.py` | 2 / 5 |
| `2-materialized-keyword` | [#752](https://github.com/andialbrecht/sqlparse/issues/752): `MATERIALIZED` in `CREATE MATERIALIZED VIEW` is not a keyword | [PR #854](https://github.com/andialbrecht/sqlparse/pull/854) | `keywords.py` | 2 / 2 |
| `3-row-format-keyword` | [#773](https://github.com/andialbrecht/sqlparse/issues/773): `ALTER TABLE mytable ROW_FORMAT=Dynamic` puts `ROW_FORMAT` into the table's Identifier | [PR #860](https://github.com/andialbrecht/sqlparse/pull/860) | `keywords.py` | 2 / 2 |
| `4-real-name-dotted` | [#332](https://github.com/andialbrecht/sqlparse/issues/332): `get_real_name()` of `db1.table1.a1` gives `table1`, not `a1` | [PR #865](https://github.com/andialbrecht/sqlparse/pull/865) | `sql.py` | 2 / 2 |
| `5-between-leading-dot-float` | [#601](https://github.com/andialbrecht/sqlparse/issues/601): `between .03 and .06` turns `between` and `and` into identifiers | [PR #868](https://github.com/andialbrecht/sqlparse/pull/868) | `keywords.py` | 3 / 4 |
| `6-stripws-short-parenthesis` | [#885](https://github.com/andialbrecht/sqlparse/issues/885): `format("( AS )", strip_whitespace=True)` raises `IndexError` | [3512a9d](https://github.com/andialbrecht/sqlparse/commit/3512a9d86912720ae67181ad2e9fd9cc28a73408) (no PR), part 1 | `engine/grouping.py`, `filters/others.py` | 3 / 3 |
| `7-aligned-case-missing-end` | [#886](https://github.com/andialbrecht/sqlparse/issues/886): `format(..., reindent_aligned=True)` raises `ValueError` on a malformed `CASE` | [3512a9d](https://github.com/andialbrecht/sqlparse/commit/3512a9d86912720ae67181ad2e9fd9cc28a73408) (no PR), part 2 | `filters/aligned_indent.py` | 3 / 3 |

All paths are under `sqlparse/`. Four fixes touch `sqlparse/keywords.py`, in
four different places, so agents that work in parallel will meet there.

Tests that already pass at the base are kept on purpose. They guard against a
fix that breaks something nearby, for example treating every `FOR` as the start
of a block (task 1) or breaking `schema.name` (task 5).

## How it was built

1. **Choosing the project.** sqlparse was the first choice and was enough, so
   click was not needed. It is pure Python, has no runtime dependencies, its
   suite runs in about a second, and its maintainers add a regression test with
   almost every fix.
2. **Choosing the base.** I took the release tag `0.5.5`. Every real issue
   fixed after it, up to the last release 0.6.1, became a candidate. The fix
   for #845 is the first commit after the tag. The others came between May and
   November 2026. All 7 bugs reproduce at the base.
3. **Task text.** The issue's title and body, word for word, followed by
   `(From <issue URL>.)`. None of the issues has a maintainer reply. What was
   cut:
   - Everywhere: line endings normalised, trailing spaces removed, runs of
     blank lines collapsed. Comments by people other than the maintainer were
     left out.
   - #601: the one comment, by a contributor, which explains the cause and the
     regex change.
   - #885 and #886: the line `**Version:** reproduced on current master
     (commit 60cdc64)`. That commit is after the base and is not in the agents'
     repository. Also the contributors' "I'll take this" comments.
   - Nothing else. No images, no requirements added.
4. **Hidden tests.** I copied the tests that the fix added and trimmed them to
   what the issue text decides. Each change is recorded in the test file's
   header and in `suite.json`:
   - #845: dropped the fix's test for a procedural `CASE ... END CASE;` inside
     `BEGIN ... END`. It fails at the base, but the issue does not mention
     `END CASE`.
   - #752: asks for `is_keyword` and `normalized == 'MATERIALIZED'`, which are
     the issue's own words, instead of `ttype == T.Keyword` exactly.
   - #773: only checks that `ROW_FORMAT` is no longer inside the `mytable`
     Identifier. It does not check that ROW_FORMAT became a top-level token of
     type exactly `Keyword`.
   - #332: dropped `get_parent_name()` of a four-part name and
     `get_real_name()` of a dotted function call. The issue covers neither.
   - #885 and #886: the issue allows "formatted, or a clear parse error". The
     tests therefore accept either a string or sqlparse's `SQLParseError`; any
     other exception fails. For #885 only `strip_whitespace=True` inputs are
     used. The fix's `reindent=True` runs were dropped, because they also go
     through the reindent filter, which the issue does not cover.
   - Where it helps, the issue's own example was added as an extra test (#752,
     #773, #332, #601, #886).
5. **Fix patches.** Each patch is the fix commit's diff limited to `sqlparse/`
   (no tests, CHANGELOG or AUTHORS), rebased onto the base without changing any
   line. Commit 3512a9d fixes #885 and #886 together. Its diff is split by
   file: `grouping.py` and `others.py` go to #885, `aligned_indent.py` goes to
   #886. Each part alone makes its own hidden test pass.
6. **Checks (`verify.py`).** For each issue, in a scratch copy of `base/`:
   the hidden test fails; the patch applies with `git apply` (no fuzz); the
   hidden test then passes; and the whole project suite still passes.
   It also runs:
   - a cross check: with one fix applied, every other issue's hidden test
     still fails;
   - a combined check: all 7 patches apply in sequence, all 21 hidden tests
     pass together, and the whole suite passes;
   - a check that `base/` matches the manifest hash.

   Separately, I confirmed that all 21 hidden tests pass on the upstream
   release 0.6.1, so the behaviour they test is what the project kept.

## Considered and dropped

- **Fixes after the base that have no issue:**
  - PR #867 (lowercase `as` in `CREATE TABLE ... AS SELECT`), which is only a
    PR;
  - the 0.6.1 change that stops `sqlformat --in-place` from emptying files on
    errors (commit 20caed8); I found no public issue for it;
  - the PHP `$` escaping and the backslash escaping in the output formats,
    which are security advisories;
  - the quadratic-time DoS fixes, which are advisories. Open issue #621
    (quadratic grouping) is related, but it could only be tested by timing;
  - the late-binding closure fix in `token_not_matching`, which has no issue.
- **Issues without a fix after the base:** #828 (complaint about the token
  limit, closed the day after the base with no related code change) and #827
  (fixed before the base).
- **Other bases:** `0.5.3` would add #801, #809, #812 and #826. But three of
  those and #845 rewrite the same statement splitter one after another, so
  their fixes would not apply to the base one by one. The newer base was
  enough.

## Using it

```sh
# the agents' repository: no history, one commit
cp -R base work && cd work && git init -q && git add -A && \
  git commit -qm "sqlparse 0.5.5"
# give each agent issues/<id>.md (all 7, or a subset)
```

Grading a finished tree (run in its root; `import sqlparse` must resolve to
the tree, so run from the root with `python3 -m pytest`):

```sh
mkdir -p _hidden && cp <realbench>/hidden/test_<id>.py _hidden/
python3 -m pytest -q _hidden/test_<id>.py     # the task: must pass
python3 -m pytest -q tests                    # regressions: must pass
```

Agents may edit `tests/`. To see regressions against the original suite, run
`base/tests` against the agent's `sqlparse/` (copy `base/tests` over `tests/`
in a scratch copy). Otherwise a weakened test could hide a regression.

Re-running the checks:

```sh
python3 -m venv .venv && .venv/bin/python -m pip install -r requirements-verify.txt
.venv/bin/python verify.py > verify.txt      # about 20 seconds; exit status 0 = all passed
sh make_base.sh --check                       # base/ unchanged?
```

`verify.py` writes scratch copies to `.verify_tmp/` next to itself and deletes
them at the end. It was run with Python 3.14.3 and pytest 9.2.0. The base
declares Python >= 3.8.

## Risks and caveats

- **Training data.** The fixes are public. The 0.6.0 ones are from May–July
  2026 and the 0.6.1 one from November 2026. A model trained after that may
  have seen them. Four of the issues are old (2017–2024), so a model may also
  have seen discussions of them. This is accepted, because both sides use the
  same model. It can still make absolute scores look better than they are.
- **Looking it up.** The fixes are on GitHub. An agent with network access
  could find them. Either run without network for both sides, or tell both
  sides not to look.
- **Project files that talk to agents.** The base contains the project's own
  `AGENTS.md` and `CLAUDE.md`. `CLAUDE.md` only includes `AGENTS.md`. They say
  to run tests with `pixi`, which is not needed: `python3 -m pytest` works.
  They were left in because they are part of the real tree. Both sides see
  them.
- **Line numbers in #885 and #886.** The tracebacks were recorded on a later
  commit, so their line numbers are off by about one at the base. The function
  names are right.
- **#885 and #886 are still open on GitHub**, even though 3512a9d fixed both.
  Both bugs reproduce at the base, and the 0.6.1 CHANGELOG describes the fix.
- **Shared fix and overlap.** #885 and #886 share one upstream commit. Its
  `grouping.py` change, which is part of task 6, also makes one of the three
  inputs of task 7 (`case , end`) stop crashing. Task 7 still fails at
  base + fix 6, as the cross check shows.
- **Lenient crash tests.** Tasks 6 and 7 accept `SQLParseError`, as the issue
  allows. A fix that raises that error for these inputs counts as correct.
- **Uneven tasks.** Three fixes are a one-line keyword or regex change (#752,
  #773, #601). #332 is a few lines. #845 (rewriting statement-splitter levels)
  and #885/#886 (grouping and filters on malformed input) are real work.
- **Size.** sqlparse is a real, widely used library, but it is about 4k lines.
  It is bigger than a toy, but not a large codebase.
