#!/usr/bin/env python3
"""bench-real regressions: what each side's merged sqlparse changed that it
should not have.

The hidden tests ask whether the 7 issues are fixed.  This asks the other
question: whether a fix broke something nearby.  Each side's merged code
is run on many SQL inputs, and so are two references: sqlparse 0.5.5 (the
base) and the base with the maintainers' 7 fixes (fixes/, the oracle).
For each input, eight results are compared: split(), the tokens of
parse(), the grouping of parse(), four kinds of format(), and the names
of each identifier.

  regression  the base and the oracle agree, and the side differs: it
              changed what the project had and kept.  Most such changes
              break something; a few mend what the base also got wrong,
              so read the examples the report gives
  new crash   the side raises, or hangs, where the oracle does not
  other       the oracle changed it, and the side differs from the oracle

An input counts once, however many of its results differ.  The inputs
are the SQL strings in the base's own tests (tests/*.py, tests/files/)
and regress/probes.json, written from the issue texts and the base code
only, by an agent that saw no side's work.

  regress.py report OUT      both sides of OUT (as run.py made it), as JSON
  regress.py eval TREE OUT   the results of the sqlparse in TREE, as JSON
"""
import ast
import glob
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OPS = ("split", "tokens", "tree", "reindent", "strip_whitespace", "reindent_aligned", "case", "names")
SQLISH = re.compile(r"(?i)\b(select|insert|update|delete|create|alter|drop|begin|case|with|declare|from|"
                    r"where|values|grant|set|between|join|order|group|union|replace|call|if|loop|end)\b")


def corpus(base):
    """The inputs: [(area, sql)], without repeats, in a stable order."""
    seen, out = set(), []

    def add(area, sql):
        if isinstance(sql, str) and 3 <= len(sql) <= 1500 and sql not in seen:
            seen.add(sql)
            out.append((area, sql))

    for path in sorted(glob.glob(os.path.join(base, "tests", "*.py"))):
        with open(path, encoding="utf-8") as f:
            tree = ast.parse(f.read())
        for node in ast.walk(tree):
            if isinstance(node, ast.Constant) and isinstance(node.value, str) and SQLISH.search(node.value):
                add("own-tests", node.value)
    for path in sorted(glob.glob(os.path.join(base, "tests", "files", "*.sql"))):
        with open(path, encoding="utf-8", errors="replace") as f:
            add("own-tests", f.read())
    with open(os.path.join(HERE, "regress", "probes.json"), encoding="utf-8") as f:
        for p in json.load(f):
            add(p["area"], p["sql"])
    return out


# The part that runs inside the tree's Python.
WORKER = r'''
import json, signal, sys
sys.path.insert(0, sys.argv[1])
import sqlparse
from sqlparse import sql as S

class Timeout(Exception):
    pass

def alarm(*_):
    raise Timeout()

signal.signal(signal.SIGALRM, alarm)

def shape(tok):
    if tok.is_group:
        return [type(tok).__name__, [shape(t) for t in tok.tokens]]
    return str(tok.ttype)

def names(stmts):
    out = []
    def walk(tok):
        if isinstance(tok, S.Identifier):
            out.append([tok.get_real_name(), tok.get_parent_name(), tok.get_alias()])
        if tok.is_group:
            for t in tok.tokens:
                walk(t)
    for s in stmts:
        walk(s)
    return out

OPS = {
    "split": lambda q: sqlparse.split(q),
    "tokens": lambda q: [[str(t.ttype), t.value] for s in sqlparse.parse(q) for t in s.flatten()],
    "tree": lambda q: [shape(s) for s in sqlparse.parse(q)],
    "reindent": lambda q: sqlparse.format(q, reindent=True),
    "strip_whitespace": lambda q: sqlparse.format(q, strip_whitespace=True),
    "reindent_aligned": lambda q: sqlparse.format(q, reindent_aligned=True),
    "case": lambda q: sqlparse.format(q, keyword_case="upper", identifier_case="lower"),
    "names": lambda q: names(sqlparse.parse(q)),
}

inputs = json.load(open(sys.argv[2], encoding="utf-8"))
res = []
for q in inputs:
    row = {}
    for name, op in OPS.items():
        signal.alarm(5)
        try:
            row[name] = op(q)
        except Timeout:
            row[name] = "TIMEOUT"
        except RecursionError:
            row[name] = "EXC:RecursionError"
        except Exception as e:
            row[name] = "EXC:" + type(e).__name__
        finally:
            signal.alarm(0)
    res.append(row)
json.dump(res, open(sys.argv[3], "w", encoding="utf-8"))
'''


def evaluate(tree, inputs, out):
    """The results of the sqlparse in TREE on INPUTS, cached in OUT."""
    key = hashlib.sha256(json.dumps(inputs).encode()).hexdigest()[:16]
    if os.path.exists(out):
        with open(out, encoding="utf-8") as f:
            d = json.load(f)
        if d.get("key") == key:
            return d["results"]
    worker = out + ".worker.py"
    data = out + ".inputs.json"
    raw = out + ".raw.json"
    with open(worker, "w", encoding="utf-8") as f:
        f.write(WORKER)
    with open(data, "w", encoding="utf-8") as f:
        json.dump(inputs, f)
    # -I: nothing from the current folder or the environment; the tree is
    # put first on the path by the worker itself.
    subprocess.run([sys.executable, "-I", worker, os.path.abspath(tree), data, raw], check=True, timeout=3600)
    with open(raw, encoding="utf-8") as f:
        results = json.load(f)
    for p in (worker, data, raw):
        os.remove(p)
    with open(out, "w", encoding="utf-8") as f:
        json.dump({"key": key, "tree": os.path.basename(tree), "results": results}, f)
    return results


def oracle(out, src):
    """OUT/oracle: the base with the maintainers' 7 fixes."""
    tree = os.path.join(out, "oracle")
    if not os.path.isdir(tree):
        shutil.copytree(src, tree)
        for patch in sorted(glob.glob(os.path.join(HERE, "fixes", "*.patch"))):
            subprocess.run(["git", "apply", "--whitespace=nowarn", patch], cwd=tree, check=True)
    return tree


def bad(v):
    return isinstance(v, str) and (v.startswith("EXC:") or v == "TIMEOUT")


def compare(inputs, base, orc, side):
    per_area, examples = {}, []
    counts = {"inputs": len(inputs), "regression": 0, "new_crash": 0, "other": 0, "same_as_oracle": 0}
    for (area, sql), b, o, s in zip(inputs, base, orc, side):
        kinds = set()
        for op in OPS:
            if s[op] == o[op]:
                continue
            if bad(s[op]) and not bad(o[op]):
                kinds.add("new_crash")
            elif b[op] == o[op]:
                kinds.add("regression")
            else:
                kinds.add("other")
        for k in kinds:
            counts[k] += 1
            a = per_area.setdefault(area, {"inputs": 0, "regression": 0, "new_crash": 0, "other": 0})
            a[k] += 1
        per_area.setdefault(area, {"inputs": 0, "regression": 0, "new_crash": 0, "other": 0})["inputs"] += 1
        if not kinds:
            counts["same_as_oracle"] += 1
        elif ("regression" in kinds or "new_crash" in kinds) and len(examples) < 12:
            ops = [op for op in OPS if s[op] != o[op] and (b[op] == o[op] or bad(s[op]))]
            examples.append({"area": area, "sql": sql[:300], "ops": ops})
    counts["by_area"] = per_area
    counts["examples"] = examples
    return counts


def report(out):
    src = os.path.join(out, "src")
    inputs = corpus(src)
    sqls = [q for _, q in inputs]
    cache = os.path.join(out, "regress")
    os.makedirs(cache, exist_ok=True)
    base = evaluate(src, sqls, os.path.join(cache, "base.json"))
    orc = evaluate(oracle(out, src), sqls, os.path.join(cache, "oracle.json"))
    res = {"references": {"inputs": len(sqls),
                          "base_vs_oracle_differ": sum(1 for b, o in zip(base, orc) if b != o)}}
    for name in ("vscode", "solo", "kiai"):
        # Claude Code alone: what it committed on main (run.py's solo-head).
        tree = os.path.join(out, "solo-head" if name == "solo" else name)
        if os.path.isdir(os.path.join(tree, "sqlparse")):
            side = evaluate(tree, sqls, os.path.join(cache, f"{name}.json"))
            res[name] = compare(inputs, base, orc, side)
    print(json.dumps(res, indent=1, ensure_ascii=False))


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "report":
        report(os.path.abspath(sys.argv[2]))
    elif len(sys.argv) == 4 and sys.argv[1] == "eval":
        src = os.path.abspath(sys.argv[2])
        ins = [q for _, q in corpus(src if os.path.isdir(os.path.join(src, "tests")) else os.path.join(HERE, "base"))]
        evaluate(src, ins, os.path.abspath(sys.argv[3]))
    else:
        sys.exit(__doc__)
