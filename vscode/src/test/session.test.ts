// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as path from "node:path";
import { afterEach, beforeEach, test } from "node:test";
import { Kiai, KiaiError } from "../kiai";
import { Session } from "../session";
import { Fake, makeFake, sampleState, until } from "./fake";

let fake: Fake;
let session: Session;
function make(): Session {
  return new Session({ kiai: new Kiai({ program: () => fake.program, cwd: fake.dir }), pollMs: 60, settleMs: 20 });
}

const branch = (): string | undefined => session.state?.branch;
const issueCalls = (): number => fake.calls().filter((a) => a[1] === "issue.list").length;
const stateCalls = (): number => fake.calls().filter((a) => a[0] === "call" && a[1] === "state").length;

beforeEach(() => {
  fake = makeFake();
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

test("engage reads the state and the open issues, as kiAI lists them", async () => {
  session = make();
  let changes = 0;
  session.onChange(() => changes++);
  await session.engage();
  assert.equal(session.state?.tasks.length, 3);
  assert.equal(session.state?.runs[0]?.id, "a1");
  assert.deepEqual(session.issues.map((i) => [i.ref, i.leftOut === ""]), [["I1", false], ["I2", true]]);
  assert.equal(session.error, undefined);
  assert.ok(changes >= 1);
  // The state has the runs: auto.list is not asked.
  assert.deepEqual(fake.calls().slice(0, 2), [
    ["call", "state"],
    ["call", "issue.list"],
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
  // The first line of the watch says it is JSON: no poll from then on.
  await until(() => session.mode === "events", 5000, "the watch");
  await new Promise((r) => setTimeout(r, 500));
  const entries: string[] = [];
  session.onEntry((t) => entries.push(t));
  const before = stateCalls();
  await new Promise((r) => setTimeout(r, 300));
  assert.equal(stateCalls(), before);
  fake.append("watch.txt", '{"type":"entry","task":"t1","entry":{"kind":"agent","text":"Hi"}}\n');
  await until(() => entries.length === 1, 5000, "the entry");
  assert.equal(stateCalls(), before);
  fake.write("state.json", JSON.stringify({ ...sampleState, branch: "other" }));
  fake.append("watch.txt", '{"type":"task","task":{"id":"t1","status":"done"}}\n');
  await until(() => branch() === "other", 5000, "the new state");
  assert.equal(stateCalls(), before + 1);
  assert.equal(issueCalls(), 1);
  assert.deepEqual(entries, ["t1"]);
});

test("the issues are read again when a run begins or ends, not at each line of its log", async () => {
  session = make();
  await session.engage();
  await until(() => session.mode === "events", 5000, "the watch");
  // The run a1 is known as running: a line of its log.
  fake.append("watch.txt", '{"type":"auto","run":{"id":"a1","status":"running"}}\n');
  await until(() => stateCalls() === 2, 5000, "the state again");
  await new Promise((r) => setTimeout(r, 200));
  assert.equal(issueCalls(), 1);
  fake.append("watch.txt", '{"type":"auto","run":{"id":"a1","status":"done"}}\n');
  await until(() => issueCalls() === 2, 5000, "the issues again");
  fake.append("watch.txt", '{"type":"memory","record":{"id":"I3"}}\n');
  await until(() => issueCalls() === 3, 5000, "the issues after a record");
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
  // A kiai without --json: words, and some events as JSON among them.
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

test("a kiai without issue.list is one clear error: kiAI must be updated", async () => {
  fake.write("old", "1");
  session = make();
  const errors: KiaiError[] = [];
  session.onError((e) => errors.push(e));
  await session.engage();
  assert.equal(errors.length, 1);
  assert.equal(errors[0]?.kind, "outdated");
  assert.match(errors[0]?.message ?? "", /update kiAI Emacs/);
  assert.deepEqual(session.issues, []);
  // Nothing else is tried in its place.
  assert.ok(!fake.calls().some((a) => a[1] === "memory.list"));
});
