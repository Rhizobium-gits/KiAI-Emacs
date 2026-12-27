// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

// One project's state, kept up to date: by the kernel's events when
// `kiai watch --json' gives them, else by asking again every few seconds
// while a view is visible.  Nothing is asked of kiAI before `engage':
// asking starts the kernel of the repository.  No VS Code here.

import { Disposable, Kiai, KiaiError, KiaiEvent } from "./kiai";
import { Issue, obj, parseIssues, parseRuns, parseState, State, str } from "./model";

export interface SessionOptions {
  kiai: Kiai;
  /** Milliseconds between two polls. */
  pollMs?: number;
  /** Milliseconds to wait after an event before asking for the state. */
  settleMs?: number;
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

  constructor(options: SessionOptions) {
    this.kiai = options.kiai;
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

  private async loadIssues(): Promise<void> {
    let v: unknown;
    try {
      v = await this.kiai.call("issue.list");
    } catch (e) {
      if (e instanceof KiaiError && e.kind === "exit" && /unknown method/.test(e.message)) {
        throw new KiaiError("this kiai has no issue.list: update kiAI Emacs", "outdated", e.code, e.stderr);
      }
      throw e;
    }
    this.issues = parseIssues(v);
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
      // The issues change seldom, and may be read from GitHub: every tenth time.
      void this.refresh(this.polls % 10 === 0);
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
    if (ev.type === "usage" || ev.type === "hook" || ev.type === "subscribed") {
      return;
    }
    if (ev.type === "memory" || ev.type === "memory.reloaded" || ev.type === "resync") {
      this.settleIssues = true;
    }
    if (ev.type === "auto") {
      // A run that began or ended changes which issues are left out; a
      // line of its log does not.
      const run = obj(ev.run);
      const known = this.state?.runs.find((r) => r.id === str(run.id));
      if (!known || known.status !== str(run.status)) {
        this.settleIssues = true;
      }
    }
    if (this.settle) {
      return;
    }
    this.settle = setTimeout(() => {
      this.settle = undefined;
      const issues = this.settleIssues;
      this.settleIssues = false;
      void this.refresh(issues);
    }, this.settleMs);
  }
}
