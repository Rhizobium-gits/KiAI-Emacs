// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

// A stand-in for the `kiai' program, for the tests: a script that prints
// canned JSON.  What it answers is in files of its directory, which a
// test may change while it runs.

import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";

const script = String.raw`#!/usr/bin/env node
const fs = require("fs");
const path = require("path");
const dir = __dirname;
const args = process.argv.slice(2);
const read = (name, fallback) => {
  try { return fs.readFileSync(path.join(dir, name), "utf8"); } catch { return fallback; }
};
fs.appendFileSync(path.join(dir, "calls.log"), JSON.stringify({ args, cwd: process.cwd() }) + "\n");
const die = (text) => { process.stderr.write("Loading something...\nkiai: " + text + "\n"); process.exit(1); };
const cmd = args[0];
if (cmd === "call") {
  const method = args[1];
  if (read("down", "") !== "") die(read("down", "").trim());
  switch (method) {
    case "state": process.stdout.write(read("state.json", "{}")); break;
    case "auto.list": process.stdout.write(read("runs.json", "[]")); break;
    case "memory.list": process.stdout.write(read("issues.json", "[]")); break;
    case "memory.add": {
      const p = JSON.parse(args[2]);
      process.stdout.write(JSON.stringify({ id: "I9", kind: p.kind, title: p.title, status: "open", body: p.body }));
      break;
    }
    case "task.transcript":
      process.stdout.write(JSON.stringify([{ i: 0, kind: "user", text: "Do it", ts: "2026-01-02T03:04:05+09:00" }]));
      break;
    case "permission.respond": case "task.send": case "task.cancel": case "task.delete": case "auto.stop":
      process.stdout.write('{"ok":true}'); break;
    case "task.create": {
      const p = JSON.parse(args[2]);
      process.stdout.write(JSON.stringify({ id: "t7", title: p.prompt, status: "queued", agent: p.agent, role: "" }));
      break;
    }
    case "auto.issues": process.stdout.write(JSON.stringify([{ id: "a2", status: "running", issue: "I2", title: "Second" }])); break;
    case "auto.start": process.stdout.write(JSON.stringify({ id: "a3", status: "running", issue: "", title: "A goal" })); break;
    case "task.diff": process.stdout.write(JSON.stringify({ diff: "diff --git a/x b/x\n+new\n", stat: {} })); break;
    case "task.adopt": process.stdout.write('{"commit":"abc1234"}'); break;
    case "lesson.add": process.stdout.write('{"id":"L1","title":"Run the tests"}'); break;
    case "lesson.list": process.stdout.write('{"own":[{"id":"Y1","text":"Be brief"}],"project":[]}'); break;
    case "garbage": process.stdout.write("this is not JSON\n"); break;
    case "slow": setTimeout(() => process.stdout.write("{}"), 5000); break;
    default: die("unknown method ` + "`" + String.raw`" + method + "'");
  }
} else if (cmd === "watch") {
  let sent = 0;
  const tick = () => {
    if (fs.existsSync(path.join(dir, "watch.stop"))) die("the kernel closed the connection");
    const lines = read("watch.txt", "").split("\n").filter((l) => l.length > 0);
    while (sent < lines.length) process.stdout.write(lines[sent++] + "\n");
  };
  tick();
  setInterval(tick, 20);
} else if (cmd === "help") {
  process.stdout.write(read("help.txt", "USAGE\n  kiai watch    stream kernel events\n"));
} else if (cmd === "stats") {
  process.stdout.write("Agents\n  claude  3 tasks\n\n");
} else if (cmd === "doctor") {
  process.stdout.write("kiai 0.6.0\n  ok  git      git version 2\n");
} else if (cmd === "stop") {
  process.stdout.write("stopped\n");
} else {
  die("unknown command ` + "`" + String.raw`" + cmd + "' (see ` + "`" + String.raw`kiai help')");
}
`;

export interface Fake {
  /** The directory of the script and of the files it answers from. */
  dir: string;
  /** The program to run. */
  program: string;
  write(name: string, content: string): void;
  append(name: string, content: string): void;
  /** The arguments of each run so far. */
  calls(): string[][];
  remove(): void;
}

export const sampleState = {
  workspace: "/repo",
  name: "repo",
  branch: "main",
  tasks: [
    { id: "t1", title: "Add a parser", status: "running", agent: "claude", role: "implementer", parent: "", summary: "" },
    { id: "t2", title: "Check the parser", status: "needs_you", agent: "codex", role: "verifier", parent: "t1", summary: "" },
    { id: "t3", title: "Old work", status: "done", agent: "local", role: "", parent: "", summary: "It is done." },
  ],
  permissions: [
    {
      id: "p1",
      task: "t2",
      title: "Run npm test",
      detail: '{"command":"npm test"}',
      options: [
        { optionId: "allow", name: "Allow", kind: "allow_once" },
        { optionId: "reject", name: "Reject", kind: "reject_once" },
      ],
      created: "2026-01-02T03:04:05+09:00",
    },
  ],
  autos: [
    {
      id: "a1",
      title: "Parse dates",
      status: "running",
      step: "check",
      round: 1,
      rounds: 3,
      issue: "I1",
      pr: "",
      task: "t1",
      log: [
        { ts: "2026-01-02T03:04:05+09:00", text: "Implementing: claude" },
        { ts: "2026-01-02T03:14:05+09:00", text: "Checking: codex" },
      ],
    },
  ],
  agents: [
    { name: "claude", label: "Claude", color: "#d97757", available: true, local: false, note: "" },
    { name: "codex", label: "Codex", color: "#e8e8e8", available: false, local: false, note: "Install the Codex CLI" },
  ],
  config_errors: [],
};

export const sampleIssues = [
  { id: "I2", kind: "issue", title: "Second", status: "open", tags: ["bug"], created: "2026-01-02T00:00:00+09:00", excerpt: "Two" },
  { id: "I1", kind: "issue", title: "First", status: "todo", tags: [], created: "2026-01-01T00:00:00+09:00", excerpt: "One" },
  { id: "I3", kind: "issue", title: "Closed", status: "Resolved", tags: [], created: "2026-01-03T00:00:00+09:00", excerpt: "" },
];

/** Make a fake `kiai' in a new directory, with the sample state. */
export function makeFake(): Fake {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "kiai-fake-"));
  const file = path.join(dir, "kiai.js");
  fs.writeFileSync(file, script, { mode: 0o755 });
  let program = file;
  if (process.platform === "win32") {
    program = path.join(dir, "kiai.cmd");
    fs.writeFileSync(program, `@echo off\r\n"${process.execPath}" "${file}" %*\r\n`);
  }
  const fake: Fake = {
    dir,
    program,
    write: (name, content) => fs.writeFileSync(path.join(dir, name), content),
    append: (name, content) => fs.appendFileSync(path.join(dir, name), content),
    calls: () => {
      try {
        return fs
          .readFileSync(path.join(dir, "calls.log"), "utf8")
          .split("\n")
          .filter((l) => l.length > 0)
          .map((l) => (JSON.parse(l) as { args: string[] }).args);
      } catch {
        return [];
      }
    },
    remove: () => fs.rmSync(dir, { recursive: true, force: true }),
  };
  fake.write("state.json", JSON.stringify(sampleState));
  fake.write("issues.json", JSON.stringify(sampleIssues));
  return fake;
}

/** Wait until COND holds, or fail after MS milliseconds. */
export async function until(cond: () => boolean, ms = 5000, what = "the condition"): Promise<void> {
  const end = Date.now() + ms;
  while (!cond()) {
    if (Date.now() > end) {
      throw new Error(`timed out waiting for ${what}`);
    }
    await new Promise((r) => setTimeout(r, 15));
  }
}
