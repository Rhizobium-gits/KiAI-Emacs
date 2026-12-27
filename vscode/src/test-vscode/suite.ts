// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

// What `npm run test:vscode' runs inside Visual Studio Code.

import * as assert from "node:assert/strict";
import * as vscode from "vscode";
import type { Api } from "../extension";

export async function run(): Promise<void> {
  const extension = vscode.extensions.getExtension<Api>("auralune.kiai");
  assert.ok(extension, "the extension is installed");
  const api = await extension.activate();

  // Activation alone asks nothing of kiai.
  assert.equal(api.session.engaged, false);
  assert.deepEqual(api.roots.tasks(), []);

  const commands = await vscode.commands.getCommands(true);
  const manifest = extension.packageJSON as { contributes: { commands: { command: string }[] } };
  for (const c of manifest.contributes.commands) {
    assert.ok(commands.includes(c.command), `${c.command} is registered`);
  }

  // Refresh asks the stand-in for kiai, and the views get their items.
  await vscode.commands.executeCommand("kiai.refresh");
  assert.equal(api.session.error, undefined);
  assert.deepEqual(api.roots.tasks().map((n) => n.ref), ["t3", "t2", "t1"]);
  assert.deepEqual(api.roots.autopilot().map((n) => n.ref), ["a1"]);
  assert.equal(api.roots.autopilot()[0]?.children.length, 2);
  assert.deepEqual(api.roots.issues().map((n) => n.ref), ["I1", "I2"]);
  assert.deepEqual(api.roots.agents().map((n) => n.ref), ["claude", "codex"]);

  // The log of a task is a read-only document.
  await vscode.commands.executeCommand("kiai.showLog", api.roots.tasks()[2]);
  const doc = vscode.window.activeTextEditor?.document;
  assert.equal(doc?.uri.scheme, "kiai");
  assert.match(doc?.getText() ?? "", /Do it/);

  await vscode.commands.executeCommand("kiai.stopKernel");
  assert.equal(api.session.engaged, false);
}
