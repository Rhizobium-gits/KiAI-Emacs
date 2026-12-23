#!/usr/bin/env python3
"""bench-backlog: six issues of one project, done in VS Code and in kiAI.

Both sides get the same AI: the claude program that the Claude Code
extension of VS Code runs, with the same model.  What differs is what
is around it.

  vscode  How a developer gets six issues done in VS Code with the
          Claude Code extension: six sessions at once, each in a git
          worktree of its own.  When a session ends, the developer runs
          the tests and sends the failures back (three rounds at most),
          then merges the change; when it conflicts, Claude resolves it
          (the extension's "Resolve Merge Conflicts").  The developer
          answers at once and does not read the code: this side waits
          for no one, which favours it.
  kiai    `kiai auto ISSUE --agent claude' for each issue: kiAI runs
          the tests, has the work checked (by Codex first) while the
          model on this computer judges it, sends it back when either
          finds problems, while the model on this computer tries plan
          B on a copy (from the second time, Codex may), and merges it;
          when other work was merged first and conflicts, the model on
          this computer resolves it (else the implementer), and the
          merge is checked again.  A run that stops for a person is
          then merged as on the other side.  Six at a time, as the
          sessions on the other side.

Each side counts the developer's actions (prompts, merges, test runs),
the time until the last issue is merged, the tokens and the cost the
claude program reports, and the memory of its processes.  The hidden
tests in hidden/ then say which issues are really done.

  run.py setup OUT     the project at OUT/base, one commit
  run.py vscode OUT    the VS Code side, in OUT/vscode
  run.py kiai OUT      the kiAI side, in OUT/kiai
  run.py score REPO    the hidden tests on the checkout REPO
  run.py report OUT    the results of both sides, as JSON, with the
                       crashes probe.py finds in each

Environment: CLAUDE_BIN (default: the newest claude of the VS Code
extension), BENCH_MODEL (default: opus), KIAI (default: bin/kiai of
this checkout), BENCH_KIAI_AGENTS (the agents kiai auto may use;
default: claude,codex,local).
"""
import glob
import importlib.util
import io
import json
import os
import shutil
import subprocess
import sys
import threading
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ISSUES = sorted(glob.glob(os.path.join(HERE, "issues", "*.md")))
TEST = "python3 -m unittest -q"
TAIL = ("Make the change in small, tested steps: add or update tests, and run them (`python3 -m unittest`) "
        "before you finish. Do not commit: the change is reviewed and merged afterwards.")
RESOLVE = ("Resolve the merge conflicts in this checkout (`git status` lists them), keeping what both sides "
           "do, then run the tests (`python3 -m unittest`). Do not commit.")
ROUNDS = 3
# The agents kiai auto may use; without "local", the checks are Codex's or Claude's.
KIAI_AGENTS = os.environ.get("BENCH_KIAI_AGENTS", "claude,codex,local").split(",")


def claude_bin():
    b = os.environ.get("CLAUDE_BIN")
    if b:
        return b
    found = sorted(glob.glob(os.path.expanduser(
        "~/.vscode/extensions/anthropic.claude-code-*/resources/native-binary/claude")))
    if not found:
        sys.exit("no claude: set CLAUDE_BIN")
    return found[-1]


MODEL = os.environ.get("BENCH_MODEL", "opus")


def sh(args, cwd, check=True, env=None, timeout=None):
    p = subprocess.run(args, cwd=cwd, capture_output=True, text=True, env=env, timeout=timeout)
    if check and p.returncode != 0:
        raise RuntimeError(f"{args} in {cwd}: {p.stderr}{p.stdout}")
    return p


def git(cwd, *args, check=True):
    return sh(["git", *args], cwd, check=check)


def tests_pass(cwd):
    p = sh(["sh", "-c", TEST], cwd, check=False, timeout=600)
    return p.returncode == 0, (p.stdout + p.stderr)[-3000:]


def issue_text(path):
    with open(path, encoding="utf-8") as f:
        return f.read().strip()


def issue_name(path):
    return os.path.splitext(os.path.basename(path))[0]


class Log:
    """What one side did: the developer's actions, events and memory."""

    def __init__(self, path):
        self.path, self.t0, self.lock = path, time.time(), threading.Lock()
        self.data = {"actions": [], "events": [], "memory": [], "agent_runs": []}

    def now(self):
        return round(time.time() - self.t0, 1)

    def action(self, issue, what):
        with self.lock:
            self.data["actions"].append({"t": self.now(), "issue": issue, "what": what})
        print(f"[{self.now():7.1f}s] {issue}: {what}", flush=True)

    def event(self, issue, what, **kw):
        with self.lock:
            self.data["events"].append({"t": self.now(), "issue": issue, "what": what, **kw})
        print(f"[{self.now():7.1f}s] {issue}: {what}", flush=True)

    def save(self):
        with self.lock:
            # Keys that start with _ are the driver's own (a set of pids).
            with open(self.path, "w", encoding="utf-8") as f:
                json.dump({k: v for k, v in self.data.items() if not k.startswith("_")},
                          f, indent=1, ensure_ascii=False)


# Memory: the sum of the footprints of a set of processes, as Activity
# Monitor's Memory column shows them.

def process_table():
    out = sh(["ps", "-axo", "pid=,ppid=,command="], "/").stdout
    rows = []
    for line in out.splitlines():
        parts = line.split(None, 2)
        if len(parts) >= 2:
            rows.append((int(parts[0]), int(parts[1]), parts[2] if len(parts) > 2 else ""))
    return rows


def descendants(roots, rows):
    kids = {}
    for pid, ppid, _ in rows:
        kids.setdefault(ppid, []).append(pid)
    seen, todo = set(), list(roots)
    while todo:
        p = todo.pop()
        if p in seen:
            continue
        seen.add(p)
        todo.extend(kids.get(p, []))
    return seen


def footprint_mb(pids):
    if not pids:
        return 0.0
    out = sh(["/usr/bin/footprint", "-f", "bytes", "--noCategories", *map(str, sorted(pids))], "/",
             check=False).stdout
    total = 0
    for line in out.splitlines():
        line = line.strip()
        if line.startswith("phys_footprint:"):
            total += int(line.split()[1])
    return total / 1e6


class Sampler(threading.Thread):
    """Every 5 seconds, the memory of the processes ROOTS() gives, with
    their descendants; GROUPS() names parts of them."""

    def __init__(self, log, groups):
        super().__init__(daemon=True)
        self.log, self.groups, self.stop = log, groups, threading.Event()

    def run(self):
        while not self.stop.is_set():
            try:
                rows = process_table()
                sample = {"t": self.log.now()}
                for name, roots in self.groups().items():
                    sample[name] = round(footprint_mb(descendants(roots, rows) if roots else set()), 1)
                with self.log.lock:
                    self.log.data["memory"].append(sample)
            except Exception as e:  # a process that ended between the two reads
                print("sampler:", e, file=sys.stderr)
            self.stop.wait(5)


# The project

def setup(out):
    base = os.path.join(out, "base")
    if os.path.exists(base):
        sys.exit(f"{base} exists")
    shutil.copytree(os.path.join(HERE, "project"), base)
    git(base, "init", "-q", "-b", "main")
    for repo_args in (["config", "user.name", "bench"], ["config", "user.email", "bench@example.invalid"]):
        git(base, *repo_args)
    git(base, "add", "-A")
    git(base, "commit", "-q", "-m", "ledger: report and total")
    print(base)


def clone(out, side):
    repo = os.path.join(out, side)
    git(out, "clone", "-q", os.path.join(out, "base"), repo)
    git(repo, "config", "user.name", "bench")
    git(repo, "config", "user.email", "bench@example.invalid")
    git(repo, "remote", "remove", "origin")
    return repo


# The VS Code side

def claude(log, issue, cwd, prompt, resume=None):
    args = [claude_bin(), "-p", prompt, "--model", MODEL, "--permission-mode", "acceptEdits",
            "--allowedTools", "Bash", "--output-format", "json"]
    if resume:
        args += ["--resume", resume]
    started = time.time()
    proc = subprocess.Popen(args, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    with log.lock:
        log.data.setdefault("_procs", set()).add(proc.pid)
    out, err = proc.communicate()
    with log.lock:
        log.data["_procs"].discard(proc.pid)
    try:
        r = json.loads(out)
    except ValueError:
        r = {"is_error": True, "result": (out + err)[-2000:]}
    u = r.get("usage") or {}
    run = {"issue": issue, "seconds": round(time.time() - started, 1), "cost": r.get("total_cost_usd", 0),
           "tokens": sum(u.get(k, 0) or 0 for k in ("input_tokens", "output_tokens",
                                                     "cache_creation_input_tokens", "cache_read_input_tokens")),
           "turns": r.get("num_turns", 0), "error": bool(r.get("is_error")),
           "models": sorted((r.get("modelUsage") or {}).keys())}
    with log.lock:
        log.data["agent_runs"].append(run)
    return r


def vscode(out):
    repo = clone(out, "vscode")
    log = Log(os.path.join(out, "vscode.json"))
    log.data["claude"] = sh([claude_bin(), "--version"], "/").stdout.strip()
    log.data["model"] = MODEL
    wts = {}
    for path in ISSUES:
        name = issue_name(path)
        wts[name] = os.path.join(out, "vscode-wt", name)
        git(repo, "worktree", "add", "-q", "-b", name, wts[name], "main")
    sampler = Sampler(log, lambda: {"agents": set(log.data.get("_procs", set()))})
    sampler.start()
    ready, merged = [], {}
    cv = threading.Condition()

    def session(path):
        name, wt = issue_name(path), wts[issue_name(path)]
        log.action(name, "start a session with the issue")
        r = claude(log, name, wt, f"{issue_text(path)}\n\n{TAIL}")
        sid = r.get("session_id")
        ok = False
        for rnd in range(ROUNDS + 1):
            log.action(name, "run the tests")
            ok, report = tests_pass(wt)
            if ok or rnd == ROUNDS or not sid:
                break
            log.action(name, "send the failures back")
            r = claude(log, name, wt, f"The tests fail:\n\n{report}\n\nFix it.", resume=sid)
        log.event(name, "session ended", tests=ok)
        with cv:
            ready.append((name, ok))
            cv.notify()

    threads = [threading.Thread(target=session, args=(p,)) for p in ISSUES]
    for t in threads:
        t.start()
    done = 0
    while done < len(ISSUES):
        with cv:
            while not ready:
                cv.wait()
            name, ok = ready.pop(0)
        done += 1
        if not ok:
            log.event(name, "not merged: the tests still fail")
            merged[name] = False
            continue
        merged[name] = merge(log, repo, name, wts[name])
    for t in threads:
        t.join()
    sampler.stop.set()
    sampler.join()
    log.data["seconds"] = log.now()
    log.data["merged"] = merged
    log.data.pop("_procs", None)
    log.save()
    print(json.dumps({"seconds": log.data["seconds"], "merged": merged}))


def merge(log, repo, name, wt, branch=None):
    """Merge the work of NAME, in WT on BRANCH (NAME), into REPO as one
    commit, as a developer does.  Return whether it was merged."""
    log.action(name, "merge the change")
    if wt and git(wt, "status", "--porcelain").stdout.strip():
        git(wt, "add", "-A")
        git(wt, "commit", "-q", "-m", f"wip: {name}")
    r = git(repo, "merge", "--squash", branch or name, check=False)
    if r.returncode != 0:
        log.event(name, "the merge conflicts")
        log.action(name, "ask Claude to resolve the conflicts")
        claude(log, name, repo, RESOLVE)
        markers = sh(["git", "grep", "-n", "-e", "^<<<<<<< ", "-e", "^>>>>>>> "], repo, check=False).stdout.strip()
        if markers:
            log.event(name, "not merged: conflict markers are left")
            git(repo, "reset", "-q", "--merge")
            return False
        git(repo, "add", "-A")
    elif not git(repo, "diff", "--cached", "--name-only").stdout.strip():
        log.event(name, "not merged: no changes")
        return False
    for rnd in range(ROUNDS + 1):
        log.action(name, "run the tests")
        ok, report = tests_pass(repo)
        if ok:
            break
        if rnd == ROUNDS:
            log.event(name, "not merged: the tests fail after the merge")
            git(repo, "reset", "-q", "--hard", "HEAD")
            return False
        log.action(name, "send the failures back")
        claude(log, name, repo, f"The tests fail after merging:\n\n{report}\n\nFix it. Do not commit.")
        git(repo, "add", "-A")
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", name)
    log.event(name, "merged")
    return True


# The kiAI side

def kiai(out):
    repo = clone(out, "kiai")
    log = Log(os.path.join(out, "kiai.json"))
    log.data["claude"] = sh([claude_bin(), "--version"], "/").stdout.strip()
    log.data["model"] = MODEL
    log.data["agents"] = KIAI_AGENTS
    home = os.path.join(out, "kiai-home")
    os.makedirs(home, exist_ok=True)
    for d in ("adapters", "models"):
        if not os.path.exists(os.path.join(home, d)):
            os.symlink(os.path.expanduser(f"~/.kiai/{d}"), os.path.join(home, d))
    os.makedirs(os.path.join(repo, ".kiai"), exist_ok=True)
    with open(os.path.join(repo, ".kiai", "config.eld"), "w", encoding="utf-8") as f:
        f.write(f"""(:test "{TEST}"
 :local (:port 47191)
 :max-parallel 6
 :auto (:merge "ai" :rounds {ROUNDS} :agents ({" ".join(f'"{a}"' for a in KIAI_AGENTS)}))
 :agents (:claude (:permissions "allow" :mode "acceptEdits")
          :local (:permissions "allow")))
""")
    with open(os.path.join(repo, ".git", "info", "exclude"), "a", encoding="utf-8") as f:
        f.write(".kiai/\n")
    env = dict(os.environ, KIAI_HOME=home, CLAUDE_CODE_EXECUTABLE=claude_bin(), ANTHROPIC_MODEL=MODEL)
    kiai_bin = os.environ.get("KIAI", os.path.join(HERE, "..", "..", "bin", "kiai"))

    def k(*args, check=True):
        return sh([kiai_bin, *args], repo, check=check, env=env, timeout=120)

    def groups():
        rows = process_table()
        kernel = {pid for pid, _, cmd in rows if "kiai-kernel-serve" in cmd and repo in cmd}
        server = set()
        pidf = os.path.join(home, "run", "llama-server.pid")
        if os.path.exists(pidf):
            try:
                server = {int(open(pidf).read().strip())}
            except ValueError:
                pass
        return {"kernel_and_agents": kernel, "local_model": server}

    sampler = Sampler(log, groups)
    sampler.start()
    runs = {}
    for path in ISSUES:
        name = issue_name(path)
        log.action(name, "kiai auto ISSUE --agent claude")
        line = k("auto", issue_text(path), "--agent", "claude").stdout.strip()
        runs[line.split()[0]] = name
        log.event(name, "run started", run=line.split()[0])
    deadline = time.time() + 3 * 3600
    seen = {}
    while True:
        state = json.loads(k("call", "auto.list").stdout)
        for r in state:
            key = (r["id"], r["status"], r.get("step"), r.get("round"))
            if seen.get(r["id"]) != key:
                seen[r["id"]] = key
                log.event(runs.get(r["id"], r["id"]), f"run {r['status']} at {r.get('step')}, round {r.get('round')}")
        if all(r["status"] != "running" for r in state) or time.time() > deadline:
            break
        log.save()
        time.sleep(15)
    log.data["runs"] = state
    merged = {}
    for r in state:
        name = runs.get(r["id"], r["id"])
        if r["status"] == "done":
            merged[name] = True
            continue
        if r["status"] == "running":
            k("auto", "stop", r["id"], check=False)
        # A person takes over: the implementer's work, on its task branch.
        task = json.loads(k("call", "task.get", json.dumps({"id": r["task"]})).stdout)
        log.event(name, f"needs you: {r['log'][-1]['text'] if r.get('log') else r['status']}")
        log.action(name, "run the tests")
        ok, _ = tests_pass(task["worktree"]) if os.path.isdir(task.get("worktree", "")) else (False, "")
        if not ok:
            log.event(name, "not merged: the tests fail")
            merged[name] = False
            continue
        merged[name] = merge(log, repo, name, None, branch=task["branch"])
    tasks = json.loads(k("call", "state").stdout).get("tasks", [])
    log.data["tasks"] = [{key: t.get(key) for key in ("id", "agent", "role", "status", "tokens", "usage",
                                                       "elapsed", "check", "title", "created", "finished")}
                         for t in tasks]
    sampler.stop.set()
    sampler.join()
    log.data["seconds"] = log.now()
    log.data["merged"] = merged
    log.save()
    k("stop", check=False)
    print(json.dumps({"seconds": log.data["seconds"], "merged": merged}))


# The hidden tests

def score(repo):
    """{issue class: [tests failed]}, and the counts of tests."""
    os.environ["LEDGER_REPO"] = os.path.abspath(repo)
    spec = importlib.util.spec_from_file_location("test_hidden", os.path.join(HERE, "hidden", "test_hidden.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    suite = unittest.defaultTestLoader.loadTestsFromModule(mod)
    # Running a suite empties it: the names first.
    classes = sorted({t.id().split(".")[-2] for t in _flatten(suite)})
    result = unittest.TextTestRunner(stream=io.StringIO(), verbosity=0).run(suite)
    failed = {}
    for test, _ in result.failures + result.errors:
        tid = test.id() if not hasattr(test, "test_case") else test.test_case.id()
        failed.setdefault(tid.split(".")[-2], set()).add(tid.split(".")[-1])
    per = {c: sorted(failed.get(c, ())) for c in classes}
    return {"issues_done": sum(1 for c in classes if c.startswith("Issue") and not per[c]),
            "before_kept": not per.get("Before"), "failed": per}


def _flatten(suite):
    for t in suite:
        if isinstance(t, unittest.TestSuite):
            yield from _flatten(t)
        else:
            yield t


def report(out):
    res = {}
    for side in ("vscode", "kiai"):
        p = os.path.join(out, f"{side}.json")
        if not os.path.exists(p):
            continue
        with open(p, encoding="utf-8") as f:
            d = json.load(f)
        runs = d["agent_runs"]
        tasks = d.get("tasks", [])
        cloud = [t for t in tasks if t.get("agent") == "claude"]
        mem = d["memory"]
        # When each issue was done: merged by kiAI, or by the developer.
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
        res[side] = {
            "finished": "seconds" in d,
            "minutes": round(d.get("seconds", max((e["t"] for e in d["events"]), default=0)) / 60, 1),
            "actions": len(d["actions"]),
            "actions_by_kind": _count(a["what"] for a in d["actions"]),
            "calls": _calls(d["actions"]),
            "merged": sum(1 for v in d.get("merged", {}).values() if v),
            "done_minutes": {k: round(v / 60, 1) for k, v in sorted(done.items())},
            "claude_runs": len(runs) + len(cloud),
            "tokens": sum(r["tokens"] for r in runs) + sum(t.get("tokens") or 0 for t in cloud),
            "cost": round(sum(r["cost"] or 0 for r in runs)
                          + sum(((t.get("usage") or {}).get("cost") or {}).get("amount", 0) or 0 for t in cloud), 2),
            "agents": per_agent,
            "memory_peak_mb": {k: max((m.get(k, 0) for m in mem), default=0) for k in (mem[0] if mem else {})
                               if k != "t"},
            "hidden": score(os.path.join(out, side)),
            "probe_crashes": _probe(os.path.join(out, side)),
        }
    print(json.dumps(res, indent=1, ensure_ascii=False))


def _calls(actions):
    """How many times the developer was needed after starting the work:
    actions within 2 seconds of each other are one call."""
    later = sorted(a["t"] for a in actions
                   if not a["what"].startswith(("start a session", "kiai auto")))
    return sum(1 for i, t in enumerate(later) if i == 0 or t - later[i - 1] > 2)


def _probe(repo):
    """The crashes of probe.py on REPO: (crashes, cases, names)."""
    out = sh([sys.executable, os.path.join(HERE, "probe.py"), repo], HERE, check=False).stdout
    names = [line.split()[1] for line in out.splitlines() if line.startswith("CRASH")]
    total = out.strip().splitlines()[-1].split()
    return {"crashes": int(total[1]), "cases": int(total[3]), "names": names}


def _count(xs):
    c = {}
    for x in xs:
        c[x] = c.get(x, 0) + 1
    return c


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] not in ("setup", "vscode", "kiai", "score", "report"):
        sys.exit(__doc__)
    cmd, arg = sys.argv[1], os.path.abspath(sys.argv[2])
    if cmd == "score":
        print(json.dumps(score(arg), indent=1))
    else:
        globals()[cmd](arg)
