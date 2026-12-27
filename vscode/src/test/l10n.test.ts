// Copyright (C) 2026 Auralune
// SPDX-License-Identifier: GPL-3.0-or-later

// Every text a person sees has a Japanese translation.

import * as assert from "node:assert/strict";
import * as fs from "node:fs";
import * as path from "node:path";
import { test } from "node:test";

const root = path.resolve(__dirname, "..", "..");
const json = (file: string): Record<string, unknown> => JSON.parse(fs.readFileSync(path.join(root, file), "utf8"));

/** The first argument of every call of t in the sources. */
function messages(): string[] {
  const out = new Set<string>();
  const dir = path.join(root, "src");
  for (const file of fs.readdirSync(dir).filter((f) => f.endsWith(".ts"))) {
    const text = fs.readFileSync(path.join(dir, file), "utf8");
    for (const m of text.matchAll(/\bt\(\s*"((?:[^"\\]|\\.)*)"/g)) {
      out.add(JSON.parse(`"${m[1]}"`) as string);
    }
    assert.doesNotMatch(text, /\bt\(\s*['`]/, `${file}: write the message of t in double quotes`);
  }
  return [...out];
}

test("the bundle has a Japanese text for every message, and nothing else", () => {
  const bundle = json("l10n/bundle.l10n.ja.json");
  const used = messages();
  assert.ok(used.length > 30);
  assert.deepEqual(used.filter((m) => typeof bundle[m] !== "string" || bundle[m] === ""), []);
  assert.deepEqual(Object.keys(bundle).filter((k) => !used.includes(k)), []);
});

test("a translation keeps the places of its message", () => {
  const bundle = json("l10n/bundle.l10n.ja.json");
  for (const [en, ja] of Object.entries(bundle)) {
    const places = (s: string) => [...s.matchAll(/\{\d+\}/g)].map((m) => m[0]).sort();
    assert.deepEqual(places(String(ja)), places(en), en);
  }
});

test("package.nls has the same keys in both languages, all used", () => {
  const en = json("package.nls.json");
  const ja = json("package.nls.ja.json");
  assert.deepEqual(Object.keys(ja).sort(), Object.keys(en).sort());
  const manifest = fs.readFileSync(path.join(root, "package.json"), "utf8");
  const used = [...manifest.matchAll(/"%([^%"]+)%"/g)].map((m) => m[1] as string);
  assert.deepEqual([...new Set(used)].filter((k) => !(k in en)), []);
  assert.deepEqual(Object.keys(en).filter((k) => !used.includes(k)), []);
  // A link in a welcome text names the same command in both.
  for (const k of Object.keys(en)) {
    const links = (s: string) => [...s.matchAll(/\(command:[^)]+\)/g)].map((m) => m[0]);
    assert.deepEqual(links(String(ja[k])), links(String(en[k])), k);
  }
});

test("every command of the manifest is one the extension registers", () => {
  const manifest = json("package.json") as { contributes: { commands: { command: string }[]; menus: Record<string, { command: string }[]> } };
  const source = fs.readFileSync(path.join(root, "src", "extension.ts"), "utf8");
  const registered = [...source.matchAll(/^\s+"(kiai\.[A-Za-z]+)": async/gm)].map((m) => m[1] as string);
  const declared = manifest.contributes.commands.map((c) => c.command);
  assert.deepEqual([...declared].sort(), [...registered].sort());
  for (const items of Object.values(manifest.contributes.menus)) {
    for (const i of items) {
      assert.ok(declared.includes(i.command), i.command);
    }
  }
});
