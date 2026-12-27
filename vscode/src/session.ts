// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

// One project's state, kept up to date: by the kernel's events when
// `kiai watch --json' gives them, else by asking again every few seconds
// while a view is visible.  Nothing is asked of kiAI before `engage':
// asking starts the kernel of the repository.  No VS Code here.

import { execFile } from "node:child_process";
import { Disposable, Kiai, KiaiError, KiaiEvent } from "./kiai";
import { Issue, parseGithubIssues, parseMemoryIssues, parseRuns, parseState, State } from "./model";

export type IssueSource = "auto" | "memory" | "github";

export interface ExecResult {
  code: number | null;
  stdout: string;
}

/** Run a program other than kiai (git, gh). */
export type Exec = (command: string, args: string[], cwd: string) => Promise<ExecResult>;

export const nodeExec: Exec = (command, args, cwd) =>
  new Promise((resolve) => {
    execFile(command, args, { cwd, timeout: 20000, maxBuffer: 16 * 1024 * 1024 }, (err, stdout) => {
      const code = err ? (typeof (err as { code?: unknown }).code === "number" ? ((err as { code: number }).code) : 1) : 0;
      resolve({ code, stdout: String(stdout) });
    });
  });

export interface SessionOptions {
  kiai: Kiai;
  exec?: Exec;
  /** Milliseconds between two polls. */
  pollMs?: number;
  /** Milliseconds to wait after an event before asking for the state. */
  settleMs?: number;
  issueSource?: () => IssueSource;
}

export type Mode = "idle" | "polling" | "events";

type Listener<A extends unknown[]> = (...args: A) => void;

class Emitter<A extends unknown[]> {
  private listeners: Listener<A>[] = [];
  on(l: Listener<A>): Disposable {
    this.listeners.push(l);
    return { dispose: () => (this.listeners = this.listeners.filter((x) => x !== l)) };
  }
  fire(...args: A): void {
    for (const l of [...this.listeners]) {
      l(...args);
    }
  }
}

export class Session {
  state: State | undefined;
  issues: Issue[] = [];
  /** Where `issues' came from. */
  issuesFrom: "memory" | "github" = "memory";
  /** What went wrong at the last refresh, or undefined. */
  error: KiaiError | undefined;
  /** True once the person opened a view or ran a command. */
  engaged = false;
  mode: Mode = "idle";
  /** The kernel stopped while it was watched: nothing is asked until `refresh'. */
  stopped = false;

  private readonly changed = new Emitter<[]>();
  private readonly entry = new Emitter<[string]>();
  private readonly failed = new Emitter<[KiaiError]>();
  private readonly kiai: Kiai;
  private readonly exec: Exec;
  private readonly pollMs: number;
  private readonly settleMs: number;
  private visible = false;
  private paused = false;
  private watch: Disposable | undefined;
  private watchTried = false;
  private poll: ReturnType<typeof setInterval> | undefined;
  private settle: ReturnType<typeof setTimeout> | undefined;
  private settleIssues = false;
  private running: Promise<void> | undefined;
  private again: { issues: boolean } | undefined;
  private polls = 0;
  private disposed = false;

  constructor(private readonly options: SessionOptions) {
    this.kiai = options.kiai;
    this.exec = options.exec ?? nodeExec;
    this.pollMs = options.pollMs ?? 3000;
    this.settleMs = options.settleMs ?? 300;
  }

  /** The state, the issues or the error changed. */
  onChange(l: () => void): Disposable {
    return this.changed.on(l);
  }

  /** The transcript of a task got an entry. */
  onEntry(l: (task: string) => void): Disposable {
    return this.entry.on(l);
  }

  /** A refresh failed with an error that the one before did not have. */
  onError(l: (e: KiaiError) => void): Disposable {
    return this.failed.on(l);
  }

  /** Start asking kiAI: the person opened a view or ran a command. */
  engage(): Promise<void> {
    if (this.disposed) {
      return Promise.resolve();
    }
    if (this.engaged && !this.paused) {
      return this.running ?? Promise.resolve();
    }
    this.engaged = true;
    this.paused = false;
    this.stopped = false;
    this.startPolling();
    return this.refresh(true);
  }

  /** Whether one of the views is visible: nothing is polled when none is. */
  setVisible(visible: boolean): void {
    this.visible = visible;
    if (visible && this.engaged && this.paused) {
      void this.engage();
    }
  }

  /** Stop asking kiAI, and forget the state: the kernel was stopped. */
  disengage(): void {
    this.engaged = false;
    this.paused = false;
    this.stopped = false;
    this.mode = "idle";
    this.stopWatch();
    this.watchTried = false;
    if (this.poll) {
      clearInterval(this.poll);
      this.poll = undefined;
    }
    if (this.settle) {
      clearTimeout(this.settle);
      this.settle = undefined;
    }
    this.state = undefined;
    this.issues = [];
    this.error = undefined;
    this.changed.fire();
  }

  dispose(): void {
    this.disengage();
    this.disposed = true;
  }

  /**
   * Ask for the state again, and with ISSUES for the issues too.  Calls
   * made while one runs are joined into one more.
   */
  refresh(issues: boolean): Promise<void> {
    if (this.disposed) {
      return Promise.resolve();
    }
    if (!this.engaged) {
      return this.engage();
    }
    if (this.running) {
      this.again = { issues: issues || (this.again?.issues ?? false) };
      return this.running;
    }
    this.paused = false;
    this.stopped = false;
    const p = this.refreshNow(issues).finally(() => {
      this.running = undefined;
      const next = this.again;
      this.again = undefined;
      if (next && this.engaged && !this.paused) {
        void this.refresh(next.issues);
      }
    });
    this.running = p;
    return p;
  }

  private async refreshNow(issues: boolean): Promise<void> {
    try {
      const state = parseState(await this.kiai.call("state"));
      if (!state.hasRuns) {
        state.runs = parseRuns(await this.kiai.call("auto.list"));
      }
      if (!this.engaged) {
        return;
      }
      this.state = state;
      if (issues) {
        await this.loadIssues();
      }
      this.error = undefined;
      if (!this.paused) {
        this.startWatch();
      }
    } catch (e) {
      const err = e instanceof KiaiError ? e : new KiaiError(String((e as Error).message ?? e), "spawn");
      if (!this.engaged) {
        return;
      }
      const same = this.error?.message === err.message;
      this.error = err;
      // Do not ask again and again for what fails: until the person does.
      this.paused = true;
      if (!same) {
        this.failed.fire(err);
      }
    }
    this.changed.fire();
  }

  private async githubIssues(): Promise<Issue[] | undefined> {
    const source = this.options.issueSource?.() ?? "auto";
    if (source === "memory") {
      return undefined;
    }
    try {
      if (source === "auto") {
        const remote = await this.exec("git", ["remote", "get-url", "origin"], this.kiai.cwd);
        if (remote.code !== 0 || !remote.stdout.includes("github.com")) {
          return undefined;
        }
      }
      const r = await this.exec(
        "gh",
        ["issue", "list", "--state", "open", "--limit", "200", "--json", "number,title,labels,createdAt"],
        this.kiai.cwd,
      );
      return r.code === 0 ? parseGithubIssues(JSON.parse(r.stdout)) : undefined;
    } catch {
      return undefined;
    }
  }

  private async loadIssues(): Promise<void> {
    const github = await this.githubIssues();
    if (github) {
      this.issues = github;
      this.issuesFrom = "github";
    } else {
      this.issues = parseMemoryIssues(await this.kiai.call("memory.list", { kind: "issue" }));
      this.issuesFrom = "memory";
    }
  }

  private startPolling(): void {
    if (this.poll) {
      return;
    }
    this.poll = setInterval(() => {
      if (!this.engaged || this.paused || !this.visible || this.mode === "events" || this.running) {
        return;
      }
      this.polls++;
      // The issues of the project memory change seldom: every tenth time.
      void this.refresh(this.polls % 10 === 0 && this.issuesFrom === "memory");
    }, this.pollMs);
  }

  private startWatch(): void {
    if (this.watch || this.watchTried || !this.engaged) {
      return;
    }
    this.watchTried = true;
    if (this.mode === "idle") {
      this.mode = "polling";
    }
    this.watch = this.kiai.watch({
      onEvent: (ev) => this.onEvent(ev),
      onUnsupported: () => {
        // This kiai prints its events as text: go on polling.
        this.mode = "polling";
      },
      onExit: () => {
        // The kernel stopped.  Asking again would start it again, so
        // nothing is asked until the person does.
        this.watch = undefined;
        this.watchTried = false;
        if (this.engaged) {
          this.mode = "idle";
          this.paused = true;
          this.stopped = true;
          this.changed.fire();
        }
      },
    });
  }

  private stopWatch(): void {
    this.watch?.dispose();
    this.watch = undefined;
  }

  private onEvent(ev: KiaiEvent): void {
    if (!this.engaged) {
      return;
    }
    this.mode = "events";
    if (ev.type === "entry") {
      if (typeof ev.task === "string") {
        this.entry.fire(ev.task);
      }
      return;
    }
    if (ev.type === "usage" || ev.type === "hook") {
      return;
    }
    if (ev.type === "memory" || ev.type === "memory.reloaded" || ev.type === "resync") {
      this.settleIssues = true;
    }
    if (this.settle) {
      return;
    }
    this.settle = setTimeout(() => {
      this.settle = undefined;
      const issues = this.settleIssues && this.issuesFrom === "memory";
      this.settleIssues = false;
      void this.refresh(issues);
    }, this.settleMs);
  }
}
