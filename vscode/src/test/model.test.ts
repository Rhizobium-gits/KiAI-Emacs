// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

import * as assert from "node:assert/strict";
import { test } from "node:test";
import { counts, parseIssues, parseLessons, parseState, parseTranscript } from "../model";
import { sampleIssues, sampleState } from "./fake";

test("parseState reads tasks, runs, agents and permissions", () => {
  const s = parseState(sampleState);
  assert.equal(s.branch, "main");
  assert.deepEqual(s.tasks.map((t) => [t.id, t.status, t.agent, t.role]), [
    ["t1", "running", "claude", "implementer"],
    ["t2", "needs_you", "codex", "verifier"],
    ["t3", "done", "local", ""],
  ]);
  assert.equal(s.hasRuns, true);
  assert.equal(s.runs[0]?.id, "a1");
  assert.equal(s.runs[0]?.round, 1);
  assert.equal(s.runs[0]?.log.length, 2);
  assert.deepEqual(s.agents.map((a) => [a.name, a.available, a.note]), [
    ["claude", true, ""],
    ["codex", false, "Install the Codex CLI"],
  ]);
  assert.deepEqual(s.permissions[0]?.options, [
    { optionId: "allow", name: "Allow", kind: "allow_once" },
    { optionId: "reject", name: "Reject", kind: "reject_once" },
  ]);
});

test("parseState takes whatever it is given", () => {
  for (const v of [null, undefined, 3, "x", [], {}, { tasks: null, agents: {}, permissions: "no" }]) {
    const s = parseState(v);
    assert.deepEqual(s.tasks, []);
    assert.deepEqual(s.agents, []);
    assert.deepEqual(s.permissions, []);
    assert.equal(s.hasRuns, false);
  }
  // Emacs writes false for an agent that is not available, never a string.
  assert.equal(parseState({ agents: [{ name: "x", available: "yes" }] }).agents[0]?.available, false);
  // An option without a name is shown by its id; one without an id is dropped.
  assert.deepEqual(parseState({ permissions: [{ id: "p", options: [{ optionId: "a" }, { name: "b" }] }] }).permissions[0]?.options, [
    { optionId: "a", name: "a", kind: "" },
  ]);
});

test("parseIssues reads issue.list, in kiAI's order", () => {
  assert.deepEqual(parseIssues(sampleIssues), [
    { ref: "I1", title: "First", labels: [], leftOut: "was taken on by the run a1 already (running)" },
    { ref: "I2", title: "Second", labels: ["bug"], leftOut: "" },
  ]);
  assert.deepEqual(parseIssues([{ ref: "#12", title: "x", labels: null }, { title: "no ref" }, null]), [
    { ref: "#12", title: "x", labels: [], leftOut: "" },
  ]);
  assert.deepEqual(parseIssues(null), []);
});

test("counts: what runs, and what waits for the person, each once", () => {
  assert.deepEqual(counts(undefined), { running: 0, waiting: 0 });
  // t1 and the run a1 are running; t2 needs you because of p1: one thing.
  assert.deepEqual(counts(parseState(sampleState)), { running: 2, waiting: 1 });
  const s = parseState({
    tasks: [{ id: "t1", status: "needs_you" }, { id: "t2", status: "needs_you" }],
    permissions: [{ id: "p1", task: "t1" }, { id: "p2", task: "t1" }],
    autos: [{ id: "a1", status: "needs_you" }],
  });
  assert.deepEqual(counts(s), { running: 0, waiting: 4 });
});

test("parseTranscript and parseLessons", () => {
  assert.deepEqual(parseTranscript([{ i: 0, kind: "tool", text: "ls", ts: "x", status: "completed" }, null]), [
    { kind: "tool", text: "ls", ts: "x", status: "completed" },
    { kind: "", text: "", ts: "", status: "" },
  ]);
  assert.deepEqual(parseTranscript(null), []);
  assert.deepEqual(
    parseLessons({ own: [{ id: "Y1", text: "Be brief" }], project: [{ id: "L2", title: "Run the tests", status: "retired" }] }),
    [
      { id: "Y1", text: "Be brief", scope: "own", status: "active" },
      { id: "L2", text: "Run the tests", scope: "project", status: "retired" },
    ],
  );
  assert.deepEqual(parseLessons(null), []);
});
