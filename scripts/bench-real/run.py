#!/usr/bin/env python3
"""bench-real: seven real issues of sqlparse, done in VS Code and in kiAI.

The project is sqlparse at its tag 0.5.5 (4,146 lines, BSD-3-Clause),
and the issues are seven that its maintainers fixed after that tag
(issues/).  The hidden tests come from their fixes (hidden/); neither
side sees them.  See README.md for how they were chosen and checked.

Both sides get the same AI: the claude program that the Claude Code
extension of VS Code runs, with the same model.  What differs is what
is around it.

  vscode  As in ../bench-backlog: seven sessions at once, each in a git
          worktree of its own.  When a session ends, the developer runs
          the tests and sends the failures back (three rounds at most),
          then merges the change; when it conflicts, Claude resolves it.
          The developer answers at once and does not read the code.
  kiai    The issues go into the project memory, and the developer runs
          `kiai auto --agent claude' once: kiAI takes on every open issue,
          :parallel 7 at a time, runs the tests, has the work checked (by
          Codex, or Claude when Codex is busy) while the model on this
          computer judges it, sends back what blocks a merge, records the
          smaller points as issues for later, and merges.  A run that
          stops for a person is then merged as on the other side.

Each side counts the developer's actions, the time until the last issue
is merged, the tokens each agent used and the memory of its processes.
The hidden tests then say which issues are really done, with the
project's own tests (as they were at the base) for what broke.

  run.py setup OUT     OUT/base (one commit), OUT/venv (pytest)
  run.py vscode OUT    the VS Code side, in OUT/vscode
  run.py kiai OUT      the kiAI side, in OUT/kiai
  run.py score REPO    the hidden tests on the checkout REPO
  run.py report OUT    the results of both sides, as JSON

Environment as in ../bench-backlog/run.py: CLAUDE_BIN, BENCH_MODEL
(default: opus), KIAI, BENCH_KIAI_AGENTS (default: claude,codex,local).
BENCH_KIAI_EFFORT, such as verifier=medium, sets kiAI's :effort: the
reasoning effort of Codex in that role (by default, its own setting).
"""
import glob
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("bb", os.path.join(HERE, "..", "bench-backlog", "run.py"))
bb = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bb)

ISSUES = sorted(glob.glob(os.path.join(HERE, "issues", "*.md")))
TEST = "python3 -m pytest -q tests"
NO_LOOKUP = "Work from the code in this repository: do not look this project, its issues or its history up online."
bb.ISSUES = ISSUES
bb.TEST = TEST
bb.TAIL = (f"{NO_LOOKUP}\n\nMake the change in small, tested steps: add or update tests, and run them "
           f"(`{TEST}`) before you finish. Do not commit: the change is reviewed and merged afterwards.")
bb.RESOLVE = ("Resolve the merge conflicts in this checkout (`git status` lists them), keeping what both sides "
              f"do, then run the tests (`{TEST}`). Do not commit.")


def use_venv(out):
    """Put OUT/venv/bin first on PATH: `python3' there has pytest, for
    the developer, the agents and kiAI alike."""
    os.environ["PATH"] = os.path.join(out, "venv", "bin") + os.pathsep + os.environ["PATH"]


def setup(out):
    base = os.path.join(out, "base")
    if os.path.exists(base):
        sys.exit(f"{base} exists")
    os.makedirs(out, exist_ok=True)
    src = os.path.join(out, "src")
    if not os.path.isdir(src):
        bb.sh(["sh", os.path.join(HERE, "make_base.sh"), src], HERE)
    shutil.copytree(src, base)
    bb.git(base, "init", "-q", "-b", "main")
    for args in (["config", "user.name", "bench"], ["config", "user.email", "bench@example.invalid"]):
        bb.git(base, *args)
    bb.git(base, "add", "-A")
    bb.git(base, "commit", "-q", "-m", "sqlparse 0.5.5")
    venv = os.path.join(out, "venv")
    if not os.path.isdir(venv):
        bb.sh([sys.executable, "-m", "venv", venv], out)
        bb.sh([os.path.join(venv, "bin", "python"), "-m", "pip", "install", "-q", "-r",
               os.path.join(HERE, "requirements-verify.txt")], out)
    use_venv(out)
    ok, report = bb.tests_pass(base)
    print(base, "tests pass" if ok else f"tests FAIL:\n{report}")


def vscode(out):
    use_venv(out)
    bb.vscode(out)


def effort():
    """The :effort of kiAI's config, from BENCH_KIAI_EFFORT (role=level,...)."""
    pairs = [p.split("=", 1) for p in os.environ.get("BENCH_KIAI_EFFORT", "").split(",") if "=" in p]
    if not pairs:
        return ""
    return "\n :effort (" + " ".join(f':{r.strip()} "{l.strip()}"' for r, l in pairs) + ")"


def kiai(out):
    use_venv(out)
    repo = bb.clone(out, "kiai")
    log = bb.Log(os.path.join(out, "kiai.json"))
    log.data["claude"] = bb.sh([bb.claude_bin(), "--version"], "/").stdout.strip()
    log.data["model"] = bb.MODEL
    log.data["agents"] = bb.KIAI_AGENTS
    log.data["effort"] = os.environ.get("BENCH_KIAI_EFFORT", "")
    home = os.path.join(out, "kiai-home")
    os.makedirs(home, exist_ok=True)
    for d in ("adapters", "models"):
        if not os.path.exists(os.path.join(home, d)):
            os.symlink(os.path.expanduser(f"~/.kiai/{d}"), os.path.join(home, d))
    os.makedirs(os.path.join(repo, ".kiai"), exist_ok=True)
    with open(os.path.join(repo, ".kiai", "config.eld"), "w", encoding="utf-8") as f:
        f.write(f"""(:test "{TEST}"
 :local (:port 47191)
 :max-parallel 10
 :auto (:merge "ai" :rounds {bb.ROUNDS} :parallel {len(ISSUES)}
        :agents ({" ".join(f'"{a}"' for a in bb.KIAI_AGENTS)}))
 :agents (:claude (:permissions "allow" :mode "acceptEdits")
          :local (:permissions "allow")){effort()})
""")
    with open(os.path.join(repo, ".git", "info", "exclude"), "a", encoding="utf-8") as f:
        f.write(".kiai/\n")
    env = dict(os.environ, KIAI_HOME=home, CLAUDE_CODE_EXECUTABLE=bb.claude_bin(), ANTHROPIC_MODEL=bb.MODEL)
    kiai_bin = os.environ.get("KIAI", os.path.join(HERE, "..", "..", "bin", "kiai"))

    def k(*args, check=True):
        return bb.sh([kiai_bin, *args], repo, check=check, env=env, timeout=600)

    def groups():
        rows = bb.process_table()
        kernel = {pid for pid, _, cmd in rows if "kiai-kernel-serve" in cmd and repo in cmd}
        server = set()
        pidf = os.path.join(home, "run", "llama-server.pid")
        if os.path.exists(pidf):
            try:
                server = {int(open(pidf).read().strip())}
            except ValueError:
                pass
        return {"kernel_and_agents": kernel, "local_model": server}

    sampler = bb.Sampler(log, groups)
    sampler.start()
    # The issues, as a person files them: into the project memory (there
    # is no GitHub here).  Filing them is not counted as an action: the
    # other side gets them filed too.
    names = {}
    for path in ISSUES:
        text = bb.issue_text(path)
        title = text.splitlines()[0].lstrip("# ").strip()
        body = text.split("\n", 1)[1].strip() if "\n" in text else ""
        rec = json.loads(k("call", "memory.add", json.dumps(
            {"kind": "issue", "title": title, "body": f"{body}\n\n{NO_LOOKUP}"})).stdout)
        names[rec["id"]] = bb.issue_name(path)
    log.action("all", "kiai auto --agent claude")
    started = json.loads(k("call", "auto.issues", json.dumps({"agent": "claude"})).stdout)
    runs = {r["id"]: names.get(r["issue"], r["issue"]) for r in started}
    for r in started:
        log.event(runs[r["id"]], "run started", run=r["id"], ref=r["issue"])
    deadline = time.time() + 3 * 3600
    seen = {}
    while True:
        state = [r for r in json.loads(k("call", "auto.list").stdout) if r["id"] in runs]
        for r in state:
            key = (r["id"], r["status"], r.get("step"), r.get("round"))
            if seen.get(r["id"]) != key:
                seen[r["id"]] = key
                log.event(runs[r["id"]], f"run {r['status']} at {r.get('step')}, round {r.get('round')}")
        if all(r["status"] not in ("running", "queued") for r in state) or time.time() > deadline:
            break
        log.save()
        time.sleep(15)
    log.data["runs"] = state
    merged = {}
    for r in state:
        name = runs[r["id"]]
        if r["status"] == "done":
            merged[name] = True
            continue
        if r["status"] in ("running", "queued"):
            k("auto", "stop", r["id"], check=False)
        log.event(name, f"needs you: {r['log'][-1]['text'] if r.get('log') else r['status']}")
        if not r.get("task"):
            merged[name] = False
            continue
        # A person takes over: the implementer's work, on its task branch.
        task = json.loads(k("call", "task.get", json.dumps({"id": r["task"]})).stdout)
        log.action(name, "run the tests")
        ok, _ = bb.tests_pass(task["worktree"]) if os.path.isdir(task.get("worktree", "")) else (False, "")
        if not ok:
            log.event(name, "not merged: the tests fail")
            merged[name] = False
            continue
        merged[name] = bb.merge(log, repo, name, None, branch=task["branch"])
    # The journal of the batch, which the model on this computer writes.
    for _ in range(40):
        js = json.loads(k("call", "journal.list").stdout)
        if js and js[-1]["status"] != "writing":
            break
        time.sleep(5)
    log.data["journal"] = js[-1] if js else None
    memory = json.loads(k("call", "memory.list", json.dumps({"kind": "issue"})).stdout)
    log.data["issues_after"] = [{key: m.get(key) for key in ("id", "title", "status")} for m in memory]
    tasks = json.loads(k("call", "state").stdout).get("tasks", [])
    log.data["tasks"] = [{key: t.get(key) for key in ("id", "agent", "role", "status", "tokens", "usage",
                                                       "elapsed", "check", "title", "created", "finished", "group")}
                         for t in tasks]
    sampler.stop.set()
    sampler.join()
    log.data["seconds"] = log.now()
    log.data["merged"] = merged
    log.save()
    k("stop", check=False)
    print(json.dumps({"seconds": log.data["seconds"], "merged": merged}))


# The hidden tests

def score(repo, venv=None):
    """The hidden tests on the sqlparse of REPO, with the project's own
    tests as they were at the base: what passes, and what broke."""
    python = os.path.join(venv, "bin", "python") if venv else "python3"
    scratch = repo.rstrip("/") + "-score"
    shutil.rmtree(scratch, ignore_errors=True)
    os.makedirs(scratch)
    shutil.copytree(os.path.join(repo, "sqlparse"), os.path.join(scratch, "sqlparse"))
    base = os.path.join(os.path.dirname(repo.rstrip("/")), "base")
    shutil.copytree(os.path.join(base, "tests"), os.path.join(scratch, "tests"))
    for f in ("pyproject.toml",):
        if os.path.exists(os.path.join(base, f)):
            shutil.copy(os.path.join(base, f), scratch)
    os.makedirs(os.path.join(scratch, "_hidden"))
    per, passed, total = {}, 0, 0
    for path in sorted(glob.glob(os.path.join(HERE, "hidden", "test_*.py"))):
        shutil.copy(path, os.path.join(scratch, "_hidden"))
        name = os.path.basename(path)[5:-3]
        p = bb.sh([python, "-m", "pytest", "-q", "-p", "no:cacheprovider", os.path.join("_hidden", os.path.basename(path))],
                  scratch, check=False, timeout=300)
        tail = (p.stdout + p.stderr).strip().splitlines()[-1] if (p.stdout + p.stderr).strip() else ""
        n_pass = int(m.group(1)) if (m := re.search(r"(\d+) passed", tail)) else 0
        n_fail = sum(int(x) for x in re.findall(r"(\d+) (?:failed|error)", tail))
        per[name] = {"passed": n_pass, "failed": n_fail}
        passed += n_pass
        total += n_pass + n_fail
    own = bb.sh([python, "-m", "pytest", "-q", "-p", "no:cacheprovider", "tests"], scratch, check=False, timeout=600)
    tail = (own.stdout + own.stderr).strip().splitlines()[-1]
    return {"issues_done": sum(1 for v in per.values() if v["failed"] == 0 and v["passed"] > 0),
            "issues": len(per), "hidden_passed": passed, "hidden_total": total, "per_issue": per,
            "own_tests": tail,
            "own_failed": sum(int(x) for x in re.findall(r"(\d+) (?:failed|error)", tail))}


def report(out):
    venv = os.path.join(out, "venv")
    res = {}
    for side in ("vscode", "kiai"):
        p = os.path.join(out, f"{side}.json")
        if not os.path.exists(p):
            continue
        with open(p, encoding="utf-8") as f:
            d = json.load(f)
        runs = d["agent_runs"]
        tasks = d.get("tasks", [])
        mem = d["memory"]
        done = {}
        for e in d["events"]:
            if e["what"] == "merged" or e["what"].startswith("run done at done"):
                done.setdefault(e["issue"], e["t"])
        per_agent = {}
        for t in tasks:
            a = per_agent.setdefault(t.get("agent") or "?", {"tasks": 0, "tokens": 0, "roles": {}})
            a["tasks"] += 1
            a["tokens"] += t.get("tokens") or 0
            a["roles"][t.get("role") or "-"] = a["roles"].get(t.get("role") or "-", 0) + 1
        cloud = [t for t in tasks if t.get("agent") == "claude"]
        res[side] = {
            "finished": "seconds" in d,
            "minutes": round(d.get("seconds", 0) / 60, 1),
            "last_merge_minutes": round(max(done.values()) / 60, 1) if done else None,
            "actions": len(d["actions"]),
            "actions_by_kind": bb._count(a["what"] for a in d["actions"]),
            "calls": bb._calls(d["actions"]),
            "merged": sum(1 for v in d.get("merged", {}).values() if v),
            "done_minutes": {k: round(v / 60, 1) for k, v in sorted(done.items())},
            "claude_runs": len(runs) + len(cloud),
            "claude_tokens": sum(r["tokens"] for r in runs) + sum(t.get("tokens") or 0 for t in cloud),
            "cost": round(sum(r["cost"] or 0 for r in runs)
                          + sum(((t.get("usage") or {}).get("cost") or {}).get("amount", 0) or 0 for t in cloud), 2),
            "agents": per_agent,
            # The most rounds of fixes a run went through: its :round
            # starts again when a remix's work is kept.
            "rounds": {r["id"]: max([int(m.group(1)) for e in r.get("log", [])
                                     if (m := re.search(r"fixing, round (\d+)", e.get("text", "")))] or [0])
                       for r in d.get("runs", [])},
            "joined": sum(1 for r in d.get("runs", []) for e in r.get("log", [])
                          if e.get("text", "").startswith("Kept the lines that")),
            "resolved": sum(1 for r in d.get("runs", []) for e in r.get("log", [])
                            if e.get("text", "").startswith("The work conflicts with")),
            "follow_ups": [i for i in d.get("issues_after", []) if i["title"].startswith("Follow-ups from")],
            "memory_peak_mb": {k: max((m.get(k, 0) for m in mem), default=0) for k in (mem[0] if mem else {})
                               if k != "t"},
            "score": score(os.path.join(out, side), venv),
        }
    print(json.dumps(res, indent=1, ensure_ascii=False))


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] not in ("setup", "vscode", "kiai", "score", "report"):
        sys.exit(__doc__)
    cmd, arg = sys.argv[1], os.path.abspath(sys.argv[2])
    if cmd == "score":
        print(json.dumps(score(arg, os.path.join(os.path.dirname(arg), "venv")), indent=1))
    else:
        globals()[cmd](arg)
