// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

import * as assert from "node:assert/strict";
import { EventEmitter } from "node:events";
import * as fs from "node:fs";
import * as path from "node:path";
import { after, before, test } from "node:test";
import {
  ChildLike,
  errorMessage,
  gitToplevel,
  Kiai,
  KiaiError,
  KiaiEvent,
  parseWatchLine,
  quoteForCmd,
  resolveProgram,
  spawnPlan,
} from "../kiai";
import { Fake, makeFake, until } from "./fake";

test("errorMessage takes what kiai said after its name", () => {
  assert.equal(errorMessage("Loading x...\nkiai: no task t9\n", 1), "no task t9");
  assert.equal(errorMessage("kiai: first\nkiai: second\nnoise\n", 1), "second");
  assert.equal(errorMessage("something else\n", 2), "something else");
  assert.equal(errorMessage("", 3), "kiai exited with code 3");
});

test("resolveProgram: a path is used as it is, a name is looked up", () => {
  const files = new Set(["/opt/bin/kiai", "/Applications/kiAI Emacs.app/Contents/MacOS/bin/kiai"]);
  const e = { platform: "darwin" as const, env: { PATH: "/usr/bin:/opt/bin" }, home: "/home/u", exists: (f: string) => files.has(f) };
  assert.equal(resolveProgram("kiai", e), "/opt/bin/kiai");
  assert.equal(resolveProgram("", e), "/opt/bin/kiai");
  assert.equal(resolveProgram("/x/y/kiai", e), "/x/y/kiai");
  assert.equal(resolveProgram("~/bin/kiai", e), "/home/u/bin/kiai");
  // Not on PATH: on macOS, the one in the app.
  assert.equal(resolveProgram("kiai", { ...e, env: { PATH: "/usr/bin" } }), "/Applications/kiAI Emacs.app/Contents/MacOS/bin/kiai");
  assert.equal(resolveProgram("kiai", { ...e, platform: "linux", env: { PATH: "/usr/bin" } }), null);
  assert.equal(resolveProgram("other", { ...e, env: { PATH: "/usr/bin" } }), null);
});

test("resolveProgram on MS-Windows tries the extensions of PATHEXT", () => {
  const files = new Set(["C:\\kiai\\bin\\kiai.cmd"]);
  const e = {
    platform: "win32" as const,
    env: { Path: "C:\\Windows;C:\\kiai\\bin", PATHEXT: ".EXE;.CMD" },
    home: "C:\\Users\\u",
    exists: (f: string) => files.has(f),
  };
  assert.equal(resolveProgram("kiai", e), "C:\\kiai\\bin\\kiai.cmd");
});

test("spawnPlan runs a .cmd through cmd.exe, and anything else directly", () => {
  assert.deepEqual(spawnPlan("/bin/kiai", ["call", "state"], "darwin", {}), {
    command: "/bin/kiai",
    args: ["call", "state"],
    verbatim: false,
  });
  const p = spawnPlan("C:\\k\\kiai.cmd", ["call", "state"], "win32", { ComSpec: "C:\\cmd.exe" });
  assert.equal(p.command, "C:\\cmd.exe");
  assert.equal(p.verbatim, true);
  assert.deepEqual(p.args.slice(0, 3), ["/d", "/s", "/c"]);
  assert.match(p.args[3] ?? "", /kiai\.cmd/);
  assert.equal(quoteForCmd("a b", false), '^"a^ b^"');
});

test("parseWatchLine tells events from text", () => {
  assert.deepEqual(parseWatchLine('{"type":"task","task":{"id":"t1"}}'), {
    kind: "event",
    event: { type: "task", task: { id: "t1" } },
  });
  // The whole notification is read as its params.
  assert.deepEqual(parseWatchLine('{"jsonrpc":"2.0","method":"event","params":{"type":"auto"}}'), {
    kind: "event",
    event: { type: "auto" },
  });
  assert.deepEqual(parseWatchLine("subscribed to /repo"), { kind: "ignore" });
  assert.deepEqual(parseWatchLine(""), { kind: "ignore" });
  assert.deepEqual(parseWatchLine('{"subscribed":"/repo"}'), { kind: "ignore" });
  assert.deepEqual(parseWatchLine("[t1] status → running"), { kind: "text" });
  assert.deepEqual(parseWatchLine("{broken"), { kind: "text" });
});

test("gitToplevel finds the nearest directory with .git, running nothing", () => {
  const has = (f: string) => f === "/a/b/.git";
  assert.equal(gitToplevel("/a/b/c/d", has), "/a/b");
  assert.equal(gitToplevel("/a/b", has), "/a/b");
  assert.equal(gitToplevel("/a", has), null);
});

// The real wrapper, against a script that stands in for kiai.

let fake: Fake;
let kiai: Kiai;
before(() => {
  fake = makeFake();
  kiai = new Kiai({ program: () => fake.program, cwd: fake.dir });
});
after(() => fake.remove());

test("call runs `kiai call METHOD JSON' in the folder and reads the JSON", async () => {
  const state = (await kiai.call("state")) as { branch: string };
  assert.equal(state.branch, "main");
  const made = (await kiai.call("memory.add", { kind: "issue", title: 'Quotes " and 日本語', body: "" })) as { id: string; title: string };
  assert.equal(made.id, "I9");
  assert.equal(made.title, 'Quotes " and 日本語');
  const calls = fake.calls();
  assert.deepEqual(calls[0], ["call", "state"]);
  assert.deepEqual(calls[1], ["call", "memory.add", '{"kind":"issue","title":"Quotes \\" and 日本語","body":""}']);
});

test("an error exit gives what kiai said, not the noise before it", async () => {
  await assert.rejects(kiai.call("nope"), (e: unknown) => {
    assert.ok(e instanceof KiaiError);
    assert.equal(e.kind, "exit");
    assert.equal(e.code, 1);
    assert.equal(e.message, "unknown method `nope'");
    return true;
  });
  await assert.rejects(kiai.text(["frobnicate"]), /unknown command `frobnicate'/);
});

test("output that is not JSON is an error", async () => {
  await assert.rejects(kiai.call("garbage"), (e: unknown) => {
    assert.ok(e instanceof KiaiError);
    assert.equal(e.kind, "json");
    assert.match(e.message, /did not print JSON: this is not JSON/);
    return true;
  });
});

test("text gives the output without the newlines at its end", async () => {
  assert.equal(await kiai.text(["stats"]), "Agents\n  claude  3 tasks");
});

test("a command that does not answer is ended", async () => {
  await assert.rejects(kiai.call("slow", undefined, { timeoutMs: 300 }), (e: unknown) => {
    assert.ok(e instanceof KiaiError);
    assert.equal(e.kind, "timeout");
    return true;
  });
});

test("a program that is nowhere is an error, at the call", async () => {
  const none = new Kiai({ program: () => null, cwd: fake.dir });
  await assert.rejects(none.call("state"), (e: unknown) => e instanceof KiaiError && e.kind === "not-found");
  const missing = new Kiai({ program: () => "/nonexistent/kiai", cwd: fake.dir });
  await assert.rejects(missing.call("state"), (e: unknown) => e instanceof KiaiError && e.kind === "spawn");
});

test("hasBoard reads the help: the short one, and the one of every command", async () => {
  // An older kiai: no board in its help, which `help all' prints too.
  assert.equal(await kiai.hasBoard(), false);
  assert.deepEqual(fake.calls().slice(-2), [["help"], ["help", "all"]]);
  fake.write("help.txt", "WHERE\n  kiai board                       the board of the project, in this terminal (-g: in a window)\n");
  const other = new Kiai({ program: () => fake.program, cwd: fake.dir });
  assert.equal(await other.hasBoard(), true);
  // Only in the long help.
  fake.write("help.txt", "EVERY DAY\n  kiai auto\n");
  fake.write("help-all.txt", "USAGE\n  kiai board [-g]                     the board of the project\n");
  const third = new Kiai({ program: () => fake.program, cwd: fake.dir });
  assert.equal(await third.hasBoard(), true);
});

test("watch gives the events of `kiai watch --json'", async () => {
  fake.write("watch.txt", '{"type":"subscribed","workspace":"/repo"}\n{"type":"task","task":{"id":"t1","status":"done"}}\n');
  const events: KiaiEvent[] = [];
  let unsupported = 0;
  const w = kiai.watch({ onEvent: (e) => events.push(e), onUnsupported: () => unsupported++, onExit: () => undefined });
  await until(() => events.length === 2, 5000, "the first event");
  fake.append("watch.txt", '{"type":"entry","task":"t1","entry":{"kind":"agent","text":"Hi"}}\n');
  await until(() => events.length === 3, 5000, "the second event");
  w.dispose();
  assert.deepEqual(events.map((e) => e.type), ["subscribed", "task", "entry"]);
  assert.equal(unsupported, 0);
  assert.deepEqual(fake.calls().at(-1), ["watch", "--json"]);
});

test("a watch that prints text is not supported, and still says when the kernel stops", async () => {
  fake.write("watch.txt", "subscribed to /repo\n[t1] status → running\n[t1]   agent Hello\n");
  const lines: string[] = [];
  const events: KiaiEvent[] = [];
  const exits: (KiaiError | null)[] = [];
  kiai.watch({ onEvent: (e) => events.push(e), onUnsupported: (l) => lines.push(l), onExit: (e) => exits.push(e) });
  await until(() => lines.length > 0, 5000, "the text line");
  assert.deepEqual(lines, ["[t1] status → running"]);
  assert.equal(events.length, 0);
  assert.equal(exits.length, 0);
  fake.write("watch.stop", "1");
  await until(() => exits.length > 0, 5000, "the end of the watch");
  assert.equal(exits[0]?.message, "the kernel closed the connection");
  fake.write("watch.txt", "");
  fs.rmSync(path.join(fake.dir, "watch.stop"));
});

test("after a line of text no event is taken, though some lines are JSON", async () => {
  // What a kiai without --json prints: the events it has no words for as JSON.
  fake.write("watch.txt", 'subscribed to /repo\n{"type":"claims","claims":[]}\n');
  const seen: string[] = [];
  const w = kiai.watch({
    onEvent: (e) => seen.push(`event ${e.type}`),
    onUnsupported: () => seen.push("unsupported"),
    onExit: () => undefined,
  });
  await until(() => seen.length === 1, 5000, "the event");
  fake.append("watch.txt", '[t1] status → done\n{"type":"permissions","permissions":[]}\n[t1] status → running\n');
  await until(() => seen.length >= 2, 5000, "the text line");
  await new Promise((r) => setTimeout(r, 150));
  w.dispose();
  assert.deepEqual(seen, ["event claims", "unsupported"]);
  fake.write("watch.txt", "");
});

// With a spawn of the test's own.

class FakeChild extends EventEmitter {
  stdout = new EventEmitter();
  stderr = new EventEmitter();
  killed = false;
  kill(): void {
    this.killed = true;
  }
}

test("commands run one at a time, in order", async () => {
  const children: FakeChild[] = [];
  const k = new Kiai({
    program: () => "kiai",
    cwd: "/repo",
    spawn: (_c, _a, _o): ChildLike => {
      const c = new FakeChild();
      children.push(c);
      return c as unknown as ChildLike;
    },
  });
  const a = k.call("state");
  const b = k.call("auto.list");
  await new Promise((r) => setTimeout(r, 20));
  assert.equal(children.length, 1);
  children[0]?.stdout.emit("data", '{"a":');
  children[0]?.stdout.emit("data", "1}");
  children[0]?.emit("close", 0);
  assert.deepEqual(await a, { a: 1 });
  await until(() => children.length === 2, 1000, "the second command");
  children[1]?.stderr.emit("data", "kiai: no\n");
  children[1]?.emit("close", 1);
  await assert.rejects(b, /^KiaiError: no$/);
});

test("the spawn gets the program, the arguments and the folder", async () => {
  const seen: { command: string; args: string[]; cwd?: string }[] = [];
  const k = new Kiai({
    program: () => "/bin/kiai",
    cwd: "/repo",
    platform: "linux",
    spawn: (command, args, o): ChildLike => {
      seen.push({ command, args, cwd: o.cwd });
      const c = new FakeChild();
      queueMicrotask(() => {
        c.stdout.emit("data", "[]");
        c.emit("close", 0);
      });
      return c as unknown as ChildLike;
    },
  });
  await k.call("memory.list", { kind: "issue" });
  assert.deepEqual(seen, [{ command: "/bin/kiai", args: ["call", "memory.list", '{"kind":"issue"}'], cwd: "/repo" }]);
});
