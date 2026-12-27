// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

// The glue to Visual Studio Code.  What is shown is computed in
// model.ts, format.ts and tree.ts; kiAI is run by kiai.ts and session.ts.

import * as os from "node:os";
import * as vscode from "vscode";
import { permissionMessage, runLogText, statusBar, statusWord, transcriptText } from "./format";
import { fileExists, gitToplevel, Kiai, resolveProgram } from "./kiai";
import { counts, liveRunStatuses, liveTaskStatuses, obj, parseLessons, parseRuns, parseTask, parseTranscript, Permission, str } from "./model";
import { IssueSource, nodeExec, Session } from "./session";
import { agentNodes, issueNodes, Node, runNodes, taskNodes } from "./tree";

const t = vscode.l10n.t;
const scheme = "kiai";

class NodeProvider implements vscode.TreeDataProvider<Node> {
  private readonly emitter = new vscode.EventEmitter<Node | undefined>();
  readonly onDidChangeTreeData = this.emitter.event;

  constructor(readonly roots: () => Node[]) {}

  refresh(): void {
    this.emitter.fire(undefined);
  }

  getTreeItem(n: Node): vscode.TreeItem {
    const item = new vscode.TreeItem(
      n.label,
      n.children.length > 0 ? vscode.TreeItemCollapsibleState.Collapsed : vscode.TreeItemCollapsibleState.None,
    );
    item.id = n.key;
    item.description = n.description;
    item.tooltip = n.tooltip;
    item.contextValue = n.context;
    if (n.icon) {
      item.iconPath = new vscode.ThemeIcon(n.icon, n.color ? new vscode.ThemeColor(n.color) : undefined);
    }
    if (n.open) {
      item.command = { command: n.open, title: "", arguments: [n] };
    }
    return item;
  }

  getChildren(n?: Node): Node[] {
    return n ? n.children : this.roots();
  }
}

/** The read-only documents: logs, diffs, and what a command printed. */
class Documents implements vscode.TextDocumentContentProvider {
  private readonly emitter = new vscode.EventEmitter<vscode.Uri>();
  readonly onDidChange = this.emitter.event;
  private readonly texts = new Map<string, string>();
  private readonly statuses = new Map<string, string>();
  private readonly timers = new Map<string, ReturnType<typeof setTimeout>>();
  private wasLoaded = false;

  constructor(
    private readonly kiai: Kiai,
    private readonly session: Session,
  ) {}

  static uri(kind: "task" | "run" | "diff" | "text", name: string): vscode.Uri {
    const ext = kind === "diff" ? "diff" : kind === "text" ? "txt" : "log";
    return vscode.Uri.from({ scheme, path: `/${kind}/${name}.${ext}` });
  }

  private static parts(uri: vscode.Uri): { kind: string; name: string } {
    const m = /^\/([a-z]+)\/(.+)\.[a-z]+$/.exec(uri.path);
    return { kind: m?.[1] ?? "", name: m?.[2] ?? "" };
  }

  setText(name: string, text: string): vscode.Uri {
    const uri = Documents.uri("text", name);
    this.texts.set(name, text);
    this.emitter.fire(uri);
    return uri;
  }

  async provideTextDocumentContent(uri: vscode.Uri): Promise<string> {
    const { kind, name } = Documents.parts(uri);
    if (kind !== "text" && !this.session.engaged) {
      // A document that the editor opens again by itself asks nothing:
      // asking would start the kernel.
      return t("kiAI has not been started for this folder. Refresh the kiAI view to read this.");
    }
    try {
      switch (kind) {
        case "text":
          return this.texts.get(name) ?? "";
        case "run": {
          // The state has the log of every run.
          let run = this.session.state?.runs.find((r) => r.id === name);
          if (!run) {
            run = parseRuns(await this.kiai.call("auto.list")).find((r) => r.id === name);
          }
          return run ? runLogText(run, t) : t("No run {0}.", name);
        }
        case "task": {
          const entries = parseTranscript(await this.kiai.call("task.transcript", { id: name }));
          const task = this.session.state?.tasks.find((x) => x.id === name);
          this.statuses.set(name, task?.status ?? "");
          return transcriptText(task, entries, t);
        }
        case "diff": {
          const diff = str(obj(await this.kiai.call("task.diff", { id: name })).diff);
          return diff || t("Task {0} changed nothing yet.", name);
        }
        default:
          return "";
      }
    } catch (e) {
      return `kiai: ${e instanceof Error ? e.message : String(e)}`;
    }
  }

  private open(): { uri: vscode.Uri; kind: string; name: string }[] {
    return vscode.workspace.textDocuments
      .filter((d) => d.uri.scheme === scheme)
      .map((d) => ({ uri: d.uri, ...Documents.parts(d.uri) }));
  }

  /** Read URI again, if it is open: what it shows may be old. */
  reload(uri: vscode.Uri): void {
    this.emitter.fire(uri);
  }

  /** The state changed: show the logs that are open again. */
  stateChanged(): void {
    const loaded = this.session.state !== undefined;
    const first = loaded && !this.wasLoaded;
    this.wasLoaded = loaded;
    for (const d of this.open()) {
      if (first && d.kind !== "text") {
        this.emitter.fire(d.uri);
      } else if (d.kind === "run") {
        this.emitter.fire(d.uri);
      } else if (d.kind === "task") {
        const status = this.session.state?.tasks.find((x) => x.id === d.name)?.status ?? "";
        // With the kernel's events, `entryAdded' says when to read again.
        const polled = this.session.mode !== "events" && liveTaskStatuses.includes(status);
        if (polled || status !== (this.statuses.get(d.name) ?? "")) {
          this.emitter.fire(d.uri);
        }
      }
    }
  }

  /** The transcript of TASK got an entry: read it again, soon. */
  entryAdded(task: string): void {
    const d = this.open().find((x) => x.kind === "task" && x.name === task);
    if (!d || this.timers.has(task)) {
      return;
    }
    this.timers.set(
      task,
      setTimeout(() => {
        this.timers.delete(task);
        this.emitter.fire(d.uri);
      }, 700),
    );
  }

  dispose(): void {
    for (const timer of this.timers.values()) {
      clearTimeout(timer);
    }
    this.emitter.dispose();
  }
}

export interface Api {
  session: Session;
  roots: { autopilot: () => Node[]; tasks: () => Node[]; issues: () => Node[]; agents: () => Node[] };
}

export function activate(context: vscode.ExtensionContext): Api {
  const folder = vscode.workspace.workspaceFolders?.[0]?.uri.fsPath ?? "";
  const repository = folder ? gitToplevel(folder) !== null : false;
  void vscode.commands.executeCommand("setContext", "kiai.hasFolder", folder.length > 0);
  void vscode.commands.executeCommand("setContext", "kiai.isRepository", repository);

  const config = () => vscode.workspace.getConfiguration("kiai");
  const kiai = new Kiai({
    cwd: folder,
    program: () =>
      resolveProgram(config().get<string>("path", "kiai"), {
        platform: process.platform,
        env: process.env,
        home: os.homedir(),
        exists: fileExists,
      }),
  });
  const session = new Session({
    kiai,
    pollMs: Math.max(1, config().get<number>("pollInterval", 3)) * 1000,
    issueSource: () => config().get<IssueSource>("issues.source", "auto"),
  });
  const documents = new Documents(kiai, session);
  context.subscriptions.push(
    { dispose: () => session.dispose() },
    documents,
    vscode.workspace.registerTextDocumentContentProvider(scheme, documents),
  );

  // The views.

  const roots = {
    autopilot: () => runNodes(session.state?.runs ?? [], t),
    tasks: () => taskNodes(session.state?.tasks ?? [], t),
    issues: () => (session.state ? issueNodes(session.issues, session.state.runs, t) : []),
    agents: () => agentNodes(session.state, t),
  };
  const providers = {
    autopilot: new NodeProvider(roots.autopilot),
    tasks: new NodeProvider(roots.tasks),
    issues: new NodeProvider(roots.issues),
    agents: new NodeProvider(roots.agents),
  };
  const views = [
    vscode.window.createTreeView("kiai.autopilot", { treeDataProvider: providers.autopilot, showCollapseAll: true }),
    vscode.window.createTreeView("kiai.tasks", { treeDataProvider: providers.tasks }),
    vscode.window.createTreeView("kiai.issues", { treeDataProvider: providers.issues }),
    vscode.window.createTreeView("kiai.agents", { treeDataProvider: providers.agents }),
  ];
  context.subscriptions.push(...views);

  // An error is shown once, though a command and the session both report it.
  let shown = { message: "", at: 0 };
  const fail = (e: unknown): void => {
    const message = e instanceof Error ? e.message : String(e);
    if (message === shown.message && Date.now() - shown.at < 1500) {
      return;
    }
    shown = { message, at: Date.now() };
    void vscode.window.showErrorMessage(`kiAI: ${message}`);
  };

  // True after `Stop kernel', until the person asks for kiAI again.
  let stoppedByPerson = false;

  // Nothing is asked of kiAI until a view is opened: asking starts the kernel.
  const visibility = (): void => {
    const visible = views.some((v) => v.visible);
    session.setVisible(visible);
    if (visible && repository && !session.engaged && !stoppedByPerson) {
      void session.engage();
    }
  };
  for (const v of views) {
    context.subscriptions.push(
      v.onDidChangeVisibility((e) => {
        if (e.visible) {
          // Opening the view again asks again.
          stoppedByPerson = false;
        }
        visibility();
      }),
    );
  }

  // The status bar.

  const bar = vscode.window.createStatusBarItem(vscode.StatusBarAlignment.Left, 0);
  bar.command = "kiai.focus";
  context.subscriptions.push(bar);

  // Requests for a permission.

  const asked = new Set<string>();
  const answer = async (p: Permission, option: string): Promise<void> => {
    try {
      await kiai.call("permission.respond", { id: p.id, option });
    } catch (e) {
      fail(e);
    }
    void session.refresh(false);
  };
  const ask = (p: Permission): void => {
    const task = session.state?.tasks.find((x) => x.id === p.task);
    const names = p.options.map((o) => o.name);
    void vscode.window.showWarningMessage(permissionMessage(p.title, p.detail, task, t), ...names).then((name) => {
      const o = p.options.find((x) => x.name === name);
      if (o) {
        void answer(p, o.optionId);
      }
    });
  };

  const show = (): void => {
    const state = session.state;
    void vscode.commands.executeCommand("setContext", "kiai.loaded", state !== undefined);
    for (const p of Object.values(providers)) {
      p.refresh();
    }
    const message = session.stopped
      ? t("The kernel of this project stopped. Refresh to start it again.")
      : session.error
        ? `kiai: ${session.error.message}`
        : undefined;
    for (const v of views) {
      v.message = message;
    }
    if (views[2]) {
      views[2].description = state ? (session.issuesFrom === "github" ? "GitHub" : t("project memory")) : undefined;
    }
    const s = statusBar(state, counts(state), t);
    bar.text = s.text;
    bar.tooltip = s.tooltip;
    if (repository) {
      bar.show();
    } else {
      bar.hide();
    }
    for (const p of state?.permissions ?? []) {
      if (!asked.has(p.id)) {
        asked.add(p.id);
        ask(p);
      }
    }
    documents.stateChanged();
  };
  context.subscriptions.push(
    session.onChange(show),
    session.onEntry((task) => documents.entryAdded(task)),
    session.onError(fail),
  );
  show();
  visibility();

  // Commands.

  /** Run F; an error of kiai is shown, never lost. */
  const guard = async <R>(f: () => Promise<R>): Promise<R | undefined> => {
    try {
      return await f();
    } catch (e) {
      fail(e);
      return undefined;
    }
  };

  /** True when there is a repository to work on; else say why not. */
  const ready = (): boolean => {
    if (!folder) {
      void vscode.window.showErrorMessage(t("kiAI: open a folder first."));
      return false;
    }
    if (!repository) {
      void vscode.window.showErrorMessage(t("kiAI: this folder is not a git repository."));
      return false;
    }
    stoppedByPerson = false;
    return true;
  };

  /** The state, asked for if it was not yet. */
  const loaded = async (): Promise<boolean> => {
    if (!session.state) {
      await session.refresh(true);
    }
    if (!session.state && session.error) {
      fail(session.error);
    }
    return session.state !== undefined;
  };

  const pick = async (items: { label: string; description: string; ref: string }[], placeHolder: string, none: string): Promise<string | undefined> => {
    if (items.length === 0) {
      void vscode.window.showInformationMessage(none);
      return undefined;
    }
    return (await vscode.window.showQuickPick(items, { placeHolder }))?.ref;
  };

  const pickTask = async (n: Node | undefined, placeHolder: string, statuses?: string[]): Promise<string | undefined> => {
    if (n?.kind === "task") {
      return n.ref;
    }
    if (!(await loaded())) {
      return undefined;
    }
    const tasks = [...(session.state?.tasks ?? [])].reverse().filter((x) => !statuses || statuses.includes(x.status));
    return pick(
      tasks.map((x) => ({ label: x.title || x.id, description: `${x.id} · ${statusWord(x.status, t)} · ${x.agent}`, ref: x.id })),
      placeHolder,
      t("kiAI: no such task."),
    );
  };

  const openDocument = async (uri: vscode.Uri): Promise<void> => {
    documents.reload(uri);
    const doc = await vscode.workspace.openTextDocument(uri);
    await vscode.window.showTextDocument(doc, { preview: false });
  };

  const showText = async (name: string, text: string): Promise<void> => {
    await openDocument(documents.setText(name, text));
  };

  const started = (v: unknown): void => {
    const runs = parseRuns(Array.isArray(v) ? v : [v]);
    if (runs.length === 0) {
      void vscode.window.showInformationMessage(t("kiAI: no open issue to take on."));
    } else if (runs.length === 1) {
      void vscode.window.showInformationMessage(t("kiAI: started the run {0}.", (runs[0]?.id ?? "")));
    } else {
      void vscode.window.showInformationMessage(t("kiAI: started {0} runs.", runs.length));
    }
  };

  const terminal = (name: string, args: string[]): void => {
    const term = vscode.window.createTerminal({ name, cwd: folder, shellPath: kiai.program(), shellArgs: args });
    term.show();
  };

  const commands: Record<string, (n?: Node) => Promise<void>> = {
    "kiai.focus": async () => {
      await vscode.commands.executeCommand("workbench.view.extension.kiai");
    },

    "kiai.refresh": async () => {
      if (ready()) {
        await session.refresh(true);
        if (session.error) {
          fail(session.error);
        }
      }
    },

    "kiai.takeAll": async () => {
      if (!ready()) {
        return;
      }
      const yes = t("Take them on");
      const choice = await vscode.window.showWarningMessage(
        t("Take on every open issue of this project?"),
        { modal: true, detail: t("kiAI starts agents that work on each issue, checks their work and merges it.") },
        yes,
      );
      if (choice === yes) {
        await guard(async () => started(await kiai.call("auto.issues", {})));
        await session.refresh(true);
      }
    },

    "kiai.takeGoal": async () => {
      if (!ready()) {
        return;
      }
      const goal = await vscode.window.showInputBox({ prompt: t("The goal for kiAI to take on"), ignoreFocusOut: true });
      if (goal?.trim()) {
        await guard(async () => started(await kiai.call("auto.start", { goal: goal.trim() })));
        await session.refresh(true);
      }
    },

    "kiai.takeIssue": async (n) => {
      if (!ready()) {
        return;
      }
      let ref = n?.kind === "issue" ? n.ref : undefined;
      if (!ref && (await loaded())) {
        ref = await pick(
          session.issues.map((i) => ({ label: i.title || i.ref, description: i.ref, ref: i.ref })),
          t("The issue for kiAI to take on"),
          t("kiAI: no open issue to take on."),
        );
      }
      if (ref) {
        const only = [ref];
        await guard(async () => started(await kiai.call("auto.issues", { only })));
        await session.refresh(true);
      }
    },

    "kiai.stopRun": async (n) => {
      if (!ready()) {
        return;
      }
      let id = n?.kind === "run" || n?.kind === "line" ? n.ref : undefined;
      if (!id && (await loaded())) {
        id = await pick(
          [...(session.state?.runs ?? [])]
            .reverse()
            .filter((r) => liveRunStatuses.includes(r.status))
            .map((r) => ({ label: [r.issue, r.title].filter(Boolean).join(" ") || r.id, description: `${r.id} · ${statusWord(r.status, t)}`, ref: r.id })),
          t("The run to stop"),
          t("kiAI: no run is going."),
        );
      }
      if (id) {
        const run = id;
        await guard(() => kiai.call("auto.stop", { id: run }));
        await session.refresh(false);
      }
    },

    "kiai.newTask": async () => {
      if (!ready() || !(await loaded())) {
        return;
      }
      const agents = session.state?.agents ?? [];
      const agent = await vscode.window.showQuickPick(
        agents.map((a) => ({
          label: a.name,
          description: a.available && !a.note ? t("ready") : a.note || t("unavailable"),
        })),
        { placeHolder: t("The agent for the task") },
      );
      if (!agent) {
        return;
      }
      const prompt = await vscode.window.showInputBox({ prompt: t("What {0} is to do", agent.label), ignoreFocusOut: true });
      if (prompt?.trim()) {
        const made = await guard(() => kiai.call("task.create", { agent: agent.label, prompt: prompt.trim(), start: true }));
        if (made) {
          void vscode.window.showInformationMessage(t("kiAI: started the task {0}.", parseTask(made).id));
        }
        await session.refresh(false);
      }
    },

    "kiai.sendTask": async (n) => {
      if (!ready()) {
        return;
      }
      const id = await pickTask(n, t("The task to send more to"));
      if (!id) {
        return;
      }
      const text = await vscode.window.showInputBox({ prompt: t("More for the task {0}", id), ignoreFocusOut: true });
      if (text?.trim()) {
        await guard(() => kiai.call("task.send", { id, text: text.trim() }));
        await session.refresh(false);
      }
    },

    "kiai.cancelTask": async (n) => {
      if (!ready()) {
        return;
      }
      const id = await pickTask(n, t("The task to cancel"), ["draft", ...liveTaskStatuses]);
      if (id) {
        await guard(() => kiai.call("task.cancel", { id }));
        await session.refresh(false);
      }
    },

    "kiai.deleteTask": async (n) => {
      if (!ready()) {
        return;
      }
      const id = await pickTask(n, t("The task to delete"));
      if (!id) {
        return;
      }
      const yes = t("Delete");
      const choice = await vscode.window.showWarningMessage(
        t("Delete the task {0}?", id),
        { modal: true, detail: t("Its transcript and its worktree go with it.") },
        yes,
      );
      if (choice === yes) {
        await guard(() => kiai.call("task.delete", { id }));
        await session.refresh(false);
      }
    },

    "kiai.adoptTask": async (n) => {
      if (!ready()) {
        return;
      }
      const id = await pickTask(n, t("The task whose work to adopt"), ["done", "failed", "stopped"]);
      if (!id) {
        return;
      }
      const yes = t("Adopt");
      const choice = await vscode.window.showWarningMessage(
        t("Adopt the work of the task {0} into your branch?", id),
        { modal: true },
        yes,
      );
      if (choice === yes) {
        const r = await guard(() => kiai.call("task.adopt", { id }));
        if (r) {
          void vscode.window.showInformationMessage(t("kiAI: adopted the work of {0} as {1}.", id, str(obj(r).commit) || "?"));
        }
        await session.refresh(false);
      }
    },

    "kiai.showLog": async (n) => {
      if (!ready() || !(await loaded())) {
        return;
      }
      if (n?.kind === "run" || n?.kind === "line") {
        await openDocument(Documents.uri("run", n.ref));
        return;
      }
      if (n?.kind === "task") {
        await openDocument(Documents.uri("task", n.ref));
        return;
      }
      const items = [
        ...[...(session.state?.runs ?? [])].reverse().map((r) => ({
          label: [r.issue, r.title].filter(Boolean).join(" ") || r.id,
          description: `${t("run")} ${r.id} · ${statusWord(r.status, t)}`,
          ref: `run/${r.id}`,
        })),
        ...[...(session.state?.tasks ?? [])].reverse().map((x) => ({
          label: x.title || x.id,
          description: `${t("task")} ${x.id} · ${statusWord(x.status, t)} · ${x.agent}`,
          ref: `task/${x.id}`,
        })),
      ];
      const ref = await pick(items, t("The run or task whose log to show"), t("kiAI: no run and no task yet."));
      if (ref) {
        const [kind, id] = ref.split("/");
        await openDocument(Documents.uri(kind === "run" ? "run" : "task", id ?? ""));
      }
    },

    "kiai.showDiff": async (n) => {
      if (!ready() || !(await loaded())) {
        return;
      }
      const id = await pickTask(n, t("The task whose diff to show"));
      if (id) {
        await openDocument(Documents.uri("diff", id));
      }
    },

    "kiai.newIssue": async () => {
      if (!ready() || !(await loaded())) {
        return;
      }
      let github = false;
      if (session.issuesFrom === "github") {
        const onGithub = t("On GitHub (gh issue create)");
        const where = await vscode.window.showQuickPick([onGithub, t("In the project memory")], {
          placeHolder: t("Where to record the issue"),
        });
        if (!where) {
          return;
        }
        github = where === onGithub;
      }
      const title = await vscode.window.showInputBox({ prompt: t("The title of the issue"), ignoreFocusOut: true });
      if (!title?.trim()) {
        return;
      }
      const body = await vscode.window.showInputBox({ prompt: t("What the issue is about (may be empty)"), ignoreFocusOut: true });
      if (body === undefined) {
        return;
      }
      if (github) {
        const r = await nodeExec("gh", ["issue", "create", "--title", title.trim(), "--body", body], folder);
        if (r.code === 0) {
          void vscode.window.showInformationMessage(t("kiAI: opened {0}.", r.stdout.trim()));
        } else {
          void vscode.window.showErrorMessage(t("kiAI: gh issue create failed."));
        }
      } else {
        const r = await guard(() => kiai.call("memory.add", { kind: "issue", title: title.trim(), body }));
        if (r) {
          void vscode.window.showInformationMessage(t("kiAI: recorded the issue {0}.", str(obj(r).id)));
        }
      }
      await session.refresh(true);
    },

    "kiai.teachLesson": async () => {
      if (!ready()) {
        return;
      }
      const text = await vscode.window.showInputBox({
        prompt: t("The lesson: the agents that work on this project are told it"),
        ignoreFocusOut: true,
      });
      if (!text?.trim()) {
        return;
      }
      const here = t("This project");
      const scope = await vscode.window.showQuickPick([here, t("All your projects")], { placeHolder: t("Who is told the lesson") });
      if (!scope) {
        return;
      }
      const r = await guard(() => kiai.call("lesson.add", { text: text.trim(), all: scope !== here }));
      if (r) {
        void vscode.window.showInformationMessage(t("kiAI: taught the lesson {0}.", str(obj(r).id)));
      }
    },

    "kiai.showLessons": async () => {
      if (!ready()) {
        return;
      }
      const r = await guard(() => kiai.call("lesson.list"));
      if (r !== undefined) {
        const lessons = parseLessons(r);
        const lines = lessons.map(
          (l) =>
            `${l.id.padEnd(4)} ${(l.scope === "own" ? t("all your projects") : t("this project")).padEnd(18)} ${l.text}${
              l.status && l.status !== "active" ? `  (${l.status})` : ""
            }`,
        );
        await showText("lessons", lines.length > 0 ? lines.join("\n") + "\n" : t("No lessons yet."));
      }
    },

    "kiai.showStats": async () => {
      if (!ready()) {
        return;
      }
      const text = await guard(() => kiai.text(["stats"]));
      if (text !== undefined) {
        await showText("stats", text + "\n");
      }
    },

    "kiai.writeJournal": async () => {
      if (!ready()) {
        return;
      }
      const text = await vscode.window.withProgress(
        { location: vscode.ProgressLocation.Notification, title: t("kiAI is writing the journal") },
        () => guard(() => kiai.text(["journal"], { timeoutMs: 11 * 60 * 1000 })),
      );
      if (text !== undefined) {
        await showText("journal", text + "\n");
      }
    },

    "kiai.doctor": async () => {
      if (!folder) {
        void vscode.window.showErrorMessage(t("kiAI: open a folder first."));
        return;
      }
      const text = await guard(() => kiai.text(["doctor"]));
      if (text !== undefined) {
        await showText("doctor", text + "\n");
      }
    },

    "kiai.openShell": async () => {
      if (ready()) {
        await guard(async () => terminal(t("kiAI shell"), ["sh"]));
      }
    },

    "kiai.openBoard": async () => {
      if (ready()) {
        await guard(async () => terminal(t("kiAI board"), (await kiai.hasBoard()) ? ["board"] : ["edit", "-t"]));
      }
    },

    "kiai.answerPermission": async () => {
      if (!ready() || !(await loaded())) {
        return;
      }
      const perms = session.state?.permissions ?? [];
      const id = await pick(
        perms.map((p) => ({
          label: p.title,
          description: `${p.task} ${p.detail}`.trim(),
          ref: p.id,
        })),
        t("The request to answer"),
        t("kiAI: nothing asks for a permission."),
      );
      const p = perms.find((x) => x.id === id);
      if (!p) {
        return;
      }
      const option = await pick(
        [
          ...p.options.map((o) => ({ label: o.name, description: o.kind, ref: o.optionId })),
          { label: t("Cancel the request"), description: "", ref: "cancel" },
        ],
        p.title,
        "",
      );
      if (option) {
        await answer(p, option);
      }
    },

    "kiai.stopKernel": async () => {
      if (!ready()) {
        return;
      }
      stoppedByPerson = true;
      session.disengage();
      const out = await guard(() => kiai.text(["stop"]));
      if (out !== undefined) {
        void vscode.window.showInformationMessage(t("kiAI: the kernel of this project is stopped."));
      }
    },
  };

  for (const [id, f] of Object.entries(commands)) {
    context.subscriptions.push(
      vscode.commands.registerCommand(id, async (n?: unknown) => {
        // A command of the palette gets no item; a menu's gets the item.
        const node = typeof n === "object" && n !== null && "kind" in n && "ref" in n ? (n as Node) : undefined;
        try {
          await f(node);
        } catch (e) {
          fail(e);
        }
      }),
    );
  }

  return { session, roots };
}

export function deactivate(): void {
  // The session is disposed with the subscriptions of the context.
}
