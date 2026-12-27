// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

// What the kernel answers, read into plain objects.  The kernel writes
// JSON from Emacs Lisp, where an empty list may come as null: every
// reader here takes what it is given and never throws.

export interface Task {
  id: string;
  title: string;
  status: string;
  agent: string;
  role: string;
  parent: string;
  summary: string;
  created: string;
  finished: string;
  branch: string;
}

export interface LogLine {
  ts: string;
  text: string;
}

export interface Run {
  id: string;
  title: string;
  status: string;
  step: string;
  round: number;
  rounds: number;
  issue: string;
  pr: string;
  task: string;
  merge: string;
  agent: string;
  log: LogLine[];
}

export interface Agent {
  name: string;
  label: string;
  available: boolean;
  local: boolean;
  note: string;
}

export interface PermissionOption {
  optionId: string;
  name: string;
  kind: string;
}

export interface Permission {
  id: string;
  task: string;
  title: string;
  detail: string;
  options: PermissionOption[];
  created: string;
}

export interface State {
  workspace: string;
  name: string;
  branch: string;
  tasks: Task[];
  runs: Run[];
  /** False when the kernel's state had no `autos': ask `auto.list'. */
  hasRuns: boolean;
  agents: Agent[];
  permissions: Permission[];
  configErrors: string[];
}

/** An open issue the autopilot would take. */
export interface Issue {
  /** `#12' on GitHub, or the id of a record of the project memory (`I3'). */
  ref: string;
  title: string;
  status: string;
  labels: string[];
  excerpt: string;
  created: string;
  source: "memory" | "github";
}

export interface TranscriptEntry {
  kind: string;
  text: string;
  ts: string;
  status: string;
}

export interface Lesson {
  id: string;
  text: string;
  scope: "own" | "project";
  status: string;
}

type Obj = Record<string, unknown>;

export function obj(v: unknown): Obj {
  return typeof v === "object" && v !== null && !Array.isArray(v) ? (v as Obj) : {};
}

export function arr(v: unknown): unknown[] {
  return Array.isArray(v) ? v : [];
}

export function str(v: unknown): string {
  if (typeof v === "string") {
    return v;
  }
  if (typeof v === "number") {
    return String(v);
  }
  return "";
}

export function num(v: unknown): number {
  return typeof v === "number" && Number.isFinite(v) ? v : 0;
}

function strings(v: unknown): string[] {
  return arr(v).map(str).filter((s) => s.length > 0);
}

export function parseTask(v: unknown): Task {
  const o = obj(v);
  return {
    id: str(o.id),
    title: str(o.title),
    status: str(o.status),
    agent: str(o.agent),
    role: str(o.role),
    parent: str(o.parent),
    summary: str(o.summary),
    created: str(o.created),
    finished: str(o.finished),
    branch: str(o.branch),
  };
}

export function parseRun(v: unknown): Run {
  const o = obj(v);
  return {
    id: str(o.id),
    title: str(o.title),
    status: str(o.status),
    step: str(o.step),
    round: num(o.round),
    rounds: num(o.rounds),
    issue: str(o.issue),
    pr: str(o.pr),
    task: str(o.task),
    merge: str(o.merge),
    agent: str(o.agent),
    log: arr(o.log).map((l) => ({ ts: str(obj(l).ts), text: str(obj(l).text) })),
  };
}

export function parseRuns(v: unknown): Run[] {
  return arr(v).map(parseRun).filter((r) => r.id.length > 0);
}

export function parseAgent(v: unknown): Agent {
  const o = obj(v);
  return {
    name: str(o.name),
    label: str(o.label) || str(o.name),
    available: o.available === true,
    local: o.local === true,
    note: str(o.note),
  };
}

export function parsePermission(v: unknown): Permission {
  const o = obj(v);
  return {
    id: str(o.id),
    task: str(o.task),
    title: str(o.title),
    detail: str(o.detail),
    options: arr(o.options)
      .map((x) => {
        const p = obj(x);
        return { optionId: str(p.optionId), name: str(p.name) || str(p.optionId), kind: str(p.kind) };
      })
      .filter((p) => p.optionId.length > 0),
    created: str(o.created),
  };
}

export function parseState(v: unknown): State {
  const o = obj(v);
  return {
    workspace: str(o.workspace),
    name: str(o.name),
    branch: str(o.branch),
    tasks: arr(o.tasks).map(parseTask).filter((t) => t.id.length > 0),
    runs: parseRuns(o.autos),
    hasRuns: Array.isArray(o.autos),
    agents: arr(o.agents).map(parseAgent).filter((a) => a.name.length > 0),
    permissions: arr(o.permissions).map(parsePermission).filter((p) => p.id.length > 0),
    configErrors: strings(o.config_errors),
  };
}

const closedStatuses = ["resolved", "closed", "fixed", "done", "wontfix", "won't fix", "invalid", "duplicate"];

/** As `kiai-kernel--issue-open-p': an issue that still needs work. */
export function issueOpen(status: string): boolean {
  return !closedStatuses.includes(status.toLowerCase());
}

function recordNumber(id: string): number {
  const n = parseInt(id.slice(1), 10);
  return Number.isFinite(n) ? n : 0;
}

/**
 * The open issues among the records of `memory.list', oldest first, as
 * `kiai-autopilot-open-issues' orders those of the project memory.
 */
export function parseMemoryIssues(v: unknown): Issue[] {
  return arr(v)
    .map(obj)
    .filter((r) => str(r.id).length > 0 && (str(r.kind) === "" || str(r.kind) === "issue") && issueOpen(str(r.status)))
    .map(
      (r): Issue => ({
        ref: str(r.id),
        title: str(r.title),
        status: str(r.status),
        labels: strings(r.tags),
        excerpt: str(r.excerpt),
        created: str(r.created),
        source: "memory",
      }),
    )
    .sort((a, b) =>
      a.created === b.created ? recordNumber(a.ref) - recordNumber(b.ref) : a.created < b.created ? -1 : 1,
    );
}

/** The issues of `gh issue list --json number,title,labels,createdAt', by number. */
export function parseGithubIssues(v: unknown): Issue[] {
  return arr(v)
    .map(obj)
    .filter((i) => typeof i.number === "number")
    .sort((a, b) => num(a.number) - num(b.number))
    .map(
      (i): Issue => ({
        ref: `#${num(i.number)}`,
        title: str(i.title),
        status: "open",
        labels: arr(i.labels).map((l) => str(obj(l).name)).filter((s) => s.length > 0),
        excerpt: "",
        created: str(i.createdAt),
        source: "github",
      }),
    );
}

export function parseTranscript(v: unknown): TranscriptEntry[] {
  return arr(v).map((e) => {
    const o = obj(e);
    return { kind: str(o.kind), text: str(o.text), ts: str(o.ts), status: str(o.status) };
  });
}

export function parseLessons(v: unknown): Lesson[] {
  const o = obj(v);
  const own = arr(o.own).map((l): Lesson => ({ id: str(obj(l).id), text: str(obj(l).text), scope: "own", status: "active" }));
  const project = arr(o.project).map(
    (l): Lesson => ({ id: str(obj(l).id), text: str(obj(l).title), scope: "project", status: str(obj(l).status) }),
  );
  return [...own, ...project].filter((l) => l.id.length > 0);
}

export const activeTaskStatuses = ["running", "needs_you"];
export const liveTaskStatuses = ["queued", "running", "needs_you"];
export const liveRunStatuses = ["queued", "running", "needs_you"];

export interface Counts {
  /** Tasks and runs that are running. */
  running: number;
  /** What waits for the person: tasks and runs that need them, and permission requests. */
  waiting: number;
}

export function counts(state: State | undefined): Counts {
  if (!state) {
    return { running: 0, waiting: 0 };
  }
  const running =
    state.tasks.filter((t) => t.status === "running").length + state.runs.filter((r) => r.status === "running").length;
  // A task that asks for a permission is `needs_you' too: count it once.
  const asking = new Set(state.permissions.map((p) => p.task));
  const waiting =
    state.permissions.length +
    state.tasks.filter((t) => t.status === "needs_you" && !asking.has(t.id)).length +
    state.runs.filter((r) => r.status === "needs_you").length;
  return { running, waiting };
}

/** The run that took ISSUE on last, if one did. */
export function runOfIssue(runs: Run[], ref: string): Run | undefined {
  for (let i = runs.length - 1; i >= 0; i--) {
    const r = runs[i] as Run;
    if (r.issue === ref) {
      return r;
    }
  }
  return undefined;
}
