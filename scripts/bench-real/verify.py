#!/usr/bin/env python3
"""Check the benchmark suite against the base tree.

Run from anywhere with a Python that has pytest (see README.md):

    .venv/bin/python verify.py            # writes the report to stdout
    .venv/bin/python verify.py > verify.txt

For every issue in suite.json, in a fresh scratch copy of base/:
  1. the hidden test must FAIL at the base;
  2. the source-only fix patch must apply (``git apply``, no fuzz);
  3. the hidden test must then PASS;
  4. the project's whole test suite must pass on the patched tree
     (it passes at the base too, which is checked first).
Then:
  5. cross check: at base + one fix, the hidden tests of the OTHER issues must
     still fail (so no task is solved by another task's fix);
  6. combined: all fix patches applied in sequence must apply, all hidden
     tests together must pass, and the whole test suite must pass.

Exit status 0 only if every check holds. Scratch copies live in
.verify_tmp/ next to this file and are removed at the end.
"""

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.join(HERE, 'base')
TMP = os.path.join(HERE, '.verify_tmp')
PY = sys.executable
ENV = dict(os.environ, PYTHONDONTWRITEBYTECODE='1', PYTHONHASHSEED='0',
           COLUMNS='250')  # wide enough for pytest to print failure reasons
ENV.pop('PYTHONPATH', None)

failures = []


def out(line=''):
    print(line, flush=True)


def check(ok, what):
    out(('  ok    ' if ok else '  FAIL  ') + what)
    if not ok:
        failures.append(what)
    return ok


def run(cmd, cwd):
    t0 = time.monotonic()
    p = subprocess.run(cmd, cwd=cwd, env=ENV, capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr, time.monotonic() - t0


def scratch(name):
    path = os.path.join(TMP, name)
    shutil.copytree(BASE, path)
    return path


def apply_patch(tree, patch):
    rc, text, _ = run(['git', 'apply', '--verbose', os.path.join(HERE, patch)],
                      tree)
    return rc == 0, text


def install_hidden(tree, hidden_files):
    dest = os.path.join(tree, '_hidden')
    os.makedirs(dest, exist_ok=True)
    for h in hidden_files:
        shutil.copy(os.path.join(HERE, h), dest)
    return ['_hidden/' + os.path.basename(h) for h in hidden_files]


def pytest(tree, args):
    """Run pytest in tree; return (returncode, summary, per-test outcomes)."""
    rc, text, secs = run([PY, '-m', 'pytest', '-q', '-rA', '-p',
                          'no:cacheprovider'] + args, tree)
    outcomes = []
    for m in re.finditer(r'^(PASSED|FAILED|ERROR|XFAIL|XPASS) ([^\s\[]+(?:\[.*?\])?)'
                         r'(?: - (.*))?$', text, flags=re.M):
        outcomes.append((m.group(1), m.group(2), (m.group(3) or '')[:70]))
    summary = ''
    for line in text.splitlines()[::-1]:
        if re.search(r'\d+ (passed|failed|error)', line):
            summary = line.strip('= ').strip()
            break
    return rc, summary, outcomes, secs, text


def manifest(root):
    """sha256 over 'sha256  ./path' lines of all files, sorted by path."""
    lines = []
    for dirpath, _, files in os.walk(root):
        for name in files:
            full = os.path.join(dirpath, name)
            rel = './' + os.path.relpath(full, root).replace(os.sep, '/')
            with open(full, 'rb') as f:
                lines.append((rel, hashlib.sha256(f.read()).hexdigest()))
    text = ''.join('%s  %s\n' % (h, rel) for rel, h in sorted(lines))
    return hashlib.sha256(text.encode()).hexdigest()


def short(nodeid):
    return nodeid.split('::', 1)[1] if '::' in nodeid else nodeid


def main():
    with open(os.path.join(HERE, 'suite.json')) as f:
        suite = json.load(f)
    issues = suite['issues']
    if os.path.exists(TMP):
        shutil.rmtree(TMP)
    os.makedirs(TMP)

    rc, ver, _ = run([PY, '-m', 'pytest', '--version'], HERE)
    out('sqlparse benchmark verification')
    out('python: ' + sys.version.split()[0] + ', ' + ver.strip())
    out('base: %s (tag %s)' % (suite['base_commit'], suite.get('base_tag')))
    out('issues: %d' % len(issues))
    out()

    # 0. the base itself
    out('== base tree')
    check(manifest(BASE) == suite['base_manifest_sha256'],
          'base/ matches the manifest hash in suite.json (same as make_base.sh)')
    tree = scratch('base')
    rc, text, _ = run([PY, '-c', 'import sqlparse, os; '
                       'print(os.path.relpath(sqlparse.__file__))'], tree)
    check(rc == 0 and text.strip() == os.path.join('sqlparse', '__init__.py'),
          'sqlparse is imported from the scratch copy (%s)' % text.strip())
    rc, summary, _, secs, text = pytest(tree, ['tests'])
    check(rc == 0, 'project test suite passes at the base: %s (%.1f s)'
          % (summary, secs))
    out()

    hidden_all = [i['hidden_test'] for i in issues]

    # 1-4. each issue on its own
    for issue in issues:
        iid = issue['id']
        out('== %s (issue #%d)' % (iid, issue['issue_number']))
        tree = scratch(iid)
        hidden = install_hidden(tree, [issue['hidden_test']])
        rc, summary, outcomes, _, _ = pytest(tree, hidden)
        failed = [o for o, _, _ in outcomes if o in ('FAILED', 'ERROR')]
        check(rc != 0 and failed, 'hidden test fails at the base: ' + summary)
        for o, nid, why in outcomes:
            out('          base: %-6s %s%s' % (o, short(nid),
                                            ('  (' + why + ')') if why else ''))
        ok, text = apply_patch(tree, issue['fix_patch'])
        check(ok, 'fix patch applies: ' + issue['fix_patch'])
        if not ok:
            out(text)
            continue
        rc, summary, outcomes, _, _ = pytest(tree, hidden)
        check(rc == 0 and outcomes and
              all(o == 'PASSED' for o, _, _ in outcomes),
              'hidden test passes with the fix: ' + summary)
        rc, summary, _, secs, text = pytest(tree, ['tests'])
        check(rc == 0, 'project test suite passes with the fix: %s (%.1f s)'
              % (summary, secs))
        if rc != 0:
            out(text[-3000:])
        out()

    # 5. cross check
    out('== cross check: base + one fix, the other issues\' hidden tests')
    for issue in issues:
        tree = scratch('cross-' + issue['id'])
        ok, _ = apply_patch(tree, issue['fix_patch'])
        others = [i for i in issues if i['id'] != issue['id']]
        hidden = install_hidden(tree, [i['hidden_test'] for i in others])
        for other, h in zip(others, hidden):
            rc, summary, outcomes, _, _ = pytest(tree, [h])
            passed = sum(o == 'PASSED' for o, _, _ in outcomes)
            check(ok and rc != 0,
                  'fix %s leaves %s failing (%d of %d hidden tests pass)'
                  % (issue['id'], other['id'], passed, len(outcomes)))
    out()

    # 6. all fixes together
    out('== combined: all fix patches applied in sequence')
    tree = scratch('combined')
    all_ok = True
    for issue in issues:
        ok, text = apply_patch(tree, issue['fix_patch'])
        all_ok &= check(ok, 'applies in sequence: ' + issue['fix_patch'])
        if not ok:
            out(text)
    if all_ok:
        hidden = install_hidden(tree, hidden_all)
        rc, summary, outcomes, _, _ = pytest(tree, hidden)
        check(rc == 0 and len(outcomes) > 0 and
              all(o == 'PASSED' for o, _, _ in outcomes),
              'all hidden tests pass together: ' + summary)
        rc, summary, _, secs, text = pytest(tree, ['tests'])
        check(rc == 0, 'project test suite passes with all fixes: %s (%.1f s)'
              % (summary, secs))
        if rc != 0:
            out(text[-3000:])
    out()

    # also: all hidden tests together at the base (each file must fail)
    out('== all hidden tests at the base')
    tree = scratch('base-hidden')
    hidden = install_hidden(tree, hidden_all)
    for issue, h in zip(issues, hidden):
        rc, summary, outcomes, _, _ = pytest(tree, [h])
        check(rc != 0, '%s fails at the base: %s' % (issue['id'], summary))
    out()

    shutil.rmtree(TMP)
    if failures:
        out('RESULT: %d check(s) FAILED' % len(failures))
        for f in failures:
            out('  - ' + f)
        return 1
    out('RESULT: all checks passed')
    return 0


if __name__ == '__main__':
    sys.exit(main())
