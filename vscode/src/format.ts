// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

// Texts: labels, times, the documents of a log.  No VS Code here.

import { Counts, Run, State, Task, TranscriptEntry } from "./model";

/** Translate MESSAGE and put ARGS at {0}, {1}...: `vscode.l10n.t' in the editor. */
export type T = (message: string, ...args: (string | number)[]) => string;

/** MESSAGE as it is, in English. */
export const plain: T = (message, ...args) =>
  message.replace(/\{(\d+)\}/g, (m, i: string) => {
    const v = args[Number(i)];
    return v === undefined ? m : String(v);
  });

/** The time of day of the kernel's time TS (2026-01-02T03:04:05+09:00), or TS. */
export function clock(ts: string): string {
  return /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d/.test(ts) ? ts.slice(11, 19) : ts;
}

/** The day and minute of TS: 2026-01-02 03:04. */
export function dayAndMinute(ts: string): string {
  return /^\d{4}-\d\d-\d\dT\d\d:\d\d/.test(ts) ? `${ts.slice(0, 10)} ${ts.slice(11, 16)}` : ts;
}

export function oneLine(text: string, max = 200): string {
  const s = text.replace(/\s+/g, " ").trim();
  return s.length > max ? `${s.slice(0, max - 1)}…` : s;
}

/** The word for the status STATUS of a task or a run. */
export function statusWord(status: string, t: T): string {
  switch (status) {
    case "draft":
      return t("draft");
    case "queued":
      return t("queued");
    case "running":
      return t("running");
    case "needs_you":
      return t("waits for you");
    case "done":
      return t("done");
    case "failed":
      return t("failed");
    case "stopped":
      return t("stopped");
    default:
      return status;
  }
}

/** The text of the status bar item, and what it says when pointed at. */
export function statusBar(state: State | undefined, c: Counts, t: T): { text: string; tooltip: string } {
  if (!state) {
    return { text: "kiAI", tooltip: t("kiAI: open the view to see this project's agents") };
  }
  const parts = ["kiAI"];
  if (c.running > 0) {
    parts.push(`$(sync~spin) ${c.running}`);
  }
  if (c.waiting > 0) {
    parts.push(`$(bell) ${c.waiting}`);
  }
  return {
    text: parts.join(" "),
    tooltip: t("kiAI: {0} running, {1} waiting for you", c.running, c.waiting),
  };
}

/** The log of the autopilot run RUN, as a document. */
export function runLogText(run: Run, t: T): string {
  const head = [
    `${run.id}  ${statusWord(run.status, t)}  ${run.step}  ${t("round {0}", run.round)}`,
    [run.issue, run.title].filter((s) => s.length > 0).join("  "),
    run.pr,
  ].filter((s) => s.length > 0);
  const lines = run.log.map((l) => `${clock(l.ts)}  ${l.text}`);
  return [...head, "", ...(lines.length > 0 ? lines : [t("(nothing yet)")]), ""].join("\n");
}

/** The transcript ENTRIES of the task TASK, as a document: like `kiai log'. */
export function transcriptText(task: Task | undefined, entries: TranscriptEntry[], t: T): string {
  const out: string[] = [];
  if (task) {
    out.push(`${task.id}  ${statusWord(task.status, t)}  ${task.agent}  ${task.role}`.trimEnd(), task.title, "");
  }
  if (entries.length === 0) {
    out.push(t("(nothing yet)"), "");
  }
  for (const e of entries) {
    const status = e.status ? ` [${e.status}]` : "";
    const time = e.ts ? `  ${clock(e.ts)}` : "";
    out.push(`── ${e.kind}${status}${time}`, e.text, "");
  }
  return out.join("\n");
}

/** The request for a permission, in one line for a notification. */
export function permissionMessage(title: string, detail: string, task: Task | undefined, t: T): string {
  const who = task ? `${task.agent} (${task.id})` : "";
  const what = detail ? `${title}: ${oneLine(detail, 160)}` : title;
  return who ? t("{0} asks: {1}", who, what) : what;
}
