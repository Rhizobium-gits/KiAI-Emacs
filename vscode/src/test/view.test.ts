// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

import * as assert from "node:assert/strict";
import { test } from "node:test";
import { clock, dayAndMinute, oneLine, permissionMessage, plain, runLogText, statusBar, statusWord, transcriptText } from "../format";
import { counts, parseMemoryIssues, parseState, parseTranscript } from "../model";
import { agentNodes, issueNodes, runNodes, statusIcon, taskNodes } from "../tree";
import { sampleIssues, sampleState } from "./fake";

const state = parseState(sampleState);

test("plain puts the arguments in", () => {
  assert.equal(plain("{0} of {1}, {0}", "a", 2), "a of 2, a");
  assert.equal(plain("{0} {1}", "a"), "a {1}");
});

test("times", () => {
  assert.equal(clock("2026-01-02T03:04:05+09:00"), "03:04:05");
  assert.equal(clock("soon"), "soon");
  assert.equal(dayAndMinute("2026-01-02T03:04:05+09:00"), "2026-01-02 03:04");
  assert.equal(oneLine("a\n  b\tc"), "a b c");
  assert.equal(oneLine("abcdef", 4), "abc…");
});

test("statusWord names the statuses of the kernel", () => {
  assert.equal(statusWord("needs_you", plain), "waits for you");
  assert.equal(statusWord("running", (m) => `<${m}>`), "<running>");
  assert.equal(statusWord("something new", plain), "something new");
});

test("statusBar counts what runs and what waits", () => {
  assert.deepEqual(statusBar(undefined, counts(undefined), plain), {
    text: "kiAI",
    tooltip: "kiAI: open the view to see this project's agents",
  });
  assert.deepEqual(statusBar(state, counts(state), plain), {
    text: "kiAI $(sync~spin) 2 $(bell) 1",
    tooltip: "kiAI: 2 running, 1 waiting for you",
  });
  const idle = parseState({ tasks: [], autos: [] });
  assert.equal(statusBar(idle, counts(idle), plain).text, "kiAI");
});

test("runLogText is the log of a run, with its times", () => {
  const run = state.runs[0];
  assert.ok(run);
  assert.equal(
    runLogText(run, plain),
    ["a1  running  check  round 1", "I1  Parse dates", "", "03:04:05  Implementing: claude", "03:14:05  Checking: codex", ""].join("\n"),
  );
  assert.match(runLogText({ ...run, log: [] }, plain), /\(nothing yet\)/);
});

test("transcriptText is the transcript of a task", () => {
  const entries = parseTranscript([
    { kind: "user", text: "Do it", ts: "2026-01-02T03:04:05+09:00" },
    { kind: "tool", text: "npm test", ts: "2026-01-02T03:05:00+09:00", status: "completed" },
  ]);
  assert.equal(
    transcriptText(state.tasks[0], entries, plain),
    [
      "t1  running  claude  implementer",
      "Add a parser",
      "",
      "── user  03:04:05",
      "Do it",
      "",
      "── tool [completed]  03:05:00",
      "npm test",
      "",
    ].join("\n"),
  );
  assert.equal(transcriptText(undefined, [], plain), "(nothing yet)\n");
});

test("permissionMessage says who asks for what", () => {
  assert.equal(
    permissionMessage("Run npm test", '{"command":"npm test"}', state.tasks[1], plain),
    'codex (t2) asks: Run npm test: {"command":"npm test"}',
  );
  assert.equal(permissionMessage("Run", "", undefined, plain), "Run");
});

test("runNodes: the newest first, the log lines under each", () => {
  const runs = parseState({
    autos: [
      { id: "a0", status: "done", step: "done", round: 2, issue: "#12", title: "Fix", pr: "https://example.invalid/pr/1", log: [] },
      sampleState.autos[0],
    ],
  }).runs;
  const nodes = runNodes(runs, plain);
  assert.deepEqual(nodes.map((n) => n.label), ["I1 Parse dates", "#12 Fix"]);
  const live = nodes[0];
  assert.ok(live);
  assert.equal(live.description, "a1 · running · check · round 1");
  assert.equal(live.context, "run:live");
  assert.equal(live.icon, "sync~spin");
  assert.deepEqual(live.children.map((c) => [c.description, c.label, c.ref, c.kind]), [
    ["03:04:05", "Implementing: claude", "a1", "line"],
    ["03:14:05", "Checking: codex", "a1", "line"],
  ]);
  assert.equal(nodes[1]?.context, "run:ended");
  assert.equal(nodes[1]?.icon, "check");
  assert.match(nodes[1]?.tooltip ?? "", /example\.invalid/);
  // The keys are unique.
  const keys = nodes.flatMap((n) => [n.key, ...n.children.map((c) => c.key)]);
  assert.equal(new Set(keys).size, keys.length);
});

test("taskNodes: id, status, agent and role; the icon by status", () => {
  const nodes = taskNodes(state.tasks, plain);
  assert.deepEqual(nodes.map((n) => [n.ref, n.label, n.description, n.icon, n.context]), [
    ["t3", "Old work", "t3 · done · local", "check", "task:done"],
    ["t2", "Check the parser", "t2 · waits for you · codex · verifier", "bell", "task:needs_you"],
    ["t1", "Add a parser", "t1 · running · claude · implementer", "sync~spin", "task:running"],
  ]);
  assert.equal(nodes[0]?.open, "kiai.showLog");
  assert.match(nodes[0]?.tooltip ?? "", /It is done\./);
  for (const s of ["draft", "queued", "running", "needs_you", "done", "failed", "stopped", "?"]) {
    assert.ok(statusIcon(s).icon.length > 0);
  }
});

test("issueNodes say which run took an issue on", () => {
  const nodes = issueNodes(parseMemoryIssues(sampleIssues), state.runs, plain);
  assert.deepEqual(nodes.map((n) => [n.ref, n.label, n.description, n.context]), [
    ["I1", "First", "I1 · run a1 (running)", "issue:taken"],
    ["I2", "Second", "I2 · bug", "issue:open"],
  ]);
  // One whose last run was stopped can be taken on again.
  const stopped = parseState({ autos: [{ id: "a3", issue: "I2", status: "stopped" }] }).runs;
  assert.equal(issueNodes(parseMemoryIssues(sampleIssues), stopped, plain)[1]?.context, "issue:open");
});

test("agentNodes: ready, or the note that says what to do", () => {
  assert.deepEqual(agentNodes(state, plain).map((n) => [n.label, n.description, n.icon, n.context]), [
    ["claude (Claude)", "ready", "check", "agent:ready"],
    ["codex (Codex)", "Install the Codex CLI", "warning", "agent:unavailable"],
  ]);
  assert.deepEqual(agentNodes(undefined, plain), []);
});
