// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

// The `kiai' program, as this extension runs it.  Nothing here needs
// VS Code: the spawn function can be replaced, so it is tested with node.

import { spawn as nodeSpawn } from "node:child_process";
import * as fs from "node:fs";
import * as path from "node:path";

/** What this module needs of a child process. */
export interface ChildLike {
  stdout: { on(event: "data", listener: (chunk: Buffer | string) => void): unknown } | null;
  stderr: { on(event: "data", listener: (chunk: Buffer | string) => void): unknown } | null;
  on(event: "error", listener: (err: Error) => void): unknown;
  on(event: "close", listener: (code: number | null) => void): unknown;
  kill(): unknown;
}

export interface SpawnOptions {
  cwd?: string;
  env?: NodeJS.ProcessEnv;
  windowsVerbatimArguments?: boolean;
}

export type SpawnFn = (command: string, args: string[], options: SpawnOptions) => ChildLike;

export type KiaiErrorKind = "exit" | "spawn" | "timeout" | "json" | "not-found" | "outdated";

/** An error of `kiai': what it said after `kiai: ', or why it did not run. */
export class KiaiError extends Error {
  constructor(
    message: string,
    readonly kind: KiaiErrorKind,
    readonly code: number | null = null,
    readonly stderr: string = "",
  ) {
    super(message);
    this.name = "KiaiError";
  }
}

/**
 * What `kiai' said went wrong: the last line of STDERR that begins with
 * `kiai: ', without that prefix.  Without such a line, the last lines of
 * STDERR, or the exit code.
 */
export function errorMessage(stderr: string, code: number | null): string {
  const lines = stderr.split(/\r?\n/).map((l) => l.trimEnd()).filter((l) => l.length > 0);
  for (let i = lines.length - 1; i >= 0; i--) {
    const line = lines[i] as string;
    if (line.startsWith("kiai: ")) {
      return line.slice("kiai: ".length);
    }
  }
  if (lines.length > 0) {
    return lines.slice(-5).join("\n");
  }
  return `kiai exited with code ${code === null ? "?" : code}`;
}

export interface ResolveEnvironment {
  platform: NodeJS.Platform;
  env: NodeJS.ProcessEnv;
  home: string;
  exists: (file: string) => boolean;
}

export const macAppPrograms = (home: string): string[] => [
  "/Applications/kiAI Emacs.app/Contents/MacOS/bin/kiai",
  path.posix.join(home, "Applications/kiAI Emacs.app/Contents/MacOS/bin/kiai"),
];

/**
 * The program to run for the setting SETTING (`kiai.path').  A setting
 * with a directory in it is used as it is (~ is the home directory).  A
 * bare name is looked up on PATH, then on macOS in kiAI Emacs.app.
 * Null when it is nowhere.
 */
export function resolveProgram(setting: string, e: ResolveEnvironment): string | null {
  const name = setting.trim() || "kiai";
  const win = e.platform === "win32";
  const p = win ? path.win32 : path.posix;
  if (name.startsWith("~/") || name === "~") {
    return p.join(e.home, name.slice(2));
  }
  if (name.includes("/") || (win && name.includes("\\"))) {
    return name;
  }
  const dirs = (e.env.PATH ?? e.env.Path ?? "").split(win ? ";" : ":").filter((d) => d.length > 0);
  const exts = win
    ? ["", ...(e.env.PATHEXT ?? ".COM;.EXE;.BAT;.CMD").split(";").filter((x) => x.length > 0)]
    : [""];
  for (const dir of dirs) {
    for (const ext of exts) {
      const file = p.join(dir, name + ext);
      if (e.exists(file)) {
        return file;
      }
      if (ext && e.exists(p.join(dir, name + ext.toLowerCase()))) {
        return p.join(dir, name + ext.toLowerCase());
      }
    }
  }
  if (e.platform === "darwin" && name === "kiai") {
    for (const file of macAppPrograms(e.home)) {
      if (e.exists(file)) {
        return file;
      }
    }
  }
  return null;
}

export function fileExists(file: string): boolean {
  try {
    return fs.statSync(file).isFile();
  } catch {
    return false;
  }
}

/** Quote ARG for cmd.exe running a batch file that passes %* on. */
export function quoteForCmd(arg: string, batch: boolean): string {
  let a = arg.replace(/(\\*)"/g, '$1$1\\"').replace(/(\\*)$/, "$1$1");
  a = `"${a}"`;
  a = a.replace(/([()\][%!^"`<>&|;, *?])/g, "^$1");
  if (batch) {
    a = a.replace(/([()\][%!^"`<>&|;, *?])/g, "^$1");
  }
  return a;
}

/**
 * The command, arguments and options to spawn PROGRAM with ARGS.  On
 * MS-Windows a .cmd or .bat file is run by cmd.exe.
 */
export function spawnPlan(
  program: string,
  args: string[],
  platform: NodeJS.Platform,
  env: NodeJS.ProcessEnv,
): { command: string; args: string[]; verbatim: boolean } {
  if (platform === "win32" && /\.(cmd|bat)$/i.test(program)) {
    const line = [quoteForCmd(program, false), ...args.map((a) => quoteForCmd(a, true))].join(" ");
    return { command: env.ComSpec ?? "cmd.exe", args: ["/d", "/s", "/c", `"${line}"`], verbatim: true };
  }
  return { command: program, args, verbatim: false };
}

export interface KiaiOptions {
  /** The program, or null when it was not found.  Asked at each run. */
  program: () => string | null;
  /** The directory `kiai' runs in: the workspace folder. */
  cwd: string;
  spawn?: SpawnFn;
  env?: NodeJS.ProcessEnv;
  platform?: NodeJS.Platform;
  /** How long a command may take, in milliseconds. */
  timeoutMs?: number;
}

export interface RunOptions {
  timeoutMs?: number;
}

export interface RunResult {
  stdout: string;
  stderr: string;
}

/** A kernel event, as `kiai watch --json' prints it: one object a line. */
export interface KiaiEvent {
  type: string;
  [key: string]: unknown;
}

export interface WatchHandlers {
  onEvent: (event: KiaiEvent) => void;
  /**
   * `kiai watch' printed a line of text: it does not print JSON here, so
   * poll instead, and no event is given from then on.  The watch goes on
   * all the same, and `onExit' still says when the kernel stopped.
   */
  onUnsupported: (line: string) => void;
  /** The watch ended (the kernel stopped, or kiai could not run). */
  onExit: (error: KiaiError | null) => void;
}

export interface Disposable {
  dispose(): void;
}

/**
 * Read LINE of `kiai watch --json'.  An event is an object with a string
 * `type'.  `ignore' is a line that says nothing (the line that says it
 * subscribed, or an object without a type); `text' is anything else,
 * which a `kiai' without --json prints.
 */
export function parseWatchLine(line: string): { kind: "event"; event: KiaiEvent } | { kind: "ignore" } | { kind: "text" } {
  const s = line.trim();
  // A kiai without --json says it subscribed in words.
  if (s.length === 0 || s.startsWith("subscribed to ")) {
    return { kind: "ignore" };
  }
  if (!s.startsWith("{")) {
    return { kind: "text" };
  }
  let v: unknown;
  try {
    v = JSON.parse(s);
  } catch {
    return { kind: "text" };
  }
  if (typeof v !== "object" || v === null || Array.isArray(v)) {
    return { kind: "text" };
  }
  const o = v as Record<string, unknown>;
  // The whole notification, or its params alone.
  const params = o.method === "event" && typeof o.params === "object" && o.params !== null ? o.params : o;
  const ev = params as Record<string, unknown>;
  if (typeof ev.type === "string") {
    return { kind: "event", event: ev as KiaiEvent };
  }
  return { kind: "ignore" };
}

export class Kiai {
  private readonly spawnFn: SpawnFn;
  private readonly env: NodeJS.ProcessEnv;
  private readonly platform: NodeJS.Platform;
  private readonly timeoutMs: number;
  private tail: Promise<unknown> = Promise.resolve();
  private board: boolean | undefined;

  constructor(private readonly options: KiaiOptions) {
    this.spawnFn = options.spawn ?? ((c, a, o) => nodeSpawn(c, a, { ...o, stdio: ["ignore", "pipe", "pipe"] }));
    this.env = options.env ?? process.env;
    this.platform = options.platform ?? process.platform;
    this.timeoutMs = options.timeoutMs ?? 60000;
  }

  get cwd(): string {
    return this.options.cwd;
  }

  /** The program, or a `not-found' error. */
  program(): string {
    const p = this.options.program();
    if (!p) {
      throw new KiaiError("the kiai program was not found (set kiai.path)", "not-found");
    }
    return p;
  }

  private start(args: string[]): ChildLike {
    const plan = spawnPlan(this.program(), args, this.platform, this.env);
    return this.spawnFn(plan.command, plan.args, {
      cwd: this.options.cwd,
      env: this.env,
      ...(plan.verbatim ? { windowsVerbatimArguments: true } : {}),
    });
  }

  private runNow(args: string[], opts: RunOptions): Promise<RunResult> {
    return new Promise<RunResult>((resolve, reject) => {
      let child: ChildLike;
      try {
        child = this.start(args);
      } catch (e) {
        reject(e instanceof KiaiError ? e : new KiaiError(String((e as Error).message ?? e), "spawn"));
        return;
      }
      let stdout = "";
      let stderr = "";
      let done = false;
      const limit = opts.timeoutMs ?? this.timeoutMs;
      const timer = setTimeout(() => {
        if (!done) {
          done = true;
          child.kill();
          reject(new KiaiError(`kiai ${args[0] ?? ""} did not answer in ${Math.round(limit / 1000)} seconds`, "timeout", null, stderr));
        }
      }, limit);
      child.stdout?.on("data", (c) => (stdout += c.toString()));
      child.stderr?.on("data", (c) => (stderr += c.toString()));
      child.on("error", (err) => {
        if (!done) {
          done = true;
          clearTimeout(timer);
          reject(new KiaiError(`kiai could not run: ${err.message}`, "spawn", null, stderr));
        }
      });
      child.on("close", (code) => {
        if (done) {
          return;
        }
        done = true;
        clearTimeout(timer);
        if (code === 0) {
          resolve({ stdout, stderr });
        } else {
          reject(new KiaiError(errorMessage(stderr, code), "exit", code, stderr));
        }
      });
    });
  }

  /**
   * Run `kiai ARGS...' and give what it printed.  One command runs at a
   * time: two that start a kernel at once could start two.
   */
  run(args: string[], opts: RunOptions = {}): Promise<RunResult> {
    const next = this.tail.then(
      () => this.runNow(args, opts),
      () => this.runNow(args, opts),
    );
    this.tail = next.catch(() => undefined);
    return next;
  }

  /** The standard output of `kiai ARGS...', without the newline at its end. */
  async text(args: string[], opts: RunOptions = {}): Promise<string> {
    return (await this.run(args, opts)).stdout.replace(/\s+$/, "");
  }

  /** The answer of the kernel to METHOD with PARAMS: `kiai call METHOD JSON'. */
  async call(method: string, params?: Record<string, unknown>, opts: RunOptions = {}): Promise<unknown> {
    const args = ["call", method];
    if (params !== undefined) {
      args.push(JSON.stringify(params));
    }
    const { stdout, stderr } = await this.run(args, opts);
    try {
      return JSON.parse(stdout);
    } catch {
      throw new KiaiError(
        `kiai call ${method} did not print JSON: ${stdout.trim().slice(0, 200) || "(nothing)"}`,
        "json",
        0,
        stderr,
      );
    }
  }

  /** Whether this `kiai' has the `board' command (its help lists it). */
  async hasBoard(): Promise<boolean> {
    if (this.board === undefined) {
      try {
        // The short help of a newer kiai names it; an older one lists
        // every command at `help', and so does `help all'.
        const names = (text: string): boolean => /^\s*kiai board\b/m.test(text);
        this.board = names(await this.text(["help"])) || names(await this.text(["help", "all"]));
      } catch {
        return false;
      }
    }
    return this.board;
  }

  /**
   * Follow the kernel's events with `kiai watch --json'.  The watch is
   * a process of its own, and goes on until disposed or the kernel ends.
   */
  watch(handlers: WatchHandlers): Disposable {
    let child: ChildLike;
    let ended = false;
    let rest = "";
    let stderr = "";
    let text = false;
    try {
      child = this.start(["watch", "--json"]);
    } catch (e) {
      const err = e instanceof KiaiError ? e : new KiaiError(String((e as Error).message ?? e), "spawn");
      queueMicrotask(() => handlers.onExit(err));
      return { dispose: () => undefined };
    }
    const end = (error: KiaiError | null) => {
      if (!ended) {
        ended = true;
        handlers.onExit(error);
      }
    };
    child.stdout?.on("data", (c) => {
      if (ended) {
        return;
      }
      rest += c.toString();
      let i: number;
      while (!ended && (i = rest.indexOf("\n")) >= 0) {
        const line = rest.slice(0, i);
        rest = rest.slice(i + 1);
        const r = parseWatchLine(line);
        if (r.kind === "event") {
          // A kiai without --json prints some events as JSON too, among
          // lines of text: after a line of text, none is taken.
          if (!text) {
            handlers.onEvent(r.event);
          }
        } else if (r.kind === "text" && !text) {
          // It goes on: when it ends, the kernel has stopped.
          text = true;
          handlers.onUnsupported(line.trim());
        }
      }
    });
    child.stderr?.on("data", (c) => (stderr += c.toString()));
    child.on("error", (err) => end(new KiaiError(`kiai could not run: ${err.message}`, "spawn", null, stderr)));
    child.on("close", (code) => end(code === 0 ? null : new KiaiError(errorMessage(stderr, code), "exit", code, stderr)));
    return {
      dispose: () => {
        if (!ended) {
          ended = true;
          child.kill();
        }
      },
    };
  }
}

/**
 * The top of the git repository that holds DIR, or null: the nearest
 * directory, from DIR up, with a `.git' in it.  No program is run.
 */
export function gitToplevel(dir: string, exists: (file: string) => boolean = (f) => fs.existsSync(f)): string | null {
  let d = path.resolve(dir);
  for (;;) {
    if (exists(path.join(d, ".git"))) {
      return d;
    }
    const up = path.dirname(d);
    if (up === d) {
      return null;
    }
    d = up;
  }
}
