// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

// The glue of extension.ts, run in node against a small stand-in for the
// `vscode' module and the stand-in for kiai.  It shows that the commands
// ask kiai for the right things; it is not Visual Studio Code.

import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import Module = require("node:module");
import * as os from "node:os";
import * as path from "node:path";
import { afterEach, beforeEach, test } from "node:test";
import type { Api } from "../extension";
import { plain } from "../format";
import type { Node } from "../tree";
import { Fake, makeFake, until } from "./fake";

interface View {
  id: string;
  visible: boolean;
  message?: string;
  description?: string;
  provider: { getChildren(n?: Node): Node[]; getTreeItem(n: Node): Record<string, unknown> };
  listeners: ((e: { visible: boolean }) => void)[];
}

class Emitter<T> {
  private listeners: ((v: T) => void)[] = [];
  event = (l: (v: T) => void) => {
    this.listeners.push(l);
    return { dispose: () => undefined };
  };
  fire(v: T): void {
    for (const l of this.listeners) {
      l(v);
    }
  }
  dispose(): void {
    this.listeners = [];
  }
}

/** A stand-in for the `vscode' module, with what the extension uses. */
function makeVscode(folder: string | undefined, settings: Record<string, unknown>) {
  const state = {
    views: new Map<string, View>(),
    commands: new Map<string, (...args: unknown[]) => unknown>(),
    context: new Map<string, unknown>(),
    errors: [] as string[],
    infos: [] as string[],
    warnings: [] as { message: string; items: string[] }[],
    /** What the person answers, in order: to warnings, quick picks, input boxes. */
    answers: [] as (string | undefined)[],
    documents: [] as { uri: { scheme: string; path: string }; getText(): string }[],
    terminals: [] as { name: string; shellPath: string; shellArgs: string[]; cwd: string }[],
    bar: { text: "", tooltip: "", command: "", shown: false, show() { this.shown = true; }, hide() { this.shown = false; }, dispose() {} },
    provider: undefined as undefined | { provideTextDocumentContent(uri: unknown): Promise<string> },
  };
  const pickLabel = (i: unknown): string => (typeof i === "string" ? i : (i as { label: string }).label);
  const api = {
    l10n: { t: plain },
    EventEmitter: Emitter,
    TreeItem: class {
      constructor(public label: string, public collapsibleState: number) {}
    },
    ThemeIcon: class {
      constructor(public id: string, public color?: unknown) {}
    },
    ThemeColor: class {
      constructor(public id: string) {}
    },
    TreeItemCollapsibleState: { None: 0, Collapsed: 1, Expanded: 2 },
    StatusBarAlignment: { Left: 1, Right: 2 },
    ProgressLocation: { Notification: 15 },
    Uri: { from: (c: { scheme: string; path: string }) => ({ ...c, toString: () => `${c.scheme}:${c.path}` }) },
    workspace: {
      workspaceFolders: folder ? [{ uri: { fsPath: folder } }] : undefined,
      getConfiguration: () => ({ get: (k: string, d: unknown) => (k in settings ? settings[k] : d) }),
      registerTextDocumentContentProvider: (_s: string, p: typeof state.provider) => {
        state.provider = p;
        return { dispose: () => undefined };
      },
      get textDocuments() {
        return state.documents;
      },
      openTextDocument: async (uri: { scheme: string; path: string }) => {
        const text = (await state.provider?.provideTextDocumentContent(uri)) ?? "";
        const doc = { uri, getText: () => text };
        state.documents = state.documents.filter((d) => d.uri.path !== uri.path).concat(doc);
        return doc;
      },
    },
    window: {
      createTreeView: (id: string, o: { treeDataProvider: View["provider"] }) => {
        const v: View = { id, visible: false, provider: o.treeDataProvider, listeners: [] };
        state.views.set(id, v);
        return Object.assign(v, {
          onDidChangeVisibility: (l: (e: { visible: boolean }) => void) => {
            v.listeners.push(l);
            return { dispose: () => undefined };
          },
          dispose: () => undefined,
        });
      },
      createStatusBarItem: () => state.bar,
      showErrorMessage: async (m: string) => {
        state.errors.push(m);
        return undefined;
      },
      showInformationMessage: async (m: string) => {
        state.infos.push(m);
        return undefined;
      },
      showWarningMessage: async (m: string, ...rest: unknown[]) => {
        const items = rest.filter((r): r is string => typeof r === "string");
        state.warnings.push({ message: m, items });
        return state.answers.shift();
      },
      showQuickPick: async (items: unknown[]) => {
        const want = state.answers.shift();
        return items.find((i) => pickLabel(i) === want);
      },
      showInputBox: async () => state.answers.shift(),
      showTextDocument: async () => undefined,
      withProgress: async (_o: unknown, f: () => Promise<unknown>) => f(),
      createTerminal: (o: { name: string; shellPath: string; shellArgs: string[]; cwd: string }) => {
        state.terminals.push(o);
        return { show: () => undefined };
      },
    },
    commands: {
      registerCommand: (id: string, f: (...args: unknown[]) => unknown) => {
        state.commands.set(id, f);
        return { dispose: () => undefined };
      },
      executeCommand: async (id: string, ...args: unknown[]) => {
        if (id === "setContext") {
          state.context.set(args[0] as string, args[1]);
          return undefined;
        }
        return state.commands.get(id)?.(...args);
      },
    },
  };
  const open = (id: string): void => {
    const v = state.views.get(id);
    assert.ok(v);
    v.visible = true;
    for (const l of v.listeners) {
      l({ visible: true });
    }
  };
  return { api, state, open };
}

type Mock = ReturnType<typeof makeVscode>;

let fake: Fake;
let repo: string;
let mock: Mock;
let subscriptions: { dispose(): unknown }[];
let api: Api;

const loader = Module as unknown as { _load: (request: string, ...rest: unknown[]) => unknown };
const realLoad = loader._load;

function start(folder: string | undefined): void {
  mock = makeVscode(folder, { path: fake.program, pollInterval: 1 });
  loader._load = function (this: unknown, request: string, ...rest: unknown[]) {
    return request === "vscode" ? mock.api : realLoad.call(this, request, ...rest);
  };
  const file = require.resolve("../extension");
  delete require.cache[file];
  const extension = require("../extension") as { activate(c: { subscriptions: { dispose(): unknown }[] }): Api };
  subscriptions = [];
  api = extension.activate({ subscriptions });
}

const run = (id: string, ...args: unknown[]): Promise<unknown> => mock.api.commands.executeCommand(id, ...args) as Promise<unknown>;
const called = (method: string): string[][] => fake.calls().filter((a) => a[0] === "call" && a[1] === method);
const view = (id: string): View => mock.state.views.get(id) as View;

beforeEach(() => {
  fake = makeFake();
  repo = fs.mkdtempSync(path.join(os.tmpdir(), "kiai-repo-"));
  fs.mkdirSync(path.join(repo, ".git"));
});
afterEach(() => {
  for (const s of subscriptions ?? []) {
    s.dispose();
  }
  loader._load = realLoad;
  fake.remove();
  fs.rmSync(repo, { recursive: true, force: true });
});

test("activation asks nothing of kiai, and registers every command of the manifest", async () => {
  start(repo);
  await new Promise((r) => setTimeout(r, 150));
  assert.deepEqual(fake.calls(), []);
  assert.equal(mock.state.context.get("kiai.hasFolder"), true);
  assert.equal(mock.state.context.get("kiai.isRepository"), true);
  assert.equal(mock.state.context.get("kiai.loaded"), false);
  assert.equal(mock.state.bar.text, "kiAI");
  assert.equal(mock.state.bar.shown, true);
  const manifest = JSON.parse(fs.readFileSync(path.resolve(__dirname, "..", "..", "package.json"), "utf8")) as {
    contributes: { commands: { command: string }[]; views: { kiai: { id: string }[] } };
  };
  assert.deepEqual([...mock.state.commands.keys()].sort(), manifest.contributes.commands.map((c) => c.command).sort());
  assert.deepEqual([...mock.state.views.keys()].sort(), manifest.contributes.views.kiai.map((v) => v.id).sort());
});

test("opening a view reads the state: the items, the status bar, the request for a permission", async () => {
  start(repo);
  mock.state.answers.push("Allow");
  mock.open("kiai.tasks");
  await until(() => api.session.issues.length === 2, 5000, "the state and the issues");
  await until(() => called("permission.respond").length === 1, 5000, "the answer");
  assert.equal(mock.state.context.get("kiai.loaded"), true);
  const tasks = view("kiai.tasks").provider.getChildren();
  assert.deepEqual(tasks.map((n) => n.ref), ["t3", "t2", "t1"]);
  const item = view("kiai.tasks").provider.getTreeItem(tasks[2] as Node);
  assert.equal(item.label, "Add a parser");
  assert.equal(item.description, "t1 · running · claude · implementer");
  assert.equal(item.contextValue, "task:running");
  assert.equal((item.iconPath as { id: string }).id, "sync~spin");
  assert.equal((item.command as { command: string }).command, "kiai.showLog");
  const runs = view("kiai.autopilot").provider.getChildren();
  assert.equal(runs.length, 1);
  assert.equal(view("kiai.autopilot").provider.getTreeItem(runs[0] as Node).collapsibleState, 1);
  assert.deepEqual(view("kiai.autopilot").provider.getChildren(runs[0]).map((n) => n.description), ["03:04:05", "03:14:05"]);
  assert.deepEqual(view("kiai.issues").provider.getChildren().map((n) => n.ref), ["I1", "I2"]);
  const left = view("kiai.issues").provider.getTreeItem(view("kiai.issues").provider.getChildren()[0] as Node);
  assert.equal(left.description, "I1 · left out");
  assert.equal(left.contextValue, "issue:left_out");
  assert.equal((left.iconPath as { id: string }).id, "circle-slash");
  assert.deepEqual(view("kiai.agents").provider.getChildren().map((n) => n.description), ["ready", "Install the Codex CLI"]);
  assert.equal(mock.state.bar.text, "kiAI $(sync~spin) 2 $(bell) 1");
  assert.equal(mock.state.bar.command, "kiai.focus");
  // The request, with the agent's own answers as buttons.
  assert.deepEqual(mock.state.warnings[0], {
    message: 'codex (t2) asks: Run npm test: {"command":"npm test"}',
    items: ["Allow", "Reject"],
  });
  assert.deepEqual(called("permission.respond")[0]?.[2], '{"id":"p1","option":"allow"}');
  assert.deepEqual(mock.state.errors, []);
});

test("the commands ask kiai for what they say", async () => {
  start(repo);
  mock.open("kiai.tasks");
  await until(() => api.session.issues.length === 2, 5000, "the state and the issues");
  const tasks = view("kiai.tasks").provider.getChildren();
  const issues = view("kiai.issues").provider.getChildren();
  const runs = view("kiai.autopilot").provider.getChildren();

  mock.state.answers.push("claude", "Write the parser");
  await run("kiai.newTask");
  assert.equal(called("task.create")[0]?.[2], '{"agent":"claude","prompt":"Write the parser","start":true}');
  assert.ok(mock.state.infos.includes("kiAI: started the task t7."));

  mock.state.answers.push("And the tests");
  await run("kiai.sendTask", tasks[2]);
  assert.equal(called("task.send")[0]?.[2], '{"id":"t1","text":"And the tests"}');

  await run("kiai.cancelTask", tasks[2]);
  assert.equal(called("task.cancel")[0]?.[2], '{"id":"t1"}');

  // Without the confirmation nothing is deleted.
  mock.state.answers.push(undefined);
  await run("kiai.deleteTask", tasks[0]);
  assert.equal(called("task.delete").length, 0);
  mock.state.answers.push("Delete");
  await run("kiai.deleteTask", tasks[0]);
  assert.equal(called("task.delete")[0]?.[2], '{"id":"t3"}');

  mock.state.answers.push("Adopt");
  await run("kiai.adoptTask", tasks[0]);
  assert.equal(called("task.adopt")[0]?.[2], '{"id":"t3"}');
  assert.ok(mock.state.infos.includes("kiAI: adopted the work of t3 as abc1234."));

  await run("kiai.takeIssue", issues[1]);
  assert.equal(called("auto.issues")[0]?.[2], '{"only":["I2"]}');
  assert.ok(mock.state.infos.includes("kiAI: started the run a2."));

  mock.state.answers.push(undefined);
  await run("kiai.takeAll");
  assert.equal(called("auto.issues").length, 1);
  mock.state.answers.push("Take them on");
  await run("kiai.takeAll");
  assert.equal(called("auto.issues")[1]?.[2], "{}");

  mock.state.answers.push("Make it faster");
  await run("kiai.takeGoal");
  assert.equal(called("auto.start")[0]?.[2], '{"goal":"Make it faster"}');

  await run("kiai.stopRun", runs[0]);
  assert.equal(called("auto.stop")[0]?.[2], '{"id":"a1"}');

  mock.state.answers.push("A title", "A body");
  await run("kiai.newIssue");
  assert.equal(called("issue.add")[0]?.[2], '{"title":"A title","body":"A body"}');
  assert.ok(mock.state.infos.includes("kiAI: filed the issue I9."));

  mock.state.answers.push("Run the tests", "All your projects");
  await run("kiai.teachLesson");
  assert.equal(called("lesson.add")[0]?.[2], '{"text":"Run the tests","all":true}');

  // From the palette, with no item: a pick.
  mock.state.answers.push("Check the parser", "More");
  await run("kiai.sendTask");
  assert.equal(called("task.send")[1]?.[2], '{"id":"t2","text":"More"}');
  assert.deepEqual(mock.state.errors, []);
});

test("logs, diffs and what a command printed open as documents", async () => {
  start(repo);
  mock.open("kiai.tasks");
  await until(() => api.session.issues.length === 2, 5000, "the state and the issues");
  const tasks = view("kiai.tasks").provider.getChildren();
  const runs = view("kiai.autopilot").provider.getChildren();
  const last = () => mock.state.documents.at(-1);

  await run("kiai.showLog", tasks[2]);
  assert.equal(last()?.uri.path, "/task/t1.log");
  assert.equal(last()?.getText(), "t1  running  claude  implementer\nAdd a parser\n\n── user  03:04:05\nDo it\n");
  assert.equal(called("task.transcript")[0]?.[2], '{"id":"t1"}');

  await run("kiai.showLog", runs[0]?.children[0]);
  assert.equal(last()?.uri.path, "/run/a1.log");
  assert.match(last()?.getText() ?? "", /03:14:05 {2}Checking: codex/);

  await run("kiai.showDiff", tasks[2]);
  assert.equal(last()?.uri.path, "/diff/t1.diff");
  assert.equal(last()?.getText(), "diff --git a/x b/x\n+new\n");

  await run("kiai.showStats");
  assert.equal(last()?.uri.path, "/text/stats.txt");
  assert.equal(last()?.getText(), "Agents\n  claude  3 tasks\n");

  await run("kiai.doctor");
  assert.match(last()?.getText() ?? "", /^kiai 0\.6\.0/);

  await run("kiai.showLessons");
  assert.match(last()?.getText() ?? "", /^Y1 {3}all your projects {2}Be brief/);

  await run("kiai.openShell");
  await run("kiai.openBoard");
  assert.deepEqual(mock.state.terminals.map((x) => [x.shellPath, x.shellArgs.join(" "), x.cwd]), [
    [fake.program, "sh", repo],
    [fake.program, "edit -t", repo],
  ]);
  assert.deepEqual(mock.state.errors, []);
});

test("an error of kiai is shown, in a message and in the views", async () => {
  start(repo);
  fake.write("down", "the kernel did not start\n");
  await run("kiai.refresh");
  assert.deepEqual(mock.state.errors, ["kiAI: the kernel did not start"]);
  assert.equal(view("kiai.tasks").message, "kiai: the kernel did not start");
  fs.rmSync(path.join(fake.dir, "down"));
  await run("kiai.refresh");
  assert.equal(view("kiai.tasks").message, undefined);
  // An error of one command.
  fake.write("state.json", JSON.stringify({ tasks: [{ id: "t1", title: "x", status: "running" }], agents: [], autos: [] }));
  await run("kiai.refresh");
  await run("kiai.showStats");
  fake.write("down", "no task t1\n");
  await run("kiai.cancelTask", view("kiai.tasks").provider.getChildren()[0]);
  assert.equal(mock.state.errors.at(-1), "kiAI: no task t1");
});

test("an older kiai, without issue.list: one message that kiAI must be updated", async () => {
  start(repo);
  fake.write("old", "1");
  await run("kiai.refresh");
  const message = "this kiAI is too old for the extension. Update kiAI Emacs: its kiai command has no issue.list.";
  assert.deepEqual(mock.state.errors, [`kiAI: ${message}`]);
  assert.equal(view("kiai.issues").message, `kiai: ${message}`);
});

test("a document the editor opens again by itself does not start the kernel", async () => {
  start(repo);
  const text = await mock.state.provider?.provideTextDocumentContent(mock.api.Uri.from({ scheme: "kiai", path: "/task/t1.log" }));
  assert.match(text ?? "", /has not been started/);
  assert.deepEqual(fake.calls(), []);
});

test("after `Stop kernel' nothing is asked until the person asks again", async () => {
  start(repo);
  mock.open("kiai.tasks");
  await until(() => api.session.issues.length === 2, 5000, "the state and the issues");
  await run("kiai.stopKernel");
  assert.deepEqual(fake.calls().at(-1), ["stop"]);
  assert.equal(api.session.engaged, false);
  assert.equal(mock.state.context.get("kiai.loaded"), false);
  assert.deepEqual(view("kiai.tasks").provider.getChildren(), []);
  const n = fake.calls().length;
  await new Promise((r) => setTimeout(r, 1300));
  assert.equal(fake.calls().length, n);
  await run("kiai.refresh");
  assert.equal(api.session.state?.tasks.length, 3);
});

test("in a folder that is not a git repository, kiai is not run", async () => {
  const plainDir = fs.mkdtempSync(path.join(os.tmpdir(), "kiai-plain-"));
  try {
    start(plainDir);
    assert.equal(mock.state.context.get("kiai.isRepository"), false);
    assert.equal(mock.state.bar.shown, false);
    mock.open("kiai.tasks");
    await run("kiai.refresh");
    await run("kiai.newTask");
    assert.deepEqual(mock.state.errors, ["kiAI: this folder is not a git repository.", "kiAI: this folder is not a git repository."]);
    assert.deepEqual(fake.calls(), []);
  } finally {
    fs.rmSync(plainDir, { recursive: true, force: true });
  }
});

test("without a folder, the commands say to open one", async () => {
  start(undefined);
  assert.equal(mock.state.context.get("kiai.hasFolder"), false);
  await run("kiai.takeAll");
  assert.deepEqual(mock.state.errors, ["kiAI: open a folder first."]);
  assert.deepEqual(fake.calls(), []);
});
