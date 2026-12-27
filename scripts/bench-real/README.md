# bench-real: 7 real sqlparse issues on one base commit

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
- **Tasks:** 7 issues, 21 hidden test cases. `verify.py` passes every check.
- **Fair, but not hard:** an agent given only the issue texts, with no hidden
  tests, fixed all 7 so that all 21 hidden tests passed. The suite therefore
  shows what each way of working costs (time, tokens, the developer's actions)
  better than how good the work is: both sides can reach the top score.

`run.py` runs the comparison of kiAI with VS Code on this suite; see
[Running the comparison](#running-the-comparison).

The hidden tests and the fix patches are taken from sqlparse, and the
issue texts from its issue tracker. sqlparse is under the BSD 3-Clause
license, kept in `LICENSE.sqlparse`; the rest of this folder is under
kiAI's license.

## Files

| Path | What it is | Shown to agents? |
|---|---|---|
| `base/` | The tree at the base, from `git archive` (no history); not kept in this repository, `make_base.sh` makes it | yes, as a new repository with one commit |
| `make_base.sh` | Recreates `base/` from the public repository and checks it against a manifest hash | no |
| `issues/<id>.md` | The task text: the issue's title and body | yes |
| `hidden/test_<id>.py` | Hidden tests, one file per issue | no |
| `fixes/<id>.patch` | The source-only part of the real fix, rebased onto the base (only used by `verify.py`) | no |
| `suite.json` | Everything in machine-readable form, including what was cut from each issue and how each hidden test was changed | no |
| `verify.py` | The check script | no |
| `run.py` | The comparison of kiAI with VS Code | no |
| `regress.py`, `regress/probes.json` | What else each side's fixes changed, against the base and the maintainers' fixes | no |
| `requirements-verify.txt` | Exact pytest version used for `verify.py` | no |
| `LICENSE.sqlparse` | The license of sqlparse, which the hidden tests and the patches come from | no |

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

1. **Choosing the project.** sqlparse is pure Python, has no runtime dependencies, its
   suite runs in about a second, and its maintainers add a regression test with
   almost every fix.
2. **Choosing the base.** The release tag `0.5.5`. Every real issue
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
4. **Hidden tests.** The tests that the fix added, trimmed to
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

   All 21 hidden tests also pass on the upstream release 0.6.1 (checked by
   hand), so the behaviour they test is what the project kept.
7. **A blind fix.** One agent was given the 7 issue texts and the base, and
   nothing else. All 21 hidden tests passed on its work, and so did the
   project's own suite. The tests ask for nothing the issues leave out.

## Considered and dropped

- **Fixes after the base that have no issue:**
  - PR #867 (lowercase `as` in `CREATE TABLE ... AS SELECT`), which is only a
    PR;
  - the 0.6.1 change that stops `sqlformat --in-place` from emptying files on
    errors (commit 20caed8), which has no public issue;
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
sh make_base.sh                 # base/, from the public repository
# the agents' repository: no history, one commit
cp -R base work && cd work && git init -q && git add -A && \
  git commit -qm "sqlparse 0.5.5"
# give each agent issues/<id>.md (all 7, or a subset)
```

Grading a finished tree (run in its root; `import sqlparse` must resolve to
the tree, so run from the root with `python3 -m pytest`):

```sh
mkdir -p _hidden && cp <bench-real>/hidden/test_<id>.py _hidden/
python3 -m pytest -q _hidden/test_<id>.py     # the task: must pass
python3 -m pytest -q tests                    # regressions: must pass
```

Agents may edit `tests/`. To see regressions against the original suite, run
`base/tests` against the agent's `sqlparse/` (copy `base/tests` over `tests/`
in a scratch copy). Otherwise a weakened test could hide a regression.

Re-running the checks:

```sh
python3 -m venv .venv && .venv/bin/python -m pip install -r requirements-verify.txt
sh make_base.sh                               # makes base/
.venv/bin/python verify.py > verify.txt      # about 20 seconds; exit status 0 = all passed
sh make_base.sh --check                       # base/ unchanged?
```

`verify.py` writes scratch copies to `.verify_tmp/` next to itself and deletes
them at the end. It was run with Python 3.14.3 and pytest 9.2.0. The base
declares Python >= 3.8.

## Running the comparison

`run.py` has the developer fix all 7 issues three times, on three copies
of the base: once with seven Claude Code sessions as in VS Code, once
with one Claude Code session asked once, and once with `kiai auto`. All sides run the same `claude` program with the same model,
and all are told not to look the project up online. None sees the hidden
tests.

- **VS Code side.** Seven sessions at once, each in a git worktree of its
  own. When a session ends, the developer runs the tests, sends the failures
  back (three rounds at most) and merges; when a merge conflicts, Claude
  resolves it. The developer answers at once and does not read the code.
- **Solo side.** One Claude Code session, asked once: it is given all 7
  issues, told to fix, test and commit each on main, and told that nobody
  will answer. It may start subagents of its own. This is Claude Code used
  with as few actions as kiAI: one. It is scored on what it committed;
  what it left uncommitted is reported and not counted.
- **kiAI side.** The issues are filed in the project memory, and the
  developer runs `kiai auto --agent claude` once. kiAI takes on all 7
  issues at the same time, runs the tests, has each piece of work checked by
  another agent while the model on the computer judges it, sends back what
  blocks a merge, records smaller points as issues for later, and merges. A
  run that stops for a person is then handled as on the other side.

```sh
python3 run.py setup OUT     # OUT/base (one commit) and OUT/venv (pytest)
python3 run.py vscode OUT    # the VS Code side, in OUT/vscode
python3 run.py solo OUT      # Claude Code alone, asked once, in OUT/solo
python3 run.py kiai OUT      # the kiAI side, in OUT/kiai
python3 run.py report OUT    # both sides as JSON, with the hidden tests
```

`run.py kiai OUT` is `run.py kiai-start OUT` (set up, file the issues,
start the runs) and then `run.py kiai-collect OUT`, which exits 3 while
runs are at work and writes `OUT/kiai.json` when all have ended. The
kernel does the work, so the two may be far apart; the times are read
from the kernel's own log of each run.

It needs the `claude` program of the Claude Code extension (`CLAUDE_BIN`),
and for the kiAI side Codex and the model on the computer
(`BENCH_KIAI_AGENTS`, default `claude,codex,local`). `BENCH_MODEL` picks
the model (default `opus`). The report counts the developer's actions, the
minutes until the last merge, the tokens of each agent, the memory of the
processes, the hidden tests that pass and the project's own tests (as they
were at the base) on the merged tree. The results are in the main README,
under "Against VS Code, on 7 real issues".

## What else a fix changed (`regress.py`)

The hidden tests ask whether each issue is fixed. `regress.py` asks
whether a fix also changed something it should not have. It runs each
side's merged `sqlparse/` on 1,020 SQL inputs, and so two references:
the base, and the base with the maintainers' 7 fixes applied
(`fixes/`, the oracle). For each input it compares eight results:
`split()`, the tokens and the grouping of `parse()`, `format()` with
`reindent`, `strip_whitespace`, `reindent_aligned` and keyword case,
and the names of each identifier.

- **Changed what both kept** (`regression`): the base and the oracle
  agree, and the side differs. A fix that broke something would show
  here, but the base and the oracle can both be wrong, and a side can
  mend that too: read the examples the report lists, not only the
  count. In the twelve runs made so far (the six of the main README,
  and the six of earlier versions before them), every input counted
  here was read: 7 distinct inputs.
  - Two `REPEAT ... END REPEAT;` inside `BEGIN ... END` are kept whole
    by every tree of both sides, where the base ends the block at
    `END REPEAT;`.
  - `BEGIN TRAN; UPDATE ...; COMMIT TRAN;`, and the same with
    `DISTRIBUTED TRANSACTION`, are split in three by one tree of VS
    Code and five of kiAI, where the base keeps each as one statement.
    T-SQL means three, and so does the base's code, which lists `TRAN`
    and `DISTRIBUTED` among the words that make a `BEGIN` start a
    transaction and never reaches them. But the same trees also split
    `BEGIN work(); NULL; END;` in three, a block that calls a routine
    named `work`: the change that mends the one breaks the other.
  - Two T-SQL `IF ... BEGIN ... END` in a row are split before
    `SELECT 3;` by one tree of kiAI.
  - `   FROM bar) as foo`, a fragment of a test with a parenthesis that
    is not opened, is grouped as two names instead of one by three
    trees of kiAI.
  - In `ALTER TABLE..... ;`, at the end of a test of two `CREATE
    FUNCTION`, the parent name of `TABLE.....` is `.` instead of
    `TABLE` in one tree of VS Code.
  Three more runs of the kiAI side were made after those twelve (runs
  13, 14 and 15 of the main README, under "After the comparison: three
  more runs of kiAI"), with two texts added together: implementers
  told to change only what the issue asks for, and checks told which
  program ran the tests. No input is counted here in any of the three:
  0, 0 and 0, against 4, 4 and 2 in the kiAI side of runs 10, 11 and
  12 (the two `REPEAT` inputs above in each, and the two `BEGIN TRAN`
  inputs in runs 10 and 11). That includes the two `REPEAT` inputs,
  which these trees split as the base does. Runs 14 and 15 also had a
  newer Claude Code (2.1.357, after 2.1.353), so only run 13 is like
  for like with runs 10 to 12. The VS Code side was not run again.
- **New crash:** the side raises an exception or hangs (5 s) where the
  oracle does not.
- **Other:** the oracle changed the result, and the side's differs from
  the oracle's.

An input counts once, however many of its results differ. The inputs
are the 457 SQL strings in the base's own tests (`tests/*.py`,
`tests/files/`) and 563 of the 576 in `regress/probes.json` (the others
repeat one already there). The probes were
written by an agent that was given only the base and the 7 issue texts,
and saw no side's work: for each issue, about three inputs that the base
already handles and a careless fix could break, for each input of the
issue itself. The base and the oracle differ on 156 of the 1,020.

```sh
python3 regress.py report OUT     # both sides of OUT, as JSON
```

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
- **The top score is reachable.** One agent with only the issue texts passed
  all 21 hidden tests (step 7 above). A difference in quality between two
  ways of working can only show as a lower score on one side.
