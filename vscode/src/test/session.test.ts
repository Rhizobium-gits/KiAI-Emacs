// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as path from "node:path";
import { afterEach, beforeEach, test } from "node:test";
import { Kiai, KiaiError } from "../kiai";
import { Exec, Session } from "../session";
import { Fake, makeFake, sampleState, until } from "./fake";

let fake: Fake;
let session: Session;
const noGit: Exec = async () => ({ code: 1, stdout: "" });

function make(exec: Exec = noGit, source: "auto" | "memory" | "github" = "auto"): Session {
  return new Session({
    kiai: new Kiai({ program: () => fake.program, cwd: fake.dir }),
    exec,
    pollMs: 60,
    settleMs: 20,
    issueSource: () => source,
  });
}

const branch = (): string | undefined => session.state?.branch;
const stateCalls = (): number => fake.calls().filter((a) => a[0] === "call" && a[1] === "state").length;

beforeEach(() => {
  fake = makeFake();
  fake.write("watch.txt", "subscribed to /repo\n");
});
afterEach(() => {
  session?.dispose();
  fake.remove();
});

test("nothing is asked of kiai before the session is engaged", async () => {
  session = make();
  session.setVisible(true);
  await new Promise((r) => setTimeout(r, 500));
  assert.deepEqual(fake.calls(), []);
  assert.equal(session.state, undefined);
  assert.equal(session.mode, "idle");
});

test("engage reads the state and the open issues of the project memory", async () => {
  session = make();
  let changes = 0;
  session.onChange(() => changes++);
  await session.engage();
  assert.equal(session.state?.tasks.length, 3);
  assert.equal(session.state?.runs[0]?.id, "a1");
  assert.deepEqual(session.issues.map((i) => i.ref), ["I1", "I2"]);
  assert.equal(session.issuesFrom, "memory");
  assert.equal(session.error, undefined);
  assert.ok(changes >= 1);
  // The state has the runs: auto.list is not asked.
  assert.deepEqual(fake.calls().slice(0, 2), [
    ["call", "state"],
    ["call", "memory.list", '{"kind":"issue"}'],
  ]);
});

test("a state without the runs asks auto.list", async () => {
  const { autos, ...rest } = sampleState;
  fake.write("state.json", JSON.stringify(rest));
  fake.write("runs.json", JSON.stringify(autos));
  session = make();
  await session.engage();
  assert.equal(session.state?.runs[0]?.id, "a1");
  assert.ok(fake.calls().some((a) => a[1] === "auto.list"));
});

test("with events as JSON, the state is read again after an event, and not polled", async () => {
  session = make();
  session.setVisible(true);
  await session.engage();
  await until(() => fake.calls().some((a) => a[0] === "watch"), 5000, "the watch");
  const entries: string[] = [];
  session.onEntry((t) => entries.push(t));
  fake.append("watch.txt", '{"type":"entry","task":"t1","entry":{"kind":"agent","text":"Hi"}}\n');
  await until(() => entries.length === 1, 5000, "the entry");
  assert.equal(session.mode, "events");
  // A poll may have been on its way when the first event came.
  await new Promise((r) => setTimeout(r, 500));
  const before = stateCalls();
  fake.write("state.json", JSON.stringify({ ...sampleState, branch: "other" }));
  fake.append("watch.txt", '{"type":"task","task":{"id":"t1","status":"done"}}\n');
  await until(() => session.state?.branch === "other", 5000, "the new state");
  const after = stateCalls();
  assert.equal(after, before + 1);
  // No polling: nothing more is asked while nothing happens.
  await new Promise((r) => setTimeout(r, 300));
  assert.equal(stateCalls(), after);
  assert.deepEqual(entries, ["t1"]);
});

test("with a watch that prints text, the state is polled while a view is visible", async () => {
  fake.write("watch.txt", "subscribed to /repo\n[t1] status → running\n");
  session = make();
  session.setVisible(true);
  await session.engage();
  const n = stateCalls();
  await until(() => stateCalls() >= n + 3, 5000, "three polls");
  assert.equal(session.mode, "polling");
  // Hidden: no more.
  session.setVisible(false);
  await new Promise((r) => setTimeout(r, 150));
  const hidden = stateCalls();
  await new Promise((r) => setTimeout(r, 300));
  assert.equal(stateCalls(), hidden);
});

test("a watch that turns out to print text goes back to polling", async () => {
  fake.write("watch.txt", 'subscribed to /repo\n{"type":"claims","claims":[]}\n');
  session = make();
  session.setVisible(true);
  await session.engage();
  await until(() => session.mode === "events", 5000, "the event");
  fake.append("watch.txt", "[t1] status → done\n");
  await until(() => session.mode === "polling", 5000, "the text line");
  const n = stateCalls();
  await until(() => stateCalls() >= n + 2, 5000, "two polls");
});

test("an error of kiai is reported once, and nothing is asked again until the person asks", async () => {
  fake.write("down", "the kernel did not start; see ~/.kiai/logs/x.log\n");
  session = make();
  session.setVisible(true);
  const errors: KiaiError[] = [];
  session.onError((e) => errors.push(e));
  await session.engage();
  assert.equal(session.state, undefined);
  assert.equal(session.error?.message, "the kernel did not start; see ~/.kiai/logs/x.log");
  assert.equal(errors.length, 1);
  const n = stateCalls();
  await new Promise((r) => setTimeout(r, 300));
  assert.equal(stateCalls(), n);
  // The same error again is not reported twice; then it works.
  await session.refresh(false);
  assert.equal(errors.length, 1);
  fs.rmSync(path.join(fake.dir, "down"));
  await session.refresh(true);
  assert.equal(session.error, undefined);
  assert.equal(branch(), "main");
});

test("when the watch ends the kernel has stopped: it is not started again by polling", async () => {
  session = make();
  session.setVisible(true);
  await session.engage();
  await until(() => fake.calls().some((a) => a[0] === "watch"), 5000, "the watch");
  fake.write("watch.stop", "1");
  await until(() => session.stopped, 5000, "the end of the watch");
  // A poll may have been on its way when the watch ended.
  await new Promise((r) => setTimeout(r, 500));
  assert.equal(session.stopped, true);
  const n = stateCalls();
  await new Promise((r) => setTimeout(r, 300));
  assert.equal(stateCalls(), n);
  fs.rmSync(path.join(fake.dir, "watch.stop"));
  await session.refresh(false);
  assert.equal(session.stopped, false);
  assert.ok(stateCalls() > n);
});

test("disengage forgets the state and ends the watch", async () => {
  session = make();
  session.setVisible(true);
  await session.engage();
  session.disengage();
  assert.equal(session.state, undefined);
  assert.equal(session.engaged, false);
  assert.equal(session.stopped, false);
  const n = fake.calls().length;
  await new Promise((r) => setTimeout(r, 300));
  assert.equal(fake.calls().length, n);
});

test("the issues are GitHub's when the origin is there and gh answers", async () => {
  const ran: string[] = [];
  const exec: Exec = async (command, args) => {
    ran.push([command, ...args].join(" "));
    if (command === "git") {
      return { code: 0, stdout: "https://github.com/example/repo.git\n" };
    }
    return { code: 0, stdout: JSON.stringify([{ number: 7, title: "From GitHub", labels: [{ name: "bug" }] }]) };
  };
  session = make(exec);
  await session.engage();
  assert.equal(session.issuesFrom, "github");
  assert.deepEqual(session.issues.map((i) => [i.ref, i.title]), [["#7", "From GitHub"]]);
  assert.equal(ran[0], "git remote get-url origin");
  assert.match(ran[1] ?? "", /^gh issue list --state open/);
  assert.ok(!fake.calls().some((a) => a[1] === "memory.list"));
});

test("without gh, or when the setting says memory, the issues are the project memory's", async () => {
  const exec: Exec = async (command) =>
    command === "git" ? { code: 0, stdout: "ssh://github.com/example/repo.git\n" } : { code: 127, stdout: "" };
  session = make(exec);
  await session.engage();
  assert.equal(session.issuesFrom, "memory");
  assert.deepEqual(session.issues.map((i) => i.ref), ["I1", "I2"]);
  session.dispose();
  let asked = 0;
  session = make(async () => {
    asked++;
    return { code: 0, stdout: "[]" };
  }, "memory");
  await session.engage();
  assert.equal(asked, 0);
  assert.equal(session.issuesFrom, "memory");
});
