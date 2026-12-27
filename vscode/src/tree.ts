// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

// The items of the four views, as plain objects.  The glue in
// extension.ts turns each into a `vscode.TreeItem'.

import { clock, oneLine, statusWord, T } from "./format";
import { Agent, Issue, Run, runOfIssue, State, Task, liveRunStatuses } from "./model";

export type NodeKind = "run" | "line" | "task" | "issue" | "agent";

export interface Node {
  kind: NodeKind;
  /** Unique among the items of its view. */
  key: string;
  /** What a command acts on: the id of the run or task, the reference of the issue. */
  ref: string;
  label: string;
  description: string;
  tooltip: string;
  /** The name of a codicon. */
  icon: string;
  /** The id of a theme color for the icon, or "". */
  color: string;
  /** For the `when' of menus: `run:running', `task:done', `issue:memory'... */
  context: string;
  children: Node[];
  /** The command to run when the item is chosen, or "". */
  open: string;
}

export function statusIcon(status: string): { icon: string; color: string } {
  switch (status) {
    case "draft":
      return { icon: "circle-outline", color: "" };
    case "queued":
      return { icon: "clock", color: "" };
    case "running":
      return { icon: "sync~spin", color: "charts.blue" };
    case "needs_you":
      return { icon: "bell", color: "charts.yellow" };
    case "done":
      return { icon: "check", color: "charts.green" };
    case "failed":
      return { icon: "error", color: "charts.red" };
    case "stopped":
      return { icon: "circle-slash", color: "" };
    default:
      return { icon: "circle-outline", color: "" };
  }
}

function leaf(n: Omit<Node, "children" | "open" | "color"> & Partial<Pick<Node, "children" | "open" | "color">>): Node {
  return { children: [], open: "", color: "", ...n };
}

export function runNode(run: Run, t: T): Node {
  const { icon, color } = statusIcon(run.status);
  const live = liveRunStatuses.includes(run.status);
  const what = [run.issue, run.title].filter((s) => s.length > 0).join(" ");
  return leaf({
    kind: "run",
    key: `run:${run.id}`,
    ref: run.id,
    label: what || run.id,
    description: [run.id, statusWord(run.status, t), run.step, t("round {0}", run.round)].filter((s) => s.length > 0).join(" · "),
    tooltip: [what, `${run.id}  ${statusWord(run.status, t)}  ${run.step}`, run.pr].filter((s) => s.length > 0).join("\n"),
    icon,
    color,
    context: `run:${live ? "live" : "ended"}`,
    children: run.log.map((l, i) =>
      leaf({
        kind: "line",
        key: `run:${run.id}:${i}`,
        ref: run.id,
        label: oneLine(l.text, 300),
        description: clock(l.ts),
        tooltip: `${clock(l.ts)}  ${l.text}`,
        icon: "",
        context: "line",
        open: "kiai.showLog",
      }),
    ),
  });
}

/** The runs, the newest first. */
export function runNodes(runs: Run[], t: T): Node[] {
  return [...runs].reverse().map((r) => runNode(r, t));
}

export function taskNode(task: Task, t: T): Node {
  const { icon, color } = statusIcon(task.status);
  return leaf({
    kind: "task",
    key: `task:${task.id}`,
    ref: task.id,
    label: task.title || task.id,
    description: [task.id, statusWord(task.status, t), task.agent, task.role].filter((s) => s.length > 0).join(" · "),
    tooltip: [task.title, `${task.id}  ${statusWord(task.status, t)}  ${task.agent}  ${task.role}`.trimEnd(), oneLine(task.summary, 400)]
      .filter((s) => s.length > 0)
      .join("\n"),
    icon,
    color,
    context: `task:${task.status}`,
    open: "kiai.showLog",
  });
}

/** The tasks, the newest first. */
export function taskNodes(tasks: Task[], t: T): Node[] {
  return [...tasks].reverse().map((x) => taskNode(x, t));
}

export function issueNode(issue: Issue, runs: Run[], t: T): Node {
  const run = runOfIssue(runs, issue.ref);
  const taken = run ? t("run {0} ({1})", run.id, statusWord(run.status, t)) : "";
  return leaf({
    kind: "issue",
    key: `issue:${issue.ref}`,
    ref: issue.ref,
    label: issue.title || issue.ref,
    description: [issue.ref, ...issue.labels, taken].filter((s) => s.length > 0).join(" · "),
    tooltip: [`${issue.ref}  ${issue.title}`, issue.excerpt, taken].filter((s) => s.length > 0).join("\n"),
    icon: run ? statusIcon(run.status).icon : "issues",
    color: run ? statusIcon(run.status).color : "",
    context: `issue:${run && run.status !== "stopped" ? "taken" : "open"}`,
  });
}

export function issueNodes(issues: Issue[], runs: Run[], t: T): Node[] {
  return issues.map((i) => issueNode(i, runs, t));
}

export function agentNode(agent: Agent, t: T): Node {
  const ready = agent.available && agent.note.length === 0;
  return leaf({
    kind: "agent",
    key: `agent:${agent.name}`,
    ref: agent.name,
    label: agent.label === agent.name ? agent.name : `${agent.name} (${agent.label})`,
    description: ready ? t("ready") : agent.note || t("unavailable"),
    tooltip: ready ? t("ready") : agent.note || t("unavailable"),
    icon: ready ? "check" : "warning",
    color: ready ? "charts.green" : "charts.yellow",
    context: `agent:${ready ? "ready" : "unavailable"}`,
  });
}

export function agentNodes(state: State | undefined, t: T): Node[] {
  return (state?.agents ?? []).map((a) => agentNode(a, t));
}
