// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

// Run the extension in a Visual Studio Code that @vscode/test-electron
// downloads, against a stand-in for kiai: `npm run test:vscode'.  It
// opens a window, so it is not part of `npm test'.

import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { runTests } from "@vscode/test-electron";
import { makeFake } from "../test/fake";

async function main(): Promise<void> {
  const fake = makeFake();
  fake.write("watch.txt", "subscribed to /repo\n");
  const workspace = fs.mkdtempSync(path.join(os.tmpdir(), "kiai-workspace-"));
  fs.mkdirSync(path.join(workspace, ".git"));
  fs.mkdirSync(path.join(workspace, ".vscode"));
  fs.writeFileSync(path.join(workspace, ".vscode", "settings.json"), JSON.stringify({ "kiai.path": fake.program, "kiai.issues.source": "memory" }));
  try {
    await runTests({
      extensionDevelopmentPath: path.resolve(__dirname, "..", ".."),
      extensionTestsPath: path.resolve(__dirname, "suite.js"),
      launchArgs: [workspace, "--disable-extensions", "--disable-workspace-trust"],
    });
  } finally {
    fake.remove();
    fs.rmSync(workspace, { recursive: true, force: true });
  }
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
